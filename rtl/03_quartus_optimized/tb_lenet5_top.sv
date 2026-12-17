`timescale 1ns/1ps

module tb_lenet5_top;
    localparam int W = 16; 

    // ---- DUT Signals ----
    logic clk = 0;
    logic rst_n = 0;
    logic start = 0;
    logic busy;
    logic done;

    logic signed [W-1:0] image[32][32];
    logic signed [W-1:0] c1_w[6][5][5],     c1_b[6];
    logic signed [W-1:0] c2_w[16][6][5][5], c2_b[16];
    logic signed [W-1:0] fc1_w[120][400],   fc1_b[120];
    logic signed [W-1:0] fc2_w[84][120],    fc2_b[84];
    logic signed [W-1:0] fc3_w[10][84],     fc3_b[10];
    logic signed [W-1:0] final_out[10];

    // ---- DUT Instantiation ----
    lenet5_top dut (.*);

    // ---- Clock ----
    always #5 clk = ~clk;

    // ---- 10 Test Images ----
    string img_files[10] = '{
        "test_inputs/image_0_label_7.txt",
        "test_inputs/image_1_label_2.txt",
        "test_inputs/image_2_label_1.txt",
        "test_inputs/image_3_label_0.txt",
        "test_inputs/image_4_label_4.txt",
        "test_inputs/image_5_label_1.txt",
        "test_inputs/image_6_label_4.txt",
        "test_inputs/image_7_label_9.txt",
        "test_inputs/image_8_label_5.txt",
        "test_inputs/image_9_label_9.txt"
    };

    int labels[10] = '{7, 2, 1, 0, 4, 1, 4, 9, 5, 9};

    // ---- Helper task for robust file loading ----
    task automatic load_weights();
        int fd, val, code;

        fd = $fopen("weights/feature_extractor_0_weight.txt", "r");
        if (fd == 0) $fatal(1, "FATAL: Could not open weights/feature_extractor_0_weight.txt");
        for (int f = 0; f < 6; f++) for (int r = 0; r < 5; r++) for (int c = 0; c < 5; c++) begin
            code = $fscanf(fd, "%d\n", val); c1_w[f][r][c] = val[W-1:0];
        end $fclose(fd);

        fd = $fopen("weights/feature_extractor_0_bias.txt", "r");
        if (fd == 0) $fatal(1, "FATAL: Could not open weights/feature_extractor_0_bias.txt");
        for (int f = 0; f < 6; f++) begin
            code = $fscanf(fd, "%d\n", val); c1_b[f] = val[W-1:0];
        end $fclose(fd);

        fd = $fopen("weights/feature_extractor_3_weight.txt", "r");
        if (fd == 0) $fatal(1, "FATAL: Could not open weights/feature_extractor_3_weight.txt");
        for (int f = 0; f < 16; f++) for (int ch = 0; ch < 6; ch++) for (int r = 0; r < 5; r++) for (int c = 0; c < 5; c++) begin
            code = $fscanf(fd, "%d\n", val); c2_w[f][ch][r][c] = val[W-1:0];
        end $fclose(fd);

        fd = $fopen("weights/feature_extractor_3_bias.txt", "r");
        if (fd == 0) $fatal(1, "FATAL: Could not open weights/feature_extractor_3_bias.txt");
        for (int f = 0; f < 16; f++) begin
            code = $fscanf(fd, "%d\n", val); c2_b[f] = val[W-1:0];
        end $fclose(fd);

        fd = $fopen("weights/classifier_0_weight.txt", "r");
        if (fd == 0) $fatal(1, "FATAL: Could not open weights/classifier_0_weight.txt");
        for (int f = 0; f < 120; f++) for (int k = 0; k < 400; k++) begin
            code = $fscanf(fd, "%d\n", val); fc1_w[f][k] = val[W-1:0];
        end $fclose(fd);

        fd = $fopen("weights/classifier_0_bias.txt", "r");
        if (fd == 0) $fatal(1, "FATAL: Could not open weights/classifier_0_bias.txt");
        for (int f = 0; f < 120; f++) begin
            code = $fscanf(fd, "%d\n", val); fc1_b[f] = val[W-1:0];
        end $fclose(fd);

        fd = $fopen("weights/classifier_2_weight.txt", "r");
        if (fd == 0) $fatal(1, "FATAL: Could not open weights/classifier_2_weight.txt");
        for (int f = 0; f < 84; f++) for (int k = 0; k < 120; k++) begin
            code = $fscanf(fd, "%d\n", val); fc2_w[f][k] = val[W-1:0];
        end $fclose(fd);

        fd = $fopen("weights/classifier_2_bias.txt", "r");
        if (fd == 0) $fatal(1, "FATAL: Could not open weights/classifier_2_bias.txt");
        for (int f = 0; f < 84; f++) begin
            code = $fscanf(fd, "%d\n", val); fc2_b[f] = val[W-1:0];
        end $fclose(fd);

        fd = $fopen("weights/classifier_4_weight.txt", "r");
        if (fd == 0) $fatal(1, "FATAL: Could not open weights/classifier_4_weight.txt");
        for (int f = 0; f < 10; f++) for (int k = 0; k < 84; k++) begin
            code = $fscanf(fd, "%d\n", val); fc3_w[f][k] = val[W-1:0];
        end $fclose(fd);

        fd = $fopen("weights/classifier_4_bias.txt", "r");
        if (fd == 0) $fatal(1, "FATAL: Could not open weights/classifier_4_bias.txt");
        for (int f = 0; f < 10; f++) begin
            code = $fscanf(fd, "%d\n", val); fc3_b[f] = val[W-1:0];
        end $fclose(fd);
    endtask

    // ---- Main Simulation Process ----
    initial begin
        int fd, val, code, pred, max_v, correct = 0;

        $display("========================================");
        $display(" LOADING WEIGHTS AND BIASES...");
        $display("========================================");
        load_weights();

        rst_n = 0;
        repeat (3) @(negedge clk);
        rst_n = 1;
        repeat (2) @(negedge clk);

        $display("========================================");
        $display(" POINT 9: END-TO-END LENET-5 INFERENCE");
        $display("========================================");

        for (int i = 0; i < 10; i++) begin
            fd = $fopen(img_files[i], "r");
            if (fd == 0) $fatal(1, "FATAL: Could not open %s", img_files[i]);

            for (int r = 0; r < 32; r++) begin
                for (int c = 0; c < 32; c++) begin
                    code = $fscanf(fd, "%d\n", val);
                    image[r][c] = val[W-1:0];
                end
            end
            $fclose(fd);

            @(negedge clk);
            start = 1;
            @(negedge clk);
            start = 0;

            wait (done == 1'b1);
            @(negedge clk);

            max_v = -2147483648;
            pred = 0;
            for (int k = 0; k < 10; k++) begin
                if (final_out[k] > max_v) begin
                    max_v = final_out[k];
                    pred = k;
                end
            end

            if (pred == labels[i]) begin
                $display("Image %0d: PASS | Predicted = %0d | Actual = %0d", i, pred, labels[i]);
                correct++;
            end else begin
                $display("Image %0d: FAIL | Predicted = %0d | Actual = %0d", i, pred, labels[i]);
            end
        end

        $display("========================================");
        $display(" TOTAL ACCURACY: %0d / 10", correct);
        $display("========================================");
        $finish;
    end
endmodule