# LeNet-5 RTL — Point 5 (ReLU1) and Point 6 (MaxPool1)

This folder contains complete, **compiled and simulation-tested** SystemVerilog for the
next two points in your project. Everything here was verified with a real simulator
(Icarus Verilog) against independently-computed reference data before being handed to you —
both blocks produce a **bit-exact 100% match** against their expected outputs, and both
testbenches were confirmed to correctly *fail* when a value is deliberately corrupted (so you
know the pass/fail check itself is trustworthy, not just always printing "PASS").

You should be able to compile and run these directly in ModelSim with no changes, aside from
pointing the two `$fopen(...)` lines in each testbench at your actual file paths.

```
lenet5_point5_6/
├── README.md                    <- this file
├── 01_relu1/
│   ├── relu1_pe.sv               <- the single ReLU "building block"
│   ├── relu1_top.sv              <- applies it to the full 6x28x28 Conv1 tensor
│   └── tb_relu1.sv               <- testbench: loads data, runs it, compares to golden, reports PASS/FAIL
└── 02_maxpool1/
    ├── maxpool1_pe.sv             <- the single 2x2-window "building block"
    ├── maxpool1_top.sv            <- applies it to the full 6x28x28 -> 6x14x14 tensor
    └── tb_maxpool1.sv             <- testbench: loads data, runs it, compares to golden, reports PASS/FAIL
```

---

## 1. `01_relu1/relu1_pe.sv` — the ReLU building block

This is the smallest possible ReLU unit: **one number in, one number out.**

