// =============================================================================
// FILE: tb_relu2.sv
// PURPOSE: Loads the Conv2 output (conv2.txt), runs it through the
//          relu_tensor DUT (unmodified, exact ports/interface taken from
//          relu_tensor.sv), and compares every one of the 1600 results
//          against the Python golden file relu2.txt. Prints a PASS/FAIL
//          report in the same style as tb_relu1.sv.
//
//          Data format: signed INT16, Q8.8 fixed point. The comparison
//          itself is bit-exact integer compare (Q8.8 doesn't change how
//          many bits match); on mismatch we also print the Q8.8 real
//          value (raw/256.0) to make debugging easier.
//
// DUT INTERFACE (unchanged, copied exactly from relu_tensor.sv):
//   module relu_tensor #(parameter int DATA_W=16, CH=16, ROWS=10, COLS=10)
//     (input  logic clk, rst_n, start,
//      input  logic signed [DATA_W-1:0] data_in  [CH][ROWS][COLS],
//      output logic signed [DATA_W-1:0] data_out [CH][ROWS][COLS],
//      output logic done);
//
// FILES THIS TESTBENCH EXPECTS TO FIND (edit the two $fopen lines below if
// your paths differ):
//     1) conv2.txt -- 1600 signed integers, one per line, in the same
//        [CH][ROWS][COLS] order the DUT iterates in (c outer, then r,
//        then x inner) -- i.e. channel-major, row-major, col-fastest.
//     2) relu2.txt -- golden ReLU2 output, same order, provided by the
//        Python team.
// =============================================================================

