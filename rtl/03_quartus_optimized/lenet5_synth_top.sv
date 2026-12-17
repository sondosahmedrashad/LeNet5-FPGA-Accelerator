`timescale 1ns/1ps

module lenet5_synth_top #(
    parameter int DATA_W = 16,
    parameter int ACC_W  = 32
)(
    input  logic clk,
    input  logic rst_n,
    input  logic start,

    output logic signed [DATA_W-1:0] final_out [10],

    output logic busy,
    output logic done
);

    // ============================================================
    // Internal Image Memory
    //
    // 32 x 32 = 1024 pixels
    // ============================================================

    logic signed [DATA_W-1:0] image_mem [0:1023];

    logic signed [DATA_W-1:0] image [32][32];


    // ============================================================
    // Internal Bias Memories
    // ============================================================

    logic signed [DATA_W-1:0] c1_b  [6];
    logic signed [DATA_W-1:0] c2_b  [16];

    logic signed [DATA_W-1:0] fc1_b [120];
    logic signed [DATA_W-1:0] fc2_b [84];
    logic signed [DATA_W-1:0] fc3_b [10];


    // ============================================================
    // Initialize Image + Biases
    //
    // For synthesis testing, one image is stored internally.
    // All weights are already internal ROMs in the layer modules.
    // ============================================================

    initial begin

        // --------------------------------------------------------
        // Test image
        // --------------------------------------------------------

        $readmemh(
            "D:/Vlsi/weights/image_synth.hex",
            image_mem
        );


        // --------------------------------------------------------
        // Biases
        // --------------------------------------------------------

        $readmemh(
            "D:/Vlsi/weights/conv1_bias.hex",
            c1_b
        );

        $readmemh(
            "D:/Vlsi/weights/conv2_bias.hex",
            c2_b
        );

        $readmemh(
            "D:/Vlsi/weights/fc1_bias.hex",
            fc1_b
        );

        $readmemh(
            "D:/Vlsi/weights/fc2_bias.hex",
            fc2_b
        );

        $readmemh(
            "D:/Vlsi/weights/fc3_bias.hex",
            fc3_b
        );

    end


    // ============================================================
    // Convert Linear Image Memory -> 32 x 32 Tensor
    // ============================================================

   genvar r;
   genvar c;

generate

    for (r = 0; r < 32; r = r + 1) begin : GEN_IMAGE_ROW

        for (c = 0; c < 32; c = c + 1) begin : GEN_IMAGE_COL

            assign image[r][c] =
                image_mem[r*32 + c];

        end

    end

endgenerate


    // ============================================================
    // Verified LeNet-5 Core
    //
    // Conv1 weights : Internal ROM
    // Conv2 weights : Internal ROM
    // FC1 weights   : Internal ROM
    // FC2 weights   : Internal ROM
    // FC3 weights   : Internal ROM
    //
    // Biases + image are supplied by this wrapper's internal
    // memories instead of FPGA top-level pins.
    // ============================================================

    lenet5_top #(
        .DATA_W (DATA_W),
        .ACC_W  (ACC_W)
    ) u_lenet5 (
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

endmodule