ReLU's rule is: if the number is negative, output 0; otherwise, pass it through unchanged.
In your Q8.8 signed 16-bit format (two's complement), the very top bit of the number (bit 15)
*is* the sign — 1 means negative, 0 means positive/zero. So the entire module is just:
"look at bit 15; if it's 1, output all zeros; otherwise output the number as-is." No
subtraction, no comparator circuit needed — this is about as cheap as hardware gets.

There's no clock in this file (`assign`, not `always_ff`) because ReLU has no memory — it only
ever needs to look at the current input.

## 2. `01_relu1/relu1_top.sv` — applying ReLU to all 4704 values at once

This module wraps 4704 copies of `relu1_pe`, one for every value in the 6×28×28 Conv1 output,
all computing **simultaneously** (this is the hardware advantage over software — a CPU would do
this one value at a time in a loop; here, all 4704 exist as physical circuits at once).

**Why the input/output ports look like one giant number instead of an array:**
You'd expect a port like "an array of 4704 16-bit values." That's legal SystemVerilog, but
different simulators handle "array ports" inconsistently — during testing, we actually hit a
real case where a simulator silently failed to pass array data through a port correctly. To
guarantee this works on any tool including ModelSim, the ports are one big packed bus (16 ×
4704 = 75,264 bits), and the module immediately slices it back into a normal indexable array
internally. You don't need to do anything differently because of this — just connect the flat
bus in your testbench the same way `tb_relu1.sv` does.

The module works like this:
1. **Unpack** the incoming bus into 4704 individual 16-bit values.
2. **Compute** — instantiate 4704 `relu1_pe` copies (this is the actual hardware).
3. **Register** the result on the next clock edge after `start` is pulsed, and raise `done`.
4. **Pack** the result back into one big output bus.

## 3. `01_relu1/tb_relu1.sv` — the Point 5 testbench

This is what you actually run in ModelSim. It:
1. Resets the design.
2. Opens `conv1_rtl_output.txt` (your Point 4 Conv1 RTL output — **rename this to match your
   actual file**, or point it at `golden_outputs/conv1.txt` if you haven't exported your RTL
   output as a file yet) and `golden_outputs/relu1.txt` (provided by the Python team).
3. Reads all 4704 values from each.
4. Packs the input values onto the DUT's bus, pulses `start`, waits for `done`.
5. Unpacks the DUT's output bus and compares every value against the golden file.
6. Prints a report in the same style as your Point 4 log:
   ```
   POINT 5: RELU1 (Conv1 RTL output -> ReLU)
   Exact matches        : 4704 / 4704
   PASS: RELU1 MATCHES golden_outputs/relu1.txt (bit-exact)
   ```

**ReLU should always come back bit-exact (100%)** — there's no arithmetic involved, only a sign
check. If you see anything less than 4704/4704, the bug is almost certainly in how
`conv1_rtl_output.txt` was generated/saved from your Point 4 run, not in this ReLU logic.

### How to run it in ModelSim
```
vlog relu1_pe.sv relu1_top.sv tb_relu1.sv
vsim work.tb_relu1
run -all
```
Read the PASS/FAIL line in the Transcript window.

---

## 4. `02_maxpool1/maxpool1_pe.sv` — the MaxPool building block

Takes one 2×2 window (4 numbers, labeled `a b / c d`) and outputs the largest of the four.
Built as two small comparisons (`max(a,b)` and `max(c,d)`) followed by one more comparison —
easier to read than one long if/else chain and maps naturally to real comparator hardware.

## 5. `02_maxpool1/maxpool1_top.sv` — applying MaxPool to the full tensor

Same packed-bus port strategy as `relu1_top.sv`, for the same tool-compatibility reason.

**This file is where almost all MaxPool bugs happen — not in the max-of-4 math (that's trivial),
but in picking the *correct* 4 input values for each output pixel.** The comments in this file
spell out the index math explicitly:

- The data is stored "row-major": `flat_index = channel*28*28 + row*28 + col`.
- For output pixel `(channel, row, col)` in the 14×14 result, the 2×2 input window sits at
  `(2*row, 2*col)`, `(2*row, 2*col+1)`, `(2*row+1, 2*col)`, `(2*row+1, 2*col+1)` in the 28×28
  input — i.e., each output pixel "owns" a non-overlapping 2×2 block of input pixels.

This indexing was independently verified against a from-scratch Python reference
implementation (not just re-checked against itself) — see the verification note at the bottom
of this file.

## 6. `02_maxpool1/tb_maxpool1.sv` — the Point 6 testbench

Same structure as `tb_relu1.sv`: loads `relu1_rtl_output.txt` (your ReLU1 RTL output from
Point 5 — rename to match your actual file, or use `golden_outputs/relu1.txt` as a stand-in)
and `golden_outputs/pool1.txt`, runs the pooling, compares all 1176 outputs, and prints:
```
POINT 6: MAXPOOL1 (ReLU1 output -> 2x2 MaxPool, stride 2)
Exact matches        : 1176 / 1176
PASS: MAXPOOL1 MATCHES golden_outputs/pool1.txt (bit-exact)
```
MaxPool should also come back bit-exact — it only ever picks one of its four inputs, it never
does arithmetic that could introduce rounding error.

### How to run it in ModelSim
```
vlog maxpool1_pe.sv maxpool1_top.sv tb_maxpool1.sv
vsim work.tb_maxpool1
run -all
```

---

## Before you run these for real: two things to edit

1. **File paths.** Both testbenches currently expect:
   - `conv1_rtl_output.txt` / `relu1_rtl_output.txt` in the simulation's working directory
   - `golden_outputs/relu1.txt` and `golden_outputs/pool1.txt` in a `golden_outputs/`
     subfolder relative to where you run the simulation

   Edit the two `$fopen(...)` lines near the top of each testbench's `initial` block if your
   actual paths/filenames differ.

2. **The Conv1 RTL output file.** These testbenches assume you can export your Point 4 Conv1
   RTL output to a plain text file (one integer per line, 4704 lines, same order as
   `golden_outputs/conv1.txt`). If your Point 4 testbench doesn't already write this file, add
   a small `$fwrite` loop to it that dumps the Conv1 output array to a `.txt` file after
   comparison — this is a very small addition and is the only piece connecting Point 4 to
   Point 5. Until you've done that, you can point `tb_relu1.sv` at
   `golden_outputs/conv1.txt` instead, to verify ReLU1 works correctly in isolation.

## How this was verified before being handed to you

Both blocks were compiled and simulated end-to-end with Icarus Verilog (a real SystemVerilog
simulator) against synthetic test data:
- **ReLU1**: 4704 random signed values compared against a Python-computed `max(0, x)`
  reference → 4704/4704 bit-exact.
- **MaxPool1**: a full 6×28×28 random tensor compared against an independently-written Python
  2×2/stride-2 max-pooling reference → 1176/1176 bit-exact.

In both cases, a value was then deliberately corrupted in the golden file to confirm the
testbench correctly reports `FAIL` and the wrong match count (not just always printing PASS),
then restored to confirm PASS again. This gives good confidence that both the design logic
and the testbenches themselves are correct — not just that they compile.

**What was not tested:** integration with your team's actual Point 4 Conv1 RTL output file
format/interface, since that file wasn't available. The interface for `relu1_top.sv` /
`maxpool1_top.sv` was intentionally kept simple and self-contained; if your Conv1
mapper/controller uses a different array/memory interface style, you may need to adjust how
the testbench packs data onto the flat bus (the packing loop is clearly marked in each
testbench) rather than changing the design modules themselves.
