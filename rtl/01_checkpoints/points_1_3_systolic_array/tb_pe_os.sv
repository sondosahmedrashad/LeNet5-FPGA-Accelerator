`timescale 1ns/1ps

module tb_pe_os;
    localparam int DATA_W = 16;
    localparam int ACC_W  = 32;

    logic clk;
    logic rst_n;
    logic signed [DATA_W-1:0] a_in, b_in;
    logic a_valid_in, b_valid_in;
    logic acc_clear, acc_load;
    logic signed [ACC_W-1:0] acc_init;
    logic signed [DATA_W-1:0] a_out, b_out;
    logic a_valid_out, b_valid_out;
    logic signed [ACC_W-1:0] acc_out;

    pe_os #(.DATA_W(DATA_W), .ACC_W(ACC_W)) dut (
        .clk, .rst_n,
        .a_in, .b_in,
        .a_valid_in, .b_valid_in,
        .acc_clear, .acc_load, .acc_init,
        .a_out, .b_out,
        .a_valid_out, .b_valid_out,
        .acc_out
    );

    always #5 clk = ~clk;

    task automatic drive_mac(input integer a_q88, input integer b_q88);
        begin
            @(negedge clk);
            a_in       = a_q88;
            b_in       = b_q88;
            a_valid_in = 1'b1;
            b_valid_in = 1'b1;
            @(negedge clk);
            a_valid_in = 1'b0;
            b_valid_in = 1'b0;
        end
    endtask

    initial begin
        clk = 0;
        rst_n = 0;
        a_in = 0;
        b_in = 0;
        a_valid_in = 0;
        b_valid_in = 0;
        acc_clear = 0;
        acc_load = 0;
        acc_init = 0;

        repeat (2) @(negedge clk);
        rst_n = 1;

        // Load bias = +0.25 in Q8.8.
        // Bias integer = 0.25*256 = 64.
        // Accumulator is at product scale (2^16), so bias is aligned by << 8:
        // 64 << 8 = 16384.
        @(negedge clk);
        acc_load = 1;
        acc_init = 32'sd16384;
        @(negedge clk);
        acc_load = 0;

        // Dot product:
        // a = [ 1.5, -2.0,  0.5] -> [ 384, -512,  128]
        // b = [ 2.0,  1.25, -4.0] -> [ 512,  320, -1024]
        // sum(a*b) = 3.0 - 2.5 - 2.0 = -1.5
        // + bias 0.25 = -1.25
        // Expected accumulator = -1.25 * 65536 = -81920.
        drive_mac( 384,   512);
        drive_mac(-512,   320);
        drive_mac( 128, -1024);

        @(negedge clk);
        if (acc_out === -32'sd81920)
            $display("PASS: acc_out = %0d", acc_out);
        else begin
            $display("FAIL: acc_out = %0d, expected -81920", acc_out);
            $fatal(1);
        end

        $finish;
    end
endmodule
