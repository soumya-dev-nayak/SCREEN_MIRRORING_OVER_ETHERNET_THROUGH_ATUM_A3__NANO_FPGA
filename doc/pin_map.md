# Pin map: Atum A3 Nano <-> TI DP83867CR (RGMII)

All signals are 1.8-V LVCMOS, bank 6E, unless noted.

## Verification status

| Column | Meaning |
|---|---|
| Pin Planner | Confirmed in Quartus Pin Planner (eth_top project) |
| Research file | From Atum_A3_Nano_Ethernet_DP83867_Research.md, Table 3-13 |

| Net | FPGA pin | Dir (FPGA) | Bank | Special function (Pin Planner) | Pin Planner | Research file |
|---|---|---|---|---|---|---|
| NET_RX_CLK | PIN_AT9 | in | 6E | PLLREFCLK2, TXCLK10, RXCLK2 | yes | yes |
| NET_RX_CTRL | PIN_AU4 | in | 6E | PLLREFCLK1, TXCLK9, RXCLK1 | yes | yes |
| NET_RX_DATA[0] | PIN_BF12 | in | 6E | TXCLK16 | yes | yes |
| NET_RX_DATA[1] | PIN_BF9 | in | 6E | TXCLK15 | yes | yes |
| NET_RX_DATA[2] | PIN_BB12 | in | 6E | TXCLK14 | yes | yes |
| NET_RX_DATA[3] | PIN_BH3 | in | 6E | TXCLK13 | yes | yes |
| NET_TX_CLK | PIN_AY6 | out | 6E | SOURCE_SYNC_CLK2, TXCLK12, RXCLK4 | yes | yes |
| NET_TX_CTRL | PIN_AU6 | out | 6E | SOURCE_SYNC_CLK1, TXCLK11, RXCLK3 | yes | yes |
| NET_TX_DATA[0] | PIN_BH10 | out | 6E | TXCLK20 | yes | yes |
| NET_TX_DATA[1] | PIN_BK10 | out | 6E | TXCLK19 | yes | yes |
| NET_TX_DATA[2] | PIN_BM2 | out | 6E | TXCLK18 | yes | yes |
| NET_TX_DATA[3] | PIN_BM3 | out | 6E | TXCLK17 | yes | yes |
| NET_MDC | PIN_BB9 | out | 6E | TXCLK8 | yes | yes |
| NET_MDIO | PIN_BH7 | bidir | 6E | TXCLK7 | yes | yes |
| NET_RESET_n | PIN_AW12 | out | 6E | TXCLK6 | yes | yes |

## Notes

- NET_RX_CLK on PIN_AT9 carries the PLLREFCLK2 function, so it is a clock-capable input. The clock-routing explanation from the old design is ruled out.
- Pin Planner's "Special Function" column lists capabilities, not the design's use. Capturing RX via direct DDIO input is still the plan.
- The research file's pin table matches Pin Planner for all 15 nets.

## Still to verify

- The research file says the table was cross-checked against golden_top.qsf. We have not checked that file directly yet.
- PHY strap resistor values and the TX/RX clock routing on the board. These need the schematic.

## PHY register facts (DP83867CR)

Do not write any register until these rows are copied from the datasheet register table.

| Register | Name | Bits to confirm | Expected role | Source |
|---|---|---|---|---|
| 0x0032 | RGMIICTL | RX delay enable, TX delay enable | Enables internal clock delay | TO CONFIRM from datasheet |
| 0x0086 | RGMIIDCTL | [3:0] RX delay, [7:4] TX delay | Delay code, 0x7 = 2.0 ns | TO CONFIRM from datasheet |

The research file's claim that 0x0032 uses bits [1:0] = 11 is unverified and must not be used.

## Strap defaults

Confirmed from the datasheet strap table (user verified). With the straps floating, use the strap defaults and read back 0x0032 and 0x0086 at reset before any write.
