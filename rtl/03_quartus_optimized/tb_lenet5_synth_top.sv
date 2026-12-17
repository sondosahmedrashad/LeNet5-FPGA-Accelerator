`timescale 1ns/1ps

module tb_lenet5_synth_top;

    localparam int DATA_W = 16;
    localparam int ACC_W  = 32;

    logic clk;
    logic rst_n;
    logic start;

    logic signed [DATA_W-1:0] final_out [10];

    logic busy;
    logic done;

    int pred;
    int max_v;


    // ============================================================
    // Clock
    // ============================================================

    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end


    // ============================================================
    // DUT
    // ============================================================

    lenet5_synth_top #(
        .DATA_W (DATA_W),
        .ACC_W  (ACC_W)
    ) dut (
        .clk       (clk),
        .rst_n     (rst_n),
        .start     (start),

        .final_out (final_out),

        .busy      (busy),
        .done      (done)
    );


    // ============================================================
    // Test
    //
    // image_synth.hex = image_0_label_7
    // Expected prediction = 7
    // ============================================================

    initial begin

        rst_n = 1'b0;
        start = 1'b0;

        repeat (5)
            @(posedge clk);

        rst_n = 1'b1;

        repeat (3)
            @(posedge clk);


        // --------------------------------------------------------
        // Start inference
        // --------------------------------------------------------

        @(negedge clk);

        start = 1'b1;

        @(negedge clk);

        start = 1'b0;


        $display(
            "========================================"
        );

        $display(
            " SYNTH TOP TEST STARTED"
        );

        $display(
            "========================================"
        );


        // --------------------------------------------------------
        // Wait until full LeNet inference is done
        // --------------------------------------------------------

        wait(done == 1'b1);

        @(negedge clk);


        // --------------------------------------------------------
        // Find predicted class
        // --------------------------------------------------------

        max_v = -2147483648;
        pred  = 0;

        for (int k = 0; k < 10; k++) begin

            $display(
                "final_out[%0d] = %0d",
                k,
                $signed(final_out[k])
            );

            if ($signed(final_out[k]) > max_v) begin

                max_v = $signed(final_out[k]);
                pred  = k;

            end

        end


        // --------------------------------------------------------
        // Result
        // --------------------------------------------------------

        $display(
            "========================================"
        );

        $display(
            "Predicted class = %0d",
            pred
        );

        $display(
            "Expected class  = 7"
        );


        if (pred == 7) begin

            $display(
                "PASS: lenet5_synth_top prediction is correct"
            );

        end

        else begin

            $display(
                "FAIL: lenet5_synth_top prediction is incorrect"
            );

        end


        $display(
            "========================================"
        );

        $finish;

    end

endmodule
