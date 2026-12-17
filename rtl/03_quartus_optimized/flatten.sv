`timescale 1ns/1ps

// LeNet flatten preserves channel-major, row-major order:
// [16][5][5] -> [400]

module flatten #(
    parameter int DATA_W = 16,
    parameter int CH     = 16,
    parameter int ROWS   = 5,
    parameter int COLS   = 5
)(
    input  logic clk,
    input  logic rst_n,
    input  logic start,

    input  logic signed [DATA_W-1:0]
        tensor [CH][ROWS][COLS],

    output logic signed [DATA_W-1:0]
        vector [CH*ROWS*COLS],

    output logic done
);

    // ============================================================
    // Combinational flatten
    // No vector registers
    // ============================================================

    always_comb begin

        for (int c = 0; c < CH; c = c + 1) begin
            for (int r = 0; r < ROWS; r = r + 1) begin
                for (int x = 0; x < COLS; x = x + 1) begin

                    vector[(c*ROWS + r)*COLS + x] =
                        tensor[c][r][x];

                end
            end
        end

    end


    // ============================================================
    // Done pulse
    // ============================================================

    always_ff @(posedge clk or negedge rst_n) begin

        if (!rst_n) begin
            done <= 1'b0;
        end

        else begin

            done <= 1'b0;

            if (start)
                done <= 1'b1;

        end

    end

endmodule