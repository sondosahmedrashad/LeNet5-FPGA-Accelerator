`timescale 1ns/1ps
//=============================================================================
// lenet5_accel_core.sv  -- POINT 10 (Zynq edition): complete LeNet-5 datapath
//
// ONE shared 4x4 output-stationary systolic array (pe_os + systolic_4x4 of
// Points 1-2, unchanged) executes all five compute layers, one after another:
//
//   Conv1  X 784x25  * W 25x6    196 patch groups x 2 filter groups  (K=25)
//   ReLU1 (on write) -> MaxPool1 (sequential, 2x2/2)
//   Conv2  X 100x150 * W 150x16   25 patch groups x 4 filter groups  (K=150)
//   ReLU2 (on write) -> MaxPool2 -> Flatten (identity: Pool2 is stored
//                                  channel/row-major = FC1 input order)
//   FC1 400->120 (30 groups, K=400) -> ReLU
//   FC2 120->84  (21 groups, K=120) -> ReLU
//   FC3  84->10  ( 3 groups, K=84)  -> logits -> argmax
//
// Tiling, bias alignment (bias <<< 8), requantisation (round half away from
// zero) and tensor ordering are the same as conv1_top / conv2_top /
// fc_layer_top, so every stored value is bit-identical to the Point 9 RTL.
// What changed is WHERE data lives (block RAM instead of registers/ports)
// and HOW it is addressed (counters instead of / and % and wide muxes).
//=============================================================================
module lenet5_accel_core
    import lenet5_pkg::*;
#(
    parameter        WROM_FILE = "weight_rom.mem",
    parameter        BROM_FILE = "bias_rom.mem"
) (
    input  logic                     clk,
    input  logic                     rst_n,

    // image loading (32x32 Q8.8, row-major), accepted while not busy
    input  logic                     img_we,
    input  logic [9:0]               img_addr,
    input  logic signed [DATA_W-1:0] img_wdata,

    input  logic                     start,
    output logic                     busy,
    output logic                     done,          // 1-cycle pulse
    output logic [3:0]               pred_class,
    output logic signed [DATA_W-1:0] logits [10],
    output logic [31:0]              cycles         // clock cycles of the last inference
);

    localparam int ROWS = 4;
    localparam int COLS = 4;

    // =====================================================================
    // Memories
    // =====================================================================
    // ACT RAM, two identical copies -> 4 simultaneous reads for the 4 tile rows
    logic                     act_we;
    logic [ACT_AW-1:0]        act_waddr;
    logic [DATA_W-1:0]        act_wdata;
    logic [ACT_AW-1:0]        s_act_addr  [ROWS];
    logic [DATA_W-1:0]        s_act_rdata [ROWS];

    ram_dp #(.DW(DATA_W), .DEPTH(ACT_DEPTH), .AW(ACT_AW)) u_act_ram0 (
        .clk     (clk),
        .a_we    (act_we),
        .a_addr  (act_we ? act_waddr : s_act_addr[0]),
        .a_wdata (act_wdata),
        .a_rdata (s_act_rdata[0]),
        .b_addr  (s_act_addr[1]),
        .b_rdata (s_act_rdata[1])
    );

    ram_dp #(.DW(DATA_W), .DEPTH(ACT_DEPTH), .AW(ACT_AW)) u_act_ram1 (
        .clk     (clk),
        .a_we    (act_we),
        .a_addr  (act_we ? act_waddr : s_act_addr[2]),
        .a_wdata (act_wdata),
        .a_rdata (s_act_rdata[2]),
        .b_addr  (s_act_addr[3]),
        .b_rdata (s_act_rdata[3])
    );

    // CONV RAM: port A written by the conv store, port B read by MaxPool
    logic                     conv_we;
    logic [CONV_AW-1:0]       conv_waddr;
    logic [DATA_W-1:0]        conv_wdata;
    logic [CONV_AW-1:0]       pool_raddr;
    logic [DATA_W-1:0]        pool_rdata;
    logic [DATA_W-1:0]        conv_a_rdata_unused;

    ram_dp #(.DW(DATA_W), .DEPTH(CONV_DEPTH), .AW(CONV_AW)) u_conv_ram (
        .clk     (clk),
        .a_we    (conv_we),
        .a_addr  (conv_waddr),
        .a_wdata (conv_wdata),
        .a_rdata (conv_a_rdata_unused),
        .b_addr  (pool_raddr),
        .b_rdata (pool_rdata)
    );

    // weight / bias ROMs
    logic [WROM_AW-1:0]       s_w_addr;
    logic [4*DATA_W-1:0]      s_w_rdata;
    logic [BROM_AW-1:0]       b_addr;
    logic [4*DATA_W-1:0]      b_rdata;

    rom_sync #(.DW(4*DATA_W), .DEPTH(WROM_DEPTH), .AW(WROM_AW), .INIT_FILE(WROM_FILE), .STYLE("block"))
        u_weight_rom (.clk(clk), .addr(s_w_addr), .rdata(s_w_rdata));

    rom_sync #(.DW(4*DATA_W), .DEPTH(BROM_DEPTH), .AW(BROM_AW), .INIT_FILE(BROM_FILE), .STYLE("distributed"))
        u_bias_rom (.clk(clk), .addr(b_addr), .rdata(b_rdata));

    // =====================================================================
    // Shared compute engine: stream controller + systolic_4x4 (unchanged)
    // =====================================================================
    logic                     s_start, s_busy, s_done;
    logic [8:0]               cfg_k;
    logic                     cfg_conv;
    logic [ACT_AW-1:0]        cfg_step_row, cfg_step_ch;
    logic [ACT_AW-1:0]        win_base [ROWS];
    logic [WROM_AW-1:0]       wg_base;

    logic signed [DATA_W-1:0] a_in  [ROWS];
    logic                     a_vld [ROWS];
    logic signed [DATA_W-1:0] b_in  [COLS];
    logic                     b_vld [COLS];
    logic                     acc_load;
    logic signed [ACC_W-1:0]  acc_init [ROWS][COLS];
    logic signed [ACC_W-1:0]  out_tile [ROWS][COLS];

    systolic_stream_ctrl #(
        .ROWS(ROWS), .COLS(COLS), .DATA_W(DATA_W), .ACC_W(ACC_W),
        .ACT_AW(ACT_AW), .W_AW(WROM_AW), .K_W(9), .KH(5), .KW(5)
    ) u_stream (
        .clk        (clk),
        .rst_n      (rst_n),
        .start      (s_start),
        .k_len      (cfg_k),
        .conv_mode  (cfg_conv),
        .step_row   (cfg_step_row),
        .step_ch    (cfg_step_ch),
        .win_base   (win_base),
        .w_base     (wg_base),
        .bias_word  (b_rdata),          // stable from S_TILE_GO until the next tile
        .act_addr   (s_act_addr),
        .act_rdata  (s_act_rdata),
        .w_addr     (s_w_addr),
        .w_rdata    (s_w_rdata),
        .a_in       (a_in),
        .a_valid_in (a_vld),
        .b_in       (b_in),
        .b_valid_in (b_vld),
        .acc_load   (acc_load),
        .acc_init   (acc_init),
        .busy       (s_busy),
        .done       (s_done)
    );

    systolic_4x4 #(.ROWS(ROWS), .COLS(COLS), .DATA_W(DATA_W), .ACC_W(ACC_W)) u_array (
        .clk        (clk),
        .rst_n      (rst_n),
        .a_in       (a_in),
        .a_valid_in (a_vld),
        .b_in       (b_in),
        .b_valid_in (b_vld),
        .acc_clear  (1'b0),
        .acc_load   (acc_load),
        .acc_init   (acc_init),
        .out_tile   (out_tile)
    );

    // =====================================================================
    // Layer configuration
    // =====================================================================
    layer_t                   layer;
    logic [5:0]               cfg_w;          // conv input width  (32 / 14)
    logic [4:0]               cfg_out;        // conv output width (28 / 10)
    logic [7:0]               cfg_npg;        // patch groups (196 / 25 / 1)
    logic [4:0]               cfg_nfg;        // filter groups
    logic [6:0]               cfg_nf;         // filters / neurons
    logic [ACT_AW-1:0]        cfg_act_base;
    logic [WROM_AW-1:0]       cfg_wbase;
    logic [BROM_AW-1:0]       cfg_bbase;
    logic [CONV_AW-1:0]       cfg_out_base;   // CONV RAM (conv) or ACT RAM (FC1/FC2) base
    logic                     cfg_relu;
    logic [CONV_AW-1:0]       cmul [COLS];    // c * out_plane

    // tile iteration state
    logic [7:0]               pg;             // patch group
    logic [4:0]               fg;             // filter group
    logic [6:0]               fidx;           // 4*fg  (first filter of the group)
    logic [9:0]               pidx;           // 4*pg  (first patch of the group)
    logic [4:0]               pcol;           // column of the group's first patch
    logic [ACT_AW-1:0]        prow_base;      // act_base + row*W
    logic [CONV_AW-1:0]       f_base;         // output address of filter fidx, patch 0

    // store pipeline
    logic [1:0]               sp, sc;
    logic signed [ACC_W-1:0]  st0_val;
    logic [CONV_AW-1:0]       st0_addr;
    logic                     st0_we;
    logic [3:0]               st0_idx;
    logic signed [DATA_W-1:0] st1_q;
    logic [CONV_AW-1:0]       st1_addr;
    logic                     st1_we;
    logic [3:0]               st1_idx;
    logic                     st_active;
    layer_t                   st_layer;       // layer of the values currently in the pipeline

    // pooling
    logic                     pool2;          // 0: Pool1 (C1 -> P1), 1: Pool2 (C2 -> P2)
    logic [4:0]               pl_in_w, pl_out_w;
    logic [4:0]               pl_nch;
    logic [4:0]               pl_c, pl_r, pl_q;
    logic [1:0]               pl_ph;
    logic [CONV_AW-1:0]       pl_in_ptr;
    logic [ACT_AW-1:0]        pl_out_ptr;
    logic                     t0_v, t1_v, t2_v;
    logic [1:0]               t0_ph, t1_ph, t2_ph;
    logic [ACT_AW-1:0]        t0_o, t1_o, t2_o;
    logic signed [DATA_W-1:0] pl_max;
    logic                     pool_we;
    logic [ACT_AW-1:0]        pool_waddr;
    logic [DATA_W-1:0]        pool_wdata;

    // image load
    logic                     img_we_r;
    logic [ACT_AW-1:0]        img_waddr_r;
    logic [DATA_W-1:0]        img_wdata_r;

    // argmax
    logic [3:0]               am_idx;
    logic signed [DATA_W-1:0] am_best;

    logic [2:0]               wait_cnt;

    typedef enum logic [3:0] {
        S_IDLE, S_LAYER_INIT, S_TILE_PREP, S_TILE_BIAS1, S_TILE_BIAS2, S_TILE_GO, S_TILE_WAIT,
        S_STORE, S_STORE_FLUSH, S_TILE_NEXT, S_POOL_INIT, S_POOL_RUN, S_POOL_FLUSH,
        S_ARGMAX, S_DONE
    } state_t;
    state_t state;

    // ACT RAM write bus (image load, pooling and FC1/FC2 stores never overlap)
    assign act_we    = img_we_r | pool_we | (st1_we & (st_layer == LY_FC1 || st_layer == LY_FC2));
    assign act_waddr = img_we_r ? img_waddr_r : pool_we ? pool_waddr : st1_addr[ACT_AW-1:0];
    assign act_wdata = img_we_r ? img_wdata_r : pool_we ? pool_wdata : st1_q;

    assign conv_we    = st1_we & (st_layer == LY_CONV1 || st_layer == LY_CONV2);
    assign conv_waddr = st1_addr;
    assign conv_wdata = st1_q;

    // =====================================================================
    // Main sequencer
    // =====================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state        <= S_IDLE;
            layer        <= LY_CONV1;
            busy         <= 1'b0;
            done         <= 1'b0;
            pred_class   <= '0;
            cycles       <= '0;
            s_start      <= 1'b0;
            cfg_k        <= '0;
            cfg_conv     <= 1'b0;
            cfg_step_row <= '0;
            cfg_step_ch  <= '0;
            cfg_w        <= '0;
            cfg_out      <= '0;
            cfg_npg      <= '0;
            cfg_nfg      <= '0;
            cfg_nf       <= '0;
            cfg_act_base <= '0;
            cfg_wbase    <= '0;
            cfg_bbase    <= '0;
            cfg_out_base <= '0;
            cfg_relu     <= 1'b0;
            pg           <= '0;
            fg           <= '0;
            fidx         <= '0;
            pidx         <= '0;
            pcol         <= '0;
            prow_base    <= '0;
            f_base       <= '0;
            wg_base      <= '0;
            b_addr       <= '0;
            sp           <= '0;
            sc           <= '0;
            st_active    <= 1'b0;
            st_layer     <= LY_CONV1;
            pool2        <= 1'b0;
            pl_in_w      <= '0;
            pl_out_w     <= '0;
            pl_nch       <= '0;
            pl_c         <= '0;
            pl_r         <= '0;
            pl_q         <= '0;
            pl_ph        <= '0;
            pl_in_ptr    <= '0;
            pl_out_ptr   <= '0;
            wait_cnt     <= '0;
            am_idx       <= '0;
            am_best      <= '0;
            img_we_r     <= 1'b0;
            img_waddr_r  <= '0;
            img_wdata_r  <= '0;
            for (int c = 0; c < COLS; c++) cmul[c] <= '0;
            for (int p = 0; p < ROWS; p++) win_base[p] <= '0;
            for (int i = 0; i < 10; i++) logits[i] <= '0;
        end else begin
            s_start  <= 1'b0;
            done     <= 1'b0;
            img_we_r <= 1'b0;
            if (busy) cycles <= cycles + 1'b1;

            // FC3 results land in the logits register (no ReLU)
            if (st1_we && st_layer == LY_FC3) logits[st1_idx] <= st1_q;

            unique case (state)

                // ---------------------------------------------------------
                S_IDLE: begin
                    if (img_we) begin
                        img_we_r    <= 1'b1;
                        img_waddr_r <= ACT_AW'(ACT_IMG) + img_addr;
                        img_wdata_r <= img_wdata;
                    end
                    if (start) begin
                        busy   <= 1'b1;
                        cycles <= '0;
                        layer  <= LY_CONV1;
                        state  <= S_LAYER_INIT;
                    end
                end

                // ---------------------------------------------------------
                S_LAYER_INIT: begin
                    unique case (layer)
                        LY_CONV1: begin
                            cfg_k <= 25;  cfg_conv <= 1'b1; cfg_w <= 32; cfg_out <= 28;
                            cfg_npg <= 196; cfg_nfg <= 2; cfg_nf <= 6;
                            cfg_act_base <= ACT_IMG; cfg_wbase <= WROM_C1; cfg_bbase <= BROM_C1;
                            cfg_out_base <= CONV_C1; cfg_relu <= 1'b1;
                            cfg_step_row <= 32 - 4;  cfg_step_ch <= 1024 - 4*32 - 4;
                        end
                        LY_CONV2: begin
                            cfg_k <= 150; cfg_conv <= 1'b1; cfg_w <= 14; cfg_out <= 10;
                            cfg_npg <= 25; cfg_nfg <= 4; cfg_nf <= 16;
                            cfg_act_base <= ACT_P1; cfg_wbase <= WROM_C2; cfg_bbase <= BROM_C2;
                            cfg_out_base <= CONV_C2; cfg_relu <= 1'b1;
                            cfg_step_row <= 14 - 4;  cfg_step_ch <= 196 - 4*14 - 4;
                        end
                        LY_FC1: begin
                            cfg_k <= 400; cfg_conv <= 1'b0; cfg_w <= 0; cfg_out <= 0;
                            cfg_npg <= 1; cfg_nfg <= 30; cfg_nf <= 120;
                            cfg_act_base <= ACT_P2; cfg_wbase <= WROM_FC1; cfg_bbase <= BROM_FC1;
                            cfg_out_base <= ACT_FC1; cfg_relu <= 1'b1;
                            cfg_step_row <= 0; cfg_step_ch <= 0;
                        end
                        LY_FC2: begin
                            cfg_k <= 120; cfg_conv <= 1'b0; cfg_w <= 0; cfg_out <= 0;
                            cfg_npg <= 1; cfg_nfg <= 21; cfg_nf <= 84;
                            cfg_act_base <= ACT_FC1; cfg_wbase <= WROM_FC2; cfg_bbase <= BROM_FC2;
                            cfg_out_base <= ACT_FC2; cfg_relu <= 1'b1;
                            cfg_step_row <= 0; cfg_step_ch <= 0;
                        end
                        default: begin // LY_FC3
                            cfg_k <= 84;  cfg_conv <= 1'b0; cfg_w <= 0; cfg_out <= 0;
                            cfg_npg <= 1; cfg_nfg <= 3; cfg_nf <= 10;
                            cfg_act_base <= ACT_FC2; cfg_wbase <= WROM_FC3; cfg_bbase <= BROM_FC3;
                            cfg_out_base <= 0; cfg_relu <= 1'b0;
                            cfg_step_row <= 0; cfg_step_ch <= 0;
                        end
                    endcase
                    // loop state: first patch group, first filter group
                    pg        <= '0;
                    fg        <= '0;
                    fidx      <= '0;
                    pidx      <= '0;
                    pcol      <= '0;
                    unique case (layer)
                        LY_CONV1: begin prow_base <= ACT_IMG; wg_base <= WROM_C1;  f_base <= CONV_C1; end
                        LY_CONV2: begin prow_base <= ACT_P1;  wg_base <= WROM_C2;  f_base <= CONV_C2; end
                        LY_FC1:   begin prow_base <= ACT_P2;  wg_base <= WROM_FC1; f_base <= ACT_FC1; end
                        LY_FC2:   begin prow_base <= ACT_FC1; wg_base <= WROM_FC2; f_base <= ACT_FC2; end
                        default:  begin prow_base <= ACT_FC2; wg_base <= WROM_FC3; f_base <= '0;      end
                    endcase
                    unique case (layer)
                        LY_CONV1: begin cmul[0] <= 0; cmul[1] <= 784; cmul[2] <= 1568; cmul[3] <= 2352; end
                        LY_CONV2: begin cmul[0] <= 0; cmul[1] <= 100; cmul[2] <= 200;  cmul[3] <= 300;  end
                        default:  begin cmul[0] <= 0; cmul[1] <= 1;   cmul[2] <= 2;    cmul[3] <= 3;    end
                    endcase
                    state <= S_TILE_PREP;
                end

                // ---------------------------------------------------------
                // Tile: window bases of the 4 patches, bias ROM read
                // ---------------------------------------------------------
                S_TILE_PREP: begin
                    for (int p = 0; p < ROWS; p++) begin
                        automatic logic [5:0] c = pcol + p;
                        if (!cfg_conv)
                            win_base[p] <= cfg_act_base;
                        else if (c >= cfg_out)       // patch wraps to the next output row
                            win_base[p] <= prow_base + cfg_w + (c - cfg_out);
                        else
                            win_base[p] <= prow_base + c;
                    end
                    b_addr <= cfg_bbase + fg;
                    state  <= S_TILE_BIAS1;
                end

                S_TILE_BIAS1: state <= S_TILE_BIAS2;       // ROM latches address

                S_TILE_BIAS2: begin                        // ROM output register loads
                    s_start <= 1'b1;
                    state   <= S_TILE_GO;
                end

                S_TILE_GO: begin                           // b_rdata valid, stream starts now
                    state <= S_TILE_WAIT;
                end

                S_TILE_WAIT: begin
                    if (s_done) begin
                        sp        <= '0;
                        sc        <= '0;
                        st_active <= 1'b1;
                        st_layer  <= layer;
                        state     <= S_STORE;
                    end
                end

                // ---------------------------------------------------------
                // Store: walk (patch p, column c), 16 values for conv,
                // row 0 only (4 values) for dense layers
                // ---------------------------------------------------------
                S_STORE: begin
                    if (sc != COLS - 1) begin
                        sc <= sc + 1'b1;
                    end else begin
                        sc <= '0;
                        if (cfg_conv && sp != ROWS - 1) begin
                            sp <= sp + 1'b1;
                        end else begin
                            st_active <= 1'b0;
                            wait_cnt  <= '0;
                            state     <= S_STORE_FLUSH;
                        end
                    end
                end

                S_STORE_FLUSH: begin
                    if (wait_cnt == 3'd2) state <= S_TILE_NEXT;
                    else wait_cnt <= wait_cnt + 1'b1;
                end

                // ---------------------------------------------------------
                S_TILE_NEXT: begin
                    if (fg != cfg_nfg - 1) begin
                        fg      <= fg + 1'b1;
                        fidx    <= fidx + 7'd4;
                        wg_base <= wg_base + cfg_k;
                        f_base  <= f_base + (cfg_conv ? (cmul[2] << 1) : CONV_AW'(4));   // + 4*out_plane or + 4
                        state   <= S_TILE_PREP;
                    end else if (pg != cfg_npg - 1) begin
                        fg      <= '0;
                        fidx    <= '0;
                        wg_base <= cfg_wbase;
                        f_base  <= cfg_out_base;
                        pg      <= pg + 1'b1;
                        pidx    <= pidx + 10'd4;
                        if (pcol + 4 >= cfg_out) begin
                            pcol      <= pcol + 5'd4 - cfg_out;
                            prow_base <= prow_base + cfg_w;
                        end else begin
                            pcol      <= pcol + 5'd4;
                        end
                        state   <= S_TILE_PREP;
                    end else begin
                        unique case (layer)
                            LY_CONV1: begin pool2 <= 1'b0; state <= S_POOL_INIT; end
                            LY_CONV2: begin pool2 <= 1'b1; state <= S_POOL_INIT; end
                            LY_FC1:   begin layer <= LY_FC2; state <= S_LAYER_INIT; end
                            LY_FC2:   begin layer <= LY_FC3; state <= S_LAYER_INIT; end
                            default:  begin
                                am_idx  <= 4'd1;
                                am_best <= logits[0];
                                pred_class <= 4'd0;
                                state   <= S_ARGMAX;
                            end
                        endcase
                    end
                end

                // ---------------------------------------------------------
                // MaxPool 2x2 / stride 2 (sequential, CONV RAM -> ACT RAM)
                // ---------------------------------------------------------
                S_POOL_INIT: begin
                    pl_in_w    <= pool2 ? 5'd10 : 5'd28;
                    pl_out_w   <= pool2 ? 5'd5  : 5'd14;
                    pl_nch     <= pool2 ? 5'd16 : 5'd6;
                    pl_in_ptr  <= pool2 ? CONV_AW'(CONV_C2) : CONV_AW'(CONV_C1);
                    pl_out_ptr <= pool2 ? ACT_AW'(ACT_P2)   : ACT_AW'(ACT_P1);
                    pl_c       <= '0;
                    pl_r       <= '0;
                    pl_q       <= '0;
                    pl_ph      <= '0;
                    state      <= S_POOL_RUN;
                end

                S_POOL_RUN: begin
                    pl_ph <= pl_ph + 1'b1;
                    if (pl_ph == 2'd3) begin
                        pl_out_ptr <= pl_out_ptr + 1'b1;
                        if (pl_q != pl_out_w - 1) begin
                            pl_q      <= pl_q + 1'b1;
                            pl_in_ptr <= pl_in_ptr + 2'd2;
                        end else begin
                            pl_q      <= '0;
                            pl_in_ptr <= pl_in_ptr + 2'd2 + pl_in_w;   // skip the second row of the pair
                            if (pl_r != pl_out_w - 1) begin
                                pl_r <= pl_r + 1'b1;
                            end else begin
                                pl_r <= '0;
                                if (pl_c != pl_nch - 1) begin
                                    pl_c <= pl_c + 1'b1;
                                end else begin
                                    wait_cnt <= '0;
                                    state    <= S_POOL_FLUSH;
                                end
                            end
                        end
                    end
                end

                S_POOL_FLUSH: begin
                    if (wait_cnt == 3'd4) begin
                        layer <= pool2 ? LY_FC1 : LY_CONV2;
                        state <= S_LAYER_INIT;
                    end else begin
                        wait_cnt <= wait_cnt + 1'b1;
                    end
                end

                // ---------------------------------------------------------
                // argmax: first maximum wins (same as the Point 9 testbench)
                // ---------------------------------------------------------
                S_ARGMAX: begin
                    if (logits[am_idx] > am_best) begin
                        am_best    <= logits[am_idx];
                        pred_class <= am_idx;
                    end
                    if (am_idx == 4'd9) state <= S_DONE;
                    else am_idx <= am_idx + 1'b1;
                end

                S_DONE: begin
                    busy  <= 1'b0;
                    done  <= 1'b1;
                    state <= S_IDLE;
                end

                default: state <= S_IDLE;
            endcase
        end
    end

    // =====================================================================
    // Store pipeline: select -> requantise (+ReLU) -> write
    // =====================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            st0_val  <= '0;
            st0_addr <= '0;
            st0_we   <= 1'b0;
            st0_idx  <= '0;
            st1_q    <= '0;
            st1_addr <= '0;
            st1_we   <= 1'b0;
            st1_idx  <= '0;
        end else begin
            // stage 0: pick out_tile[sp][sc] and its destination
            st0_val  <= out_tile[sp][sc];
            st0_we   <= (state == S_STORE) && st_active && ((fidx + sc) < cfg_nf);
            st0_idx  <= fidx[3:0] + sc;
            st0_addr <= cfg_conv ? (f_base + cmul[sc] + pidx + sp)
                                 : (f_base + sc);
            // stage 1: Q16.16-scale accumulator -> Q8.8 (+ ReLU for C1/C2/FC1/FC2)
            begin
                automatic logic signed [DATA_W-1:0] q = requant_q88(st0_val);
                st1_q <= (cfg_relu && q[DATA_W-1]) ? '0 : q;
            end
            st1_addr <= st0_addr;
            st1_we   <= st0_we;
            st1_idx  <= st0_idx;
        end
    end

    // =====================================================================
    // Pooling datapath: read address -> 2-cycle RAM -> running max -> write
    // =====================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pool_raddr <= '0;
            t0_v <= 1'b0; t1_v <= 1'b0; t2_v <= 1'b0;
            t0_ph <= '0;  t1_ph <= '0;  t2_ph <= '0;
            t0_o <= '0;   t1_o <= '0;   t2_o <= '0;
            pl_max     <= '0;
            pool_we    <= 1'b0;
            pool_waddr <= '0;
            pool_wdata <= '0;
        end else begin
            unique case (pl_ph)
                2'd0: pool_raddr <= pl_in_ptr;                       // top-left
                2'd1: pool_raddr <= pl_in_ptr + 1'b1;                // top-right
                2'd2: pool_raddr <= pl_in_ptr + pl_in_w;             // bottom-left
                default: pool_raddr <= pl_in_ptr + pl_in_w + 1'b1;   // bottom-right
            endcase
            t0_v  <= (state == S_POOL_RUN);
            t0_ph <= pl_ph;
            t0_o  <= pl_out_ptr;
            t1_v <= t0_v;  t1_ph <= t0_ph;  t1_o <= t0_o;
            t2_v <= t1_v;  t2_ph <= t1_ph;  t2_o <= t1_o;

            pool_we <= 1'b0;
            if (t2_v) begin
                if (t2_ph == 2'd0) begin
                    pl_max <= $signed(pool_rdata);
                end else begin
                    automatic logic signed [DATA_W-1:0] m =
                        ($signed(pool_rdata) > pl_max) ? $signed(pool_rdata) : pl_max;
                    pl_max <= m;
                    if (t2_ph == 2'd3) begin
                        pool_we    <= 1'b1;
                        pool_waddr <= t2_o;
                        pool_wdata <= m;
                    end
                end
            end
        end
    end

endmodule
