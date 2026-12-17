// =============================================================================
// FILE: tb_maxpool1.sv
// PURPOSE: Point 6 testbench. Loads the ReLU1 output (either your RTL ReLU1
//          output from Point 5, or golden_outputs/relu1.txt as a stand-in),
//          runs it through maxpool1_top, and compares every one of the 1176
//          results against the Python golden file pool1.txt.
//
// FILES THIS TESTBENCH EXPECTS (edit paths to match your project):
//     1) relu1_rtl_output.txt      -- your RTL ReLU1 output from Point 5
//        (4704 values -- if you haven't saved this yet, point at
//         golden_outputs/relu1.txt instead to test MaxPool1 in isolation)
//     2) golden_outputs/pool1.txt  -- provided by the Python team (1176 values)
// =============================================================================

`timescale 1ns/1ps

module tb_maxpool1;

    localparam int WIDTH    = 16;
    localparam int CH       = 6;
    localparam int IN_ROWS  = 28;
    localparam int IN_COLS  = 28;
    localparam int OUT_ROWS = 14;
    localparam int OUT_COLS = 14;
    localparam int N_IN     = CH*IN_ROWS*IN_COLS;    // 4704
    localparam int N_OUT    = CH*OUT_ROWS*OUT_COLS;  // 1176

    logic clk, rst_n, start, done;
    logic [WIDTH*N_IN-1:0]  pool_in_flat;
    logic [WIDTH*N_OUT-1:0] pool_out_flat;

    // Plain arrays used only inside the testbench for file I/O and
    // comparison -- packed into / unpacked from the DUT's flat ports.
    logic signed [WIDTH-1:0] pool_in      [0:N_IN-1];
    logic signed [WIDTH-1:0] pool_out     [0:N_OUT-1];
    logic signed [WIDTH-1:0] golden_pool1 [0:N_OUT-1];

    maxpool1_top #(
        .WIDTH(WIDTH), .CH(CH),
        .IN_ROWS(IN_ROWS), .IN_COLS(IN_COLS),
        .OUT_ROWS(OUT_ROWS), .OUT_COLS(OUT_COLS),
        .N_IN(N_IN), .N_OUT(N_OUT)
    ) dut (
        .clk           (clk),
        .rst_n         (rst_n),
        .start         (start),
        .pool_in_flat  (pool_in_flat),
        .pool_out_flat (pool_out_flat),
        .done          (done)
    );

    initial clk = 0;
    always #5 clk = ~clk;

    integer relu_file, golden_file;
    integer i;
    integer total, match_count;
    integer scan_status;

    initial begin
        rst_n = 0;
        start = 0;
        @(posedge clk);
        @(posedge clk);
        rst_n = 1;

        relu_file   = $fopen("relu1_rtl_output.txt", "r");
        golden_file = $fopen("golden_outputs/pool1.txt", "r");

        if (relu_file == 0) begin
            $display("ERROR: could not open relu1_rtl_output.txt -- check the path/filename");
            $finish;
        end
        if (golden_file == 0) begin
            $display("ERROR: could not open golden_outputs/pool1.txt -- check the path/filename");
            $finish;
        end

        for (i = 0; i < N_IN; i++)
            scan_status = $fscanf(relu_file, "%d", pool_in[i]);
        for (i = 0; i < N_OUT; i++)
            scan_status = $fscanf(golden_file, "%d", golden_pool1[i]);

        $fclose(relu_file);
        $fclose(golden_file);

        // Pack pool_in[] into the DUT's flat input bus
        for (i = 0; i < N_IN; i++)
            pool_in_flat[(i+1)*WIDTH-1 -: WIDTH] = pool_in[i];

        @(posedge clk);
        start = 1;
        @(posedge clk);
        start = 0;

        wait (done == 1);
        @(posedge clk);

        // Unpack the DUT's flat output bus back into a normal array
        for (i = 0; i < N_OUT; i++)
            pool_out[i] = pool_out_flat[(i+1)*WIDTH-1 -: WIDTH];

        total       = 0;
        match_count = 0;
        for (i = 0; i < N_OUT; i++) begin
            total = total + 1;
            if (pool_out[i] === golden_pool1[i])
                match_count = match_count + 1;
        end

        $display("POINT 6: MAXPOOL1 (ReLU1 output -> 2x2 MaxPool, stride 2)");
        $display("Exact matches        : %0d / %0d", match_count, total);

        if (match_count == total)
            $display("PASS: MAXPOOL1 MATCHES golden_outputs/pool1.txt (bit-exact)");
        else
            $display("FAIL: MAXPOOL1 MISMATCH -- check indexing (see maxpool1_top.sv comments) or relu1_rtl_output.txt");

        $finish;
    end

endmodule
