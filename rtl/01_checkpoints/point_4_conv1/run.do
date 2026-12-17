vlib work

vlog pe_os.sv
vlog systolic_4x4.sv
vlog conv1_mapper.sv
vlog conv1_tile_ctrl.sv
vlog conv1_top.sv
vlog tb_conv1_with_systolic.sv

echo "==== POINT 4: CONV1 (real image + real weights vs golden) ===="
vsim -c work.tb_conv1_with_systolic -do "run -all; quit -f"
