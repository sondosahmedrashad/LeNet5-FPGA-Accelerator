`timescale 1ns/1ps

module tb_fc1;

    localparam int W = 16;
    localparam int K = 400;
    localparam int N = 120;

    logic clk = 0;
    logic rst_n = 0;
    logic start = 0;
    logic busy;
    logic done;

    logic signed [W-1:0] vector[K];
    logic signed [W-1:0] weight[N][K];
    logic signed [W-1:0] bias[N];
    logic signed [W-1:0] result[N];

    logic signed [W-1:0] vf[0:K-1];
    logic signed [W-1:0] wf[0:N*K-1];
    logic signed [W-1:0] bf[0:N-1];
    logic signed [W-1:0] gf[0:N-1];

    fc_layer_top #(
        .K(K),
        .N(N)
    ) dut (
        .*
    );

    always #5 clk = ~clk;

    initial begin
        int fd;
        int val;
        int code;
        int n;
        int exact;
        int d;
        int abs_d;
        int worst;
        int worst_idx;

        longint signed direct_acc;
        longint signed direct_q88;
        longint signed mag;

        exact = 0;
        worst = 0;
        worst_idx = 0;

        // ------------------------------------------------------------
        // Read flattened FC1 input
        // ------------------------------------------------------------
        fd = $fopen(
            "D:/Vlsi/golden_outputs/flattened.txt",
            "r"
        );

        if (!fd)
            $fatal(1, "flatten open");

        for (n = 0; n < K; n++) begin
            code = $fscanf(fd, "%d", val);

            if (code != 1)
                $fatal(1, "flatten read");

            vf[n] = val;
        end

        $fclose(fd);


        // ------------------------------------------------------------
        // Read FC1 weights
        // ------------------------------------------------------------
        fd = $fopen(
            "D:/Vlsi/weights/classifier_0_weight.txt",
            "r"
        );

        if (!fd)
            $fatal(1, "fc1 weight open");

        for (n = 0; n < N*K; n++) begin
            code = $fscanf(fd, "%d", val);

            if (code != 1)
                $fatal(1, "fc1 weight read");

            wf[n] = val;
        end

        $fclose(fd);


        // ------------------------------------------------------------
        // Read FC1 bias
        // ------------------------------------------------------------
        fd = $fopen(
            "D:/Vlsi/weights/classifier_0_bias.txt",
            "r"
        );

        if (!fd)
            $fatal(1, "fc1 bias open");

        for (n = 0; n < N; n++) begin
            code = $fscanf(fd, "%d", val);

            if (code != 1)
                $fatal(1, "fc1 bias read");

            bf[n] = val;
        end

        $fclose(fd);


        // ------------------------------------------------------------
        // Read FC1 golden output
        // ------------------------------------------------------------
        fd = $fopen(
            "D:/Vlsi/golden_outputs/fc1_rtl_golden.txt",
            "r"
        );

        if (!fd)
            $fatal(1, "fc1 golden open");

        for (n = 0; n < N; n++) begin
            code = $fscanf(fd, "%d", val);

            if (code != 1)
                $fatal(1, "fc1 golden read");

            gf[n] = val;
        end

        $fclose(fd);


        // ------------------------------------------------------------
        // Load DUT inputs
        // ------------------------------------------------------------
        for (n = 0; n < K; n++)
            vector[n] = vf[n];

        n = 0;

        for (int f = 0; f < N; f++) begin
            for (int k = 0; k < K; k++) begin
                weight[f][k] = wf[n];
                n++;
            end
        end

        for (n = 0; n < N; n++)
            bias[n] = bf[n];


        // ------------------------------------------------------------
        // Reset
        // ------------------------------------------------------------
        repeat (3)
            @(negedge clk);

        rst_n = 1;


        // ------------------------------------------------------------
        // Start FC1
        // ------------------------------------------------------------
        repeat (2)
            @(negedge clk);

        start = 1;

        @(negedge clk);
        start = 0;


        // ------------------------------------------------------------
        // Wait for completion
        // ------------------------------------------------------------
        wait(done);

        @(negedge clk);


        // ------------------------------------------------------------
        // Compare every neuron
        // ------------------------------------------------------------
        $display("");
        $display("============================================================");
        $display("FC1 DETAILED COMPARISON");
        $display("============================================================");

        for (n = 0; n < N; n++) begin

            d = result[n] - gf[n];

            if (d < 0)
                abs_d = -d;
            else
                abs_d = d;

            if (abs_d > worst) begin
                worst = abs_d;
                worst_idx = n;
            end

            if (abs_d == 0)
                exact++;

            $display(
                "Neuron %0d : RTL=%0d   Golden=%0d   Diff=%0d   AbsDiff=%0d",
                n,
                result[n],
                gf[n],
                d,
                abs_d
            );
        end


        $display("============================================================");
        $display(
            "POINT 8 FC1: exact=%0d/%0d worst_abs_diff=%0d at neuron %0d",
            exact,
            N,
            worst,
            worst_idx
        );
        $display("============================================================");

        if (worst > 3)
            $display("FAIL: FC1 residual exceeds 3 LSB");
        else
            $display("PASS: FC1 within +/-3 LSB");


        // ------------------------------------------------------------
        // DIRECT MATHEMATICAL CHECK — Neuron 0
        //
        // Same convention as RTL:
        // accumulator is Q16.16
        // bias is shifted left by 8
        // products are accumulated directly
        // final result is rounded half-away-from-zero to Q8.8
        // ------------------------------------------------------------
        direct_acc = $signed(bf[0]) <<< 8;

        for (int kk = 0; kk < K; kk++) begin
            direct_acc =
                direct_acc +
                ($signed(vf[kk]) * $signed(weight[0][kk]));
        end


        // Round-half-away-from-zero
        // Match the rq() function used in fc_layer_top
        if (direct_acc >= 0) begin

            direct_q88 = (direct_acc + 128) >>> 8;

        end
        else begin

            mag = -direct_acc;
            direct_q88 = -((mag + 128) >>> 8);

        end


        $display("");
        $display("============================================================");
        $display("NEURON 0 DIRECT CHECK");
        $display("============================================================");
        $display("Direct calculation = %0d", direct_q88);
        $display("RTL result         = %0d", $signed(result[0]));
        $display("Golden result      = %0d", $signed(gf[0]));
        $display("Raw accumulator    = %0d", direct_acc);
        $display("============================================================");

        $finish;
    end

endmodule