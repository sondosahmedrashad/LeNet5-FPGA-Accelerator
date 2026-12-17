# LeNet-5 RTL — Points 7 and 8

This package continues the existing Q8.8, 16-bit signed design. `conv2_top` maps Conv2 as
`100x150 * 150x16`, using exactly the same 4x4 output-stationary systolic array and skewing
controller used by Conv1. It produces `[16][10][10]`; `relu_tensor` and `maxpool_tensor`
produce the `[16][5][5]` Pool2 tensor.

Point 8 is split into small reusable stages:

- `flatten.sv`: channel-major / row-major `[16][5][5] -> [400]`.
- `fc_layer_top.sv`: systolic tiled dense layer, parameterized for `400->120`, `120->84`,
  and `84->10`. Each tile computes four neurons; only row 0 is stored because a dense layer
  has one input vector.
- `relu_vector.sv`: use after FC1 and FC2.

All compute stages retain the project convention: bias is shifted left by 8 into the Q16.16
accumulator and results are rounded half-away-from-zero back to Q8.8. The provided data files
map directly as follows:

| Stage | weight / bias | golden output |
|---|---|---|
| Conv2 | `feature_extractor_3_*` | `conv2.txt`, then `relu2.txt`, `pool2.txt` |
| FC1 | `classifier_0_*` | `fc1.txt`, then `relu_fc1.txt` |
| FC2 | `classifier_2_*` | `fc2.txt`, then `relu_fc2.txt`
| FC3 | `classifier_4_*` | `fc3.txt` |



The modules deliberately use unpacked tensor ports, matching Point 4. Their array ordering is
the same ordering used in the reference text files: output-channel (or neuron) first, then
row, then column.
