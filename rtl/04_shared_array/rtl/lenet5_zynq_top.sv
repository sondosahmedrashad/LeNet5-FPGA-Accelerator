`timescale 1ns/1ps
//=============================================================================
// lenet5_zynq_top.sv  -- POINT 10 (Zynq edition): stand-alone board top
//
// Self-contained LeNet-5 demonstrator for the programmable logic of a Zynq-7000
// board (pins in constraints/ follow the Digilent ZedBoard, xc7z020clg484-1).
// No processor software is needed:
//
//   SW[3:0]  select one of the 10 packaged MNIST test images (values >9 -> 9)
//   BTNC     start: copy the image from the on-chip image ROM into the
//            accelerator's input RAM, then run one inference
//   BTND     reset
//   LD[3:0]  predicted digit (binary)        LD4  result valid
//   LD5      busy                            LD6  prediction == stored label
//   LD7      heartbeat (~0.75 Hz)
//=============================================================================
module lenet5_zynq_top #(
    parameter int    DEBOUNCE_W = 20,                  // 2^20 cycles = 10.5 ms at 100 MHz
    parameter int    HEART_W    = 27,
    parameter        WROM_FILE  = "weight_rom.mem",
    parameter        BROM_FILE  = "bias_rom.mem",
    parameter        IMG_FILE   = "test_images.mem"
) (
    input  logic       GCLK,
    input  logic       BTNC,
    input  logic       BTND,
    input  logic [3:0] SW,
    output logic [7:0] LD
);
    import lenet5_pkg::*;

    // ---------------- reset: async assert, synchronous release ----------------
    logic rst_meta_n, rst_n;
    always_ff @(posedge GCLK or posedge BTND) begin
        if (BTND) begin
            rst_meta_n <= 1'b0;
            rst_n      <= 1'b0;
        end else begin
            rst_meta_n <= 1'b1;
            rst_n      <= rst_meta_n;
        end
    end

    // ---------------- start button: synchronise, debounce, edge ----------------
    logic                  btn_s1, btn_s2, btn_state, btn_state_d;
    logic [DEBOUNCE_W-1:0] btn_cnt;
    logic                  start_req;

    always_ff @(posedge GCLK or negedge rst_n) begin
        if (!rst_n) begin
            btn_s1      <= 1'b0;
            btn_s2      <= 1'b0;
            btn_state   <= 1'b0;
            btn_state_d <= 1'b0;
            btn_cnt     <= '0;
        end else begin
            btn_s1      <= BTNC;
            btn_s2      <= btn_s1;
            btn_state_d <= btn_state;
            if (btn_s2 == btn_state) begin
                btn_cnt <= '0;
            end else begin
                btn_cnt <= btn_cnt + 1'b1;
                if (&btn_cnt) btn_state <= btn_s2;
            end
        end
    end
    assign start_req = btn_state & ~btn_state_d;

    // ---------------- test-image ROM (10 x 1024 pixels) ----------------
    logic [13:0]       img_rom_addr;
    logic [DATA_W-1:0] img_rom_data;

    rom_sync #(.DW(DATA_W), .DEPTH(10240), .AW(14), .INIT_FILE(IMG_FILE), .STYLE("block"))
        u_img_rom (.clk(GCLK), .addr(img_rom_addr), .rdata(img_rom_data));

    // ---------------- accelerator core ----------------
    logic                     core_img_we;
    logic [9:0]               core_img_addr;
    logic                     core_start, core_busy, core_done;
    logic [3:0]               core_pred;
    logic signed [DATA_W-1:0] core_logits [10];
    logic [31:0]              core_cycles;

    lenet5_accel_core #(.WROM_FILE(WROM_FILE), .BROM_FILE(BROM_FILE)) u_core (
        .clk        (GCLK),
        .rst_n      (rst_n),
        .img_we     (core_img_we),
        .img_addr   (core_img_addr),
        .img_wdata  ($signed(img_rom_data)),
        .start      (core_start),
        .busy       (core_busy),
        .done       (core_done),
        .pred_class (core_pred),
        .logits     (core_logits),
        .cycles     (core_cycles)
    );

    // ---------------- loader / control FSM ----------------
    typedef enum logic [1:0] {L_IDLE, L_COPY, L_FLUSH, L_RUN} lstate_t;
    lstate_t lstate;

    logic [3:0]  sel;
    logic [10:0] pix;                 // 0..1024
    logic        v0, v1, v2;          // copy pipeline (address reg + 2-cycle ROM)
    logic [9:0]  a0, a1, a2;
    logic [1:0]  fl;
    logic [3:0]  result;
    logic        result_valid;

    localparam logic [3:0] LABELS [10] = '{4'd7, 4'd2, 4'd1, 4'd0, 4'd4, 4'd1, 4'd4, 4'd9, 4'd5, 4'd9};

    always_ff @(posedge GCLK or negedge rst_n) begin
        if (!rst_n) begin
            lstate       <= L_IDLE;
            sel          <= '0;
            pix          <= '0;
            img_rom_addr <= '0;
            v0 <= 1'b0; v1 <= 1'b0; v2 <= 1'b0;
            a0 <= '0;   a1 <= '0;   a2 <= '0;
            fl           <= '0;
            core_start   <= 1'b0;
            result       <= '0;
            result_valid <= 1'b0;
        end else begin
            core_start <= 1'b0;
            v0 <= 1'b0;
            v1 <= v0;  a1 <= a0;
            v2 <= v1;  a2 <= a1;

            unique case (lstate)
                L_IDLE: begin
                    if (start_req && !core_busy) begin
                        sel          <= (SW > 4'd9) ? 4'd9 : SW;
                        pix          <= '0;
                        result_valid <= 1'b0;
                        lstate       <= L_COPY;
                    end
                end
                L_COPY: begin
                    img_rom_addr <= {sel, pix[9:0]};       // sel*1024 + pix
                    a0           <= pix[9:0];
                    v0           <= 1'b1;
                    if (pix == 11'd1023) begin
                        fl     <= '0;
                        lstate <= L_FLUSH;
                    end
                    pix <= pix + 1'b1;
                end
                L_FLUSH: begin                                 // let the last pixels land
                    if (fl == 2'd3) begin
                        core_start <= 1'b1;
                        lstate     <= L_RUN;
                    end else begin
                        fl <= fl + 1'b1;
                    end
                end
                L_RUN: begin
                    if (core_done) begin
                        result       <= core_pred;
                        result_valid <= 1'b1;
                        lstate       <= L_IDLE;
                    end
                end
                default: lstate <= L_IDLE;
            endcase
        end
    end

    assign core_img_we   = v2;
    assign core_img_addr = a2;

    // ---------------- LEDs ----------------
    logic [HEART_W-1:0] heart;
    always_ff @(posedge GCLK or negedge rst_n) begin
        if (!rst_n) heart <= '0;
        else        heart <= heart + 1'b1;
    end

    assign LD[3:0] = result_valid ? result : 4'd0;
    assign LD[4]   = result_valid;
    assign LD[5]   = core_busy || (lstate != L_IDLE);
    assign LD[6]   = result_valid && (result == LABELS[sel]);
    assign LD[7]   = heart[HEART_W-1];

endmodule
