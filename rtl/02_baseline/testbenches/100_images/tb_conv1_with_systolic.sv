
`timescale 1ns/1ps

module tb_conv1_with_systolic;

    localparam int W          = 16;
    localparam int ACC_W     = 32;
    localparam int NUM_IMAGES = 100;

    localparam int IMG_SIZE  = 32;
    localparam int KH        = 5;
    localparam int KW        = 5;
    localparam int OUT_SIZE  = 28;
    localparam int NFILT     = 6;

    localparam int TOLERANCE_LSB = 3;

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
    // CONV1 WEIGHTS / BIASES
    // ============================================================

    logic signed [W-1:0] weight [6][5][5];
    logic signed [W-1:0] bias   [6];

    // ============================================================
    // CONV1 OUTPUT
    // ============================================================

    logic signed [W-1:0] out_mem [6][28][28];

    // ============================================================
    // GOLDEN OUTPUT
    // ============================================================

    logic signed [W-1:0] golden [6][28][28];

    // ============================================================
    // DUT
    // ============================================================

    conv1_top #(
        .DATA_W   (W),
        .ACC_W    (ACC_W),
        .IMG_SIZE (IMG_SIZE),
        .KH       (KH),
        .KW       (KW),
        .K        (25),
        .OUT_SIZE (OUT_SIZE),
        .NFILT    (NFILT)
    ) dut (
        .clk     (clk),
        .rst_n   (rst_n),
        .start   (start),
        .image   (image),
        .weight  (weight),
        .bias    (bias),
        .out_mem (out_mem),
        .busy    (busy),
        .done    (done)
    );

    // ============================================================
    // CLOCK
    // ============================================================

    always #5 clk = ~clk;

    // ============================================================
    // MAIN TEST
    // ============================================================

    initial begin

        int fd;
        int val;
        int code;

        int correct_images;
        int failed_images;

        int exact_match;
        int tolerance_match;
        int mismatch_count;

        int total_values;
        int total_exact;
        int total_tolerance;

        int worst_diff;
        int overall_worst_diff;

        int diff;

        string img_file;
        string golden_file;

        // ========================================================
        // EXPLICIT IMAGE FILES
        // ========================================================

        string image_files [NUM_IMAGES];

        // ========================================================
        // INITIALIZE COUNTERS
        // ========================================================

        correct_images     = 0;
        failed_images      = 0;

        total_exact        = 0;
        total_tolerance    = 0;
        total_values       = 0;

        overall_worst_diff = 0;

        // ========================================================
        // EXPLICIT IMAGE PATHS
        // ========================================================

        image_files[0] =
            "updated_LeNet5_100_Regression/test_inputs/image_000_label_7.txt";

        image_files[1] =
            "updated_LeNet5_100_Regression/test_inputs/image_001_label_2.txt";

        image_files[2] =
            "updated_LeNet5_100_Regression/test_inputs/image_002_label_1.txt";

        image_files[3] =
            "updated_LeNet5_100_Regression/test_inputs/image_003_label_0.txt";

        image_files[4] =
            "updated_LeNet5_100_Regression/test_inputs/image_004_label_4.txt";

        image_files[5] =
            "updated_LeNet5_100_Regression/test_inputs/image_005_label_1.txt";

        image_files[6] =
            "updated_LeNet5_100_Regression/test_inputs/image_006_label_4.txt";

        image_files[7] =
            "updated_LeNet5_100_Regression/test_inputs/image_007_label_9.txt";

        image_files[8] =
            "updated_LeNet5_100_Regression/test_inputs/image_008_label_5.txt";

        image_files[9] =
            "updated_LeNet5_100_Regression/test_inputs/image_009_label_9.txt";


        image_files[10] =
            "updated_LeNet5_100_Regression/test_inputs/image_010_label_0.txt";

        image_files[11] =
            "updated_LeNet5_100_Regression/test_inputs/image_011_label_6.txt";

        image_files[12] =
            "updated_LeNet5_100_Regression/test_inputs/image_012_label_9.txt";

        image_files[13] =
            "updated_LeNet5_100_Regression/test_inputs/image_013_label_0.txt";

        image_files[14] =
            "updated_LeNet5_100_Regression/test_inputs/image_014_label_1.txt";

        image_files[15] =
            "updated_LeNet5_100_Regression/test_inputs/image_015_label_5.txt";

        image_files[16] =
            "updated_LeNet5_100_Regression/test_inputs/image_016_label_9.txt";

        image_files[17] =
            "updated_LeNet5_100_Regression/test_inputs/image_017_label_7.txt";

        image_files[18] =
            "updated_LeNet5_100_Regression/test_inputs/image_018_label_3.txt";

        image_files[19] =
            "updated_LeNet5_100_Regression/test_inputs/image_019_label_4.txt";


        image_files[20] =
            "updated_LeNet5_100_Regression/test_inputs/image_020_label_9.txt";

        image_files[21] =
            "updated_LeNet5_100_Regression/test_inputs/image_021_label_6.txt";

        image_files[22] =
            "updated_LeNet5_100_Regression/test_inputs/image_022_label_6.txt";

        image_files[23] =
            "updated_LeNet5_100_Regression/test_inputs/image_023_label_5.txt";

        image_files[24] =
            "updated_LeNet5_100_Regression/test_inputs/image_024_label_4.txt";

        image_files[25] =
            "updated_LeNet5_100_Regression/test_inputs/image_025_label_0.txt";

        image_files[26] =
            "updated_LeNet5_100_Regression/test_inputs/image_026_label_7.txt";

        image_files[27] =
            "updated_LeNet5_100_Regression/test_inputs/image_027_label_4.txt";

        image_files[28] =
            "updated_LeNet5_100_Regression/test_inputs/image_028_label_0.txt";

        image_files[29] =
            "updated_LeNet5_100_Regression/test_inputs/image_029_label_1.txt";


        image_files[30] =
            "updated_LeNet5_100_Regression/test_inputs/image_030_label_3.txt";

        image_files[31] =
            "updated_LeNet5_100_Regression/test_inputs/image_031_label_1.txt";

        image_files[32] =
            "updated_LeNet5_100_Regression/test_inputs/image_032_label_3.txt";

        image_files[33] =
            "updated_LeNet5_100_Regression/test_inputs/image_033_label_4.txt";

        image_files[34] =
            "updated_LeNet5_100_Regression/test_inputs/image_034_label_7.txt";

        image_files[35] =
            "updated_LeNet5_100_Regression/test_inputs/image_035_label_2.txt";

        image_files[36] =
            "updated_LeNet5_100_Regression/test_inputs/image_036_label_7.txt";

        image_files[37] =
            "updated_LeNet5_100_Regression/test_inputs/image_037_label_1.txt";

        image_files[38] =
            "updated_LeNet5_100_Regression/test_inputs/image_038_label_2.txt";

        image_files[39] =
            "updated_LeNet5_100_Regression/test_inputs/image_039_label_1.txt";


        image_files[40] =
            "updated_LeNet5_100_Regression/test_inputs/image_040_label_1.txt";

        image_files[41] =
            "updated_LeNet5_100_Regression/test_inputs/image_041_label_7.txt";

        image_files[42] =
            "updated_LeNet5_100_Regression/test_inputs/image_042_label_4.txt";

        image_files[43] =
            "updated_LeNet5_100_Regression/test_inputs/image_043_label_2.txt";

        image_files[44] =
            "updated_LeNet5_100_Regression/test_inputs/image_044_label_3.txt";

        image_files[45] =
            "updated_LeNet5_100_Regression/test_inputs/image_045_label_5.txt";

        image_files[46] =
            "updated_LeNet5_100_Regression/test_inputs/image_046_label_1.txt";

        image_files[47] =
            "updated_LeNet5_100_Regression/test_inputs/image_047_label_2.txt";

        image_files[48] =
            "updated_LeNet5_100_Regression/test_inputs/image_048_label_4.txt";

        image_files[49] =
            "updated_LeNet5_100_Regression/test_inputs/image_049_label_4.txt";


        image_files[50] =
            "updated_LeNet5_100_Regression/test_inputs/image_050_label_6.txt";

        image_files[51] =
            "updated_LeNet5_100_Regression/test_inputs/image_051_label_3.txt";

        image_files[52] =
            "updated_LeNet5_100_Regression/test_inputs/image_052_label_5.txt";

        image_files[53] =
            "updated_LeNet5_100_Regression/test_inputs/image_053_label_5.txt";

        image_files[54] =
            "updated_LeNet5_100_Regression/test_inputs/image_054_label_6.txt";

        image_files[55] =
            "updated_LeNet5_100_Regression/test_inputs/image_055_label_0.txt";

        image_files[56] =
            "updated_LeNet5_100_Regression/test_inputs/image_056_label_4.txt";

        image_files[57] =
            "updated_LeNet5_100_Regression/test_inputs/image_057_label_1.txt";

        image_files[58] =
            "updated_LeNet5_100_Regression/test_inputs/image_058_label_9.txt";

        image_files[59] =
            "updated_LeNet5_100_Regression/test_inputs/image_059_label_5.txt";


        image_files[60] =
            "updated_LeNet5_100_Regression/test_inputs/image_060_label_7.txt";

        image_files[61] =
            "updated_LeNet5_100_Regression/test_inputs/image_061_label_8.txt";

        image_files[62] =
            "updated_LeNet5_100_Regression/test_inputs/image_062_label_9.txt";

        image_files[63] =
            "updated_LeNet5_100_Regression/test_inputs/image_063_label_3.txt";

        image_files[64] =
            "updated_LeNet5_100_Regression/test_inputs/image_064_label_7.txt";

        image_files[65] =
            "updated_LeNet5_100_Regression/test_inputs/image_065_label_4.txt";

        image_files[66] =
            "updated_LeNet5_100_Regression/test_inputs/image_066_label_6.txt";

        image_files[67] =
            "updated_LeNet5_100_Regression/test_inputs/image_067_label_4.txt";

        image_files[68] =
            "updated_LeNet5_100_Regression/test_inputs/image_068_label_3.txt";

        image_files[69] =
            "updated_LeNet5_100_Regression/test_inputs/image_069_label_0.txt";


        image_files[70] =
            "updated_LeNet5_100_Regression/test_inputs/image_070_label_7.txt";

        image_files[71] =
            "updated_LeNet5_100_Regression/test_inputs/image_071_label_0.txt";

        image_files[72] =
            "updated_LeNet5_100_Regression/test_inputs/image_072_label_2.txt";

        image_files[73] =
            "updated_LeNet5_100_Regression/test_inputs/image_073_label_9.txt";

        image_files[74] =
            "updated_LeNet5_100_Regression/test_inputs/image_074_label_1.txt";

        image_files[75] =
            "updated_LeNet5_100_Regression/test_inputs/image_075_label_7.txt";

        image_files[76] =
            "updated_LeNet5_100_Regression/test_inputs/image_076_label_3.txt";

        image_files[77] =
            "updated_LeNet5_100_Regression/test_inputs/image_077_label_2.txt";

        image_files[78] =
            "updated_LeNet5_100_Regression/test_inputs/image_078_label_9.txt";

        image_files[79] =
            "updated_LeNet5_100_Regression/test_inputs/image_079_label_7.txt";


        image_files[80] =
            "updated_LeNet5_100_Regression/test_inputs/image_080_label_7.txt";

        image_files[81] =
            "updated_LeNet5_100_Regression/test_inputs/image_081_label_6.txt";

        image_files[82] =
            "updated_LeNet5_100_Regression/test_inputs/image_082_label_2.txt";

        image_files[83] =
            "updated_LeNet5_100_Regression/test_inputs/image_083_label_7.txt";

        image_files[84] =
            "updated_LeNet5_100_Regression/test_inputs/image_084_label_8.txt";

        image_files[85] =
            "updated_LeNet5_100_Regression/test_inputs/image_085_label_4.txt";

        image_files[86] =
            "updated_LeNet5_100_Regression/test_inputs/image_086_label_7.txt";

        image_files[87] =
            "updated_LeNet5_100_Regression/test_inputs/image_087_label_3.txt";

        image_files[88] =
            "updated_LeNet5_100_Regression/test_inputs/image_088_label_6.txt";

        image_files[89] =
            "updated_LeNet5_100_Regression/test_inputs/image_089_label_1.txt";


        image_files[90] =
            "updated_LeNet5_100_Regression/test_inputs/image_090_label_3.txt";

        image_files[91] =
            "updated_LeNet5_100_Regression/test_inputs/image_091_label_6.txt";

        image_files[92] =
            "updated_LeNet5_100_Regression/test_inputs/image_092_label_9.txt";

        image_files[93] =
            "updated_LeNet5_100_Regression/test_inputs/image_093_label_3.txt";

        image_files[94] =
            "updated_LeNet5_100_Regression/test_inputs/image_094_label_1.txt";

        image_files[95] =
            "updated_LeNet5_100_Regression/test_inputs/image_095_label_4.txt";

        image_files[96] =
            "updated_LeNet5_100_Regression/test_inputs/image_096_label_1.txt";

        image_files[97] =
            "updated_LeNet5_100_Regression/test_inputs/image_097_label_7.txt";

        image_files[98] =
            "updated_LeNet5_100_Regression/test_inputs/image_098_label_6.txt";

        image_files[99] =
            "updated_LeNet5_100_Regression/test_inputs/image_099_label_9.txt";


        // ========================================================
        // HEADER
        // ========================================================

        $display("");
        $display("======================================================");
        $display("       Conv1 100 IMAGE REGRESSION TEST");
        $display("======================================================");
        $display("");

        // ========================================================
        // LOAD CONV1 WEIGHTS
        // ========================================================

        fd = $fopen(
            "updated_LeNet5_100_Regression/weights/feature_extractor_0_weight.txt",
            "r"
        );

        if (fd == 0)
            $fatal(1, "Cannot open Conv1 weight file");

        for (int f = 0; f < 6; f = f + 1)
            for (int r = 0; r < 5; r = r + 1)
                for (int c = 0; c < 5; c = c + 1) begin

                    code = $fscanf(fd, "%d", val);

                    if (code != 1)
                        $fatal(
                            1,
                            "Error reading Conv1 weight f=%0d r=%0d c=%0d",
                            f, r, c
                        );

                    weight[f][r][c] = val;

                end

        $fclose(fd);

        // ========================================================
        // LOAD CONV1 BIAS
        // ========================================================

        fd = $fopen(
            "updated_LeNet5_100_Regression/weights/feature_extractor_0_bias.txt",
            "r"
        );

        if (fd == 0)
            $fatal(1, "Cannot open Conv1 bias file");

        for (int f = 0; f < 6; f = f + 1) begin

            code = $fscanf(fd, "%d", val);

            if (code != 1)
                $fatal(1, "Error reading Conv1 bias f=%0d", f);

            bias[f] = val;

        end

        $fclose(fd);

        $display("Conv1 weights loaded successfully.");
        $display("Conv1 biases loaded successfully.");
        $display("");

        // ========================================================
        // INITIAL RESET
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
            // CURRENT IMAGE
            // ----------------------------------------------------

            img_file = image_files[i];

            $display("");
            $display("----------------------------------------------");
            $display(
                "IMAGE %0d / %0d",
                i + 1,
                NUM_IMAGES
            );
            $display(
                "INPUT: %s",
                img_file
            );
            $display("----------------------------------------------");


            // ----------------------------------------------------
            // OPEN IMAGE
            // ----------------------------------------------------

            fd = $fopen(img_file, "r");

            if (fd == 0)
                $fatal(
                    1,
                    "Cannot open image file: %s",
                    img_file
                );


            // ----------------------------------------------------
            // LOAD 32 x 32 IMAGE
            // ----------------------------------------------------

            for (int r = 0; r < 32; r = r + 1) begin

                for (int c = 0; c < 32; c = c + 1) begin

                    code = $fscanf(fd, "%d", val);

                    if (code != 1)
                        $fatal(
                            1,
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
            // BUILD GOLDEN FILE PATH
            //
            // Since the image filenames are explicit, the golden
            // filename can also be explicitly mapped.
            // ----------------------------------------------------

            case (i)

                0:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_000_label_7/conv1.txt";

                1:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_001_label_2/conv1.txt";

                2:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_002_label_1/conv1.txt";

                3:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_003_label_0/conv1.txt";

                4:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_004_label_4/conv1.txt";

                5:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_005_label_1/conv1.txt";

                6:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_006_label_4/conv1.txt";

                7:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_007_label_9/conv1.txt";

                8:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_008_label_5/conv1.txt";

                9:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_009_label_9/conv1.txt";

                10:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_010_label_0/conv1.txt";

                11:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_011_label_6/conv1.txt";

                12:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_012_label_9/conv1.txt";

                13:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_013_label_0/conv1.txt";

                14:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_014_label_1/conv1.txt";

                15:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_015_label_5/conv1.txt";

                16:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_016_label_9/conv1.txt";

                17:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_017_label_7/conv1.txt";

                18:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_018_label_3/conv1.txt";

                19:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_019_label_4/conv1.txt";

                20:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_020_label_9/conv1.txt";

                21:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_021_label_6/conv1.txt";

                22:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_022_label_6/conv1.txt";

                23:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_023_label_5/conv1.txt";

                24:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_024_label_4/conv1.txt";

                25:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_025_label_0/conv1.txt";

                26:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_026_label_7/conv1.txt";

                27:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_027_label_4/conv1.txt";

                28:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_028_label_0/conv1.txt";

                29:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_029_label_1/conv1.txt";

                30:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_030_label_3/conv1.txt";

                31:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_031_label_1/conv1.txt";

                32:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_032_label_3/conv1.txt";

                33:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_033_label_4/conv1.txt";

                34:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_034_label_7/conv1.txt";

                35:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_035_label_2/conv1.txt";

                36:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_036_label_7/conv1.txt";

                37:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_037_label_1/conv1.txt";

                38:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_038_label_2/conv1.txt";

                39:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_039_label_1/conv1.txt";

                40:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_040_label_1/conv1.txt";

                41:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_041_label_7/conv1.txt";

                42:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_042_label_4/conv1.txt";

                43:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_043_label_2/conv1.txt";

                44:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_044_label_3/conv1.txt";

                45:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_045_label_5/conv1.txt";

                46:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_046_label_1/conv1.txt";

                47:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_047_label_2/conv1.txt";

                48:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_048_label_4/conv1.txt";

                49:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_049_label_4/conv1.txt";

                50:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_050_label_6/conv1.txt";

                51:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_051_label_3/conv1.txt";

                52:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_052_label_5/conv1.txt";

                53:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_053_label_5/conv1.txt";

                54:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_054_label_6/conv1.txt";

                55:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_055_label_0/conv1.txt";

                56:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_056_label_4/conv1.txt";

                57:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_057_label_1/conv1.txt";

                58:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_058_label_9/conv1.txt";

                59:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_059_label_5/conv1.txt";

                60:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_060_label_7/conv1.txt";

                61:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_061_label_8/conv1.txt";

                62:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_062_label_9/conv1.txt";

                63:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_063_label_3/conv1.txt";

                64:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_064_label_7/conv1.txt";

                65:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_065_label_4/conv1.txt";

                66:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_066_label_6/conv1.txt";

                67:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_067_label_4/conv1.txt";

                68:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_068_label_3/conv1.txt";

                69:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_069_label_0/conv1.txt";

                70:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_070_label_7/conv1.txt";

                71:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_071_label_0/conv1.txt";

                72:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_072_label_2/conv1.txt";

                73:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_073_label_9/conv1.txt";

                74:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_074_label_1/conv1.txt";

                75:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_075_label_7/conv1.txt";

                76:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_076_label_3/conv1.txt";

                77:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_077_label_2/conv1.txt";

                78:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_078_label_9/conv1.txt";

                79:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_079_label_7/conv1.txt";

                80:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_080_label_7/conv1.txt";

                81:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_081_label_6/conv1.txt";

                82:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_082_label_2/conv1.txt";

                83:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_083_label_7/conv1.txt";

                84:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_084_label_8/conv1.txt";

                85:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_085_label_4/conv1.txt";

                86:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_086_label_7/conv1.txt";

                87:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_087_label_3/conv1.txt";

                88:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_088_label_6/conv1.txt";

                89:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_089_label_1/conv1.txt";

                90:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_090_label_3/conv1.txt";

                91:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_091_label_6/conv1.txt";

                92:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_092_label_9/conv1.txt";

                93:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_093_label_3/conv1.txt";

                94:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_094_label_1/conv1.txt";

                95:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_095_label_4/conv1.txt";

                96:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_096_label_1/conv1.txt";

                97:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_097_label_7/conv1.txt";

                98:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_098_label_6/conv1.txt";

                99:
                    golden_file =
                    "updated_LeNet5_100_Regression/golden_outputs/image_099_label_9/conv1.txt";

                default:
                    $fatal(1, "Invalid image index %0d", i);

            endcase


            // ----------------------------------------------------
            // OPEN GOLDEN FILE
            // ----------------------------------------------------

            fd = $fopen(golden_file, "r");

            if (fd == 0)
                $fatal(
                    1,
                    "Cannot open golden Conv1 file: %s",
                    golden_file
                );


            // ----------------------------------------------------
            // LOAD 6 x 28 x 28 GOLDEN OUTPUT
            // ----------------------------------------------------

            for (int f2 = 0; f2 < 6; f2 = f2 + 1) begin

                for (int r2 = 0; r2 < 28; r2 = r2 + 1) begin

                    for (int c2 = 0; c2 < 28; c2 = c2 + 1) begin

                        code = $fscanf(fd, "%d", val);

                        if (code != 1)
                            $fatal(
                                1,
                                "Error reading golden file %s at f=%0d r=%0d c=%0d",
                                golden_file,
                                f2,
                                r2,
                                c2
                            );

                        golden[f2][r2][c2] = val;

                    end

                end

            end

            $fclose(fd);


            // ----------------------------------------------------
            // RESET BEFORE EACH IMAGE
            // ----------------------------------------------------

            rst_n = 1'b0;
            start = 1'b0;

            repeat (2)
                @(negedge clk);

            rst_n = 1'b1;

            repeat (2)
                @(negedge clk);


            // ----------------------------------------------------
            // START CONV1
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
            // COMPARE OUTPUT
            // ----------------------------------------------------

            exact_match     = 0;
            tolerance_match = 0;
            mismatch_count  = 0;
            total_values    = 0;
            worst_diff      = 0;


            for (int f3 = 0; f3 < 6; f3 = f3 + 1) begin

                for (int r3 = 0; r3 < 28; r3 = r3 + 1) begin

                    for (int c3 = 0; c3 < 28; c3 = c3 + 1) begin

                        diff =
                            $signed(out_mem[f3][r3][c3]) -
                            $signed(golden[f3][r3][c3]);

                        if (diff < 0)
                            diff = -diff;

                        total_values = total_values + 1;

                        if (diff == 0) begin

                            exact_match = exact_match + 1;

                        end
                        else if (diff <= TOLERANCE_LSB) begin

                            tolerance_match =
                                tolerance_match + 1;

                        end
                        else begin

                            mismatch_count =
                                mismatch_count + 1;

                        end

                        if (diff > worst_diff)
                            worst_diff = diff;

                    end

                end

            end


            // ----------------------------------------------------
            // UPDATE GLOBAL STATISTICS
            // ----------------------------------------------------

            total_exact =
                total_exact + exact_match;

            total_tolerance =
                total_tolerance + tolerance_match;

            if (worst_diff > overall_worst_diff)
                overall_worst_diff = worst_diff;


            // ----------------------------------------------------
            // IMAGE RESULT
            // ----------------------------------------------------

            if (mismatch_count == 0) begin

                correct_images = correct_images + 1;

                $display(
                    "RESULT: PASS | Exact=%0d/%0d | Within tolerance=%0d | Worst diff=%0d",
                    exact_match,
                    6*28*28,
                    tolerance_match,
                    worst_diff
                );

            end
            else begin

                failed_images = failed_images + 1;

                $display(
                    "RESULT: FAIL | Exact=%0d/%0d | Within tolerance=%0d | Mismatches=%0d | Worst diff=%0d",
                    exact_match,
                    6*28*28,
                    tolerance_match,
                    mismatch_count,
                    worst_diff
                );

            end


            // ----------------------------------------------------
            // CLEAR IMAGE
            // ----------------------------------------------------

            for (int r4 = 0; r4 < 32; r4 = r4 + 1)
                for (int c4 = 0; c4 < 32; c4 = c4 + 1)
                    image[r4][c4] = '0;

        end


        // ========================================================
        // FINAL RESULTS
        // ========================================================

        $display("");
        $display("======================================================");
        $display("           FINAL CONV1 REGRESSION RESULTS");
        $display("======================================================");

        $display(
            "Total images       : %0d",
            NUM_IMAGES
        );

        $display(
            "Images passed      : %0d",
            correct_images
        );

        $display(
            "Images failed      : %0d",
            failed_images
        );

        $display(
            "Total output vals  : %0d",
            total_values
        );

        $display(
            "Exact matches      : %0d",
            total_exact
        );

        $display(
            "Tolerance matches  : %0d",
            total_tolerance
        );

        $display(
            "Tolerance          : %0d LSB",
            TOLERANCE_LSB
        );

        $display(
            "Overall worst diff : %0d",
            overall_worst_diff
        );

        $display("======================================================");

        if (failed_images == 0) begin

            $display("");
            $display("              CONV1 REGRESSION: PASS");
            $display("");

        end
        else begin

            $display("");
            $display("              CONV1 REGRESSION: FAIL");
            $display("");

        end

        $display("======================================================");
        $display("");

        $finish;

    end

endmodule

