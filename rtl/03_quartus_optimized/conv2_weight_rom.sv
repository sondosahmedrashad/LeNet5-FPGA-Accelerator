`timescale 1ns/1ps

module conv2_weight_rom #(
    parameter int DATA_W = 16
)(
    input logic clk,

    input logic [9:0] addr0,
    input logic [9:0] addr1,
    input logic [9:0] addr2,
    input logic [9:0] addr3,

    output logic signed [DATA_W-1:0] q0,
    output logic signed [DATA_W-1:0] q1,
    output logic signed [DATA_W-1:0] q2,
    output logic signed [DATA_W-1:0] q3
);

    // 4 groups × 150 weights = 600 values per bank
    logic signed [DATA_W-1:0] mem0 [0:599];
    logic signed [DATA_W-1:0] mem1 [0:599];
    logic signed [DATA_W-1:0] mem2 [0:599];
    logic signed [DATA_W-1:0] mem3 [0:599];

    initial begin
        $readmemh(
            "D:/Vlsi/weights/conv2_group_bank0.hex",
            mem0
        );

        $readmemh(
            "D:/Vlsi/weights/conv2_group_bank1.hex",
            mem1
        );

        $readmemh(
            "D:/Vlsi/weights/conv2_group_bank2.hex",
            mem2
        );

        $readmemh(
            "D:/Vlsi/weights/conv2_group_bank3.hex",
            mem3
        );
    end

    // Synchronous ROM read
    always_ff @(posedge clk) begin
        q0 <= mem0[addr0];
        q1 <= mem1[addr1];
        q2 <= mem2[addr2];
        q3 <= mem3[addr3];
    end

endmodule