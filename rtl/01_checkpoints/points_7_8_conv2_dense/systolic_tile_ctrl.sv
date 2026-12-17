`timescale 1ns/1ps
//=============================================================================
// systolic_tile_ctrl.sv  -- POINT 4 (streaming engine, K generalized)
//
// Same skewing idea proven in Point 3's systolic_ctrl_4x4, generalized to an
// arbitrary K (Conv1 needs K=25 instead of K=4), and using acc_load with a
// per-column bias (Conv1 has a bias per output filter/column) instead of a
// plain acc_clear (Point 3 had no bias).
//
// Row i of x_mat is fed starting at cycle i; column j of w_mat is fed
// starting at cycle j -- identical skewing rule as Point 3, just with K=25
// steps per row/column instead of 4.
//=============================================================================
module systolic_tile_ctrl #(
    parameter int ROWS   = 4,
    parameter int COLS   = 4,
    parameter int K      = 25,
    parameter int DATA_W = 16,
    parameter int ACC_W  = 32
) (
    input  logic clk,
    input  logic rst_n,

    input  logic start,                                    // 1-cycle pulse
    input  logic signed [DATA_W-1:0] x_mat    [ROWS][K],
    input  logic signed [DATA_W-1:0] w_mat    [K][COLS],
    input  logic signed [ACC_W-1:0]  bias_col [COLS],       // per-column bias, product scale

    output logic signed [DATA_W-1:0] a_in      [ROWS],
    output logic                     a_valid_in[ROWS],
    output logic signed [DATA_W-1:0] b_in      [COLS],
    output logic                     b_valid_in[COLS],
    output logic                     acc_load,
    output logic signed [ACC_W-1:0]  acc_init  [ROWS][COLS],

    output logic busy,
    output logic done                                        // 1-cycle pulse, tile ready
);

    localparam int LAST_ENTRY_CYCLE = (ROWS - 1) + (COLS - 1) + (K - 1);
    localparam int DRAIN_CYCLES     = 4;   // generous margin, see Point 3 README
    localparam int CNT_W            = $clog2(LAST_ENTRY_CYCLE + DRAIN_CYCLES + 2);

    typedef enum logic [1:0] {S_IDLE, S_LOAD, S_STREAM, S_DRAIN} state_t;
    state_t state;

    logic [CNT_W-1:0] cyc;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state    <= S_IDLE;
            cyc      <= '0;
            acc_load <= 1'b0;
            busy     <= 1'b0;
            done     <= 1'b0;
            for (int i = 0; i < ROWS; i++) begin
                a_in[i]       <= '0;
                a_valid_in[i] <= 1'b0;
            end
            for (int j = 0; j < COLS; j++) begin
                b_in[j]       <= '0;
                b_valid_in[j] <= 1'b0;
            end
            for (int i = 0; i < ROWS; i++)
                for (int j = 0; j < COLS; j++)
                    acc_init[i][j] <= '0;
        end else begin
            acc_load <= 1'b0;
            done     <= 1'b0;

            unique case (state)

                S_IDLE: begin
                    busy <= 1'b0;
                    if (start) begin
                        state <= S_LOAD;
                        busy  <= 1'b1;
                        // broadcast each column's bias to every row of that column
                        for (int i = 0; i < ROWS; i++)
                            for (int j = 0; j < COLS; j++)
                                acc_init[i][j] <= bias_col[j];
                        acc_load <= 1'b1;
                    end
                end

                S_LOAD: begin
                    state <= S_STREAM;
                    cyc   <= '0;
                end

                S_STREAM: begin
                    for (int i = 0; i < ROWS; i++) begin
                        if (cyc >= i && (cyc - i) < K) begin
                            a_in[i]       <= x_mat[i][cyc - i];
                            a_valid_in[i] <= 1'b1;
                        end else begin
                            a_in[i]       <= '0;
                            a_valid_in[i] <= 1'b0;
                        end
                    end
                    for (int j = 0; j < COLS; j++) begin
                        if (cyc >= j && (cyc - j) < K) begin
                            b_in[j]       <= w_mat[cyc - j][j];
                            b_valid_in[j] <= 1'b1;
                        end else begin
                            b_in[j]       <= '0;
                            b_valid_in[j] <= 1'b0;
                        end
                    end

                    if (cyc == LAST_ENTRY_CYCLE) begin
                        state <= S_DRAIN;
                        cyc   <= '0;
                    end else begin
                        cyc <= cyc + 1'b1;
                    end
                end

                S_DRAIN: begin
                    for (int i = 0; i < ROWS; i++) a_valid_in[i] <= 1'b0;
                    for (int j = 0; j < COLS; j++) b_valid_in[j] <= 1'b0;
                    if (cyc == DRAIN_CYCLES - 1) begin
                        state <= S_IDLE;
                        busy  <= 1'b0;
                        done  <= 1'b1;
                    end else begin
                        cyc <= cyc + 1'b1;
                    end
                end

                default: state <= S_IDLE;
            endcase
        end
    end

endmodule
