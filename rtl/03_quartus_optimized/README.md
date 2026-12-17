# Point 10a — Quartus optimization

Top-level entity: `lenet5_synth_top`. Project: `lenet5_synth.qpf` (revision `lenet5_top`, matching the supplied QSF), target Cyclone V 5CEBA2F17A7. The supplied source set includes optimized ROM-based convolution/dense modules, pooling, ReLU and flatten, older baseline modules, testbenches and the supplied FC HEX banks.

This folder is an **archived synthesis snapshot**, not a verified clean build. The original files reference absolute `D:/Vlsi/` paths and several memory initialization files were not provided. Specifically:

- `conv1_group_bank0.hex` through `conv1_group_bank3.hex`
- `conv2_group_bank0.hex` through `conv2_group_bank3.hex`
- `image_synth.hex` and `conv1_bias.hex`, `conv2_bias.hex`, `fc1_bias.hex`, `fc2_bias.hex`, `fc3_bias.hex`

Obtain the exact missing files and update memory paths before compiling. Do not regenerate them from a different model unless verified against this design. Some archived testbenches also expect intermediate golden vectors not present in the supplied package. The file originally named `tb_conv1_rom` has been given its `.sv` extension; contents are unchanged. The reported synthesis reduction is documented in [the research report](../../docs/Research.pdf) and [optimization progress report](../../docs/Quartus_Optimization_Progress.docx).
