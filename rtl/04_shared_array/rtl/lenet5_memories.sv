`timescale 1ns/1ps
//=============================================================================
// lenet5_memories.sv  -- POINT 10 (Zynq edition): block-RAM inference templates
//
// Both modules follow the Vivado (UG901) coding templates so that they map to
// RAMB18E1/RAMB36E1 primitives. Every read has a latency of 2 clock cycles:
//   address registered inside the BRAM  -> data latch
//   extra output register               -> absorbed as DOA_REG/DOB_REG
// The output register keeps the BRAM clock-to-out off the multiplier paths.
//=============================================================================

// ---------------------------------------------------------------------------
// ram_dp : port A read/write, port B read-only (read-first on port A)
// ---------------------------------------------------------------------------
module ram_dp #(
    parameter int DW    = 16,
    parameter int DEPTH = 1024,
    parameter int AW    = $clog2(DEPTH)
) (
    input  logic          clk,
    input  logic          a_we,
    input  logic [AW-1:0] a_addr,
    input  logic [DW-1:0] a_wdata,
    output logic [DW-1:0] a_rdata,
    input  logic [AW-1:0] b_addr,
    output logic [DW-1:0] b_rdata
);
    (* ram_style = "block" *) logic [DW-1:0] mem [0:DEPTH-1];
    logic [DW-1:0] a_q, b_q;

    always_ff @(posedge clk) begin
        if (a_we) mem[a_addr] <= a_wdata;
        a_q     <= mem[a_addr];
        a_rdata <= a_q;
    end

    always_ff @(posedge clk) begin
        b_q     <= mem[b_addr];
        b_rdata <= b_q;
    end
endmodule

// ---------------------------------------------------------------------------
// rom_sync : single-port ROM initialised with $readmemh
// ---------------------------------------------------------------------------
module rom_sync #(
    parameter int    DW        = 64,
    parameter int    DEPTH     = 1024,
    parameter int    AW        = $clog2(DEPTH),
    parameter        INIT_FILE = "",
    parameter        STYLE     = "block"          // "block" or "distributed"
) (
    input  logic          clk,
    input  logic [AW-1:0] addr,
    output logic [DW-1:0] rdata
);
    logic [DW-1:0] q;

    generate
        if (STYLE == "distributed") begin : g_lut
            (* rom_style = "distributed" *) logic [DW-1:0] mem [0:DEPTH-1];
            initial if (INIT_FILE != "") $readmemh(INIT_FILE, mem);
            always_ff @(posedge clk) begin
                q     <= mem[addr];
                rdata <= q;
            end
        end else begin : g_bram
            (* rom_style = "block" *) logic [DW-1:0] mem [0:DEPTH-1];
            initial if (INIT_FILE != "") $readmemh(INIT_FILE, mem);
            always_ff @(posedge clk) begin
                q     <= mem[addr];
                rdata <= q;
            end
        end
    endgenerate
endmodule
