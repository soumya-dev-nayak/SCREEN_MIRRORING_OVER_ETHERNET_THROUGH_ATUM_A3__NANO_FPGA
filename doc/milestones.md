# Milestones: PC <-> FPGA over Ethernet (A3 Nano, DP83867CR)

Rule: one layer per milestone. Do not start a milestone until the previous one passes.

| # | Layer | Pass criterion | Status |
|---|---|---|---|
| M0 | Project skeleton: 50 MHz -> PLL (125 MHz), reset, SignalTap/In-System Probes | Probes visible, 125 MHz clock confirmed | not started |
| M1 | MDIO controller, read-only | PHY ID read matches DP83867 datasheet value (verify) | not started |
| M2 | PHY status: link, speed, duplex. Strap defaults, read back 0x0032 and 0x0086 at reset, no writes | Link up and 1000 Mbps reported | not started |
| M3 | Raw RGMII RX capture, DDR input on NET_RX_CLK (PLLREFCLK2 pin). Add RX clock constraints here | SignalTap shows preamble and SFD on test traffic | not started |
| M4 | MAC RX: preamble/SFD strip, CRC32 check | Good-frame counter increases, bad-frame counter stays 0 | not started |
| M5 | IPv4/UDP parser, fixed MAC/IP/port filter | Payload bytes match what the PC sent | not started |
| M6 | Tile protocol into frame buffer, then HDMI | Image on monitor | not started |
| M7 | RGMII TX, ARP reply, UDP status packet to PC | Python receives FPGA reply | not started |
| M8 | Dirty-tile updates, RGB565 | Smooth live mirroring | not started |

## Test inputs, not settings

- RGMII delay (0x0086 codes) is a test variable. Start at the strap default and sweep only after M4 passes.
- Research-file delay instructions (0x0032 = 0x03) are unverified and not used.

## Log

- Dec 3 2026: pin map verified in Pin Planner. PIN_AT9 = PLLREFCLK2 (clock-capable). Research file 0x0032 claim rejected pending datasheet check.
