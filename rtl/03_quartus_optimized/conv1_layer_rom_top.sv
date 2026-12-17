`timescale 1ns/1ps

module conv1_layer_rom_top #(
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
)(
    input logic clk,
    input logic rst_n,
    input logic start,

    input logic signed [DATA_W-1:0]
        image [IMG_SIZE][IMG_SIZE],

    // Conv1 weights are stored internally in ROM.
    input logic signed [DATA_W-1:0]
        bias [NFILT],

    output logic signed [DATA_W-1:0]
        out_mem [NFILT][OUT_SIZE][OUT_SIZE],

    output logic busy,
    output logic done
);

    // ============================================================
    // Dimensions
    // ============================================================

    localparam int NUM_PATCHES =
        OUT_SIZE * OUT_SIZE;                  // 784

    localparam int NUM_PATCH_GRPS =
        (NUM_PATCHES + TILE_ROWS - 1)
        / TILE_ROWS;                          // 196

    localparam int NUM_FILT_GRPS =
        (NFILT + TILE_COLS - 1)
        / TILE_COLS;                          // 2

    localparam int LAST_ENTRY_CYCLE =
        (TILE_ROWS - 1)
        + (TILE_COLS - 1)
        + (K - 1);                            // 30

    localparam int DRAIN_CYCLES =
        TILE_ROWS;                            // 4


    // ============================================================
    // Systolic inputs
    // ============================================================

    logic signed [DATA_W-1:0]
        a_in [TILE_ROWS];

    logic
        a_valid_in [TILE_ROWS];

    logic signed [DATA_W-1:0]
        b_in [TILE_COLS];

    logic
        b_valid_in [TILE_COLS];


    // ============================================================
    // Accumulator
    // ============================================================

    logic acc_load;

    logic signed [ACC_W-1:0]
        acc_init [TILE_ROWS][TILE_COLS];

    logic signed [ACC_W-1:0]
        out_tile [TILE_ROWS][TILE_COLS];


    // ============================================================
    // Weight ROM
    // ============================================================

    logic [5:0] rom_addr [TILE_COLS];

    logic signed [DATA_W-1:0]
        rom_q [TILE_COLS];


    conv1_weight_rom #(
        .DATA_W (DATA_W)
    ) u_weight_rom (
        .clk   (clk),

        .addr0 (rom_addr[0]),
        .addr1 (rom_addr[1]),
        .addr2 (rom_addr[2]),
        .addr3 (rom_addr[3]),

        .q0    (rom_q[0]),
        .q1    (rom_q[1]),
        .q2    (rom_q[2]),
        .q3    (rom_q[3])
    );


    // ============================================================
    // Controller states
    // ============================================================

    typedef enum logic [2:0] {
        S_IDLE,
        S_LOAD,
        S_PRIME,
        S_STREAM,
        S_DRAIN,
        S_STORE
    } state_t;

    state_t state;


    // ============================================================
    // Counters
    // ============================================================

    integer cyc;
    integer drain_cnt;

    integer filter_base;
    integer patch_group;
    integer filter_group;

    // Instead of flattened patch_base / OUT_SIZE and
    // patch_base % OUT_SIZE, keep row and column directly.
    integer patch_row_base;
    integer patch_col_base;


    // ============================================================
    // Requantization
    // ============================================================

    function automatic logic signed [DATA_W-1:0] requant(
        input logic signed [ACC_W-1:0] acc
    );

        logic signed [ACC_W-1:0] mag;
        logic signed [ACC_W-1:0] q;

        begin

            if (acc >= 0) begin

                q = (acc + 128) >>> 8;

            end

            else begin

                mag = -acc;

                q = -((mag + 128) >>> 8);

            end

            requant = q[DATA_W-1:0];

        end

    endfunction


    // ============================================================
    // Kernel-row lookup
    //
    // Replaces runtime k / 5.
    // ============================================================

    function automatic integer kernel_row(
        input integer k_idx
    );

        begin

            if (k_idx < 5)
                kernel_row = 0;

            else if (k_idx < 10)
                kernel_row = 1;

            else if (k_idx < 15)
                kernel_row = 2;

            else if (k_idx < 20)
                kernel_row = 3;

            else
                kernel_row = 4;

        end

    endfunction


    // ============================================================
    // Kernel-column lookup
    //
    // Replaces runtime k % 5.
    // ============================================================

    function automatic integer kernel_col(
        input integer k_idx
    );

        begin

            if (k_idx < 5)
                kernel_col = k_idx;

            else if (k_idx < 10)
                kernel_col = k_idx - 5;

            else if (k_idx < 15)
                kernel_col = k_idx - 10;

            else if (k_idx < 20)
                kernel_col = k_idx - 15;

            else
                kernel_col = k_idx - 20;

        end

    endfunction


    // ============================================================
    // Combinational datapath
    // ============================================================

    always_comb begin

        // --------------------------------------------------------
        // Defaults
        // --------------------------------------------------------

        for (int r = 0; r < TILE_ROWS; r++) begin

            a_in[r]       = '0;
            a_valid_in[r] = 1'b0;

        end


        for (int c = 0; c < TILE_COLS; c++) begin

            b_in[c]       = '0;
            b_valid_in[c] = 1'b0;

            // Safe default ROM address
            rom_addr[c] = filter_group * K;

        end


        // --------------------------------------------------------
        // Bias initialization
        // --------------------------------------------------------

        for (int r = 0; r < TILE_ROWS; r++) begin

            for (int c = 0; c < TILE_COLS; c++) begin

                if ((filter_base + c) < NFILT) begin

                    acc_init[r][c] =
                        $signed(
                            {
                                {(ACC_W-DATA_W)
                                    {bias[filter_base+c][DATA_W-1]}},
                                bias[filter_base+c]
                            }
                        ) <<< 8;

                end

                else begin

                    acc_init[r][c] = '0;

                end

            end

        end


        // --------------------------------------------------------
        // ROM addressing
        // --------------------------------------------------------

        if (state == S_PRIME) begin

            for (int c = 0; c < TILE_COLS; c++) begin

                if ((0 >= c) &&
                    ((0-c) < K) &&
                    ((filter_base+c) < NFILT)) begin

                    rom_addr[c] =
                        filter_group*K +
                        (0-c);

                end

            end

        end


        else if (state == S_STREAM) begin

            // Prefetch weights for logical cycle cyc+1

            for (int c = 0; c < TILE_COLS; c++) begin

                if (((cyc+1) >= c) &&
                    (((cyc+1)-c) < K) &&
                    ((filter_base+c) < NFILT)) begin

                    rom_addr[c] =
                        filter_group*K +
                        ((cyc+1)-c);

                end

            end

        end


        // --------------------------------------------------------
        // Stream data into systolic array
        // --------------------------------------------------------

        if (state == S_STREAM) begin

            // ====================================================
            // A side: image patch values
            // ====================================================

            for (int r = 0; r < TILE_ROWS; r++) begin

                if ((cyc >= r) &&
                    ((cyc-r) < K)) begin

                    automatic integer k_idx;
                    automatic integer k_row;
                    automatic integer k_col;

                    automatic integer p_row;
                    automatic integer p_col;

                    k_idx = cyc - r;

                    k_row = kernel_row(k_idx);
                    k_col = kernel_col(k_idx);

                    // --------------------------------------------
                    // Patch r is patch_base + r.
                    // Since TILE_ROWS = 4 and OUT_SIZE = 28,
                    // at most one row boundary can be crossed.
                    // --------------------------------------------

                    p_row = patch_row_base;
                    p_col = patch_col_base + r;

                    if (p_col >= OUT_SIZE) begin

                        p_col = p_col - OUT_SIZE;
                        p_row = p_row + 1;

                    end


                    if (p_row < OUT_SIZE) begin

                        a_in[r] =
                            image
                            [
                                p_row + k_row
                            ]
                            [
                                p_col + k_col
                            ];

                        a_valid_in[r] = 1'b1;

                    end

                end

            end


            // ====================================================
            // B side: ROM weights
            // ====================================================

            for (int c = 0; c < TILE_COLS; c++) begin

                if ((cyc >= c) &&
                    ((cyc-c) < K) &&
                    ((filter_base+c) < NFILT)) begin

                    b_in[c]       = rom_q[c];
                    b_valid_in[c] = 1'b1;

                end

            end

        end

    end


    // ============================================================
    // Bias load into PE accumulators
    // ============================================================

    assign acc_load =
        (state == S_LOAD);


    // ============================================================
    // Existing verified 4x4 systolic array
    // ============================================================

    systolic_4x4 #(
        .ROWS   (TILE_ROWS),
        .COLS   (TILE_COLS),
        .DATA_W (DATA_W),
        .ACC_W  (ACC_W)
    ) u_array (
        .clk         (clk),
        .rst_n       (rst_n),

        .a_in        (a_in),
        .a_valid_in  (a_valid_in),

        .b_in        (b_in),
        .b_valid_in  (b_valid_in),

        .acc_clear   (1'b0),

        .acc_load    (acc_load),
        .acc_init    (acc_init),

        .out_tile    (out_tile)
    );


    // ============================================================
    // Main FSM
    // ============================================================

    always_ff @(posedge clk or negedge rst_n) begin

        if (!rst_n) begin

            state        <= S_IDLE;

            busy         <= 1'b0;
            done         <= 1'b0;

            cyc          <= 0;
            drain_cnt    <= 0;

            filter_base  <= 0;

            patch_group  <= 0;
            filter_group <= 0;

            patch_row_base <= 0;
            patch_col_base <= 0;

        end

        else begin

            done <= 1'b0;


            case (state)

                // =================================================
                // IDLE
                // =================================================

                S_IDLE: begin

                    busy <= 1'b0;

                    if (start) begin

                        busy         <= 1'b1;

                        cyc          <= 0;
                        drain_cnt    <= 0;

                        filter_base  <= 0;

                        patch_group  <= 0;
                        filter_group <= 0;

                        patch_row_base <= 0;
                        patch_col_base <= 0;

                        state <= S_LOAD;

                    end

                end


                // =================================================
                // LOAD BIAS
                // =================================================

                S_LOAD: begin

                    cyc <= 0;

                    state <= S_PRIME;

                end


                // =================================================
                // PRIME ROM
                // =================================================

                S_PRIME: begin

                    cyc <= 0;

                    state <= S_STREAM;

                end


                // =================================================
                // STREAM
                // =================================================

                S_STREAM: begin

                    if (cyc == LAST_ENTRY_CYCLE) begin

                        drain_cnt <= 0;

                        state <= S_DRAIN;

                    end

                    else begin

                        cyc <= cyc + 1;

                    end

                end


                // =================================================
                // DRAIN
                // =================================================

                S_DRAIN: begin

                    if (drain_cnt == DRAIN_CYCLES-1) begin

                        state <= S_STORE;

                    end

                    else begin

                        drain_cnt <= drain_cnt + 1;

                    end

                end


                // =================================================
                // STORE OUTPUT TILE
                // =================================================

                S_STORE: begin

                    for (int r = 0; r < TILE_ROWS; r++) begin

                        for (int c = 0; c < TILE_COLS; c++) begin

                            automatic integer store_row;
                            automatic integer store_col;

                            store_row =
                                patch_row_base;

                            store_col =
                                patch_col_base + r;

                            if (store_col >= OUT_SIZE) begin

                                store_col =
                                    store_col - OUT_SIZE;

                                store_row =
                                    store_row + 1;

                            end


                            if (
                                (store_row < OUT_SIZE)
                                &&
                                ((filter_base+c) < NFILT)
                            ) begin

                                out_mem
                                [filter_base+c]
                                [store_row]
                                [store_col]
                                <= requant(
                                    out_tile[r][c]
                                );

                            end

                        end

                    end


                    // ------------------------------------------------
                    // Advance filter group first
                    // ------------------------------------------------

                    if (filter_group == NUM_FILT_GRPS-1) begin

                        // --------------------------------------------
                        // Finished all patches?
                        // --------------------------------------------

                        if (patch_group == NUM_PATCH_GRPS-1) begin

                            busy <= 1'b0;
                            done <= 1'b1;

                            state <= S_IDLE;

                        end

                        else begin

                            patch_group <=
                                patch_group + 1;

                            filter_group <= 0;

                            filter_base <= 0;


                            // ========================================
                            // Advance patch position by TILE_ROWS.
                            //
                            // Replaces:
                            // patch_base = patch_base + 4
                            // followed by / OUT_SIZE and % OUT_SIZE.
                            // ========================================

                            if (
                                (patch_col_base + TILE_ROWS)
                                >= OUT_SIZE
                            ) begin

                                patch_col_base <=
                                    patch_col_base
                                    + TILE_ROWS
                                    - OUT_SIZE;

                                patch_row_base <=
                                    patch_row_base + 1;

                            end

                            else begin

                                patch_col_base <=
                                    patch_col_base
                                    + TILE_ROWS;

                            end


                            state <= S_LOAD;

                        end

                    end

                    else begin

                        filter_group <=
                            filter_group + 1;

                        filter_base <=
                            filter_base + TILE_COLS;

                        state <= S_LOAD;

                    end

                end


                default: begin

                    state <= S_IDLE;

                end

            endcase

        end

    end

endmodule
