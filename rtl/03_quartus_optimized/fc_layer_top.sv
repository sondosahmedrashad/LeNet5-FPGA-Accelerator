`timescale 1ns/1ps

module fc_layer_top #(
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
    input  logic signed [DATA_W-1:0] weight [N][K],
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

    logic                     acc_load;

    logic signed [ACC_W-1:0]
        acc_init [TILE_ROWS][TILE_COLS];

    logic signed [ACC_W-1:0]
        out_tile [TILE_ROWS][TILE_COLS];

    typedef enum logic [2:0] {
        S_IDLE,
        S_LOAD,
        S_STREAM,
        S_DRAIN,
        S_STORE
    } state_t;

    state_t state;

    integer cyc;
    integer drain_cnt;
    integer base;
    integer group;
    integer idx;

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

    always_comb begin

        for (int r = 0; r < TILE_ROWS; r = r + 1) begin
            a_in[r]       = '0;
            a_valid_in[r] = 1'b0;
        end

        for (int c = 0; c < TILE_COLS; c = c + 1) begin
            b_in[c]       = '0;
            b_valid_in[c] = 1'b0;
        end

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

            for (int r = 0; r < TILE_ROWS; r = r + 1) begin

                if ((cyc >= r) &&
                    ((cyc-r) < K)) begin

                    a_in[r]       = vector[cyc-r];
                    a_valid_in[r] = 1'b1;

                end

            end

            for (int c = 0; c < TILE_COLS; c = c + 1) begin

                if ((cyc >= c) &&
                    ((cyc-c) < K) &&
                    ((base+c) < N)) begin

                    b_in[c] =
                        weight[base+c][cyc-c];

                    b_valid_in[c] = 1'b1;

                end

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

                        state     <= S_LOAD;

                    end

                end

                S_LOAD: begin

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

                    for (int cc = 0; cc < TILE_COLS; cc = cc + 1) begin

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