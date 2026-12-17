`timescale 1ns/1ps

module maxpool_tensor #(
    parameter int DATA_W   = 16,
    parameter int CH       = 16,
    parameter int IN_ROWS  = 10,
    parameter int IN_COLS  = 10,
    parameter int OUT_ROWS = IN_ROWS/2,
    parameter int OUT_COLS = IN_COLS/2
)(
    input  logic clk,
    input  logic rst_n,
    input  logic start,

    input  logic signed [DATA_W-1:0]
        data_in [CH][IN_ROWS][IN_COLS],

    output logic signed [DATA_W-1:0]
        data_out [CH][OUT_ROWS][OUT_COLS],

    output logic done
);

    integer ch_idx;
    integer row_idx;
    integer col_idx;

    logic busy;

    logic signed [DATA_W-1:0] max_val;


    // ============================================================
    // 2x2 max calculation for CURRENT position only
    // ============================================================

    always_comb begin

        max_val =
            data_in
            [ch_idx]
            [row_idx << 1]
            [col_idx << 1];

        if (
            data_in
            [ch_idx]
            [row_idx << 1]
            [(col_idx << 1) + 1]
            > max_val
        )
            max_val =
                data_in
                [ch_idx]
                [row_idx << 1]
                [(col_idx << 1) + 1];


        if (
            data_in
            [ch_idx]
            [(row_idx << 1) + 1]
            [col_idx << 1]
            > max_val
        )
            max_val =
                data_in
                [ch_idx]
                [(row_idx << 1) + 1]
                [col_idx << 1];


        if (
            data_in
            [ch_idx]
            [(row_idx << 1) + 1]
            [(col_idx << 1) + 1]
            > max_val
        )
            max_val =
                data_in
                [ch_idx]
                [(row_idx << 1) + 1]
                [(col_idx << 1) + 1];

    end


    // ============================================================
    // Sequential controller
    // One pooled output per clock
    // ============================================================

    always_ff @(posedge clk or negedge rst_n) begin

        if (!rst_n) begin

            done    <= 1'b0;
            busy    <= 1'b0;

            ch_idx  <= 0;
            row_idx <= 0;
            col_idx <= 0;

        end

        else begin

            done <= 1'b0;


            // ----------------------------------------------------
            // Start new pooling operation
            // ----------------------------------------------------

            if (start && !busy) begin

                busy    <= 1'b1;

                ch_idx  <= 0;
                row_idx <= 0;
                col_idx <= 0;

            end


            // ----------------------------------------------------
            // Process one 2x2 window
            // ----------------------------------------------------

            else if (busy) begin

                data_out
                [ch_idx]
                [row_idx]
                [col_idx]
                <= max_val;


                // -----------------------------------------------
                // Next output column
                // -----------------------------------------------

                if (col_idx < OUT_COLS-1) begin

                    col_idx <= col_idx + 1;

                end


                // -----------------------------------------------
                // Next output row
                // -----------------------------------------------

                else begin

                    col_idx <= 0;

                    if (row_idx < OUT_ROWS-1) begin

                        row_idx <= row_idx + 1;

                    end


                    // -------------------------------------------
                    // Next channel
                    // -------------------------------------------

                    else begin

                        row_idx <= 0;

                        if (ch_idx < CH-1) begin

                            ch_idx <= ch_idx + 1;

                        end


                        // ---------------------------------------
                        // Finished whole tensor
                        // ---------------------------------------

                        else begin

                            ch_idx <= 0;

                            busy <= 1'b0;
                            done <= 1'b1;

                        end

                    end

                end

            end

        end

    end

endmodule