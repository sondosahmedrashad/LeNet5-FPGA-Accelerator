`timescale 1ns/1ps

module fc3_weight_rom (
    input  logic       clk,

    input  logic [7:0] addr0,
    input  logic [7:0] addr1,
    input  logic [7:0] addr2,
    input  logic [7:0] addr3,

    output logic signed [15:0] q0,
    output logic signed [15:0] q1,
    output logic signed [15:0] q2,
    output logic signed [15:0] q3
);

    logic signed [15:0] mem0 [0:251];
    logic signed [15:0] mem1 [0:251];
    logic signed [15:0] mem2 [0:251];
    logic signed [15:0] mem3 [0:251];

    initial begin
        $readmemh("D:/Vlsi/fc3_weight_bank0.hex", mem0);
        $readmemh("D:/Vlsi/fc3_weight_bank1.hex", mem1);
        $readmemh("D:/Vlsi/fc3_weight_bank2.hex", mem2);
        $readmemh("D:/Vlsi/fc3_weight_bank3.hex", mem3);
    end

    always_ff @(posedge clk) begin
        q0 <= mem0[addr0];
        q1 <= mem1[addr1];
        q2 <= mem2[addr2];
        q3 <= mem3[addr3];
    end

endmodule