`timescale 1ns/1ps

module tb_relu2;

    localparam int DATA_W = 16;
    localparam int CH     = 16;
    localparam int ROWS   = 10;
    localparam int COLS   = 10;
    localparam int N      = CH*ROWS*COLS;   // 1600

    // ---- Signals connecting to the DUT (Device Under Test) ----
    logic clk;
    logic rst_n;
    logic start;
    logic done;

    // DUT ports are unpacked multi-dim arrays -- declare matching arrays
    // and hook them straight up, no packing/flattening needed.
    // NOTE: data_out is declared as "wire" (net), not "logic" (variable).
    // Icarus Verilog has a known limitation where a variable-to-variable
    // connection on a multi-dimensional unpacked-array OUTPUT port does
    // not propagate driven values back out to the instantiating scope;
    // declaring the outward-facing array as a net sidesteps it. This has
    // no effect on the DUT itself and works the same on any standard
    // SystemVerilog simulator.
    logic signed [DATA_W-1:0] data_in  [CH][ROWS][COLS];
    wire  signed [DATA_W-1:0] data_out [CH][ROWS][COLS];

    // ---- Plain flat arrays used ONLY inside the testbench for reading
    //      files and comparing -- makes file I/O and mismatch reporting
    //      simple, in the same c/r/x order the DUT uses. ----
    logic signed [DATA_W-1:0] conv2_in     [0:N-1];
    logic signed [DATA_W-1:0] relu2_out    [0:N-1];
    logic signed [DATA_W-1:0] golden_relu2 [0:N-1];

    // ---- Instantiate the module we are testing (unmodified DUT) ----
    relu_tensor #(
        .DATA_W(DATA_W), .CH(CH), .ROWS(ROWS), .COLS(COLS)
    ) dut (
        .clk      (clk),
        .rst_n    (rst_n),
        .start    (start),
        .data_in  (data_in),
        .data_out (data_out),
        .done     (done)
    );

    // ---- Clock generator: toggles every 5ns -> 100MHz, 10ns period ----
    initial clk = 0;
    always #5 clk = ~clk;

    // ---- File handles and bookkeeping ----
    integer conv2_file, golden_file;
    integer i, c, r, x, idx;
    integer total, match_count, mismatch_count;
    integer scan_status;
    real    dut_real, golden_real;

    initial begin
        // -----------------------------------------------------------
        // STEP 1: Reset the DUT (hold reset low for a couple of clock
        // edges before doing anything else)
        // -----------------------------------------------------------
        rst_n = 0;
        start = 0;
        @(posedge clk);
        @(posedge clk);
        rst_n = 1;

        // -----------------------------------------------------------
        // STEP 2: Open both files. $fopen returns 0 if the file could
        // not be found -- checked so you get a clear error instead of
        // a confusing simulation hang.
        // -----------------------------------------------------------
        conv2_file  = $fopen("conv2.txt", "r");
        golden_file = $fopen("relu2.txt", "r");

        if (conv2_file == 0) begin
            $display("ERROR: could not open conv2.txt -- check the path/filename");
            $finish;
        end
        if (golden_file == 0) begin
            $display("ERROR: could not open relu2.txt -- check the path/filename");
            $finish;
        end

        // -----------------------------------------------------------
        // STEP 3: Read all 1600 Conv2 values into conv2_in, and all
        // 1600 golden ReLU2 values into golden_relu2.
        // %d reads a plain decimal (signed) integer from each line.
        // -----------------------------------------------------------
        for (i = 0; i < N; i++) begin
            scan_status = $fscanf(conv2_file, "%d", conv2_in[i]);
            scan_status = $fscanf(golden_file, "%d", golden_relu2[i]);
        end
        $fclose(conv2_file);
        $fclose(golden_file);

        // -----------------------------------------------------------
        // STEP 3b: Unflatten conv2_in[] into the DUT's [CH][ROWS][COLS]
        // input array, in the same c-outer / r-middle / x-inner order
        // the DUT iterates in.
        // -----------------------------------------------------------
        idx = 0;
        for (c = 0; c < CH; c++)
            for (r = 0; r < ROWS; r++)
                for (x = 0; x < COLS; x++) begin
                    data_in[c][r][x] = conv2_in[idx];
                    idx = idx + 1;
                end

        // -----------------------------------------------------------
        // STEP 4: Pulse "start" for one clock cycle to tell the DUT
        // to process the data, then wait for "done".
        // -----------------------------------------------------------
        @(posedge clk);
        start = 1;
        @(posedge clk);
        start = 0;

        // wait until the DUT raises done, then let signals settle for
        // one more clock edge before sampling
        wait (done == 1);
        @(posedge clk);

        // -----------------------------------------------------------
        // STEP 4b: Flatten the DUT's [CH][ROWS][COLS] output array back
        // into relu2_out[] so we can compare it element-by-element.
        // -----------------------------------------------------------
        idx = 0;
        for (c = 0; c < CH; c++)
            for (r = 0; r < ROWS; r++)
                for (x = 0; x < COLS; x++) begin
                    relu2_out[idx] = data_out[c][r][x];
                    idx = idx + 1;
                end

        // -----------------------------------------------------------
        // STEP 5: Compare every one of the 1600 outputs against golden.
        // Report every mismatch with index, DUT value, golden value,
        // and their Q8.8 real equivalents.
        // -----------------------------------------------------------
        total          = 0;
        match_count    = 0;
        mismatch_count = 0;
        for (i = 0; i < N; i++) begin
            total = total + 1;
            if (relu2_out[i] === golden_relu2[i]) begin
                match_count = match_count + 1;
            end else begin
                mismatch_count = mismatch_count + 1;
                dut_real    = real'(relu2_out[i])    / 256.0;
                golden_real = real'(golden_relu2[i]) / 256.0;
                if (mismatch_count <= 25)
                    $display("MISMATCH idx=%0d : DUT=%0d (%.4f)  GOLDEN=%0d (%.4f)",
                              i, relu2_out[i], dut_real, golden_relu2[i], golden_real);
            end
        end
        if (mismatch_count > 25)
            $display("... %0d additional mismatches suppressed ...", mismatch_count - 25);

        // -----------------------------------------------------------
        // STEP 6: Report results.
        // ReLU should be BIT-EXACT (100% match) since it involves no
        // arithmetic -- only a sign check. If it is not bit-exact, the
        // problem is almost certainly in conv2.txt/relu2.txt ordering,
        // not in the ReLU logic itself.
        // -----------------------------------------------------------
        $display("POINT: RELU2 (Conv2 output -> ReLU, relu_tensor DUT)");
        $display("Exact matches        : %0d / %0d", match_count, total);

        if (match_count == total)
            $display("PASS: RELU2 MATCHES relu2.txt (bit-exact)");
        else
            $display("FAIL: RELU2 MISMATCH -- %0d of %0d elements differ", mismatch_count, total);

        $finish;
    end

endmodule
