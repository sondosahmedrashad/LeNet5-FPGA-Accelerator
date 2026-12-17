## =============================================================================
## lenet5_timing.xdc -- timing constraints (board independent)
## =============================================================================
## 100 MHz board oscillator (ZedBoard GCLK). The whole design is synchronous
## to this single clock.
create_clock -period 10.000 -name GCLK [get_ports GCLK]

## Push buttons and slide switches are asynchronous, human-speed inputs that
## are synchronised (2 flip-flops) inside the design; LEDs are static outputs.
set_false_path -from [get_ports {BTNC BTND SW[*]}]
set_false_path -to   [get_ports {LD[*]}]
