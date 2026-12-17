`timescale 1ns/1ps

module conv2_layer_rom_top #(
    parameter int DATA_W    = 16,
    parameter int ACC_W     = 32,

    parameter int IN_CH     = 6,
    parameter int IN_SIZE   = 14,

    parameter int NFILT     = 16,

    parameter int KH        = 5,
    parameter int KW        = 5,

    parameter int OUT_SIZE  = 10,

    parameter int TILE_ROWS = 4,
    parameter int TILE_COLS = 4
)(
    input logic clk,
    input logic rst_n,
    input logic start,

    input logic signed [DATA_W-1:0]
        image [IN_CH][IN_SIZE][IN_SIZE],

    input logic signed [DATA_W-1:0]
        bias [NFILT],

    output logic signed [DATA_W-1:0]
        out_mem [NFILT][OUT_SIZE][OUT_SIZE],

    output logic busy,
    output logic done
);

    // ============================================================
    // Conv2 dimensions
    // ============================================================

    localparam int K =
        IN_CH * KH * KW;              // 150

    localparam int NP =
        OUT_SIZE * OUT_SIZE;          // 100

    localparam int PG =
        (NP + TILE_ROWS - 1)
        / TILE_ROWS;                  // 25

    localparam int FG =
        (NFILT + TILE_COLS - 1)
        / TILE_COLS;                  // 4

    localparam int LAST_ENTRY_CYCLE =
        (TILE_ROWS - 1) +
        (TILE_COLS - 1) +
        (K - 1);                      // 155

    localparam int DRAIN_CYCLES =
        TILE_ROWS;                    // 4


    // ============================================================
    // Systolic Array Inputs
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
    // ROM Interface
    // ============================================================

    logic [9:0] rom_addr [TILE_COLS];

    logic signed [DATA_W-1:0]
        rom_q [TILE_COLS];


    conv2_weight_rom #(
        .DATA_W (DATA_W)
    ) weight_rom (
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
    // State Machine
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

    // Keep patch coordinates directly.
    // This removes runtime patch / 10 and patch % 10.
    integer patch_row_base;
    integer patch_col_base;


    // ============================================================
    // Q16.16 -> Q8.8
    // ============================================================

    function automatic logic signed [DATA_W-1:0] rq(
        input logic signed [ACC_W-1:0] a
    );

        logic signed [ACC_W-1:0] q;
        logic signed [ACC_W-1:0] m;

        begin

            if (a >= 0) begin
                q = (a + 128) >>> 8;
            end

            else begin
                m = -a;
                q = -((m + 128) >>> 8);
            end

            rq = q[DATA_W-1:0];

        end

    endfunction


    // ============================================================
    // Decode flattened Conv2 K index
    //
    // K layout:
    //   channel 0 : 0..24
    //   channel 1 : 25..49
    //   ...
    //   channel 5 : 125..149
    //
    // No runtime division/modulo.
    // ============================================================

    function automatic integer k_channel(
        input integer k_idx
    );

        begin

            if (k_idx < 25)
                k_channel = 0;
            else if (k_idx < 50)
                k_channel = 1;
            else if (k_idx < 75)
                k_channel = 2;
            else if (k_idx < 100)
                k_channel = 3;
            else if (k_idx < 125)
                k_channel = 4;
            else
                k_channel = 5;

        end

    endfunction


    function automatic integer k_within_channel(
        input integer k_idx
    );

        begin

            if (k_idx < 25)
                k_within_channel = k_idx;
            else if (k_idx < 50)
                k_within_channel = k_idx - 25;
            else if (k_idx < 75)
                k_within_channel = k_idx - 50;
            else if (k_idx < 100)
                k_within_channel = k_idx - 75;
            else if (k_idx < 125)
                k_within_channel = k_idx - 100;
            else
                k_within_channel = k_idx - 125;

        end

    endfunction


    function automatic integer kernel_row(
        input integer k_local
    );

        begin

            if (k_local < 5)
                kernel_row = 0;
            else if (k_local < 10)
                kernel_row = 1;
            else if (k_local < 15)
                kernel_row = 2;
            else if (k_local < 20)
                kernel_row = 3;
            else
                kernel_row = 4;

        end

    endfunction


    function automatic integer kernel_col(
        input integer k_local
    );

        begin

            if (k_local < 5)
                kernel_col = k_local;
            else if (k_local < 10)
                kernel_col = k_local - 5;
            else if (k_local < 15)
                kernel_col = k_local - 10;
            else if (k_local < 20)
                kernel_col = k_local - 15;
            else
                kernel_col = k_local - 20;

        end

    endfunction


    // ============================================================
    // Combinational Datapath
    // ============================================================

    always_comb begin

        // --------------------------------------------------------
        // Defaults
        // --------------------------------------------------------

        for (int r = 0; r < TILE_ROWS; r = r + 1) begin

            a_in[r]       = '0;
            a_valid_in[r] = 1'b0;

        end


        for (int c = 0; c < TILE_COLS; c = c + 1) begin

            b_in[c]       = '0;
            b_valid_in[c] = 1'b0;

            rom_addr[c] =
                filter_group * K;

        end


        // --------------------------------------------------------
        // Bias initialization
        // --------------------------------------------------------

        for (int r = 0; r < TILE_ROWS; r = r + 1) begin

            for (int c = 0; c < TILE_COLS; c = c + 1) begin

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
        // ROM Address Generation
        // --------------------------------------------------------

        if (state == S_PRIME) begin

            for (int c = 0; c < TILE_COLS; c = c + 1) begin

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

            for (int c = 0; c < TILE_COLS; c = c + 1) begin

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
        // Stream activations + weights
        // --------------------------------------------------------

        if (state == S_STREAM) begin

            // ====================================================
            // ACTIVATIONS
            // ====================================================

            for (int r = 0; r < TILE_ROWS; r = r + 1) begin

                if ((cyc >= r) &&
                    ((cyc-r) < K)) begin

                    automatic integer k_idx;
                    automatic integer k_local;
                    automatic integer ch;
                    automatic integer kr;
                    automatic integer kc;

                    automatic integer p_row;
                    automatic integer p_col;

                    k_idx = cyc - r;

                    ch      = k_channel(k_idx);
                    k_local = k_within_channel(k_idx);

                    kr = kernel_row(k_local);
                    kc = kernel_col(k_local);


                    // --------------------------------------------
                    // Determine patch coordinates for tile row r.
                    //
                    // At most one OUT_SIZE boundary can be crossed
                    // because TILE_ROWS = 4.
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
                            [ch]
                            [p_row + kr]
                            [p_col + kc];

                        a_valid_in[r] = 1'b1;

                    end

                end

            end


            // ====================================================
            // WEIGHTS
            // ====================================================

            for (int c = 0; c < TILE_COLS; c = c + 1) begin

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
    // Load bias
    // ============================================================

    assign acc_load =
        (state == S_LOAD);


    // ============================================================
    // Existing 4x4 Systolic Array
    // ============================================================

    systolic_4x4 #(
        .DATA_W (DATA_W),
        .ACC_W  (ACC_W),
        .ROWS   (TILE_ROWS),
        .COLS   (TILE_COLS)
    ) arr (
        .clk            (clk),
        .rst_n          (rst_n),

        .a_in           (a_in),
        .a_valid_in     (a_valid_in),

        .b_in           (b_in),
        .b_valid_in     (b_valid_in),

        .acc_clear      (1'b0),

        .acc_load       (acc_load),
        .acc_init       (acc_init),

        .out_tile       (out_tile)
    );


    // ============================================================
    // Main Controller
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

                    for (
                        int r = 0;
                        r < TILE_ROWS;
                        r = r + 1
                    ) begin

                        for (
                            int c = 0;
                            c < TILE_COLS;
                            c = c + 1
                        ) begin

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
                                <= rq(out_tile[r][c]);

                            end

                        end

                    end


                    // ---------------------------------------------
                    // Finished last filter group?
                    // ---------------------------------------------

                    if (filter_group == FG-1) begin

                        if (patch_group == PG-1) begin

                            busy <= 1'b0;
                            done <= 1'b1;

                            state <= S_IDLE;

                        end

                        else begin

                            patch_group <=
                                patch_group + 1;

                            filter_group <= 0;
                            filter_base  <= 0;


                            // =====================================
                            // Advance flattened patch position
                            // by 4 using row/column counters.
                            //
                            // Replaces / OUT_SIZE and % OUT_SIZE.
                            // =====================================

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