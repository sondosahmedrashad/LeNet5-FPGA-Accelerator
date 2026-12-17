`timescale 1ns/1ps
//=====================================================================
// tb_maxpool2
//
// Self-contained testbench for maxpool2_top.
// Loads ReLU2 input (1600 signed INT16 Q8.8 values) from relu2.txt,
// loads expected MaxPool2 output (400 signed INT16 Q8.8 values) from
// pool2.txt, drives the DUT, and compares every output value.
//=====================================================================
module tb_maxpool2;

    parameter int WIDTH    = 16;
    parameter int CH       = 16;
    parameter int IN_ROWS  = 10;
    parameter int IN_COLS  = 10;
    parameter int OUT_ROWS = 5;
    parameter int OUT_COLS = 5;
    parameter int N_IN     = CH*IN_ROWS*IN_COLS;   // 1600
    parameter int N_OUT    = CH*OUT_ROWS*OUT_COLS; // 400

    logic clk;
    logic rst_n;
    logic start;
    logic [WIDTH*N_IN-1:0]  pool_in_flat;
    logic [WIDTH*N_OUT-1:0] pool_out_flat;
    logic done;

    // Memories for the text file contents (read as 32-bit ints, then truncated)
    integer relu2_mem [0:N_IN-1];
    integer pool2_mem [0:N_OUT-1];

    integer c, r, x;
    integer flat_idx;
    integer fh;
    integer i;
    integer match_count;
    integer mismatch_count;
    integer scan_ok;

    logic signed [WIDTH-1:0] exp_val;
    logic signed [WIDTH-1:0] act_val;

    //-----------------------------------------------------------------
    // DUT
    //-----------------------------------------------------------------
    maxpool2_top #(
        .WIDTH    (WIDTH),
        .CH       (CH),
        .IN_ROWS  (IN_ROWS),
        .IN_COLS  (IN_COLS),
        .OUT_ROWS (OUT_ROWS),
        .OUT_COLS (OUT_COLS),
        .N_IN     (N_IN),
        .N_OUT    (N_OUT)
    ) dut (
        .clk           (clk),
        .rst_n         (rst_n),
        .start         (start),
        .pool_in_flat  (pool_in_flat),
        .pool_out_flat (pool_out_flat),
        .done          (done)
    );

    //-----------------------------------------------------------------
    // Clock
    //-----------------------------------------------------------------
    initial clk = 1'b0;
    always #5 clk = ~clk;

    //-----------------------------------------------------------------
    // Reset
    //-----------------------------------------------------------------
    initial begin
        rst_n = 1'b0;
        start = 1'b0;
        repeat (4) @(posedge clk);
        rst_n = 1'b1;
    end

    //-----------------------------------------------------------------
    // Main test sequence
    //-----------------------------------------------------------------
    initial begin

        // ---- Load ReLU2 input values ----
        fh = $fopen("relu2.txt", "r");
        if (fh == 0) begin
            $display("ERROR: could not open relu2.txt");
            $finish;
        end
        for (i = 0; i < N_IN; i = i + 1) begin
            scan_ok = $fscanf(fh, "%d\n", relu2_mem[i]);
        end
        $fclose(fh);

        // ---- Load expected MaxPool2 output values ----
        fh = $fopen("pool2.txt", "r");
        if (fh == 0) begin
            $display("ERROR: could not open pool2.txt");
            $finish;
        end
        for (i = 0; i < N_OUT; i = i + 1) begin
            scan_ok = $fscanf(fh, "%d\n", pool2_mem[i]);
        end
        $fclose(fh);

        // ---- Pack relu2_mem -> pool_in_flat, same ordering as DUT ----
        // flat_idx = c*IN_ROWS*IN_COLS + r*IN_COLS + x
        for (c = 0; c < CH; c = c + 1)
            for (r = 0; r < IN_ROWS; r = r + 1)
                for (x = 0; x < IN_COLS; x = x + 1) begin
                    flat_idx = c*IN_ROWS*IN_COLS + r*IN_COLS + x;
                    pool_in_flat[flat_idx*WIDTH +: WIDTH] = relu2_mem[flat_idx][WIDTH-1:0];
                end

        // ---- Wait for reset to deassert ----
        @(posedge rst_n);
        @(posedge clk);

        // ---- Pulse start for one clock cycle ----
        start = 1'b1;
        @(posedge clk);
        start = 1'b0;

        // ---- Wait for done ----
        wait (done == 1'b1);
        @(posedge clk);

        // ---- Compare every output against pool2.txt ----
        // flat_idx = c*OUT_ROWS*OUT_COLS + r*OUT_COLS + x
        match_count        = 0;
        mismatch_count = 0;
        for (c = 0; c < CH; c = c + 1)
            for (r = 0; r < OUT_ROWS; r = r + 1)
                for (x = 0; x < OUT_COLS; x = x + 1) begin
                    flat_idx = c*OUT_ROWS*OUT_COLS + r*OUT_COLS + x;
                    act_val  = pool_out_flat[flat_idx*WIDTH +: WIDTH];
                    exp_val  = pool2_mem[flat_idx][WIDTH-1:0];
                    if (act_val === exp_val) begin
                        match_count = match_count + 1;
                    end
                    else begin
                        mismatch_count = mismatch_count + 1;
                        if (mismatch_count <= 20) begin
                            $display("MISMATCH  c=%0d r=%0d x=%0d  (flat=%0d)  expected=%0d  actual=%0d",
                                      c, r, x, flat_idx, exp_val, act_val);
                        end
                    end
                end

        $display("---------------------------------------------");
        $display("Total outputs   : %0d", N_OUT);
        $display("Exact matches   : %0d", match_count);
        $display("Mismatches      : %0d", mismatch_count);
        $display("---------------------------------------------");

        if (mismatch_count == 0)
            $display("PASS: MAXPOOL2 MATCHES pool2.txt");
        else
            $display("FAIL: MAXPOOL2 MISMATCH");

        $finish;
    end

endmodule
