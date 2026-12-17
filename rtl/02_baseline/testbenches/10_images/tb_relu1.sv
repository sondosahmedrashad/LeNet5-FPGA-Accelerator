// =============================================================================
// FILE: tb_relu1.sv
// PURPOSE: Point 5 testbench. Loads the Conv1 output (the RTL output you
//          already produced and verified in Point 4), runs it through
//          relu1_top, and compares every one of the 4704 results against the
//          Python golden file relu1.txt. Prints a PASS/FAIL report in the
//          exact same style as your Point 4 report.
//
// FILES THIS TESTBENCH EXPECTS TO FIND (edit the two $fopen lines below to
// match your actual filenames/paths):
//     1) conv1_rtl_output.txt  -- the RTL Conv1 output you captured in Point 4
//        (4704 signed integers, one per line, same order as golden_outputs/conv1.txt)
//        NOTE: If you don't yet have this file, you can point this at
//        golden_outputs/conv1.txt as a placeholder to test ReLU1 in isolation
//        first -- then swap in the real RTL output once you export it.
//     2) golden_outputs/relu1.txt -- provided by the Python team
// =============================================================================

`timescale 1ns/1ps

module tb_relu1;

    localparam int WIDTH = 16;
    localparam int CH    = 6;
    localparam int ROWS  = 28;
    localparam int COLS  = 28;
    localparam int N     = CH*ROWS*COLS;   // 4704

    // ---- Signals connecting to the DUT (Device Under Test) ----
    logic clk;
    logic rst_n;
    logic start;
    logic [WIDTH*N-1:0] conv1_in_flat;
    logic [WIDTH*N-1:0] relu1_out_flat;
    logic done;

    // ---- Plain arrays used ONLY inside the testbench for reading files
    //      and comparing -- these get packed into / unpacked from the
    //      DUT's flat bus ports above. See pack/unpack loops below. ----
    logic signed [WIDTH-1:0] conv1_in     [0:N-1];
    logic signed [WIDTH-1:0] relu1_out    [0:N-1];
    logic signed [WIDTH-1:0] golden_relu1 [0:N-1];

    // ---- Instantiate the module we are testing ----
    relu1_top #(
        .WIDTH(WIDTH), .CH(CH), .ROWS(ROWS), .COLS(COLS), .N(N)
    ) dut (
        .clk            (clk),
        .rst_n          (rst_n),
        .start          (start),
        .conv1_in_flat  (conv1_in_flat),
        .relu1_out_flat (relu1_out_flat),
        .done           (done)
    );

    // ---- Clock generator: toggles every 5ns -> 100MHz, 10ns period ----
    // (the exact frequency doesn't matter for functional simulation --
    //  it only matters later, in Point 10, for real timing/synthesis)
    initial clk = 0;
    always #5 clk = ~clk;

    // ---- File handles and bookkeeping ----
    integer conv1_file, golden_file;
    integer i;
    integer total, match_count;
    integer scan_status;

    initial begin
        // -----------------------------------------------------------
        // STEP 1: Reset the DUT (standard practice: hold reset low for
        // a couple of clock edges before doing anything else)
        // -----------------------------------------------------------
        rst_n = 0;
        start = 0;
        @(posedge clk);
        @(posedge clk);
        rst_n = 1;

        // -----------------------------------------------------------
        // STEP 2: Open both files. $fopen returns 0 if the file could
        // not be found -- we check for that so you get a clear error
        // instead of a confusing simulation hang.
        // -----------------------------------------------------------
        conv1_file  = $fopen("conv1_rtl_output.txt", "r");
        golden_file = $fopen("golden_outputs/relu1.txt", "r");

        if (conv1_file == 0) begin
            $display("ERROR: could not open conv1_rtl_output.txt -- check the path/filename");
            $finish;
        end
        if (golden_file == 0) begin
            $display("ERROR: could not open golden_outputs/relu1.txt -- check the path/filename");
            $finish;
        end

        // -----------------------------------------------------------
        // STEP 3: Read all 4704 Conv1 values into conv1_in, and all
        // 4704 golden ReLU1 values into golden_relu1.
        // %d reads a plain decimal integer from each line of the file.
        // -----------------------------------------------------------
        for (i = 0; i < N; i++) begin
            scan_status = $fscanf(conv1_file, "%d", conv1_in[i]);
            scan_status = $fscanf(golden_file, "%d", golden_relu1[i]);
        end
        $fclose(conv1_file);
        $fclose(golden_file);

        // -----------------------------------------------------------
        // STEP 3b: Pack conv1_in[] into the DUT's flat input bus.
        // (Mirror image of the unpack_loop inside relu1_top.sv.)
        // -----------------------------------------------------------
        for (i = 0; i < N; i++)
            conv1_in_flat[(i+1)*WIDTH-1 -: WIDTH] = conv1_in[i];

        // -----------------------------------------------------------
        // STEP 4: Pulse "start" for one clock cycle to tell the DUT
        // to process the data, then wait for "done".
        // -----------------------------------------------------------
        @(posedge clk);
        start = 1;
        @(posedge clk);
        start = 0;

        // wait until the DUT raises done, then let signals settle for
        // one more clock edge before sampling (avoids read/write races
        // on the same edge the nonblocking assignments land on)
        wait (done == 1);
        @(posedge clk);

        // -----------------------------------------------------------
        // STEP 4b: Unpack the DUT's flat output bus back into a normal
        // array so we can compare it element-by-element below.
        // -----------------------------------------------------------
        for (i = 0; i < N; i++)
            relu1_out[i] = relu1_out_flat[(i+1)*WIDTH-1 -: WIDTH];

        // -----------------------------------------------------------
        // STEP 5: Compare every one of the 4704 outputs against golden,
        // exactly like your Point 4 Conv1 comparison did.
        // -----------------------------------------------------------
        total       = 0;
        match_count = 0;
        for (i = 0; i < N; i++) begin
            total = total + 1;
            if (relu1_out[i] === golden_relu1[i])
                match_count = match_count + 1;
        end

        // -----------------------------------------------------------
        // STEP 6: Report results in the same style as your Point 4 log.
        // ReLU should be BIT-EXACT (100% match) since it involves no
        // arithmetic -- only a sign check. If it is not bit-exact, the
        // problem is almost certainly in how conv1_rtl_output.txt was
        // generated/saved, not in this ReLU logic.
        // -----------------------------------------------------------
        $display("POINT 5: RELU1 (Conv1 RTL output -> ReLU)");
        $display("Exact matches        : %0d / %0d", match_count, total);

        if (match_count == total)
            $display("PASS: RELU1 MATCHES golden_outputs/relu1.txt (bit-exact)");
        else
            $display("FAIL: RELU1 MISMATCH -- check conv1_rtl_output.txt generation");

        $finish;
    end

endmodule
