# eth_top.sdc : vol2, stage 1 + HDMI

# ---- Board clock, 50 MHz ----
create_clock -name CLOCK0_50 -period 20.000 [get_ports CLOCK0_50]

# ---- RGMII receive clock from PHY, 125 MHz ----
create_clock -name NET_RX_CLK -period 8.000 [get_ports NET_RX_CLK]

# ---- Generated clocks from V_PLL (148.5 MHz pixel clock) ----
derive_pll_clocks
derive_clock_uncertainty

# ---- RGMII RX data window from DP83867 TskewR (1.0 min, 2.6 max, ns) ----
set_input_delay -clock NET_RX_CLK -max 2.6 [get_ports {NET_RX_DATA[*] NET_RX_CTRL}]
set_input_delay -clock NET_RX_CLK -min 1.0 [get_ports {NET_RX_DATA[*] NET_RX_CTRL}]
set_input_delay -clock NET_RX_CLK -clock_fall -max 2.6 -add_delay [get_ports {NET_RX_DATA[*] NET_RX_CTRL}]
set_input_delay -clock NET_RX_CLK -clock_fall -min 1.0 -add_delay [get_ports {NET_RX_DATA[*] NET_RX_CTRL}]

# ---- Asynchronous domains ----
# NET_RX_CLK writes the frame buffer, pixel clock reads it. The only crossings are
# the dual-clock RAM and the toggle-synchronised snapshot registers, so timing
# between these three domains is not meaningful.
set_clock_groups -asynchronous \
    -group [get_clocks {CLOCK0_50 u_V_PLL|iopll_0_refclk}] \
    -group [get_clocks {NET_RX_CLK}] \
    -group [get_clocks {u_V_PLL|iopll_0_outclk0}]

# ---- Slow / asynchronous board I/O ----
set_false_path -from [get_ports {KEY[*] SW[*]}]
set_false_path -to   [get_ports {LED[*] FPGA_UART_TX NET_MDC NET_RESET_n NET_TX_CLK NET_TX_CTRL NET_TX_DATA[*]}]
set_false_path -from [get_ports NET_MDIO]
set_false_path -to   [get_ports NET_MDIO]
set_false_path -to   [get_ports {HDMI_ISEL HDMI_PD_n HDMI_I2C_SCL HDMI_I2C_SDA}]
set_false_path -from [get_ports {HDMI_I2C_SCL HDMI_I2C_SDA}]