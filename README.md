# Real-Time PC Screen Mirror over Ethernet: Project Report

Author: Soumya | Board: Atum A3 Nano (Agilex 3 A3CZ135BB18AE7S) | Tool: Quartus Prime Pro 26.1.1 | Date: 5 Dec 2026

## 1. Summary

The PC screen is captured by a Python script, scaled to 480x270, sent over Gigabit Ethernet as UDP packets, received by a hand-written RGMII/MAC/UDP receiver in the FPGA, stored in an on-chip frame buffer, and shown on a 1080p HDMI monitor. The picture can be inverted live with SW\[0\]. The whole chain works on hardware, in real time, with no Intel Ethernet IP and no admin rights on the PC.

The main limitation now is image quality: the stored image is only 480x270, shown 4x enlarged.

## 2. System architecture

**PC side:** screen capture (mss) -> resize to 480x270 -> one UDP packet per image row -> link-local broadcast 169.254.255.255, port 5000.

**FPGA side, NET\_RX\_CLK domain (125 MHz):** DP83867 PHY -> RGMII DDR capture (rx\_gpio IP) -> rgmii\_rx\_capture -> mac\_rx (preamble/SFD strip, CRC32 check, counters) -> udp\_rx (IPv4/UDP parser, port filter, row/pixel writer) -> frame\_buffer write port.

**Video side, pixel clock (148.5 MHz from V\_PLL):** video\_timing (1080p60) -> img\_reader (4x upscale addressing) -> frame\_buffer read port -> pixel\_proc (invert) -> TFP410 HDMI transmitter -> monitor. The TFP410 is configured over I2C by TFP410\_I2C.

**Status path (50 MHz):** phy\_probe reads PHY registers over MDIO; phy\_report prints four lines per second over UART (115200 8N1) on COM6.

**Clock domains:** CLOCK0\_50, NET\_RX\_CLK (from the PHY) and pclk (from the PLL). The only crossings are the dual-clock frame buffer RAM and toggle-synchronised counter snapshots.

## 3. Protocol

Each UDP payload is 1452 bytes of UDP data (1444 bytes of application data after the 8-byte UDP header):

| Offset | Size | Field |
| --- | --- | --- |
| 0 | 2 bytes | frame id (big-endian) |
| 2 | 2 bytes | row, 0 to 269 (big-endian) |
| 4 | 1440 bytes | 480 pixels, RGB, 3 bytes each |

One frame is 270 packets. The frame buffer address is row x 480 + column. Packets are sent to the link-local broadcast address so the PC needs no ARP reply from the board. udp\_rx accepts a packet only if EtherType is 0x0800, IHL is 5, protocol is 17, destination port is 5000, UDP length is 1452 and row is below 270. Pixels are written speculatively as they arrive. The CRC result only feeds the counters.

## 4. Milestones achieved

| Milestone | Result |
| --- | --- |
| M0 skeleton, LEDs, UART | PASS |
| M1 MDIO master, PHY scan | PASS (PHY 00, ID 2000A231) |
| M2 read-only PHY state | PASS (link up, 1000 Mbps, aligned RGMII mode) |
| M3b raw RGMII capture | PASS (preamble 55555555555555D5 seen, no errors) |
| M4 MAC receive | PASS in simulation and on hardware: MAC G tracks RX F, B = 0, E = 0 |
| M5 UDP parser | PASS in simulation (tb\_udp, 9 cases) and on hardware: UDP R tracks MAC G, X stays flat |
| HDMI merge | PASS: V\_PLL 148.5 MHz, frame buffer, 4x upscale, invert on SW\[0\] |
| Live mirror | PASS: desktop shown on the monitor in real time |

M3a (RX delay tuning) was skipped because RX works in aligned mode with no CRC errors under load.

## 5. Measured results

- Stream rate: about 4,000 to 5,900 packets per second, about 4 to 8 MB/s on the wire.
- Frame rate: the frame id advanced by roughly 8 to 24 per second depending on screen content, limited by the Python capture and resize, not by the FPGA or the link.
- Under load, MAC bad frames and PHY error counts stayed at zero.
- Frame buffer: 480 x 270 x 24 bit = 3.1 Mbit of the device's 6.89 Mbit of M20K memory.

## 6. Problems found and fixed

| Problem | Cause | Fix |
| --- | --- | --- |
| Every frame counted as bad | Wrong CRC residue constant | RESIDUE = 32'hDEBB20E3 for the way the CRC register is used |
| Only the first packet parsed | Byte index not reset between frames in udp\_rx | Current-byte index forced to 0 on start of frame |
| Row checked one byte early | Row used on the same cycle it was captured | Row check moved to the byte where it is captured |
| udp\_rx would not compile | Undeclared pg register and invalid syntax in a draft | Declared pg, fixed the assignments |
| Reset in wrong clock domain | 50 MHz reset used in the RX clock domain | udp\_rx uses mac\_rst |
| Stream never left the PC | Unicast to a board that cannot answer ARP | Send to 169.254.255.255 with SO\_BROADCAST |
| F and G disagree on some UART lines | Counters updated while a report was being printed | Freeze the snapshot registers while the report is busy |
| Old .mif path in frame\_buffer | Path from the previous project | Attribute removed, frame buffer starts empty |

An earlier claim that the PC-side stream was confirmed was wrong. The adapter's SentBytes counter showed the packets were not leaving until the broadcast change.

## 7. Known limitations

1. **Image quality:** 480x270 shown at 4x is blurry and blocky.
2. **Tearing:** the frame buffer is single-buffered, so a moving tear line can appear.
3. **Frame rate:** about 8 to 24 fps, limited by Python screen capture.
4. **Receive only:** the board cannot transmit. There is no ARP, ping or status back to the PC.
5. **Timing:** setup and hold warnings from earlier compiles are not yet cleaned up, and the HDMI output pins have no output timing constraints.
6. **RAM warning:** the dual-clock RAM read-during-write warning is understood and harmless in this design.
7. **Counters:** 16-bit counters wrap, so compare differences, not absolute values.
8. **LED\[3\]:** it now shows HDMI ready. It no longer shows the MDIO turnaround error.
9. **Boot:** the flash configuration settings from the golden project have not been copied, so the design is loaded over JTAG.


## 8. Files in the project

- rtl: eth\_top, rgmii\_rx\_capture, mac\_rx, udp\_rx, frame\_buffer, video\_timing, img\_reader, pixel\_proc, sync\_delay, TFP410\_I2C and its I2C modules, RESET\_DELY, CLOCKMEM, mdio\_master, phy\_probe, phy\_report, uart\_tx
- ip: reset\_release, rx\_gpio, V\_PLL
- sim: tb\_mac, tb\_udp, tb\_rx, tb\_eth\_top, tb\_nophy, phy\_model, rx\_gpio\_model
- scripts: screen\_stream.py
- eth\_top.sdc, eth\_top.qsf
