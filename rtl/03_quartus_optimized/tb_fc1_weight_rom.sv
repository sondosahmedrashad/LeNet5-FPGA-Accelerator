`timescale 1ns/1ps

module tb_fc1_weight_rom;

    logic clk;
    logic [13:0] addr;
    logic [63:0] q;

    fc1_weight_rom dut (
        .clk  (clk),
        .addr (addr),
        .q    (q)
    );

    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end

    initial begin

        addr = 0;

        #20;

        $display("Address 0:");
        $display("Neuron 0 weight = %0d", $signed(q[15:0]));
        $display("Neuron 1 weight = %0d", $signed(q[31:16]));
        $display("Neuron 2 weight = %0d", $signed(q[47:32]));
        $display("Neuron 3 weight = %0d", $signed(q[63:48]));

        $finish;

    end

endmodule
