`timescale 1ns/1ps
//=============================================================================
// lenet5_axi_lite.sv  -- POINT 10 (Zynq edition): AXI4-Lite slave for PS-PL use
//
// Lets the Zynq ARM Cortex-A9 (PS) drive the accelerator through M_AXI_GP0:
//
//   offset   access  register
//   0x0000   W       CTRL     bit0 = 1 : start one inference (self-clearing)
//   0x0004   R       STATUS   bit0 busy, bit1 done (sticky, cleared by start)
//   0x0008   R       RESULT   [3:0] predicted class
//   0x000C   R       CYCLES   clock cycles of the last inference
//   0x0010.. R       LOGIT0..LOGIT9 (Q8.8, sign-extended to 32 bit), 4 bytes apart
//   0x0040   R       ID       0x4C454E35 ("LEN5")
//   0x1000.. W       IMAGE[i] at 0x1000 + 4*i, i = 0..1023 (Q8.8 pixel, row-major)
//
// Software sequence: write 1024 pixels, write CTRL=1, poll STATUS bit1, read RESULT.
//=============================================================================
module lenet5_axi_lite #(
    parameter int C_S_AXI_ADDR_WIDTH = 16,
    parameter     WROM_FILE          = "weight_rom.mem",
    parameter     BROM_FILE          = "bias_rom.mem"
) (
    input  logic                          s_axi_aclk,
    input  logic                          s_axi_aresetn,
    input  logic [C_S_AXI_ADDR_WIDTH-1:0] s_axi_awaddr,
    input  logic                          s_axi_awvalid,
    output logic                          s_axi_awready,
    input  logic [31:0]                   s_axi_wdata,
    input  logic [3:0]                    s_axi_wstrb,
    input  logic                          s_axi_wvalid,
    output logic                          s_axi_wready,
    output logic [1:0]                    s_axi_bresp,
    output logic                          s_axi_bvalid,
    input  logic                          s_axi_bready,
    input  logic [C_S_AXI_ADDR_WIDTH-1:0] s_axi_araddr,
    input  logic                          s_axi_arvalid,
    output logic                          s_axi_arready,
    output logic [31:0]                   s_axi_rdata,
    output logic [1:0]                    s_axi_rresp,
    output logic                          s_axi_rvalid,
    input  logic                          s_axi_rready
);
    logic clk, rst_n;
    assign clk   = s_axi_aclk;
    assign rst_n = s_axi_aresetn;

    // ---------------- core ----------------
    logic               img_we;
    logic [9:0]         img_addr;
    logic signed [15:0] img_wdata;
    logic               start, busy, done;
    logic [3:0]         pred;
    logic signed [15:0] logits [10];
    logic [31:0]        cycles;

    lenet5_accel_core #(.WROM_FILE(WROM_FILE), .BROM_FILE(BROM_FILE)) u_core (
        .clk(clk), .rst_n(rst_n),
        .img_we(img_we), .img_addr(img_addr), .img_wdata(img_wdata),
        .start(start), .busy(busy), .done(done),
        .pred_class(pred), .logits(logits), .cycles(cycles)
    );

    // ---------------- write channel ----------------
    logic [C_S_AXI_ADDR_WIDTH-1:0] awaddr_q;
    logic                          aw_hold, w_hold;
    logic [31:0]                   wdata_q;
    logic                          done_sticky;

    assign s_axi_awready = ~aw_hold & ~s_axi_bvalid;
    assign s_axi_wready  = ~w_hold  & ~s_axi_bvalid;
    assign s_axi_bresp   = 2'b00;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            aw_hold      <= 1'b0;
            w_hold       <= 1'b0;
            awaddr_q     <= '0;
            wdata_q      <= '0;
            s_axi_bvalid <= 1'b0;
            img_we       <= 1'b0;
            img_addr     <= '0;
            img_wdata    <= '0;
            start        <= 1'b0;
            done_sticky  <= 1'b0;
        end else begin
            img_we <= 1'b0;
            start  <= 1'b0;
            if (done) done_sticky <= 1'b1;

            if (s_axi_awvalid && s_axi_awready) begin awaddr_q <= s_axi_awaddr; aw_hold <= 1'b1; end
            if (s_axi_wvalid  && s_axi_wready)  begin wdata_q  <= s_axi_wdata;  w_hold  <= 1'b1; end

            if (aw_hold && w_hold) begin                       // both halves received
                aw_hold      <= 1'b0;
                w_hold       <= 1'b0;
                s_axi_bvalid <= 1'b1;
                if (awaddr_q[15:12] == 4'h1) begin              // IMAGE window
                    if (!busy) begin
                        img_we    <= 1'b1;
                        img_addr  <= awaddr_q[11:2];
                        img_wdata <= wdata_q[15:0];
                    end
                end else if (awaddr_q[15:0] == 16'h0000 && wdata_q[0] && !busy) begin
                    start       <= 1'b1;
                    done_sticky <= 1'b0;
                end
            end
            if (s_axi_bvalid && s_axi_bready) s_axi_bvalid <= 1'b0;
        end
    end

    // ---------------- read channel ----------------
    assign s_axi_arready = ~s_axi_rvalid;
    assign s_axi_rresp   = 2'b00;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s_axi_rvalid <= 1'b0;
            s_axi_rdata  <= '0;
        end else begin
            if (s_axi_arvalid && s_axi_arready) begin
                s_axi_rvalid <= 1'b1;
                unique casez (s_axi_araddr[15:0])
                    16'h0004: s_axi_rdata <= {30'd0, done_sticky, busy};
                    16'h0008: s_axi_rdata <= {28'd0, pred};
                    16'h000C: s_axi_rdata <= cycles;
                    16'h0040: s_axi_rdata <= 32'h4C45_4E35;
                    default: begin
                        if (s_axi_araddr[15:0] >= 16'h0010 && s_axi_araddr[15:0] <= 16'h0034 && s_axi_araddr[1:0] == 2'b00)
                            s_axi_rdata <= {{16{logits[(s_axi_araddr[7:0] - 8'h10) >> 2][15]}},
                                            logits[(s_axi_araddr[7:0] - 8'h10) >> 2]};
                        else
                            s_axi_rdata <= 32'h0;
                    end
                endcase
            end else if (s_axi_rvalid && s_axi_rready) begin
                s_axi_rvalid <= 1'b0;
            end
        end
    end
endmodule
