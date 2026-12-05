# Pin assignments for eth_top (stage 1), Atum A3 Nano
# Ethernet rows: verified in Pin Planner and against golden_top.qsf (bank 6E, 1.8-V LVCMOS)
# Clock/KEY/LED/UART rows: taken from golden_top.qsf
# Use: Quartus Tcl console ->  source rtl/pins.tcl

# ---- Board clock / user I/O ----
set_instance_assignment -name IO_STANDARD "1.2-V"        -to CLOCK0_50
set_location_assignment PIN_K43 -to CLOCK0_50
set_instance_assignment -name IO_STANDARD "3.3-V LVCMOS" -to KEY[0]
set_instance_assignment -name IO_STANDARD "3.3-V LVCMOS" -to KEY[1]
set_location_assignment PIN_E2  -to KEY[0]
set_location_assignment PIN_K3  -to KEY[1]
set_instance_assignment -name IO_STANDARD "3.3-V LVCMOS" -to LED[0]
set_instance_assignment -name IO_STANDARD "3.3-V LVCMOS" -to LED[1]
set_instance_assignment -name IO_STANDARD "3.3-V LVCMOS" -to LED[2]
set_instance_assignment -name IO_STANDARD "3.3-V LVCMOS" -to LED[3]
set_location_assignment PIN_AG2 -to LED[0]
set_location_assignment PIN_AM6 -to LED[1]
set_location_assignment PIN_AF1 -to LED[2]
set_location_assignment PIN_AF2 -to LED[3]
set_instance_assignment -name IO_STANDARD "3.3-V LVCMOS" -to FPGA_UART_TX
set_location_assignment PIN_T6  -to FPGA_UART_TX

# ---- Ethernet PHY (DP83867, RGMII) ----
foreach s {NET_RX_CLK NET_RX_CTRL NET_RX_DATA[0] NET_RX_DATA[1] NET_RX_DATA[2] NET_RX_DATA[3] \
           NET_TX_CLK NET_TX_CTRL NET_TX_DATA[0] NET_TX_DATA[1] NET_TX_DATA[2] NET_TX_DATA[3] \
           NET_MDC NET_MDIO NET_RESET_n} {
    set_instance_assignment -name IO_STANDARD "1.8-V LVCMOS" -to $s
}
set_location_assignment PIN_AT9  -to NET_RX_CLK
set_location_assignment PIN_AU4  -to NET_RX_CTRL
set_location_assignment PIN_BF12 -to NET_RX_DATA[0]
set_location_assignment PIN_BF9  -to NET_RX_DATA[1]
set_location_assignment PIN_BB12 -to NET_RX_DATA[2]
set_location_assignment PIN_BH3  -to NET_RX_DATA[3]
set_location_assignment PIN_AY6  -to NET_TX_CLK
set_location_assignment PIN_AU6  -to NET_TX_CTRL
set_location_assignment PIN_BH10 -to NET_TX_DATA[0]
set_location_assignment PIN_BK10 -to NET_TX_DATA[1]
set_location_assignment PIN_BM2  -to NET_TX_DATA[2]
set_location_assignment PIN_BM3  -to NET_TX_DATA[3]
set_location_assignment PIN_BB9  -to NET_MDC
set_location_assignment PIN_BH7  -to NET_MDIO
set_location_assignment PIN_AW12 -to NET_RESET_n

# Optional, only if NET_MDIO reads all-ones even with the PHY up (no board pull-up):
# set_instance_assignment -name WEAK_PULL_UP_RESISTOR ON -to NET_MDIO

# RX clock constraints are added at M3, not here.
