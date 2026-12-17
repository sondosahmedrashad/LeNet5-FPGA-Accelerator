## =============================================================================
## zedboard_pins.xdc -- pin assignment for the Digilent ZedBoard (xc7z020clg484-1)
## Taken from the ZedBoard master XDC (Rev. D). Banks 34/35 are powered by VADJ;
## the IOSTANDARD below assumes the VADJ jumper (J18) is set to 1.8 V -- change
## LVCMOS18 to LVCMOS25/LVCMOS33 if the board is jumpered differently.
## =============================================================================

## Clock, bank 13 (3.3 V)
set_property -dict {PACKAGE_PIN Y9  IOSTANDARD LVCMOS33} [get_ports GCLK]

## Push buttons, bank 34 (VADJ)
set_property -dict {PACKAGE_PIN P16 IOSTANDARD LVCMOS18} [get_ports BTNC]
set_property -dict {PACKAGE_PIN R16 IOSTANDARD LVCMOS18} [get_ports BTND]

## Slide switches SW0..SW3, bank 35 (VADJ)
set_property -dict {PACKAGE_PIN F22 IOSTANDARD LVCMOS18} [get_ports {SW[0]}]
set_property -dict {PACKAGE_PIN G22 IOSTANDARD LVCMOS18} [get_ports {SW[1]}]
set_property -dict {PACKAGE_PIN H22 IOSTANDARD LVCMOS18} [get_ports {SW[2]}]
set_property -dict {PACKAGE_PIN F21 IOSTANDARD LVCMOS18} [get_ports {SW[3]}]

## User LEDs LD0..LD7, bank 33 (3.3 V)
set_property -dict {PACKAGE_PIN T22 IOSTANDARD LVCMOS33} [get_ports {LD[0]}]
set_property -dict {PACKAGE_PIN T21 IOSTANDARD LVCMOS33} [get_ports {LD[1]}]
set_property -dict {PACKAGE_PIN U22 IOSTANDARD LVCMOS33} [get_ports {LD[2]}]
set_property -dict {PACKAGE_PIN U21 IOSTANDARD LVCMOS33} [get_ports {LD[3]}]
set_property -dict {PACKAGE_PIN V22 IOSTANDARD LVCMOS33} [get_ports {LD[4]}]
set_property -dict {PACKAGE_PIN W22 IOSTANDARD LVCMOS33} [get_ports {LD[5]}]
set_property -dict {PACKAGE_PIN U19 IOSTANDARD LVCMOS33} [get_ports {LD[6]}]
set_property -dict {PACKAGE_PIN U14 IOSTANDARD LVCMOS33} [get_ports {LD[7]}]
