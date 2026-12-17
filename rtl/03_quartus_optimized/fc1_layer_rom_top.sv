`timescale 1ns/1ps

module fc1_layer_rom_top #(
    parameter int DATA_W    = 16,
    parameter int ACC_W     = 32,
    parameter int K         = 400,
    parameter int N         = 120,
    parameter int TILE_ROWS = 4,
    parameter int TILE_COLS = 4
)(
    input  logic clk,
    input  logic rst_n,
    input  logic start,

    input  logic signed [DATA_W-1:0] vector [K],
    input  logic signed [DATA_W-1:0] bias   [N],

    output logic signed [DATA_W-1:0] result [N],
    output logic busy,
    output logic done
);

    localparam int NG = (N + TILE_COLS - 1) / TILE_COLS;

    localparam int LAST_ENTRY_CYCLE =
        (TILE_ROWS - 1) +
        (TILE_COLS - 1) +
        (K - 1);

    localparam int DRAIN_CYCLES = TILE_ROWS;

    logic signed [DATA_W-1:0] a_in [TILE_ROWS];
    logic                     a_valid_in [TILE_ROWS];

    logic signed [DATA_W-1:0] b_in [TILE_COLS];
    logic                     b_valid_in [TILE_COLS];

    logic acc_load;

    logic signed [ACC_W-1:0]
        acc_init [TILE_ROWS][TILE_COLS];

    logic signed [ACC_W-1:0]
        out_tile [TILE_ROWS][TILE_COLS];


    // ------------------------------------------------------------
    // FC1 ROM interface
    // ------------------------------------------------------------
    logic [13:0] rom_addr0;
    logic [13:0] rom_addr1;
    logic [13:0] rom_addr2;
    logic [13:0] rom_addr3;

    logic signed [15:0] rom_q0;
    logic signed [15:0] rom_q1;
    logic signed [15:0] rom_q2;
    logic signed [15:0] rom_q3;


    fc1_weight_rom weights_rom (
        .clk   (clk),

        .addr0 (rom_addr0),
        .addr1 (rom_addr1),
        .addr2 (rom_addr2),
        .addr3 (rom_addr3),

        .q0    (rom_q0),
        .q1    (rom_q1),
        .q2    (rom_q2),
        .q3    (rom_q3)
    );


    typedef enum logic [2:0] {
        S_IDLE,
        S_LOAD,
        S_PRIME,
        S_STREAM,
        S_DRAIN,
        S_STORE
    } state_t;

    state_t state;

    integer cyc;
    integer drain_cnt;
    integer base;
    integer group;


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


    // ------------------------------------------------------------
    // ROM addresses
    //
    // ROM is synchronous.
    //
    // PRIME requests cycle 0 weights.
    // During STREAM cycle x, ROM requests weights for cycle x+1.
    // Current rom_q values therefore belong to cycle x.
    // ------------------------------------------------------------
    always_comb begin

        rom_addr0 = group * K;
        rom_addr1 = group * K;
        rom_addr2 = group * K;
        rom_addr3 = group * K;


        if (state == S_PRIME) begin

            // Logical systolic cycle 0

            rom_addr0 = group * K + 0;

            // columns 1,2,3 are not valid yet
            // so safe address 0 is used
            rom_addr1 = group * K;
            rom_addr2 = group * K;
            rom_addr3 = group * K;

        end

        else if (state == S_STREAM) begin

            // Prefetch weights for logical cycle cyc+1

            if (((cyc + 1) - 0) >= 0 &&
                ((cyc + 1) - 0) < K)
                rom_addr0 =
                    group * K + ((cyc + 1) - 0);

            if (((cyc + 1) - 1) >= 0 &&
                ((cyc + 1) - 1) < K)
                rom_addr1 =
                    group * K + ((cyc + 1) - 1);

            if (((cyc + 1) - 2) >= 0 &&
                ((cyc + 1) - 2) < K)
                rom_addr2 =
                    group * K + ((cyc + 1) - 2);

            if (((cyc + 1) - 3) >= 0 &&
                ((cyc + 1) - 3) < K)
                rom_addr3 =
                    group * K + ((cyc + 1) - 3);

        end

    end


    // ------------------------------------------------------------
    // Inputs to systolic array
    // ------------------------------------------------------------
    always_comb begin

        for (int r = 0; r < TILE_ROWS; r = r + 1) begin
            a_in[r]       = '0;
            a_valid_in[r] = 1'b0;
        end

        for (int c = 0; c < TILE_COLS; c = c + 1) begin
            b_in[c]       = '0;
            b_valid_in[c] = 1'b0;
        end


        // Bias initialization
        for (int r = 0; r < TILE_ROWS; r = r + 1) begin

            for (int c = 0; c < TILE_COLS; c = c + 1) begin

                if ((base + c) < N) begin

                    acc_init[r][c] =
                        $signed(
                            {
                                {(ACC_W-DATA_W)
                                    {bias[base+c][DATA_W-1]}},
                                bias[base+c]
                            }
                        ) <<< 8;

                end
                else begin
                    acc_init[r][c] = '0;
                end

            end

        end


        if (state == S_STREAM) begin

            // ----------------------------------------------------
            // Vector skew
            // ----------------------------------------------------
            for (int r = 0; r < TILE_ROWS; r = r + 1) begin

                if ((cyc >= r) &&
                    ((cyc-r) < K)) begin

                    a_in[r]       = vector[cyc-r];
                    a_valid_in[r] = 1'b1;

                end

            end


            // ----------------------------------------------------
            // Weight skew
            //
            // rom_q already contains weights for current cyc.
            // ----------------------------------------------------

            if ((cyc >= 0) && (cyc < K)) begin
                b_in[0]       = rom_q0;
                b_valid_in[0] = 1'b1;
            end

            if ((cyc >= 1) && ((cyc-1) < K)) begin
                b_in[1]       = rom_q1;
                b_valid_in[1] = 1'b1;
            end

            if ((cyc >= 2) && ((cyc-2) < K)) begin
                b_in[2]       = rom_q2;
                b_valid_in[2] = 1'b1;
            end

            if ((cyc >= 3) && ((cyc-3) < K)) begin
                b_in[3]       = rom_q3;
                b_valid_in[3] = 1'b1;
            end

        end

    end


    assign acc_load = (state == S_LOAD);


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


    always_ff @(posedge clk or negedge rst_n) begin

        if (!rst_n) begin

            state     <= S_IDLE;

            busy      <= 1'b0;
            done      <= 1'b0;

            cyc       <= 0;
            drain_cnt <= 0;

            base      <= 0;
            group     <= 0;

            for (int rr = 0; rr < N; rr = rr + 1)
                result[rr] <= '0;

        end

        else begin

            done <= 1'b0;

            case (state)

                S_IDLE: begin

                    busy <= 1'b0;

                    if (start) begin

                        busy      <= 1'b1;

                        base      <= 0;
                        group     <= 0;

                        cyc       <= 0;
                        drain_cnt <= 0;

                        state <= S_LOAD;

                    end

                end


                S_LOAD: begin

                    cyc   <= 0;
                    state <= S_PRIME;

                end


                // Give synchronous ROM one cycle
                // to fetch logical cycle 0 weights
                S_PRIME: begin

                    cyc   <= 0;
                    state <= S_STREAM;

                end


                S_STREAM: begin

                    if (cyc == LAST_ENTRY_CYCLE) begin

                        drain_cnt <= 0;
                        state     <= S_DRAIN;

                    end
                    else begin

                        cyc <= cyc + 1;

                    end

                end


                S_DRAIN: begin

                    if (drain_cnt == DRAIN_CYCLES-1) begin

                        state <= S_STORE;

                    end
                    else begin

                        drain_cnt <= drain_cnt + 1;

                    end

                end


                S_STORE: begin

                    for (
                        int cc = 0;
                        cc < TILE_COLS;
                        cc = cc + 1
                    ) begin

                        if ((base+cc) < N)
                            result[base+cc]
                                <= rq(out_tile[0][cc]);

                    end


                    if (group == NG-1) begin

                        busy  <= 1'b0;
                        done  <= 1'b1;

                        state <= S_IDLE;

                    end
                    else begin

                        group <= group + 1;
                        base  <= base + TILE_COLS;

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
