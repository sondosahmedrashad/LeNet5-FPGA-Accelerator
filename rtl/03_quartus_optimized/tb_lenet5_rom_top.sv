`timescale 1ns/1ps

module tb_lenet5_rom_top;

    localparam int W = 16;

    // ============================================================
    // DUT Signals
    // ============================================================

    logic clk = 0;
    logic rst_n = 0;
    logic start = 0;

    logic busy;
    logic done;

    logic signed [W-1:0] image [32][32];

    // Conv1 weights are now internal ROM
    logic signed [W-1:0] c1_b [6];

    // Conv2 weights are internal ROM
    logic signed [W-1:0] c2_b [16];

    // FC weights are internal ROM
    logic signed [W-1:0] fc1_b [120];
    logic signed [W-1:0] fc2_b [84];
    logic signed [W-1:0] fc3_b [10];

    logic signed [W-1:0] final_out [10];


    // ============================================================
    // DUT
    // ============================================================

    lenet5_top dut (
        .clk       (clk),
        .rst_n     (rst_n),
        .start     (start),

        .image     (image),

        .c1_b      (c1_b),

        .c2_b      (c2_b),

        .fc1_b     (fc1_b),
        .fc2_b     (fc2_b),
        .fc3_b     (fc3_b),

        .final_out (final_out),

        .busy      (busy),
        .done      (done)
    );


    // ============================================================
    // Clock
    // ============================================================

    always #5 clk = ~clk;


    // ============================================================
    // Test Images
    // ============================================================

    string img_files[10] = '{
        "D:/Vlsi/test_inputs/image_0_label_7.txt",
        "D:/Vlsi/test_inputs/image_1_label_2.txt",
        "D:/Vlsi/test_inputs/image_2_label_1.txt",
        "D:/Vlsi/test_inputs/image_3_label_0.txt",
        "D:/Vlsi/test_inputs/image_4_label_4.txt",
        "D:/Vlsi/test_inputs/image_5_label_1.txt",
        "D:/Vlsi/test_inputs/image_6_label_4.txt",
        "D:/Vlsi/test_inputs/image_7_label_9.txt",
        "D:/Vlsi/test_inputs/image_8_label_5.txt",
        "D:/Vlsi/test_inputs/image_9_label_9.txt"
    };

    int labels[10] = '{
        7, 2, 1, 0, 4, 1, 4, 9, 5, 9
    };


    // ============================================================
    // Load External Parameters
    //
    // Conv1 + Conv2 + FC weights are stored internally in ROM.
    // Only biases are loaded here.
    // ============================================================

    task automatic load_params();

        int fd;
        int val;
        int code;


        // ========================================================
        // Conv1 Biases
        // ========================================================

        fd = $fopen(
            "D:/Vlsi/weights/feature_extractor_0_bias.txt",
            "r"
        );

        if (fd == 0)
            $fatal(
                1,
                "Could not open Conv1 bias file"
            );

        for (int f = 0; f < 6; f++) begin

            code = $fscanf(
                fd,
                "%d",
                val
            );

            if (code != 1)
                $fatal(
                    1,
                    "Conv1 bias read failed"
                );

            c1_b[f] = val;

        end

        $fclose(fd);


        // ========================================================
        // Conv2 Biases
        // ========================================================

        fd = $fopen(
            "D:/Vlsi/weights/feature_extractor_3_bias.txt",
            "r"
        );

        if (fd == 0)
            $fatal(
                1,
                "Could not open Conv2 bias file"
            );

        for (int f = 0; f < 16; f++) begin

            code = $fscanf(
                fd,
                "%d",
                val
            );

            if (code != 1)
                $fatal(
                    1,
                    "Conv2 bias read failed"
                );

            c2_b[f] = val;

        end

        $fclose(fd);


        // ========================================================
        // FC1 Biases
        // ========================================================

        fd = $fopen(
            "D:/Vlsi/weights/classifier_0_bias.txt",
            "r"
        );

        if (fd == 0)
            $fatal(
                1,
                "Could not open FC1 bias file"
            );

        for (int f = 0; f < 120; f++) begin

            code = $fscanf(
                fd,
                "%d",
                val
            );

            if (code != 1)
                $fatal(
                    1,
                    "FC1 bias read failed"
                );

            fc1_b[f] = val;

        end

        $fclose(fd);


        // ========================================================
        // FC2 Biases
        // ========================================================

        fd = $fopen(
            "D:/Vlsi/weights/classifier_2_bias.txt",
            "r"
        );

        if (fd == 0)
            $fatal(
                1,
                "Could not open FC2 bias file"
            );

        for (int f = 0; f < 84; f++) begin

            code = $fscanf(
                fd,
                "%d",
                val
            );

            if (code != 1)
                $fatal(
                    1,
                    "FC2 bias read failed"
                );

            fc2_b[f] = val;

        end

        $fclose(fd);


        // ========================================================
        // FC3 Biases
        // ========================================================

        fd = $fopen(
            "D:/Vlsi/weights/classifier_4_bias.txt",
            "r"
        );

        if (fd == 0)
            $fatal(
                1,
                "Could not open FC3 bias file"
            );

        for (int f = 0; f < 10; f++) begin

            code = $fscanf(
                fd,
                "%d",
                val
            );

            if (code != 1)
                $fatal(
                    1,
                    "FC3 bias read failed"
                );

            fc3_b[f] = val;

        end

        $fclose(fd);

    endtask


    // ============================================================
    // Main Simulation
    // ============================================================

    initial begin

        int fd;
        int val;
        int code;

        int pred;
        int max_v;

        int correct;

        correct = 0;


        $display(
            "========================================"
        );

        $display(
            " LOADING PARAMETERS..."
        );

        $display(
            "========================================"
        );


        load_params();


        // ========================================================
        // Reset
        // ========================================================

        rst_n = 1'b0;

        repeat (3)
            @(negedge clk);

        rst_n = 1'b1;

        repeat (2)
            @(negedge clk);


        $display(
            "========================================"
        );

        $display(
            " FULL-ROM LENET-5 END-TO-END INFERENCE"
        );

        $display(
            "========================================"
        );


        // ========================================================
        // Run 10 Images
        // ========================================================

        for (int i = 0; i < 10; i++) begin


            // ----------------------------------------------------
            // Load Image
            // ----------------------------------------------------

            fd = $fopen(
                img_files[i],
                "r"
            );

            if (fd == 0)
                $fatal(
                    1,
                    "Could not open %s",
                    img_files[i]
                );


            for (int r = 0; r < 32; r++) begin

                for (int c = 0; c < 32; c++) begin

                    code = $fscanf(
                        fd,
                        "%d",
                        val
                    );

                    if (code != 1)
                        $fatal(
                            1,
                            "Image read failed"
                        );

                    image[r][c] = val;

                end

            end

            $fclose(fd);


            // ----------------------------------------------------
            // Start Inference
            // ----------------------------------------------------

            @(negedge clk);

            start = 1'b1;

            @(negedge clk);

            start = 1'b0;


            // ----------------------------------------------------
            // Wait for Complete Inference
            // ----------------------------------------------------

            wait(done == 1'b1);

            @(negedge clk);


            // ----------------------------------------------------
            // Find Predicted Class
            // ----------------------------------------------------

            max_v = -2147483648;
            pred  = 0;

            for (int k = 0; k < 10; k++) begin

                if ($signed(final_out[k]) > max_v) begin

                    max_v = $signed(final_out[k]);
                    pred  = k;

                end

            end


            // ----------------------------------------------------
            // Compare Prediction with Actual Label
            // ----------------------------------------------------

            if (pred == labels[i]) begin

                $display(
                    "Image %0d: PASS | Predicted = %0d | Actual = %0d",
                    i,
                    pred,
                    labels[i]
                );

                correct++;

            end

            else begin

                $display(
                    "Image %0d: FAIL | Predicted = %0d | Actual = %0d",
                    i,
                    pred,
                    labels[i]
                );

            end

        end


        // ========================================================
        // Final Accuracy
        // ========================================================

        $display(
            "========================================"
        );

        $display(
            " TOTAL ACCURACY: %0d / 10",
            correct
        );

        $display(
            "========================================"
        );


        if (correct == 10) begin

            $display(
                "PASS: Full ROM LeNet-5 passed all 10 images"
            );

        end

        else begin

            $display(
                "FAIL: Full ROM LeNet-5 did not pass all images"
            );

        end


        $display(
            "========================================"
        );


        $finish;

    end

endmodule