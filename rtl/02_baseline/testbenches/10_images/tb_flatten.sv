`timescale 1ns/1ps

module tb_flatten;

    parameter int DATA_W = 16;
    parameter int CH     = 16;
    parameter int ROWS   = 5;
    parameter int COLS   = 5;
    parameter int N      = CH*ROWS*COLS;   // 400

    logic clk;
    logic rst_n;
    logic start;

    logic signed [DATA_W-1:0] tensor [CH][ROWS][COLS];
    logic signed [DATA_W-1:0] vector [N];
    logic done;

    integer pool2_mem [0:N-1];
    integer flatten_mem [0:N-1];

    integer fh;
    integer i;
    integer c;
    integer r;
    integer x;
    integer flat_idx;
    integer scan_ok;

    integer match_count;
    integer mismatch_count;

    logic signed [DATA_W-1:0] temp_val;
    logic signed [DATA_W-1:0] expected_val;
    logic signed [DATA_W-1:0] actual_val;

    // ---------------------------------------------------------
    // DUT
    // ---------------------------------------------------------
    flatten #(
        .DATA_W (DATA_W),
        .CH     (CH),
        .ROWS   (ROWS),
        .COLS   (COLS)
    ) dut (
        .clk    (clk),
        .rst_n  (rst_n),
        .start  (start),
        .tensor (tensor),
        .vector (vector),
        .done   (done)
    );

    // ---------------------------------------------------------
    // Clock
    // ---------------------------------------------------------
    initial clk = 1'b0;
    always #5 clk = ~clk;

    // ---------------------------------------------------------
    // Reset
    // ---------------------------------------------------------
    initial begin
        rst_n = 1'b0;
        start = 1'b0;

        repeat (4) @(posedge clk);

        rst_n = 1'b1;
    end

    // ---------------------------------------------------------
    // Main test
    // ---------------------------------------------------------
    initial begin

        // -----------------------------------------------------
        // Load Pool2 output
        // -----------------------------------------------------
        fh = $fopen("pool2.txt", "r");

        if (fh == 0) begin
            $display("ERROR: could not open pool2.txt");
            $finish;
        end

        for (i = 0; i < N; i = i + 1) begin
            scan_ok = $fscanf(fh, "%d\n", pool2_mem[i]);

            if (scan_ok != 1) begin
                $display("ERROR: failed reading pool2.txt at index %0d", i);
                $fclose(fh);
                $finish;
            end
        end

        $fclose(fh);

        // -----------------------------------------------------
        // Load expected Flatten output
        // -----------------------------------------------------
        fh = $fopen("flatten.txt", "r");

        if (fh == 0) begin
            $display("ERROR: could not open flatten.txt");
            $finish;
        end

        for (i = 0; i < N; i = i + 1) begin
            scan_ok = $fscanf(fh, "%d\n", flatten_mem[i]);

            if (scan_ok != 1) begin
                $display("ERROR: failed reading flatten.txt at index %0d", i);
                $fclose(fh);
                $finish;
            end
        end

        $fclose(fh);

        // -----------------------------------------------------
        // Convert pool2 flat data -> tensor[CH][ROWS][COLS]
        // -----------------------------------------------------
        for (c = 0; c < CH; c = c + 1)
            for (r = 0; r < ROWS; r = r + 1)
                for (x = 0; x < COLS; x = x + 1) begin

                    flat_idx = (c*ROWS + r)*COLS + x;

                    temp_val = pool2_mem[flat_idx];

                    tensor[c][r][x] = temp_val;
                end

        // -----------------------------------------------------
        // Wait for reset
        // -----------------------------------------------------
        @(posedge rst_n);
        @(posedge clk);

        // -----------------------------------------------------
        // Start Flatten
        // -----------------------------------------------------
        start = 1'b1;

        @(posedge clk);

        start = 1'b0;

        // -----------------------------------------------------
        // Wait for done
        // -----------------------------------------------------
        wait (done == 1'b1);

        @(posedge clk);

        // -----------------------------------------------------
        // Compare output with flatten.txt
        // -----------------------------------------------------
        match_count = 0;
        mismatch_count = 0;

        for (i = 0; i < N; i = i + 1) begin

            actual_val   = vector[i];
            expected_val = flatten_mem[i];

            if (actual_val === expected_val) begin
                match_count = match_count + 1;
            end
            else begin
                mismatch_count = mismatch_count + 1;

                if (mismatch_count <= 20) begin
                    $display(
                        "MISMATCH index=%0d expected=%0d actual=%0d",
                        i,
                        expected_val,
                        actual_val
                    );
                end
            end
        end

        // -----------------------------------------------------
        // Results
        // -----------------------------------------------------
        $display("---------------------------------------------");
        $display("Total outputs   : %0d", N);
        $display("Exact matches   : %0d", match_count);
        $display("Mismatches      : %0d", mismatch_count);
        $display("---------------------------------------------");

        if (mismatch_count == 0)
            $display("PASS: FLATTEN MATCHES flatten.txt");
        else
            $display("FAIL: FLATTEN MISMATCH");

        $finish;

    end

endmodule