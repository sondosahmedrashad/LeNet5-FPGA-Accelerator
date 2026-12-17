`timescale 1ns/1ps
//=============================================================================
// systolic_stream_ctrl.sv  -- POINT 10 (Zynq edition): BRAM-fed tile controller
//
// Same job as conv1_tile_ctrl / systolic_tile_ctrl (Points 3,4,7,8): load the
// per-column bias into every PE, then stream K activation/weight pairs into
// the boundary of the unchanged systolic_4x4 so that PE[i][j] sees
// x[i][k] and w[k][j] on the same clock edge.
//
// Difference: the original controllers selected x_mat[i][cyc-i] and
// w_mat[cyc-j][j] out of fully-expanded im2col matrices (huge multiplexers).
// Here a single tap counter k addresses block RAM:
//   * row i  reads ACT RAM at   win_base[i] + off(k)       (4 read ports)
//   * all 4 columns read ONE weight-ROM word at w_base + k (4 weights/word)
// and the skew is produced by short delay lines: row i and column j are
// delayed by i and j cycles -- exactly the "row i starts at cycle i, column j
// starts at cycle j" rule of the original controllers.
//
// Tap offset off(k) for convolution windows (channel-major, row-major):
//   off = ch*W*W + kr*W + kc,  advanced incrementally (no multiply/divide):
//     kc <  KW-1           : off += 1
//     kc == KW-1, kr<KH-1  : off += step_row  (= W - (KW-1))
//     kc == KW-1, kr==KH-1 : off += step_ch   (= W*W - (KH-1)*W - (KW-1))
// For dense layers (conv_mode = 0) off = k.
//
// Latency tap-counter -> a_in[0]/b_in[0] : 4 cycles
//   (address register, 2-cycle BRAM read, a_in/b_in register)
//=============================================================================
module systolic_stream_ctrl #(
    parameter int ROWS   = 4,
    parameter int COLS   = 4,
    parameter int DATA_W = 16,
    parameter int ACC_W  = 32,
    parameter int ACT_AW = 12,
    parameter int W_AW   = 14,
    parameter int K_W    = 9,
    parameter int KH     = 5,
    parameter int KW     = 5
) (
    input  logic clk,
    input  logic rst_n,

    // ---- tile configuration, stable from start until done ----
    input  logic                      start,          // 1-cycle pulse
    input  logic [K_W-1:0]            k_len,          // taps per tile (25/150/400/120/84)
    input  logic                      conv_mode,
    input  logic [ACT_AW-1:0]         step_row,
    input  logic [ACT_AW-1:0]         step_ch,
    input  logic [ACT_AW-1:0]         win_base [ROWS],
    input  logic [W_AW-1:0]           w_base,
    input  logic [COLS*DATA_W-1:0]    bias_word,      // column j bias at [j*16 +: 16], Q8.8

    // ---- memory read ports (2-cycle read latency) ----
    output logic [ACT_AW-1:0]         act_addr  [ROWS],
    input  logic [DATA_W-1:0]         act_rdata [ROWS],
    output logic [W_AW-1:0]           w_addr,
    input  logic [COLS*DATA_W-1:0]    w_rdata,

    // ---- to systolic_4x4 ----
    output logic signed [DATA_W-1:0]  a_in       [ROWS],
    output logic                      a_valid_in [ROWS],
    output logic signed [DATA_W-1:0]  b_in       [COLS],
    output logic                      b_valid_in [COLS],
    output logic                      acc_load,
    output logic signed [ACC_W-1:0]   acc_init   [ROWS][COLS],

    output logic busy,
    output logic done                                  // 1-cycle pulse, out_tile valid
);

    // 4 (pipeline) + ROWS-1 (row skew) + COLS-1 (travel to last column)
    // + 1 (MAC edge of PE[ROWS-1][COLS-1]) + 1 margin
    localparam int FLUSH_CYCLES = 4 + (ROWS - 1) + (COLS - 1) + 2;
    localparam int FL_W         = $clog2(FLUSH_CYCLES + 1);

    typedef enum logic [1:0] {S_IDLE, S_LOAD, S_STREAM, S_FLUSH} state_t;
    state_t state;

    logic [K_W-1:0]    k;
    logic [ACT_AW-1:0] off;
    logic [2:0]        kr, kc;
    logic [FL_W-1:0]   fl;

    logic v_addr, v_mem1, v_mem2;       // tap-valid aligned with the memory pipeline

    // ------------------------------------------------------------------
    // Control: bias load + tap counter + address generation
    // ------------------------------------------------------------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state    <= S_IDLE;
            k        <= '0;
            off      <= '0;
            kr       <= '0;
            kc       <= '0;
            fl       <= '0;
            v_addr   <= 1'b0;
            v_mem1   <= 1'b0;
            v_mem2   <= 1'b0;
            acc_load <= 1'b0;
            busy     <= 1'b0;
            done     <= 1'b0;
            w_addr   <= '0;
            for (int i = 0; i < ROWS; i++) begin
                act_addr[i] <= '0;
                for (int j = 0; j < COLS; j++) acc_init[i][j] <= '0;
            end
        end else begin
            acc_load <= 1'b0;
            done     <= 1'b0;
            v_addr   <= 1'b0;
            v_mem1   <= v_addr;
            v_mem2   <= v_mem1;

            unique case (state)

                S_IDLE: begin
                    busy <= 1'b0;
                    if (start) begin
                        // broadcast each column's bias to every row (bias_q88 <<< 8)
                        for (int i = 0; i < ROWS; i++)
                            for (int j = 0; j < COLS; j++)
                                acc_init[i][j] <= $signed({{(ACC_W-DATA_W){bias_word[j*DATA_W+DATA_W-1]}},
                                                           bias_word[j*DATA_W +: DATA_W]}) <<< 8;
                        acc_load <= 1'b1;
                        busy     <= 1'b1;
                        state    <= S_LOAD;
                    end
                end

                S_LOAD: begin                   // PEs load acc_init at the end of this cycle
                    k     <= '0;
                    off   <= '0;
                    kr    <= '0;
                    kc    <= '0;
                    state <= S_STREAM;
                end

                S_STREAM: begin
                    for (int i = 0; i < ROWS; i++)
                        act_addr[i] <= win_base[i] + off;
                    w_addr <= w_base + k;
                    v_addr <= 1'b1;

                    if (!conv_mode || kc != KW - 1) begin
                        kc  <= kc + 1'b1;
                        off <= off + 1'b1;
                    end else if (kr != KH - 1) begin
                        kc  <= '0;
                        kr  <= kr + 1'b1;
                        off <= off + step_row;
                    end else begin
                        kc  <= '0;
                        kr  <= '0;
                        off <= off + step_ch;
                    end

                    if (k == k_len - 1'b1) begin
                        state <= S_FLUSH;
                        fl    <= '0;
                    end else begin
                        k <= k + 1'b1;
                    end
                end

                S_FLUSH: begin
                    if (fl == FLUSH_CYCLES - 1) begin
                        state <= S_IDLE;
                        busy  <= 1'b0;
                        done  <= 1'b1;
                    end else begin
                        fl <= fl + 1'b1;
                    end
                end

                default: state <= S_IDLE;
            endcase
        end
    end

    // ------------------------------------------------------------------
    // Data: memory outputs -> a_in/b_in register -> skew delay lines
    // pipe[r][0] is the a_in/b_in register, pipe[r][t] adds t cycles.
    // ------------------------------------------------------------------
    logic signed [DATA_W-1:0] a_pipe [ROWS][ROWS];
    logic                     av_pipe[ROWS][ROWS];
    logic signed [DATA_W-1:0] b_pipe [COLS][COLS];
    logic                     bv_pipe[COLS][COLS];

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (int i = 0; i < ROWS; i++)
                for (int t = 0; t < ROWS; t++) begin
                    a_pipe[i][t]  <= '0;
                    av_pipe[i][t] <= 1'b0;
                end
            for (int j = 0; j < COLS; j++)
                for (int t = 0; t < COLS; t++) begin
                    b_pipe[j][t]  <= '0;
                    bv_pipe[j][t] <= 1'b0;
                end
        end else begin
            for (int i = 0; i < ROWS; i++) begin
                a_pipe[i][0]  <= v_mem2 ? $signed(act_rdata[i]) : '0;
                av_pipe[i][0] <= v_mem2;
                for (int t = 1; t < ROWS; t++) begin
                    a_pipe[i][t]  <= a_pipe[i][t-1];
                    av_pipe[i][t] <= av_pipe[i][t-1];
                end
            end
            for (int j = 0; j < COLS; j++) begin
                b_pipe[j][0]  <= v_mem2 ? $signed(w_rdata[j*DATA_W +: DATA_W]) : '0;
                bv_pipe[j][0] <= v_mem2;
                for (int t = 1; t < COLS; t++) begin
                    b_pipe[j][t]  <= b_pipe[j][t-1];
                    bv_pipe[j][t] <= bv_pipe[j][t-1];
                end
            end
        end
    end

    always_comb begin
        for (int i = 0; i < ROWS; i++) begin
            a_in[i]       = a_pipe[i][i];
            a_valid_in[i] = av_pipe[i][i];
        end
        for (int j = 0; j < COLS; j++) begin
            b_in[j]       = b_pipe[j][j];
            b_valid_in[j] = bv_pipe[j][j];
        end
    end

endmodule
