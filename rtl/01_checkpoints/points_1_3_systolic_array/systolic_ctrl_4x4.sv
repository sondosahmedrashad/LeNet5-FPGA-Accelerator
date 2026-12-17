`timescale 1ns/1ps
//=============================================================================
// systolic_ctrl_4x4.sv  -- POINT 3 (controller half)
//
// Drives a 4x4 systolic_4x4 array to compute Y = X * W for X, W both 4x4
// (K = 4). Generates the skewed activation/weight streams:
//
//   row i of X is fed starting at cycle i      -> PE[i][j] sees X[i][k]
//   col j of W is fed starting at cycle j      -> PE[i][j] sees W[k][j]
//                                                  at cycle t = i + j + k
//
// which is exactly the timing every PE[i][j] needs, because a value takes
// j cycles to travel right from column 0 to column j, and i cycles to
// travel down from row 0 to row i.
//
// FSM: IDLE -> CLEAR -> STREAM -> DRAIN -> DONE
//=============================================================================
module systolic_ctrl_4x4 #(
    parameter int ROWS   = 4,
    parameter int COLS   = 4,
    parameter int K      = 4,
    parameter int DATA_W = 16,
    parameter int ACC_W  = 32
) (
    input  logic clk,
    input  logic rst_n,

    input  logic start,                                   // 1-cycle pulse
    input  logic signed [DATA_W-1:0] x_mat [ROWS][K],      // activations, M x K
    input  logic signed [DATA_W-1:0] w_mat [K][COLS],      // weights,     K x N

    // Drives systolic_4x4
    output logic signed [DATA_W-1:0] a_in      [ROWS],
    output logic                     a_valid_in[ROWS],
    output logic signed [DATA_W-1:0] b_in      [COLS],
    output logic                     b_valid_in[COLS],
    output logic                     acc_clear,
    output logic                     acc_load,

    output logic busy,
    output logic done                                        // 1-cycle pulse, tile is ready
);

    // Total cycles the last element needs to enter: t = (ROWS-1)+(COLS-1)+(K-1)
    // Extra drain cycles let the last MAC (issued at that cycle) register into acc_out.
    localparam int LAST_ENTRY_CYCLE = (ROWS - 1) + (COLS - 1) + (K - 1);
    localparam int DRAIN_CYCLES     = 2;
    localparam int CNT_W            = $clog2(LAST_ENTRY_CYCLE + DRAIN_CYCLES + 2);

    typedef enum logic [1:0] {S_IDLE, S_CLEAR, S_STREAM, S_DRAIN} state_t;
    state_t state;

    logic [CNT_W-1:0] cyc;   // cycle counter, valid during S_STREAM/S_DRAIN

    integer i, j, k_idx;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state     <= S_IDLE;
            cyc       <= '0;
            acc_clear <= 1'b0;
            acc_load  <= 1'b0;
            busy      <= 1'b0;
            done      <= 1'b0;
            for (i = 0; i < ROWS; i++) begin
                a_in[i]       <= '0;
                a_valid_in[i] <= 1'b0;
            end
            for (j = 0; j < COLS; j++) begin
                b_in[j]       <= '0;
                b_valid_in[j] <= 1'b0;
            end
        end else begin
            acc_clear <= 1'b0;
            acc_load  <= 1'b0;
            done      <= 1'b0;

            unique case (state)

                S_IDLE: begin
                    busy <= 1'b0;
                    if (start) begin
                        state     <= S_CLEAR;
                        acc_clear <= 1'b1;   // zero every accumulator before the tile
                        busy      <= 1'b1;
                    end
                end

                S_CLEAR: begin
                    state <= S_STREAM;
                    cyc   <= '0;
                end

                S_STREAM: begin
                    // Row i gets X[i][k] when (cyc - i) == k, for 0 <= k < K
                    for (i = 0; i < ROWS; i++) begin
                        if (cyc >= i && (cyc - i) < K) begin
                            a_in[i]       <= x_mat[i][cyc - i];
                            a_valid_in[i] <= 1'b1;
                        end else begin
                            a_in[i]       <= '0;
                            a_valid_in[i] <= 1'b0;
                        end
                    end
                    // Col j gets W[k][j] when (cyc - j) == k, for 0 <= k < K
                    for (j = 0; j < COLS; j++) begin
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
                    // stop driving new data, let the last MAC register into acc_out
                    for (i = 0; i < ROWS; i++) begin
                        a_valid_in[i] <= 1'b0;
                    end
                    for (j = 0; j < COLS; j++) begin
                        b_valid_in[j] <= 1'b0;
                    end
                    if (cyc == DRAIN_CYCLES - 1) begin
                        state <= S_IDLE;
                        busy  <= 1'b0;
                        done  <= 1'b1;      // out_tile is valid this cycle
                    end else begin
                        cyc <= cyc + 1'b1;
                    end
                end

                default: state <= S_IDLE;
            endcase
        end
    end

endmodule
