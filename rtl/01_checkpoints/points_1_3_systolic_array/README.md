# Systolic Array — Point 1 + Point 2 + Point 3

## What's in this package

| File | Point | Status |
|---|---|---|
| `pe_os.sv` | 1 | Sondos's verified single PE (unchanged, copied as-is) |
| `tb_pe_os.sv` | 1 | Sondos's single-PE testbench (unchanged, PASSED) |
| `systolic_4x4.sv` | 2 | **New.** 4x4 array of 16 `pe_os` instances, Output-Stationary, activations flow right / weights flow down |
| `systolic_ctrl_4x4.sv` | 3 | **New.** Skewing controller: feeds row *i* starting at cycle *i*, column *j* starting at cycle *j*, clears accumulators, signals `done` when the tile is ready |
| `tb_systolic_4x4.sv` | 3 | **New.** Drives X = W = 1..16 (4x4) through the controller + array and checks all 16 outputs against the golden `Y = X*W` |
| `run.do` | — | Questa/ModelSim script that compiles and runs both testbenches |

No `systolic_4x4.sv` or controller existed yet from Sondos's side, so this package builds both
directly on top of the already-verified `pe_os.sv` — matching its exact port names
(`a_in`, `b_in`, `a_valid_in`, `b_valid_in`, `acc_clear`, `acc_load`, `acc_init`, `a_out`,
`b_out`, `a_valid_out`, `b_valid_out`, `acc_out`) so nothing needed to be reverse-engineered
or guessed. If Sondos's real `systolic_4x4.sv` shows up later with different port names, only
`systolic_4x4.sv` in this package needs to be swapped/renamed to match — the PE, the
controller's math, and the testbench golden values don't change.

## How the skew works (Point 3)

`systolic_ctrl_4x4` feeds the array at its **boundary** ports only (row 0 activation entry,
column 0 weight entry) — it never touches internal PEs. The array's own `a_out`/`b_out`
forwarding registers inside `pe_os` do the rest of the skewing automatically:

- Row `i`'s activation stream `X[i][0..3]` is presented on `a_in[i]` starting at cycle `i`
  (row 0 starts immediately, row 1 waits 1 cycle, row 2 waits 2, row 3 waits 3).
- Column `j`'s weight stream `W[0..3][j]` is presented on `b_in[j]` starting at cycle `j`.
- Because `pe_os` forwards `a_in`→`a_out` and `b_in`→`b_out` one clock per PE, a value takes
  `j` extra cycles to reach column `j` and `i` extra cycles to reach row `i`. Combined with the
  controller's own per-row/per-column head start, `PE[i][j]` ends up seeing `X[i][k]` and
  `W[k][j]` on the **same** cycle for every `k = 0..3` — which is exactly what a correct MAC
  needs.

In the waveform you should be able to see `PE00`'s accumulator start changing several cycles
before `PE33`'s does — that's the skew, visible directly, not just inferred from the final
answer.

## How to run (Questa/ModelSim)

```
vlib work
vlog pe_os.sv
vlog tb_pe_os.sv
vlog systolic_4x4.sv
vlog systolic_ctrl_4x4.sv
vlog tb_systolic_4x4.sv

vsim work.tb_pe_os
run -all

vsim work.tb_systolic_4x4
run -all
```

Or just: `vsim -c -do run.do` (or paste `run.do` from the Transcript window).

## Expected output

**Point 1 (`tb_pe_os`):**
```
PASS: acc_out = -81920
```

**Point 3 (`tb_systolic_4x4`):**
```
========================================
 POINT 3: 4x4 SYSTOLIC ARRAY TEST
========================================
Input Matrix X:
1 2 3 4
5 6 7 8
9 10 11 12
13 14 15 16
Input Matrix W:
1 2 3 4
5 6 7 8
9 10 11 12
13 14 15 16
Actual Output:
90 100 110 120
202 228 254 280
314 356 398 440
426 484 542 600
========================================
 PASS: 4x4 MATRIX MULTIPLICATION
 ALL 16 OUTPUTS MATCH
========================================
```

## What this proves — and what it deliberately does NOT touch

- Proves: 16 PEs wired together (Point 2) correctly perform a 4x4 x 4x4 matrix multiply with
  proper skewing and K-accumulation (Point 3), using the *already-verified* PE unmodified.
- Does **not** touch Conv1, im2col, tiling of the 6 output channels, or LeNet at all — that's
  Point 4, and it should only start after this package's `tb_systolic_4x4` shows `PASS`.
- Bias path (`acc_load`/`acc_init`) is wired through `systolic_4x4` but tied to 0 / unused in
  this specific test, since the Point 3 golden test (from the workflow doc) has no bias term.
  It's ready for Point 4's Conv1 bias without changing `systolic_4x4.sv`.

## If ports don't match Sondos's real files

This package's `systolic_4x4.sv` was written fresh (no real copy of Sondos's array file was
provided), matched only to the confirmed `pe_os.sv` interface. If Sondos's actual
`systolic_4x4.sv` uses different port names or a different generate structure, drop this one
in favor of hers and re-point `tb_systolic_4x4.sv`'s instantiation — the controller
(`systolic_ctrl_4x4.sv`) and the golden values don't need to change as long as the array still
exposes per-row `a_in`/`a_valid_in` and per-column `b_in`/`b_valid_in` boundary ports plus a
2D `acc_out`/`out_tile`.
