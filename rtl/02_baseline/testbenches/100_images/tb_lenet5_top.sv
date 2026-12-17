
`timescale 1ns/1ps

module tb_lenet5_top;

    localparam int W = 16;
    localparam int NUM_IMAGES = 100;

    // ============================================================
    // CLOCK / CONTROL
    // ============================================================
    logic clk = 0;
    logic rst_n = 0;
    logic start = 0;
    logic busy;
    logic done;

    // ============================================================
    // INPUT IMAGE
    // ============================================================
    logic signed [W-1:0] image [32][32];

    // ============================================================
    // CONVOLUTION WEIGHTS / BIASES
    // ============================================================
    logic signed [W-1:0] c1_w [6][5][5];
    logic signed [W-1:0] c1_b [6];

    logic signed [W-1:0] c2_w [16][6][5][5];
    logic signed [W-1:0] c2_b [16];

    // ============================================================
    // FULLY CONNECTED WEIGHTS / BIASES
    // ============================================================
    logic signed [W-1:0] fc1_w [120][400];
    logic signed [W-1:0] fc1_b [120];

    logic signed [W-1:0] fc2_w [84][120];
    logic signed [W-1:0] fc2_b [84];

    logic signed [W-1:0] fc3_w [10][84];
    logic signed [W-1:0] fc3_b [10];

    // ============================================================
    // FINAL OUTPUT
    // ============================================================
    logic signed [W-1:0] final_out [10];

    // ============================================================
    // DUT
    // ============================================================
    lenet5_top dut (
        .clk       (clk),
        .rst_n     (rst_n),
        .start     (start),
        .image     (image),
        .c1_w      (c1_w),
        .c1_b      (c1_b),
        .c2_w      (c2_w),
        .c2_b      (c2_b),
        .fc1_w     (fc1_w),
        .fc1_b     (fc1_b),
        .fc2_w     (fc2_w),
        .fc2_b     (fc2_b),
        .fc3_w     (fc3_w),
        .fc3_b     (fc3_b),
        .final_out (final_out),
        .busy      (busy),
        .done      (done)
    );

    // ============================================================
    // CLOCK
    // ============================================================
    always #5 clk = ~clk;

    // ============================================================
    // LABEL ARRAY
    // ============================================================
    int labels [NUM_IMAGES];


    // ============================================================
    // TASK: LOAD ALL WEIGHTS
    // ============================================================
    task automatic load_weights();

        int fd;
        int val;
        int code;

        begin

            // ----------------------------------------------------
            // CONV1 WEIGHTS
            // ----------------------------------------------------
            fd = $fopen(
                "updated_LeNet5_100_Regression/weights/feature_extractor_0_weight.txt",
                "r"
            );

            if (fd == 0)
                $fatal(1, "Cannot open Conv1 weight file");

            for (int o = 0; o < 6; o = o + 1)
                for (int i = 0; i < 5; i = i + 1)
                    for (int j = 0; j < 5; j = j + 1) begin
                        code = $fscanf(fd, "%d", val);

                        if (code != 1)
                            $fatal(1,
                                "Error reading Conv1 weight o=%0d i=%0d j=%0d",
                                o, i, j
                            );

                        c1_w[o][i][j] = val;
                    end

            $fclose(fd);


            // ----------------------------------------------------
            // CONV1 BIAS
            // ----------------------------------------------------
            fd = $fopen(
                "updated_LeNet5_100_Regression/weights/feature_extractor_0_bias.txt",
                "r"
            );

            if (fd == 0)
                $fatal(1, "Cannot open Conv1 bias file");

            for (int o = 0; o < 6; o = o + 1) begin
                code = $fscanf(fd, "%d", val);

                if (code != 1)
                    $fatal(1, "Error reading Conv1 bias %0d", o);

                c1_b[o] = val;
            end

            $fclose(fd);


            // ----------------------------------------------------
            // CONV2 WEIGHTS
            // ----------------------------------------------------
            fd = $fopen(
                "updated_LeNet5_100_Regression/weights/feature_extractor_3_weight.txt",
                "r"
            );

            if (fd == 0)
                $fatal(1, "Cannot open Conv2 weight file");

            for (int o = 0; o < 16; o = o + 1)
                for (int i = 0; i < 6; i = i + 1)
                    for (int r = 0; r < 5; r = r + 1)
                        for (int c = 0; c < 5; c = c + 1) begin

                            code = $fscanf(fd, "%d", val);

                            if (code != 1)
                                $fatal(1,
                                    "Error reading Conv2 weight o=%0d i=%0d r=%0d c=%0d",
                                    o, i, r, c
                                );

                            c2_w[o][i][r][c] = val;

                        end

            $fclose(fd);


            // ----------------------------------------------------
            // CONV2 BIAS
            // ----------------------------------------------------
            fd = $fopen(
                "updated_LeNet5_100_Regression/weights/feature_extractor_3_bias.txt",
                "r"
            );

            if (fd == 0)
                $fatal(1, "Cannot open Conv2 bias file");

            for (int o = 0; o < 16; o = o + 1) begin

                code = $fscanf(fd, "%d", val);

                if (code != 1)
                    $fatal(1, "Error reading Conv2 bias %0d", o);

                c2_b[o] = val;

            end

            $fclose(fd);


            // ----------------------------------------------------
            // FC1 WEIGHTS
            // ----------------------------------------------------
            fd = $fopen(
                "updated_LeNet5_100_Regression/weights/classifier_0_weight.txt",
                "r"
            );

            if (fd == 0)
                $fatal(1, "Cannot open FC1 weight file");

            for (int o = 0; o < 120; o = o + 1)
                for (int i = 0; i < 400; i = i + 1) begin

                    code = $fscanf(fd, "%d", val);

                    if (code != 1)
                        $fatal(1,
                            "Error reading FC1 weight o=%0d i=%0d",
                            o, i
                        );

                    fc1_w[o][i] = val;

                end

            $fclose(fd);


            // ----------------------------------------------------
            // FC1 BIAS
            // ----------------------------------------------------
            fd = $fopen(
                "updated_LeNet5_100_Regression/weights/classifier_0_bias.txt",
                "r"
            );

            if (fd == 0)
                $fatal(1, "Cannot open FC1 bias file");

            for (int o = 0; o < 120; o = o + 1) begin

                code = $fscanf(fd, "%d", val);

                if (code != 1)
                    $fatal(1, "Error reading FC1 bias %0d", o);

                fc1_b[o] = val;

            end

            $fclose(fd);


            // ----------------------------------------------------
            // FC2 WEIGHTS
            // ----------------------------------------------------
            fd = $fopen(
                "updated_LeNet5_100_Regression/weights/classifier_2_weight.txt",
                "r"
            );

            if (fd == 0)
                $fatal(1, "Cannot open FC2 weight file");

            for (int o = 0; o < 84; o = o + 1)
                for (int i = 0; i < 120; i = i + 1) begin

                    code = $fscanf(fd, "%d", val);

                    if (code != 1)
                        $fatal(1,
                            "Error reading FC2 weight o=%0d i=%0d",
                            o, i
                        );

                    fc2_w[o][i] = val;

                end

            $fclose(fd);


            // ----------------------------------------------------
            // FC2 BIAS
            // ----------------------------------------------------
            fd = $fopen(
                "updated_LeNet5_100_Regression/weights/classifier_2_bias.txt",
                "r"
            );

            if (fd == 0)
                $fatal(1, "Cannot open FC2 bias file");

            for (int o = 0; o < 84; o = o + 1) begin

                code = $fscanf(fd, "%d", val);

                if (code != 1)
                    $fatal(1, "Error reading FC2 bias %0d", o);

                fc2_b[o] = val;

            end

            $fclose(fd);


            // ----------------------------------------------------
            // FC3 WEIGHTS
            // ----------------------------------------------------
            fd = $fopen(
                "updated_LeNet5_100_Regression/weights/classifier_4_weight.txt",
                "r"
            );

            if (fd == 0)
                $fatal(1, "Cannot open FC3 weight file");

            for (int o = 0; o < 10; o = o + 1)
                for (int i = 0; i < 84; i = i + 1) begin

                    code = $fscanf(fd, "%d", val);

                    if (code != 1)
                        $fatal(1,
                            "Error reading FC3 weight o=%0d i=%0d",
                            o, i
                        );

                    fc3_w[o][i] = val;

                end

            $fclose(fd);


            // ----------------------------------------------------
            // FC3 BIAS
            // ----------------------------------------------------
            fd = $fopen(
                "updated_LeNet5_100_Regression/weights/classifier_4_bias.txt",
                "r"
            );

            if (fd == 0)
                $fatal(1, "Cannot open FC3 bias file");

            for (int o = 0; o < 10; o = o + 1) begin

                code = $fscanf(fd, "%d", val);

                if (code != 1)
                    $fatal(1, "Error reading FC3 bias %0d", o);

                fc3_b[o] = val;

            end

            $fclose(fd);

            $display("");
            $display("============================================");
            $display("      WEIGHTS LOADED SUCCESSFULLY");
            $display("============================================");
            $display("");

        end

    endtask


    // ============================================================
    // MAIN TEST
    // ============================================================
    initial begin

        int fd;
        int val;
        int code;

        int pred;
        int max_v;
        int correct;

        string img_file;

        correct = 0;


        // ========================================================
        // LABELS
        // ========================================================

        labels[0]  = 7;
        labels[1]  = 2;
        labels[2]  = 1;
        labels[3]  = 0;
        labels[4]  = 4;
        labels[5]  = 1;
        labels[6]  = 4;
        labels[7]  = 9;
        labels[8]  = 5;
        labels[9]  = 9;

        labels[10] = 0;
        labels[11] = 6;
        labels[12] = 9;
        labels[13] = 0;
        labels[14] = 1;
        labels[15] = 5;
        labels[16] = 9;
        labels[17] = 7;
        labels[18] = 3;
        labels[19] = 4;

        labels[20] = 9;
        labels[21] = 6;
        labels[22] = 6;
        labels[23] = 5;
        labels[24] = 4;
        labels[25] = 0;
        labels[26] = 7;
        labels[27] = 4;
        labels[28] = 0;
        labels[29] = 1;

        labels[30] = 3;
        labels[31] = 1;
        labels[32] = 3;
        labels[33] = 4;
        labels[34] = 7;
        labels[35] = 2;
        labels[36] = 7;
        labels[37] = 1;
        labels[38] = 2;
        labels[39] = 1;

        labels[40] = 1;
        labels[41] = 7;
        labels[42] = 4;
        labels[43] = 2;
        labels[44] = 3;
        labels[45] = 5;
        labels[46] = 1;
        labels[47] = 2;
        labels[48] = 4;
        labels[49] = 4;

        labels[50] = 6;
        labels[51] = 3;
        labels[52] = 5;
        labels[53] = 5;
        labels[54] = 6;
        labels[55] = 0;
        labels[56] = 4;
        labels[57] = 1;
        labels[58] = 9;
        labels[59] = 5;

        labels[60] = 7;
        labels[61] = 8;
        labels[62] = 9;
        labels[63] = 3;
        labels[64] = 7;
        labels[65] = 4;
        labels[66] = 6;
        labels[67] = 4;
        labels[68] = 3;
        labels[69] = 0;

        labels[70] = 7;
        labels[71] = 0;
        labels[72] = 2;
        labels[73] = 9;
        labels[74] = 1;
        labels[75] = 7;
        labels[76] = 3;
        labels[77] = 2;
        labels[78] = 9;
        labels[79] = 7;

        labels[80] = 7;
        labels[81] = 6;
        labels[82] = 2;
        labels[83] = 7;
        labels[84] = 8;
        labels[85] = 4;
        labels[86] = 7;
        labels[87] = 3;
        labels[88] = 6;
        labels[89] = 1;

        labels[90] = 3;
        labels[91] = 6;
        labels[92] = 9;
        labels[93] = 3;
        labels[94] = 1;
        labels[95] = 4;
        labels[96] = 1;
        labels[97] = 7;
        labels[98] = 6;
        labels[99] = 9;


        // ========================================================
        // HEADER
        // ========================================================

        $display("");
        $display("======================================================");
        $display("        LeNet-5 100 IMAGE REGRESSION TEST");
        $display("======================================================");
        $display("");


        // ========================================================
        // LOAD WEIGHTS
        // ========================================================

        load_weights();


        // ========================================================
        // RESET
        // ========================================================

        rst_n = 1'b0;
        start = 1'b0;

        repeat (3)
            @(negedge clk);

        rst_n = 1'b1;

        repeat (2)
            @(negedge clk);


        // ========================================================
        // RUN ALL 100 IMAGES
        // ========================================================

        for (int i = 0; i < NUM_IMAGES; i = i + 1) begin


            // ----------------------------------------------------
            // EXPLICIT FILENAMES
            // ----------------------------------------------------

            case (i)

                0:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_000_label_7.txt";

                1:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_001_label_2.txt";

                2:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_002_label_1.txt";

                3:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_003_label_0.txt";

                4:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_004_label_4.txt";

                5:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_005_label_1.txt";

                6:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_006_label_4.txt";

                7:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_007_label_9.txt";

                8:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_008_label_5.txt";

                9:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_009_label_9.txt";


                10:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_010_label_0.txt";

                11:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_011_label_6.txt";

                12:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_012_label_9.txt";

                13:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_013_label_0.txt";

                14:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_014_label_1.txt";

                15:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_015_label_5.txt";

                16:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_016_label_9.txt";

                17:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_017_label_7.txt";

                18:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_018_label_3.txt";

                19:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_019_label_4.txt";


                20:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_020_label_9.txt";

                21:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_021_label_6.txt";

                22:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_022_label_6.txt";

                23:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_023_label_5.txt";

                24:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_024_label_4.txt";

                25:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_025_label_0.txt";

                26:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_026_label_7.txt";

                27:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_027_label_4.txt";

                28:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_028_label_0.txt";

                29:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_029_label_1.txt";


                30:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_030_label_3.txt";

                31:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_031_label_1.txt";

                32:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_032_label_3.txt";

                33:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_033_label_4.txt";

                34:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_034_label_7.txt";

                35:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_035_label_2.txt";

                36:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_036_label_7.txt";

                37:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_037_label_1.txt";

                38:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_038_label_2.txt";

                39:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_039_label_1.txt";


                40:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_040_label_1.txt";

                41:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_041_label_7.txt";

                42:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_042_label_4.txt";

                43:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_043_label_2.txt";

                44:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_044_label_3.txt";

                45:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_045_label_5.txt";

                46:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_046_label_1.txt";

                47:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_047_label_2.txt";

                48:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_048_label_4.txt";

                49:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_049_label_4.txt";


                50:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_050_label_6.txt";

                51:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_051_label_3.txt";

                52:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_052_label_5.txt";

                53:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_053_label_5.txt";

                54:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_054_label_6.txt";

                55:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_055_label_0.txt";

                56:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_056_label_4.txt";

                57:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_057_label_1.txt";

                58:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_058_label_9.txt";

                59:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_059_label_5.txt";


                60:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_060_label_7.txt";

                61:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_061_label_8.txt";

                62:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_062_label_9.txt";

                63:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_063_label_3.txt";

                64:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_064_label_7.txt";

                65:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_065_label_4.txt";

                66:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_066_label_6.txt";

                67:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_067_label_4.txt";

                68:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_068_label_3.txt";

                69:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_069_label_0.txt";


                70:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_070_label_7.txt";

                71:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_071_label_0.txt";

                72:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_072_label_2.txt";

                73:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_073_label_9.txt";

                74:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_074_label_1.txt";

                75:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_075_label_7.txt";

                76:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_076_label_3.txt";

                77:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_077_label_2.txt";

                78:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_078_label_9.txt";

                79:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_079_label_7.txt";


                80:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_080_label_7.txt";

                81:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_081_label_6.txt";

                82:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_082_label_2.txt";

                83:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_083_label_7.txt";

                84:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_084_label_8.txt";

                85:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_085_label_4.txt";

                86:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_086_label_7.txt";

                87:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_087_label_3.txt";

                88:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_088_label_6.txt";

                89:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_089_label_1.txt";


                90:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_090_label_3.txt";

                91:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_091_label_6.txt";

                92:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_092_label_9.txt";

                93:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_093_label_3.txt";

                94:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_094_label_1.txt";

                95:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_095_label_4.txt";

                96:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_096_label_1.txt";

                97:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_097_label_7.txt";

                98:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_098_label_6.txt";

                99:
                    img_file =
                    "updated_LeNet5_100_Regression/test_inputs/image_099_label_9.txt";

                default:
                    $fatal(1, "Invalid image index %0d", i);

            endcase


            // ----------------------------------------------------
            // IMAGE HEADER
            // ----------------------------------------------------

            $display("");
            $display("----------------------------------------------");
            $display("IMAGE %0d / %0d", i + 1, NUM_IMAGES);
            $display("Expected label = %0d", labels[i]);
            $display("----------------------------------------------");


            // ----------------------------------------------------
            // OPEN IMAGE
            // ----------------------------------------------------

            fd = $fopen(img_file, "r");

            if (fd == 0)
                $fatal(1, "Cannot open image file: %s", img_file);


            // ----------------------------------------------------
            // LOAD 32 x 32 IMAGE
            // ----------------------------------------------------

            for (int r = 0; r < 32; r = r + 1) begin

                for (int c = 0; c < 32; c = c + 1) begin

                    code = $fscanf(fd, "%d", val);

                    if (code != 1)
                        $fatal(1,
                            "Error reading %s at row=%0d col=%0d",
                            img_file,
                            r,
                            c
                        );

                    image[r][c] = val;

                end

            end

            $fclose(fd);


            // ----------------------------------------------------
            // START INFERENCE
            // ----------------------------------------------------

            @(negedge clk);
            start = 1'b1;

            @(negedge clk);
            start = 1'b0;


            // ----------------------------------------------------
            // WAIT FOR DONE
            // ----------------------------------------------------

            wait (done == 1'b1);

            @(negedge clk);


            // ----------------------------------------------------
            // FIND MAX OUTPUT
            // ----------------------------------------------------

            max_v = -2147483647;
            pred = 0;

            for (int k = 0; k < 10; k = k + 1) begin

                if (final_out[k] > max_v) begin
                    max_v = final_out[k];
                    pred = k;
                end

            end


            // ----------------------------------------------------
            // RESULT
            // ----------------------------------------------------

            if (pred == labels[i]) begin

                correct = correct + 1;

                $display(
                    "RESULT: PASS | predicted=%0d | expected=%0d | score=%0d",
                    pred,
                    labels[i],
                    max_v
                );

            end
            else begin

                $display(
                    "RESULT: FAIL | predicted=%0d | expected=%0d | score=%0d",
                    pred,
                    labels[i],
                    max_v
                );

            end


            // ----------------------------------------------------
            // CLEAR IMAGE
            // ----------------------------------------------------

            for (int r2 = 0; r2 < 32; r2 = r2 + 1)
                for (int c2 = 0; c2 < 32; c2 = c2 + 1)
                    image[r2][c2] = '0;


        end


        // ========================================================
        // FINAL RESULTS
        // ========================================================

        $display("");
        $display("======================================================");
        $display("             FINAL REGRESSION RESULTS");
        $display("======================================================");

        $display("Total images : %0d", NUM_IMAGES);
        $display("Correct      : %0d", correct);
        $display("Incorrect    : %0d", NUM_IMAGES - correct);

        $display(
            "Accuracy     : %0d.%0d%%",
            (correct * 100) / NUM_IMAGES,
            ((correct * 1000) / NUM_IMAGES) % 10
        );

        $display("======================================================");
        $display("              100 IMAGE TEST COMPLETE");
        $display("======================================================");
        $display("");


        $finish;

    end

endmodule