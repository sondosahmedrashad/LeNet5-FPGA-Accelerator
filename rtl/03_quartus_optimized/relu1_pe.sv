// =============================================================================
// FILE: relu1_pe.sv
// PURPOSE: The single "building block" of ReLU1 -- one element in, one element
//          out. This mirrors the same philosophy your Point 1 PE used: build
//          the smallest possible unit first, then reuse it many times.
//
// WHAT RELU DOES (math):
//     output = input if input >= 0
//     output = 0     if input <  0
//
// WHY THIS IS EASY IN HARDWARE:
//     Your numbers are stored as signed 16-bit Q8.8 (two's complement).
//     In two's complement, the very top bit (bit 15) IS the sign bit:
//         bit 15 = 0  -> the number is positive or zero
//         bit 15 = 1  -> the number is negative
//     So ReLU is just: "look at the top bit, if it's 1 output all zeros,
//     otherwise pass the number through unchanged." No subtraction, no
//     comparator, no adder needed at all.
// =============================================================================

module relu1_pe #(
    parameter int WIDTH = 16   // matches your Q8.8 16-bit format from Point 2-4
)(
    input  logic signed [WIDTH-1:0] data_in,   // one Conv1 output value
    output logic signed [WIDTH-1:0] data_out   // that value after ReLU
);

    // "assign" makes this a combinational (no-clock) piece of logic.
    // It behaves like a wire with a decision built into it -- the output
    // changes immediately (in real hardware, after one gate delay) whenever
    // data_in changes. There is no always_ff / no clock here because ReLU
    // needs no memory of anything -- it only ever looks at the current value.
    //
    // data_in[WIDTH-1] pulls out bit 15 (the sign bit) on its own.
    //   -> if it is 1 (negative number): output = '0  (all 16 bits = 0)
    //   -> if it is 0 (positive/zero):   output = data_in unchanged
    assign data_out = data_in[WIDTH-1] ? '0 : data_in;

endmodule
