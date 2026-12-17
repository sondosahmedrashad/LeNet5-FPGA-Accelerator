`timescale 1ns/1ps
//=============================================================================
// conv1_top.sv  -- POINT 4 (top-level orchestrator)
//
// Iterates:
//   patch_base  = 0, 4, 8, ..., 780      (196 groups of 4 patches)
//     filter_base = 0, 4                 (filters 0-3, then 4-5 padded)
//       -> one 4x4 tile through conv1_mapper + conv1_tile_ctrl + systolic_4x4
//       -> requantize each valid (patch,filter) result, Q(16,16)->Q8.8
//       -> store into out_mem[filter][row][col]
//
// 196 * 2 = 392 tile computations total to cover 784 patches x 6 filters.
//=============================================================================
module conv1_top #(
    parameter int DATA_W    = 16,
    parameter int ACC_W     = 32,
    parameter int IMG_SIZE  = 32,
    parameter int KH        = 5,
    parameter int KW        = 5,
    parameter int K         = 25,
    parameter int OUT_SIZE  = 28,
    parameter int NFILT     = 6,
    parameter int TILE_ROWS = 4,
    parameter int TILE_COLS = 4
) (
    input  logic clk,
    input  logic rst_n,
    input  logic start,

    input  logic signed [DATA_W-1:0] image  [IMG_SIZE][IMG_SIZE],
    input  logic signed [DATA_W-1:0] weight [NFILT][KH][KW],
    input  logic signed [DATA_W-1:0] bias   [NFILT],

    output logic signed [DATA_W-1:0] out_mem [NFILT][OUT_SIZE][OUT_SIZE],

    output logic busy,
    output logic done
);

    localparam int NUM_PATCHES     = OUT_SIZE*OUT_SIZE;                 // 784
    localparam int NUM_PATCH_GRPS  = (NUM_PATCHES + TILE_ROWS - 1)/TILE_ROWS; // 196
    localparam int NUM_FILT_GRPS   = (NFILT + TILE_COLS - 1)/TILE_COLS;       // 2

    // ---- mapper (combinational) ----
    logic [$clog2(NUM_PATCH_GRPS*TILE_ROWS)-1:0] patch_base_r;
    logic [$clog2(NUM_FILT_GRPS*TILE_COLS)-1:0]  filter_base_r;

    logic signed [DATA_W-1:0] x_tile   [TILE_ROWS][K];
    logic signed [DATA_W-1:0] w_tile   [K][TILE_COLS];
    logic signed [ACC_W-1:0]  bias_col [TILE_COLS];

    conv1_mapper #(
        .DATA_W(DATA_W), .ACC_W(ACC_W), .IMG_SIZE(IMG_SIZE),
        .KH(KH), .KW(KW), .K(K), .OUT_SIZE(OUT_SIZE), .NFILT(NFILT),
        .TILE_ROWS(TILE_ROWS), .TILE_COLS(TILE_COLS)
    ) u_mapper (
        .image       (image),
        .weight      (weight),
        .bias        (bias),
        .patch_base  (patch_base_r),
        .filter_base (filter_base_r),
        .x_tile      (x_tile),
        .w_tile      (w_tile),
        .bias_col    (bias_col)
    );

    // ---- tile controller ----
    logic signed [DATA_W-1:0] a_in      [TILE_ROWS];
    logic                     a_valid_in[TILE_ROWS];
    logic signed [DATA_W-1:0] b_in      [TILE_COLS];
    logic                     b_valid_in[TILE_COLS];
    logic                     acc_load;
    logic signed [ACC_W-1:0]  acc_init  [TILE_ROWS][TILE_COLS];
    logic                     tile_start, tile_busy, tile_done;

    conv1_tile_ctrl #(
        .ROWS(TILE_ROWS), .COLS(TILE_COLS), .K(K), .DATA_W(DATA_W), .ACC_W(ACC_W)
    ) u_tile_ctrl (
        .clk        (clk),
        .rst_n      (rst_n),
        .start      (tile_start),
        .x_mat      (x_tile),
        .w_mat      (w_tile),
        .bias_col   (bias_col),
        .a_in       (a_in),
        .a_valid_in (a_valid_in),
        .b_in       (b_in),
        .b_valid_in (b_valid_in),
        .acc_load   (acc_load),
        .acc_init   (acc_init),
        .busy       (tile_busy),
        .done       (tile_done)
    );

    // ---- the same verified 4x4 array from Point 2/3 ----
    logic signed [ACC_W-1:0] out_tile [TILE_ROWS][TILE_COLS];

    systolic_4x4 #(
        .ROWS(TILE_ROWS), .COLS(TILE_COLS), .DATA_W(DATA_W), .ACC_W(ACC_W)
    ) u_array (
        .clk         (clk),
        .rst_n       (rst_n),
        .a_in        (a_in),
        .a_valid_in  (a_valid_in),
        .b_in        (b_in),
        .b_valid_in  (b_valid_in),
        .acc_clear   (1'b0),        // Conv1 always uses acc_load (bias), never plain clear
        .acc_load    (acc_load),
        .acc_init    (acc_init),
        .out_tile    (out_tile)
    );

    // ---- requantize: round-half-away-from-zero, product scale (2^16) -> Q8.8 ----
    function automatic logic signed [DATA_W-1:0] requant(input logic signed [ACC_W-1:0] acc);
        logic signed [ACC_W-1:0] mag, q;
        begin
            if (acc >= 0) begin
                q = (acc + 32'sd128) >>> 8;
            end else begin
                mag = -acc;
                q   = -((mag + 32'sd128) >>> 8);
            end
            requant = q[DATA_W-1:0];
        end
    endfunction

    // ---- top FSM: walk patch groups x filter groups ----
    typedef enum logic [1:0] {S_IDLE, S_ISSUE, S_WAIT, S_STORE_ADV} state_t;
    state_t state;

    logic [$clog2(NUM_PATCH_GRPS)-1:0] pg;   // patch group index 0..195
    logic                              fg;   // filter group index 0..1

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state         <= S_IDLE;
            pg            <= '0;
            fg            <= 1'b0;
            patch_base_r  <= '0;
            filter_base_r <= '0;
            tile_start    <= 1'b0;
            busy          <= 1'b0;
            done          <= 1'b0;
        end else begin
            tile_start <= 1'b0;
            done       <= 1'b0;

            unique case (state)

                S_IDLE: begin
                    busy <= 1'b0;
                    if (start) begin
                        pg            <= '0;
                        fg            <= 1'b0;
                        patch_base_r  <= '0;
                        filter_base_r <= '0;
                        busy          <= 1'b1;
                        state         <= S_ISSUE;
                    end
                end

                S_ISSUE: begin
                    // patch_base_r/filter_base_r already set; mapper output settles combinationally
                    tile_start <= 1'b1;
                    state      <= S_WAIT;
                end

                S_WAIT: begin
                    if (tile_done) state <= S_STORE_ADV;
                end

                S_STORE_ADV: begin
                    // store this tile's valid results
                    for (int p = 0; p < TILE_ROWS; p++) begin
                        automatic int unsigned patch_idx = patch_base_r + p;
                        automatic int unsigned prow      = patch_idx / OUT_SIZE;
                        automatic int unsigned pcol      = patch_idx % OUT_SIZE;
                        if (patch_idx < NUM_PATCHES) begin
                            for (int c = 0; c < TILE_COLS; c++) begin
                                automatic int unsigned f = filter_base_r + c;
                                if (f < NFILT)
                                    out_mem[f][prow][pcol] <= requant(out_tile[p][c]);
                            end
                        end
                    end

                    // advance filter group, then patch group
                    if (fg == 1'b0) begin
                        fg            <= 1'b1;
                        filter_base_r <= TILE_COLS;   // 4
                        state         <= S_ISSUE;
                    end else if (pg == NUM_PATCH_GRPS-1) begin
                        state <= S_IDLE;
                        busy  <= 1'b0;
                        done  <= 1'b1;
                    end else begin
                        pg            <= pg + 1'b1;
                        fg            <= 1'b0;
                        patch_base_r  <= patch_base_r + TILE_ROWS;
                        filter_base_r <= '0;
                        state         <= S_ISSUE;
                    end
                end

                default: state <= S_IDLE;
            endcase
        end
    end

endmodule
