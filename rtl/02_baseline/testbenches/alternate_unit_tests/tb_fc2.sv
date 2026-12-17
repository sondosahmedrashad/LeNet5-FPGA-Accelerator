`timescale 1ns/1ps

module tb_fc2;

    localparam int W = 16;
    localparam int K = 120;
    localparam int N = 84;

    logic clk;
    logic rst_n;
    logic start;
    logic busy;
    logic done;

    logic signed [W-1:0] vector [K];
    logic signed [W-1:0] weight [N][K];
    logic signed [W-1:0] bias [N];
    wire  signed [W-1:0] result [N];

    integer input_mem  [0:K-1];
    integer weight_mem [0:N*K-1];
    integer bias_mem   [0:N-1];
    integer gold_mem   [0:N-1];

    integer fd;
    integer val;
    integer code;
    integer i;
    integer f;
    integer k;
    integer idx;

    integer exact_count;
    integer mismatch_count;
    integer worst_abs_diff;
    integer diff;

    logic signed [W-1:0] temp_val;

    fc_layer_top #(
        .K(K),
        .N(N)
    ) dut (
        .clk    (clk),
        .rst_n  (rst_n),
        .start  (start),
        .vector (vector),
        .weight (weight),
        .bias   (bias),
        .result (result),
        .busy   (busy),
        .done   (done)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

    initial begin

        exact_count    = 0;
        mismatch_count = 0;
        worst_abs_diff = 0;

        fd = $fopen("fc2_input.txt", "r");
        if (fd == 0) begin
            $display("ERROR: could not open fc2_input.txt");
            $finish;
        end
        for (i = 0; i < K; i = i + 1) begin
            code = $fscanf(fd, "%d", val);
            if (code != 1) begin
                $display("ERROR: failed reading fc2_input.txt at index %0d", i);
                $fclose(fd);
                $finish;
            end
            input_mem[i] = val;
        end
        $fclose(fd);

        fd = $fopen("classifier_2_weight.txt", "r");
        if (fd == 0) begin
            $display("ERROR: could not open classifier_2_weight.txt");
            $finish;
        end
        for (i = 0; i < N*K; i = i + 1) begin
            code = $fscanf(fd, "%d", val);
            if (code != 1) begin
                $display("ERROR: failed reading FC2 weight at index %0d", i);
                $fclose(fd);
                $finish;
            end
            weight_mem[i] = val;
        end
        $fclose(fd);

        fd = $fopen("classifier_2_bias.txt", "r");
        if (fd == 0) begin
            $display("ERROR: could not open classifier_2_bias.txt");
            $finish;
        end
        for (i = 0; i < N; i = i + 1) begin
            code = $fscanf(fd, "%d", val);
            if (code != 1) begin
                $display("ERROR: failed reading FC2 bias at index %0d", i);
                $fclose(fd);
                $finish;
            end
            bias_mem[i] = val;
        end
        $fclose(fd);

        fd = $fopen("fc2.txt", "r");
        if (fd == 0) begin
            $display("ERROR: could not open fc2.txt");
            $finish;
        end
        for (i = 0; i < N; i = i + 1) begin
            code = $fscanf(fd, "%d", val);
            if (code != 1) begin
                $display("ERROR: failed reading fc2.txt at index %0d", i);
                $fclose(fd);
                $finish;
            end
            gold_mem[i] = val;
        end
        $fclose(fd);

        for (i = 0; i < K; i = i + 1) begin
            temp_val = input_mem[i];
            vector[i] = temp_val;
        end

        idx = 0;
        for (f = 0; f < N; f = f + 1) begin
            for (k = 0; k < K; k = k + 1) begin
                temp_val = weight_mem[idx];
                weight[f][k] = temp_val;
                idx = idx + 1;
            end
        end

        for (i = 0; i < N; i = i + 1) begin
            temp_val = bias_mem[i];
            bias[i] = temp_val;
        end

        rst_n = 1'b0;
        start = 1'b0;
        repeat (4) @(negedge clk);
        rst_n = 1'b1;
        repeat (2) @(negedge clk);

        $display("---------------------------------------------");
        $display("Starting FC2...");
        $display("Input size  : %0d", K);
        $display("Output size : %0d", N);
        $display("---------------------------------------------");

        start = 1'b1;
        @(negedge clk);
        start = 1'b0;

        wait(done == 1'b1);
        @(negedge clk);

        for (i = 0; i < N; i = i + 1) begin
            diff = result[i] - gold_mem[i];
            if (diff < 0) diff = -diff;
            if (diff == 0) exact_count = exact_count + 1;
            else mismatch_count = mismatch_count + 1;
            if (diff > worst_abs_diff) worst_abs_diff = diff;
            if (diff > 3) begin
                if (mismatch_count <= 20) begin
                    $display("MISMATCH index=%0d expected=%0d actual=%0d diff=%0d",
                              i, gold_mem[i], result[i], diff);
                end
            end
        end

        fd = $fopen("actual_out.txt", "w");
        for (i = 0; i < N; i = i + 1) $fdisplay(fd, "%0d", result[i]);
        $fclose(fd);

        $display("---------------------------------------------");
        $display("POINT 8 FC2");
        $display("Total outputs   : %0d", N);
        $display("Exact matches   : %0d", exact_count);
        $display("Mismatches      : %0d", mismatch_count);
        $display("Worst abs diff  : %0d", worst_abs_diff);
        $display("---------------------------------------------");

        if (worst_abs_diff <= 3) $display("PASS: FC2 within +/-3 LSB");
        else $display("FAIL: FC2 residual exceeds 3 LSB");

        $finish;
    end

endmodule
