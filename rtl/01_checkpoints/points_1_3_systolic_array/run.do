vlib work

# Point 1
vlog pe_os.sv
vlog tb_pe_os.sv

# Point 2 (array) + Point 3 (controller + TB)
vlog systolic_4x4.sv
vlog systolic_ctrl_4x4.sv
vlog tb_systolic_4x4.sv

echo "==== POINT 1: single PE ===="
vsim -c work.tb_pe_os -do "run -all; quit -f"

echo "==== POINT 3: 4x4 matrix multiply (uses Point 2 array) ===="
vsim -c work.tb_systolic_4x4 -do "run -all; quit -f"
