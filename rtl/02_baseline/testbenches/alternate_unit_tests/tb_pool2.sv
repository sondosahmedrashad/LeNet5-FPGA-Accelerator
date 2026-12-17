`timescale 1ns/1ps
//=============================================================================
// tb_pool2.sv
//
// Verifies the Pool2 hardware (maxpool2_top.sv wrapping maxpool_tensor.sv,
// unmodified) against real data: feeds the already-verified relu2.txt
// (16x10x10) in through the flat-bus interface, and checks the 16x5x5
// flat-bus output against pool2.txt element-by-element.
//=============================================================================
module tb_pool2;

    localparam int WIDTH    = 16;
    localparam int CH       = 16;
    localparam int IN_ROWS  = 10;
    localparam int IN_COLS  = 10;
    localparam int OUT_ROWS = 5;
    localparam int OUT_COLS = 5;
    localparam int N_IN     = CH*IN_ROWS*IN_COLS;   // 1600
    localparam int N_OUT    = CH*OUT_ROWS*OUT_COLS; // 400

    logic clk, rst_n, start, done;
    logic [WIDTH*N_IN-1:0]  pool_in_flat;
    wire  [WIDTH*N_OUT-1:0] pool_out_flat;

    maxpool2_top #(
        .WIDTH(WIDTH), .CH(CH), .IN_ROWS(IN_ROWS), .IN_COLS(IN_COLS),
        .OUT_ROWS(OUT_ROWS), .OUT_COLS(OUT_COLS)
    ) dut (
        .clk(clk), .rst_n(rst_n), .start(start),
        .pool_in_flat(pool_in_flat), .pool_out_flat(pool_out_flat), .done(done)
    );

    initial clk = 0;
    always #5 clk = ~clk;

    integer fd, val, code, i;
    integer relu2_mem [0:N_IN-1];
    integer gold_mem  [0:N_OUT-1];
    integer exact_count, mismatch_count;
    logic signed [WIDTH-1:0] out_val, gold_val;

    initial begin
        exact_count = 0;
        mismatch_count = 0;

        fd = $fopen("relu2.txt", "r");
        if (fd == 0) begin $display("ERROR: could not open relu2.txt"); $finish; end
        for (i = 0; i < N_IN; i = i + 1) begin
            code = $fscanf(fd, "%d", val);
            if (code != 1) begin $display("ERROR reading relu2.txt at %0d", i); $finish; end
            relu2_mem[i] = val;
        end
        $fclose(fd);

        fd = $fopen("pool2.txt", "r");
        if (fd == 0) begin $display("ERROR: could not open pool2.txt"); $finish; end
        for (i = 0; i < N_OUT; i = i + 1) begin
            code = $fscanf(fd, "%d", val);
            if (code != 1) begin $display("ERROR reading pool2.txt at %0d", i); $finish; end
            gold_mem[i] = val;
        end
        $fclose(fd);

        for (i = 0; i < N_IN; i = i + 1)
            pool_in_flat[i*WIDTH +: WIDTH] = relu2_mem[i][WIDTH-1:0];

        rst_n = 0; start = 0;
        @(posedge clk); @(posedge clk);
        rst_n = 1;
        @(posedge clk);
        start = 1;
        @(posedge clk);
        start = 0;

        wait (done == 1);
        @(posedge clk);

        for (i = 0; i < N_OUT; i = i + 1) begin
            out_val  = pool_out_flat[i*WIDTH +: WIDTH];
            gold_val = gold_mem[i][WIDTH-1:0];
            if (out_val === gold_val) exact_count = exact_count + 1;
            else begin
                mismatch_count = mismatch_count + 1;
                if (mismatch_count <= 20)
                    $display("MISMATCH idx=%0d expected=%0d actual=%0d", i, gold_val, out_val);
            end
        end

        $display("---------------------------------------------");
        $display("POOL2 verification");
        $display("Exact matches : %0d / %0d", exact_count, N_OUT);
        $display("---------------------------------------------");
        if (exact_count == N_OUT) $display("PASS: Pool2 bit-exact vs pool2.txt");
        else $display("FAIL: Pool2 mismatch");

        $finish;
    end

endmodule
