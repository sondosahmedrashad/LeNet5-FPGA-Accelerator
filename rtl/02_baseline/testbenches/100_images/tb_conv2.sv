`timescale 1ns/1ps

// ============================================================
// Conv2 Point-7 Self-Checking Testbench
// Tests image_000_label_7
//
// Conv2:
//   Input  : 6 x 14 x 14
//   Kernel : 16 x 6 x 5 x 5
//   Output : 16 x 10 x 10
//
// Golden data:
//   Pool1 output -> Conv2 input
//   Conv2 golden -> expected Conv2 output
//
// PASS criterion:
//   Every output must be within +/-3 LSB
// ============================================================

module tb_conv2;

    localparam int W  = 16;
    localparam int CH = 6;
    localparam int IS = 14;
    localparam int NF = 16;
    localparam int OS = 10;
    localparam int KH = 5;
    localparam int KW = 5;

    localparam int TOTAL_INPUT  = CH * IS * IS;       // 1176
    localparam int TOTAL_WEIGHT = NF * CH * KH * KW; // 2400
    localparam int TOTAL_BIAS   = NF;                 // 16
    localparam int TOTAL_OUTPUT = NF * OS * OS;       // 1600

    localparam int TOLERANCE_LSB = 3;

    // ========================================================
    // Signals
    // ========================================================

    logic clk;
    logic rst_n;
    logic start;
    logic busy;
    logic done;

    logic signed [W-1:0] image  [CH][IS][IS];
    logic signed [W-1:0] weight [NF][CH][KH][KW];
    logic signed [W-1:0] bias   [NF];

    logic signed [W-1:0] out_mem [NF][OS][OS];
    logic signed [W-1:0] gold    [NF][OS][OS];

    // ========================================================
    // DUT
    // ========================================================

    conv2_top dut (
        .clk    (clk),
        .rst_n  (rst_n),
        .start  (start),
        .image  (image),
        .weight (weight),
        .bias   (bias),
        .out_mem(out_mem),
        .busy   (busy),
        .done   (done)
    );

    // ========================================================
    // Clock
    // ========================================================

    initial clk = 0;
    always #5 clk = ~clk;

    // ========================================================
    // Flat loading arrays
    // ========================================================

    logic signed [W-1:0] pool1_flat
        [0:TOTAL_INPUT-1];

    logic signed [W-1:0] weight_flat
        [0:TOTAL_WEIGHT-1];

    logic signed [W-1:0] bias_flat
        [0:TOTAL_BIAS-1];

    logic signed [W-1:0] gold_flat
        [0:TOTAL_OUTPUT-1];

    // ========================================================
    // Main test
    // ========================================================

    initial begin

        integer n;
        integer fd;
        integer val;
        integer code;

        integer exact;
        integer within_tol;
        integer mismatch;
        integer worst;

        integer d;

        // ----------------------------------------------------
        // Initialize counters
        // ----------------------------------------------------

        exact      = 0;
        within_tol = 0;
        mismatch   = 0;
        worst      = 0;

        // ====================================================
        // 1. LOAD POOL1 OUTPUT
        //
        // This is the input to Conv2
        // ====================================================

        fd = $fopen(
            "updated_LeNet5_100_Regression/golden_outputs/image_000_label_7/pool1.txt",
            "r"
        );

        if (!fd)
            $fatal(
                1,
                "ERROR: Could not open Pool1 golden file"
            );

        for (n = 0; n < TOTAL_INPUT; n = n + 1) begin

            code = $fscanf(fd, "%d", val);

            if (code != 1)
                $fatal(
                    1,
                    "ERROR: Failed reading Pool1 value %0d",
                    n
                );

            pool1_flat[n] = val;

        end

        $fclose(fd);

        $display(
            "Loaded Pool1 input: %0d values",
            TOTAL_INPUT
        );

        // ====================================================
        // 2. LOAD CONV2 WEIGHTS
        // ====================================================

        fd = $fopen(
            "updated_LeNet5_100_Regression/weights/feature_extractor_3_weight.txt",
            "r"
        );

        if (!fd)
            $fatal(
                1,
                "ERROR: Could not open Conv2 weight file"
            );

        for (n = 0; n < TOTAL_WEIGHT; n = n + 1) begin

            code = $fscanf(fd, "%d", val);

            if (code != 1)
                $fatal(
                    1,
                    "ERROR: Failed reading Conv2 weight %0d",
                    n
                );

            weight_flat[n] = val;

        end

        $fclose(fd);

        $display(
            "Loaded Conv2 weights: %0d values",
            TOTAL_WEIGHT
        );

        // ====================================================
        // 3. LOAD CONV2 BIAS
        // ====================================================

        fd = $fopen(
            "updated_LeNet5_100_Regression/weights/feature_extractor_3_bias.txt",
            "r"
        );

        if (!fd)
            $fatal(
                1,
                "ERROR: Could not open Conv2 bias file"
            );

        for (n = 0; n < TOTAL_BIAS; n = n + 1) begin

            code = $fscanf(fd, "%d", val);

            if (code != 1)
                $fatal(
                    1,
                    "ERROR: Failed reading Conv2 bias %0d",
                    n
                );

            bias_flat[n] = val;

        end

        $fclose(fd);

        $display(
            "Loaded Conv2 bias: %0d values",
            TOTAL_BIAS
        );

        // ====================================================
        // 4. LOAD GOLDEN CONV2 OUTPUT
        // ====================================================

        fd = $fopen(
            "updated_LeNet5_100_Regression/golden_outputs/image_000_label_7/conv2.txt",
            "r"
        );

        if (!fd)
            $fatal(
                1,
                "ERROR: Could not open Conv2 golden file"
            );

        for (n = 0; n < TOTAL_OUTPUT; n = n + 1) begin

            code = $fscanf(fd, "%d", val);

            if (code != 1)
                $fatal(
                    1,
                    "ERROR: Failed reading Conv2 golden value %0d",
                    n
                );

            gold_flat[n] = val;

        end

        $fclose(fd);

        $display(
            "Loaded Conv2 golden output: %0d values",
            TOTAL_OUTPUT
        );

        // ====================================================
        // 5. CONVERT FLAT POOL1 DATA TO IMAGE ARRAY
        //
        // pool1_flat
        //      ->
        // image[channel][row][column]
        // ====================================================

        n = 0;

        for (int c = 0; c < CH; c = c + 1) begin
            for (int r = 0; r < IS; r = r + 1) begin
                for (int x = 0; x < IS; x = x + 1) begin

                    image[c][r][x] = pool1_flat[n];

                    n = n + 1;

                end
            end
        end

        // ====================================================
        // 6. CONVERT FLAT WEIGHTS
        //
        // weight_flat
        //      ->
        // weight[filter][channel][row][column]
        // ====================================================

        n = 0;

        for (int f = 0; f < NF; f = f + 1) begin
            for (int c = 0; c < CH; c = c + 1) begin
                for (int r = 0; r < KH; r = r + 1) begin
                    for (int x = 0; x < KW; x = x + 1) begin

                        weight[f][c][r][x] =
                            weight_flat[n];

                        n = n + 1;

                    end
                end
            end
        end

        // ====================================================
        // 7. CONVERT BIAS
        // ====================================================

        for (int f = 0; f < NF; f = f + 1) begin
            bias[f] = bias_flat[f];
        end

        // ====================================================
        // 8. CONVERT GOLDEN OUTPUT
        //
        // gold_flat
        //      ->
        // gold[filter][row][column]
        // ====================================================

        n = 0;

        for (int f = 0; f < NF; f = f + 1) begin
            for (int r = 0; r < OS; r = r + 1) begin
                for (int x = 0; x < OS; x = x + 1) begin

                    gold[f][r][x] = gold_flat[n];

                    n = n + 1;

                end
            end
        end

        // ====================================================
        // 9. RESET
        // ====================================================

        rst_n = 0;
        start = 0;

        repeat (3)
            @(negedge clk);

        rst_n = 1;

        repeat (2)
            @(negedge clk);

        // ====================================================
        // 10. START CONV2
        // ====================================================

        $display("");
        $display("==============================================");
        $display("Starting Conv2 Point-7 test");
        $display("Image: image_000_label_7");
        $display("Input : 6 x 14 x 14");
        $display("Output: 16 x 10 x 10");
        $display("Tolerance: +/- %0d LSB", TOLERANCE_LSB);
        $display("==============================================");
        $display("");

        start = 1;

        @(negedge clk);

        start = 0;

        // ====================================================
        // 11. WAIT FOR CONV2 TO FINISH
        // ====================================================

        wait(done == 1'b1);

        @(negedge clk);

        $display("Conv2 DONE received.");
        $display("");

        // ====================================================
        // 12. COMPARE DUT OUTPUT AGAINST GOLDEN
        // ====================================================

        for (int f = 0; f < NF; f = f + 1) begin

            for (int r = 0; r < OS; r = r + 1) begin

                for (int x = 0; x < OS; x = x + 1) begin

                    // Convert first operand to integer
                    // before subtraction to avoid 16-bit overflow.

                    d = $signed(out_mem[f][r][x]);

                    d = d - $signed(gold[f][r][x]);

                    if (d < 0)
                        d = -d;

                    // Exact match
                    if (d == 0)
                        exact = exact + 1;

                    // Within +/-3 LSB
                    if (d <= TOLERANCE_LSB)
                        within_tol = within_tol + 1;
                    else
                        mismatch = mismatch + 1;

                    // Worst absolute difference
                    if (d > worst)
                        worst = d;

                end

            end

        end

        // ====================================================
        // 13. FINAL REPORT
        // ====================================================

        $display("");
        $display("==============================================");
        $display("          CONV2 POINT-7 RESULTS");
        $display("==============================================");

        $display(
            "Exact matches       = %0d / %0d",
            exact,
            TOTAL_OUTPUT
        );

        $display(
            "Within +/-3 LSB     = %0d / %0d",
            within_tol,
            TOTAL_OUTPUT
        );

        $display(
            "Mismatches > 3 LSB  = %0d / %0d",
            mismatch,
            TOTAL_OUTPUT
        );

        $display(
            "Worst absolute diff = %0d",
            worst
        );

        $display("==============================================");

        // ====================================================
        // 14. PASS / FAIL
        // ====================================================

        if (mismatch != 0) begin

            $display("");
            $display("FAIL: Conv2 has outputs exceeding +/-3 LSB.");
            $display("");

            $fatal(
                1,
                "Conv2 residual exceeds %0d LSB",
                TOLERANCE_LSB
            );

        end
        else begin

            $display("");
            $display("PASS: Conv2 within +/-3 LSB");
            $display("");

        end

        $finish;

    end

endmodule