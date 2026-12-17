// =============================================================================
// FILE: maxpool1_pe.sv
// PURPOSE: The smallest building block of MaxPool1: takes ONE 2x2 window
//          (4 numbers) and outputs the largest of the 4. Same "smallest unit
//          first" philosophy as your PE in Point 1.
//
// MATH: output = max(a, b, c, d)
//
// The 2x2 window layout (matches standard row-major image indexing):
//     a b
//     c d
// =============================================================================

module maxpool1_pe #(
    parameter int WIDTH = 16
)(
    input  logic signed [WIDTH-1:0] a, b, c, d,  // the four values in the 2x2 window
    output logic signed [WIDTH-1:0] max_out       // the largest of the four
);

    // Two small comparator "trees" instead of one big if/else chain --
    // this is both easier to read and maps more naturally to hardware
    // (a comparator is just a subtractor that looks at the sign of the
    // result, similar in spirit to how ReLU looked at the sign bit).
    logic signed [WIDTH-1:0] max_top, max_bottom;

    assign max_top    = (a > b) ? a : b;   // larger of the top row
    assign max_bottom = (c > d) ? c : d;   // larger of the bottom row
    assign max_out     = (max_top > max_bottom) ? max_top : max_bottom;  // overall largest

endmodule
