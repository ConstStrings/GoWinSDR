# GoWinSDRv2

> An open software-defined radio (SDR) platform built around a Gowin FPGA and an ADI AD936x RF transceiver.

GoWinSDRv2 is the second generation of GoWinSDR. It combines RF-transceiver control, FPGA baseband processing, Gigabit-Ethernet data transport, DDR3 buffering, and a Python desktop application into one end-to-end experimental SDR platform.

![GoWinSDRv2 hardware](./Image/struct_side.jpg)

![GoWinSDRv2 internal assembly and cooling fan](./Image/assembly_open.jpg)

**Language:** [中文说明](./README.MD)

**OSHWHub:** [GoWinSDRv2 project page](https://oshwhub.com/eda_grnajpsfg/project_xhrftmbq)

[Architecture](#architecture) · [Hardware and toolchain](#hardware-and-toolchain) · [Interfaces and indicators](#interfaces-and-indicators) · [Quick start](#quick-start) · [Implementation notes](#implementation-notes) · [Validation](#validation) · [Measurements and examples](#measurements-and-examples) · [Limitations](#current-limitations-and-future-work)

## Project overview

The FPGA handles Gigabit Ethernet, DDR3 buffering, and real-time baseband processing. STM32 initializes and configures the RF transceiver, while the PC provides parameter controls and application data. Hardware manufacturing files, FPGA and STM32 projects, GUI source, and enclosure models are included.

In short-range, one-board over-the-air loopback with RRC, Costas, and Gardner enabled, a 40 MiB file transfer through the GUI takes approximately 24 s, delivering about 14 Mbit/s of useful throughput. The platform also supports live audio and camera-video loopback. See [measurements and examples](#measurements-and-examples) for test conditions and results.

The system has three cooperating paths:

1. **Control path:** The PC sends commands to STM32 over serial; STM32 configures and initializes AD936x through SPI/GPIO. Users can manage TX/RX LO, sample rate, bandwidth, gain, attenuation, FIR/DDS, temperature, fan, and other board status without competing with payload traffic.
2. **Transmit path:** The PC packages text, files, audio, or video into UDP traffic and sends it over Gigabit Ethernet. The FPGA parses and buffers the data, produces differential-QPSK I/Q baseband samples for the AD936x DAC, and AD936x performs conversion, upconversion, and RF transmission.
3. **Receive path:** AD936x supplies I/Q samples to the FPGA for matched filtering, Costas carrier recovery, Gardner timing recovery, DQPSK differential detection, deframing, and clock-domain buffering. Complete packets return to the PC over UDP. Filtering and carrier recovery retain bypass parameters; both were enabled for complete-chain tests.

Continuous file and video traffic can briefly arrive over Ethernet faster than the radio baseband consumes it. A DDR3 ring queue buffers each complete frame before releasing it to the modulator, preventing reads of partially written frames. The FPGA reports admission credit bounded by ingress FIFO space, DDR capacity, and descriptor availability. The host reserves credit before sending and separately maintains its reliable-transfer window. This coordinates bursty network input with continuous baseband transmission.

The GUI provides serial logs, AD936x parameters, Ethernet configuration, buffer-credit status, file transfer, text/recording, live audio/video, network-video monitoring, a 433 MHz IoT status demo, and temperature/fan control. File transfer uses CRC, acknowledgements, and retransmission; real-time media prioritizes latency. These applications exercise the same radio link with different reliability, throughput, and latency requirements.

The project supports study and modification of AD936x CMOS I/Q interfaces, DQPSK modulation and synchronization, custom framing, reliable-transfer protocols, and wireless telemetry. Channel coding, higher-order QAM, and peripherals are possible extensions. Performance depends on the board, clocks, RF calibration, channel, and FPGA configuration.

## Highlights

- **Hardware/software co-design:** GW5AT-LV60 FPGA for high-speed baseband and networking; STM32F411 for AD936x initialization, runtime configuration, and board control; Python/PyQt6 for host interaction.
- **Radio data path:** DQPSK encoding and TX RRC shaping feed the DAC; matched filtering, Costas recovery, Gardner recovery, differential detection, and deframing recover received payloads. The complete chain has passed RTL regressions and on-board file tests.
- **Gigabit Ethernet:** RGMII Ethernet path with UDP payload handling and ARP reply support.
- **DDR3 queue and credit control:** Ethernet-to-RF traffic is buffered in a DDR3 ring queue and released to TX only after a complete frame is written and its descriptor committed. The FPGA reports available packet credit so the GUI can throttle continuous traffic and reduce buffer overflow.
- **Integrated GUI:** serial and AD936x configuration, UDP setup, file transfer, real-time audio/video, network-video monitor, an IoT demo, temperature monitoring, and fan control.
- **Reproducible project files:** FPGA and STM32 projects, PCB Gerbers, Matlab filter scripts, GUI source/binary, and enclosure models are included.

## Architecture

```mermaid
flowchart LR
    PC["PC GUI<br/>PyQt6"]
    MCU["STM32F411<br/>AD936x control"]
    ETH["Gigabit Ethernet<br/>UDP / ARP"]
    FPGA["GW5AT-LV60 FPGA<br/>networking, DDR3 queue, baseband"]
    DDR[DDR3 packet buffer]
    RF[AD936x RF transceiver]
    AIR((RF link))

    PC <-- Serial --> MCU
    MCU <-- SPI / GPIO --> RF
    PC <-- UDP --> ETH <--> FPGA
    FPGA <--> DDR
    FPGA <-- CMOS I/Q --> RF
    RF <--> AIR
```

The control plane and payload plane are separate: serial manages RF and board parameters, while user payloads use Ethernet and the FPGA radio path. This separation makes RF timing, network transport, and GUI debugging independently testable.

## What changed in v2

| Area | v2 change |
| --- | --- |
| Hardware | Improved RF/Ethernet layout, connector placement and status indication; provision for an on-board programmer, 40-pin expansion, temperature-compensated clocking, and enclosure files. |
| Networking | ARP reply support, a DDR3 ring queue with frame descriptors, and packet-credit feedback to the host. |
| Baseband | DQPSK modulation/demodulation, TX/RX RRC, Gardner timing recovery, and Costas carrier recovery with fixed-point pipelines and configurable bypasses. |
| Desktop application | A unified GUI for text, recording, files, real-time audio/video, video monitor, IoT, and temperature/fan functions. |
| Mechanical design and project organization | Added `Struct/` enclosure models; the FPGA project is named `GoWinSDRv2`, with programming artifacts and debug configurations retained in the repository. |

## Repository layout

```text
GoWinSDRv2/
├── FPGA/GoWinSDRv2/       # Gowin FPGA project, constraints, IP and implementation output
│   ├── src/               # Ethernet, DDR3, AD936x CMOS and baseband Verilog
│   ├── bitstream/         # Default complete-chain bitstream and manifest
│   └── tests/             # RTL regressions, DDR checks and validation results
├── Firmware/GoWinSDR_STM32/ # STM32F411 firmware and Keil project
├── Hardware/
│   ├── Gerber/            # SDR Base v2.0 and debugger manufacturing files
│   └── *.epro             # JLC EDA PCB project
├── Software/
│   ├── exe/               # Windows GUI binary; features depend on its build
│   └── python_SDR/        # PyQt6 GUI source and utilities
├── Matlab/                # RRC coefficient generation scripts
├── Struct/                # SolidWorks/STL enclosure models
├── Image/                 # Documentation and test images
├── docs/                  # Hardware validation and simulation reports
├── README.MD              # Chinese documentation
└── README_EN.MD           # This document
```

## Hardware and toolchain

The PCB project contains three boards:

| Board | Purpose |
| --- | --- |
| `SDR_Base` | The baseboard that implements SDR functionality. |
| `Debugger` | A JTAG debugger that can be soldered onto the baseboard for FPGA programming and debugging through a single USB cable. |
| `Extend_DACBase` | An analog expansion board. **Unverified; do not use.** |

| Item | Project reference |
| --- | --- |
| FPGA | Gowin GW5AT-60B; exact part in `FPGA/GoWinSDRv2/GoWinSDRv2.gprj`: `GW5AT-LV60PG484AC1/I0`. |
| RF front end | ADI AD936x family. The FPGA uses a CMOS I/Q interface; STM32 uses SPI/GPIO for initialization and configuration. |
| MCU | STM32F411; Keil project: `Firmware/GoWinSDR_STM32/MDK-ARM/GoWinSDR.uvprojx`. |
| Validated core board | Tang Mega 60K with GW5AT-LV60, RTL8211F-CG PHY, and x16 DDR3. |
| Networking/buffer | RGMII Gigabit Ethernet; 128-bit DDR3 user interface, 200 MHz controller, 1:4 ratio. |
| FPGA IDE | Gowin EDA; open `FPGA/GoWinSDRv2/GoWinSDRv2.gprj`. |
| MCU IDE | Keil MDK-ARM; open `Firmware/GoWinSDR_STM32/MDK-ARM/GoWinSDR.uvprojx`. |
| GUI dependencies | Python 3, PyQt6, NumPy, PySerial, SoundDevice, and OpenCV. |

## Interfaces and indicators

![Interface-side layout](./Image/interfaces_side.png)

Facing the interface panel, the four indicator windows between RJ45 and Type-C are POWER, STATUS, RX, and TX, with ventilation openings above. This is a functional side view, not a manufacturing drawing; the editable [SVG](./Image/interfaces_side.svg) is included.

| Interface | Function |
| --- | --- |
| RJ45 | Gigabit Ethernet payload path: UDP application traffic, ARP, and CRED reports. |
| Type-C | One USB connection provides FPGA JTAG programming/debugging and STM32 UART configuration. Use Gowin Programmer for JTAG and 115200 bit/s, 8N1 for serial. High-rate payload traffic uses RJ45. |
| Vents | Enclosure ventilation; keep the openings clear. |

| Panel indicator | RTL / FPGA pin | Meaning |
| --- | --- | --- |
| POWER | `led[1]` / AA14 | On after FPGA logic reset is released; not a measurement of power-rail health. |
| STATUS | `led[2]` / V14 | Regular heartbeat, approximately a 0.55 s period at 30.72 MHz. A long/short pattern indicates ingress cannot currently admit packets, for example during DDR initialization or insufficient headroom. It is not a synchronization-lock indicator. |
| RX | `led[3]` / U15 | Radio deframer payload activity with a short visible hold; not an application CRC or file-hash result. |
| TX | `led[4]` / W14 | Queued frame bytes delivered to the modulator, with visible hold and low PWM brightness; not a measurement of RF power. |

RTL also provides ACT on `led[0]` / AA18 for Ethernet activity; it is not one of these four panel windows. ARP and CRED traffic can activate it without radio payload traffic.

## Quick start

### 1. Bring up the hardware

1. Manufacture the SDR baseboard from `Hardware/Gerber/SDRBasev20_2026-07-24.zip`; debugger files are in the same directory.
2. **Populate and verify baseboard power first.** Check for shorts and correct rail voltages before installing RF and control components. The FPGA, DDR3, and Ethernet PHY are on the core board.
3. **Remove the core board's local VDDIO ferrite beads before inserting it into the SDR baseboard.** These are FB14, FB15, and FB16 on the matching core board; see the VDDIO section below.
4. Program STM32 over SWD and download/program the FPGA with the Gowin programmer.

### 2. Build firmware and FPGA image

1. Open `Firmware/GoWinSDR_STM32/MDK-ARM/GoWinSDR.uvprojx` in Keil, build, and download over SWD.
2. Open `FPGA/GoWinSDRv2/GoWinSDRv2.gprj` in Gowin EDA, run the implementation flow, and download/program the resulting bitstream.
3. If the baseboard, RF connection, or SPI pins are changed, update the STM32 hardware interface and the FPGA constraint file `src/sdr_base.cst` together.

Source defaults enable TX/RX RRC, Costas, and Gardner. The [GoWinSDRv2.fs](./FPGA/GoWinSDRv2/bitstream/GoWinSDRv2.fs) bitstream and its [build manifest](./FPGA/GoWinSDRv2/bitstream/build_manifest.json) are included. To rebuild, run from `FPGA/GoWinSDRv2`:

```powershell
python tests/check_ddr_config.py
python tests/check_implementation.py --gowin-shell "C:/path/to/gw_sh.exe"
```

Replace the example path with your installed Gowin EDA `gw_sh.exe`. The script prints a new output directory and leaves the original `impl` untouched. An SRAM download is lost on power-off; programming Flash is a separate operation.

### 3. Start the GUI

On Windows, run `Software/exe/GoWinSDR.exe` directly. This binary is built from the repository's GUI source; source hashes, dependency versions, and the EXE checksum are in the [build manifest](./Software/exe/build_manifest.json).

For development, install dependencies and start the GUI from `Software/python_SDR/`:

```bash
pip install PyQt6 numpy pyserial sounddevice opencv-python
python main.py
```

To rebuild the executable, run from the same directory:

```powershell
python -m pip install pyinstaller
python -m PyInstaller --noconfirm --distpath ../exe --workpath build main.spec
```

The output is `Software/exe/GoWinSDR.exe`. Rebuild after changing source files.

Connect the STM32 serial interface, then configure the UDP listener and FPGA destination:

| Interface | Configuration |
| --- | --- |
| STM32 UART | 115200 bit/s, 8 data bits, 1 stop bit, no parity; newline-terminated commands |
| FPGA IPv4 / UDP | `192.168.3.2:32768` |
| PC wired IPv4 / prefix | `192.168.3.3/24` (example) |
| PC UDP listener | `32768`; decimal value of RTL port `16'h8000` |
| Maximum UDP payload | 1472 bytes for IPv4/UDP with MTU 1500 |

Place the PC wired adapter and FPGA in the same subnet. If several adapters share that subnet, verify the route to the FPGA uses Ethernet. Allow inbound UDP for the Python process in the Windows firewall. Wireshark is an optional packet-analysis tool.

The AD936x sample rate must match the FPGA sample-clock and symbol-rate configuration. Changing the rate over serial does not automatically reconfigure FPGA clocks or RRC coefficients.

### 4. Suggested validation order

1. Verify power, current, and clocks; confirm AD936x initialization output on the STM32 serial console.
2. Read and change LO frequency, sample rate, bandwidth, and gain from the GUI.
3. Validate ARP and UDP connectivity, then perform a short text loopback.
4. Watch the DDR3 credit status before testing file transfer or a continuous stream.
5. Perform RF tests only in a legal band, at a compliant power level, with a suitable antenna, attenuator, or dummy load.

## Implementation notes

### FPGA payload path

**Transmit:** PC UDP → FPGA Ethernet RX → `eth2rf_ddr_queue` → DQPSK encoder → optional RRC → AD936x DAC.

`eth2rf_ddr_queue.v` stores ingress data through a 128-bit DDR3 interface. Frame descriptors are committed after the final write is accepted and the write-path guard interval has elapsed. `CRED` admission credit accounts for ingress FIFO headroom, DDR ring space, and descriptors; `ethernet_worker.py` reserves credit before sending so a large DDR capacity alone cannot admit an excessive burst into the smaller ingress FIFO.

**Receive:** AD936x ADC → RX RRC → Costas recovery → Gardner recovery → DQPSK differential detection and deframing → `rf2eth_processor` → UDP Ethernet TX. The bridge buffers a complete packet before streaming its payload to the MAC.

### Baseband and RF interface

- `phy_ad9361_cmos_dev.v` implements CMOS I/Q capture and DAC timing for the AD936x interface.
- `rf_dqpsk_encoder.v` and `rf_dqpsk_decoder.v` implement differential QPSK.
- `rf_costas_top.v`, `rf_gardner_sync.v`, `rf_gardner_ted.v`, and `rf_gradner_nco.v` implement carrier and timing recovery. Adaptive Gardner tracking is enabled by default; Costas is selected by a top-level parameter.
- `rf_rrc_filter.v` implements a symmetric 25-tap fixed-point RRC: roll-off 0.25, span 6 symbols, 4 samples/symbol, 12-bit I/Q, and 16-bit Q1.15 coefficients. `Matlab/rrc_filter.m` generates coefficients.
- The top-level defaults are **30.72 MSPS** and **7.68 Mbaud**.

Source defaults match the complete-chain hardware configuration. Bypasses remain available for isolated checks and controlled comparisons:

| Parameter | Source default | Complete-chain test |
| --- | --- | --- |
| `RRC_BYPASS_ENABLE` | `0`, TX/RX RRC enabled | `0` |
| `COSTAS_ENABLE` | `1`, carrier recovery enabled | `1` |
| `TIMING_TRACK_ENABLE` | `1` | `1` |
| `DIFFERENTIAL_IQ_ENABLE` | `1` | `1` |

The current RRC requires 4 samples/symbol. DQPSK carries 2 bits/symbol, giving a modulation bit rate of 15.36 Mbit/s at 7.68 Mbaud. Application throughput also includes training, framing, protocol, and retransmission overhead. Recheck clocks, loop parameters, and implementation timing after changing rates or coefficients.

### Source entry points

The main FPGA source is under `FPGA/GoWinSDRv2/src/`. These files are the main entry points for understanding the design and locating problems.

| Area | Main files | Role |
| --- | --- | --- |
| Top level and constraints | `top_sdr.v`, `sdr_base.cst`, `sdr.sdc`, `ila_sdr.rao` | Connect clocks, AD936x, RGMII, DDR3, LEDs, and payload modules; define pins, timing constraints, and on-chip logic-analyzer configuration. |
| AD936x interface | `phy_ad9361_cmos_dev.v`, `pll_init.v` | Capture and transmit 12-bit CMOS I/Q data and frame timing using IDDR/ODDR; generate and distribute clocks and interface control signals. |
| Ethernet | `eth_transceiver.v`, `eth_arp.v`, `eth_crc.v` | RGMII, Ethernet frame handling, UDP payload interface, ARP replies, and CRC calculation. |
| Ethernet → RF | `eth2rf_ddr_queue.v`, `eth_credit_status.v` | Build radio frames from UDP payloads, buffer complete frames in DDR3, and report available packet credit. |
| RF → Ethernet | `rf2eth_process.v`, `eth_tx_arbiter.v` | Buffer complete received radio packets across clock domains and arbitrate between payload packets and credit reports at packet boundaries. |
| TX baseband | `rf_process.v`, `rf_dqpsk_encoder.v`, `rf_rrc_filter.v` | Transfer data between byte, symbol, and sample clocks; perform DQPSK mapping, zero insertion, RRC shaping, and DAC FIFO control. |
| RX baseband | `rf_process.v`, `rf_dqpsk_decoder.v`, `rf_gardner_*`, `rf_costas_*` | Perform RRC matched filtering, Costas carrier recovery, Gardner timing recovery, complex differential detection, and deframing. |
| Debug and indication | `phy_led.v`, `ila_sdr.rao` | Drive status LEDs from payload activity and observe Ethernet, DDR3, baseband, and synchronization signals with the on-chip logic analyzer. |

#### Ethernet and DDR3 data protection

`eth2rf_ddr_queue.v` packages Ethernet payloads into radio frames and writes them through the ingress FIFO to the 128-bit DDR3 user interface. A frame descriptor is committed only after the controller accepts the final word, including its byte mask, and the write-path guard interval has elapsed. Readers consume committed descriptors only, preventing access to incomplete packets.

Ring addresses and complete-frame descriptors preserve packet boundaries. The ingress FIFO is 2048 bytes; the current configuration grants credit for 0 or 1 maximum-length packet at a time. DDR reads and writes share one interface: when the RF read FIFO falls below its refill threshold, committed-frame reads take priority; otherwise ingress writes take priority. Credit changes and periodic heartbeats notify the host when it can resume sending.

The DDR IP uses **15 row-address bits, 10 column-address bits, x16, 200 MHz, and a 1:4 clock ratio**, with all 15 physical address lines connected. In the Gowin IPC, `COL_ADDR=0` means 10 column bits. The ring occupies 256 MiB; the 2048-byte descriptor FIFO stores 2-byte frame lengths, with admission limited by an almost-full threshold. A final user word shorter than 16 bytes uses byte-write masks. When changing the core board or regenerating the IP, check DDR geometry, address-bus width, and the A14 pin together. Run `tests/check_ddr_config.py` before building.

#### Modulation, synchronization, and clock domains

TX bytes move from the Ethernet clock domain into the byte clock domain, then pass through an asynchronous FIFO and byte-holding logic to the DQPSK encoder. Each byte produces four dibit symbols. A FIFO transfers symbol data to the sample domain and DAC interface; FIFO occupancy applies backpressure to the encoder. At burst start, `TX_TRAINING_SYMBOLS` defaults to 128. `IDLE_CARRIER_ENABLE` controls idle transmission. RRC mode uses PRBS training and idle symbols to excite the synchronization loops.

Costas recovery, the Gardner timing-error detector (TED), the numerically controlled oscillator (NCO), and the interpolator are connected in the RX path. Signed I/Q is retained after Gardner recovery, and complex differential detection between adjacent symbols recovers the data. The complete combination has passed noisy RTL loopback and one-board over-the-air tests. Independent TX/RX clocks, larger frequency offsets, multipath, and long-term drift still require separate validation.

### Framing and credit protocol

`eth2rf_ddr_queue.v` builds radio frames; `rf_dqpsk_decoder.v` finds the synchronization word with a sliding window and extracts the declared payload. Multibyte fields use big-endian byte order.

| Radio-frame field | Size | Definition |
| --- | --- | --- |
| Synchronization word | 4 bytes | `0xEB90CAD3` |
| Payload length | 2 bytes | UDP payload size, maximum 1472 |
| Payload | Variable | PC application packet |
| Reserved check field | 4 bytes | Transmitted as zeros and skipped by RX; no radio-frame CRC check is performed |

Generic text, file, and audio packets contain a 1-byte type, 4-byte sequence number, data, and a 4-byte CRC32 covering type, sequence, and data. File chunks default to 1024 data bytes, producing a 1033-byte UDP payload. Selective repeat uses a 16-packet window and a 50 ms retransmission timeout. RX checks CRC32, reassembles chunks, and acknowledges them; completion state is retained so a retransmitted final packet can be acknowledged again. Application CRC32, Ethernet FCS, and the reserved radio check field are separate layers.

Real-time video uses a separate format: four 1-byte fields (type, frame ID, fragment index, fragment count), a WebP fragment, and a 4-byte CRC32. RX decodes complete frames and discards incomplete frames after a timeout.

Credit reports are bare 9-byte UDP payloads without the application header or CRC32:

| Byte offset | Field | Meaning |
| --- | --- | --- |
| 0–3 | `CRED` | Report identifier |
| 4 | Version | `1` |
| 5–6 | Available credit | Number of admissible maximum-length packets |
| 7–8 | Ingress count | Wrapping 16-bit UDP receive count, including packets rejected for lack of capacity |

Credit controls FPGA admission; application ACKs confirm reception. The ingress count does not confirm DDR commit or RF delivery. Status changes trigger reports, with an idle refresh about every 1 ms. The host waits when credit is exhausted; after 200 ms it permits a rate-limited recovery probe and resynchronizes status. ACKs are sent directly by the receive thread to avoid blocking incoming status reports.

### STM32 control firmware

STM32 handles AD936x initialization and runtime control, while the FPGA handles the payload path. The firmware ports and wraps the AD936x driver with a serial command interface for TX/RX LO frequency, sample rate, RF bandwidth, gain control, attenuation, FIR, DDS, temperature query (`query_temp?`), and fan control (`fan_state_set=`).

The main project is under `Firmware/GoWinSDR_STM32/MDK-ARM/`; application and driver interfaces are under `Firmware/GoWinSDR_STM32/Hardware/`. Build for the matching board and pin configuration. If the baseboard or control pins change, check the SPI/GPIO mapping in `Hardware/api/softspi.h`. AD936x initialization defaults can be adjusted in the main program's `AD9361_InitParam default_init_param` structure.

The GUI appends a newline to each command. Configure the line terminator yourself when using another serial terminal. The following list corresponds to the current command table in `Hardware/ad9361/command.c`: commands ending in `?` query a value, and those ending in `=` set it. Units are listed with each command.

```text
help?                         List all commands
register?                     Placeholder; register reads are not implemented

tx_lo_freq? / tx_lo_freq=     TX LO frequency (MHz)
tx_samp_freq? / tx_samp_freq= TX sample rate (Hz)
tx_rf_bandwidth? / tx_rf_bandwidth=  TX RF bandwidth (Hz)
tx1_attenuation? / tx1_attenuation=  TX1 attenuation (mdB)
tx2_attenuation? / tx2_attenuation=  TX2 attenuation (mdB)
tx_fir_en? / tx_fir_en=       TX FIR enable

rx_lo_freq? / rx_lo_freq=     RX LO frequency (MHz)
rx_samp_freq? / rx_samp_freq= RX sample rate (Hz)
rx_rf_bandwidth? / rx_rf_bandwidth=  RX RF bandwidth (Hz)
rx1_gc_mode? / rx1_gc_mode=   RX1 gain-control mode
rx2_gc_mode? / rx2_gc_mode=   RX2 gain-control mode
rx1_rf_gain? / rx1_rf_gain=   RX1 RF gain
rx2_rf_gain? / rx2_rf_gain=   RX2 RF gain
rx_fir_en? / rx_fir_en=       RX FIR enable

dds_tx1_tone1_freq? / dds_tx1_tone1_freq=    DDS TX1 tone1 frequency (Hz)
dds_tx1_tone2_freq? / dds_tx1_tone2_freq=    DDS TX1 tone2 frequency (Hz)
dds_tx1_tone1_phase? / dds_tx1_tone1_phase=  DDS TX1 tone1 phase (degrees)
dds_tx1_tone2_phase? / dds_tx1_tone2_phase=  DDS TX1 tone2 phase (degrees)
dds_tx1_tone1_scale? / dds_tx1_tone1_scale=  DDS TX1 tone1 amplitude
dds_tx1_tone2_scale? / dds_tx1_tone2_scale=  DDS TX1 tone2 amplitude
dds_tx2_tone1_freq? / dds_tx2_tone1_freq=    DDS TX2 tone1 frequency (Hz)
dds_tx2_tone2_freq? / dds_tx2_tone2_freq=    DDS TX2 tone2 frequency (Hz)
dds_tx2_tone1_phase? / dds_tx2_tone1_phase=  DDS TX2 tone1 phase (degrees)
dds_tx2_tone2_phase? / dds_tx2_tone2_phase=  DDS TX2 tone2 phase (degrees)
dds_tx2_tone1_scale? / dds_tx2_tone1_scale=  DDS TX2 tone1 amplitude
dds_tx2_tone2_scale? / dds_tx2_tone2_scale=  DDS TX2 tone2 amplitude

calibration? / calibration=   Query/calibrate LO frequency offset
rx_lo_up= / rx_lo_down=       Increase/decrease RX LO frequency
query_led_state? / query_led_state=  Query/set IoT LED state
query_temp?                    Query board temperatures
fan_state_set=                 Set fan on/off state
```

### Host application features

| Module | Features |
| --- | --- |
| Serial and parameters | Port enumeration, connection management, logs, and batch AD936x parameter queries and settings. |
| UDP and flow control | FPGA/local addresses, UDP TX/RX, available DDR3 packet-credit display, and send throttling. |
| Files and text | Text, recordings, and file transfer; files use ACKs, CRC32, retransmission, and a selective-repeat window. |
| Real-time media | Microphone/system-audio capture and playback, WebP-encoded camera transmission, network-video monitoring, and waveforms. |
| IoT and board status | 433 MHz IoT status demo, temperature polling, and fan control. |

#### Host application modules

`main_window.py` uses a two-column layout with tabs. The left side contains serial, UDP, AD936x, temperature, and fan controls; the right side contains applications and logs. Serial, UDP, audio input/output, and camera capture use separate `QThread` instances or worker threads. Qt signals and slots carry data between modules to keep the interface responsive.

- `serial_worker.py` enumerates ports, manages connections, and performs asynchronous TX/RX. Serial responses such as `key=value` are parsed as parameter responses; other output goes to the log.
- `ethernet_worker.py` implements the UDP application protocol. Short messages and file headers use acknowledgements and retries; file data uses CRC32 and selective repeat. Real-time video is fragmented and may drop frames; real-time audio sends PCM blocks to prioritize low latency. The worker also handles DDR3 credit reports and send-credit reservations.
- `params_widget.py` groups TX/RX LO, sample rate, bandwidth, gain control, FIR, and DDS settings, with individual read/write and batch-query operations. The command set is defined in `ad9363_config.py`.
- `file_send_widget.py` and `file_receive_widget.py` handle file selection, progress, speed, estimated time, received-file lists, and local saving. The protocol layer retries transmission failures or reports an error.
- `realtime_audio_widget.py`, `audio_stream_worker.py`, and `waveform_widget.py` provide input-device selection, PCM capture/playback, and live waveforms. Inputs may include WASAPI loopback devices exposed by the system; availability depends on the operating system and audio driver.
- `realtime_video_widget.py`, `camera_worker.py`, and `video_widget.py` provide bidirectional live video, camera capture/encoding, and one-way UDP video monitoring, respectively. Camera frames are encoded as WebP byte streams, decoded at RX, and rendered.
- `iot_widget.py` implements the 433 MHz wireless-status demo. Starting it switches to the corresponding RX LO and polls `query_led_state?`; a lamp widget displays the state.
- `temperature_fan_widget.py` queries `query_temp?` every second and controls the fan with `fan_state_set=1` or `fan_state_set=0`.

## Validation

From `FPGA/GoWinSDRv2/`, run RTL checks with Python, NumPy, and Vivado XSim. Replace tool paths with your installation:

```powershell
python tests/check_ddr_config.py
python tests/run_regressions.py --vivado-bin "C:/path/to/Vivado/bin" --rrc --costas
python tests/run_channel_tests.py --vivado-bin "C:/path/to/Vivado/bin" --rrc --costas --only clean,snr15,cfo10000_snr20 --strict
```

The regressions cover RRC, Costas, Gardner interpolation, differential detection, framing, credit feedback, the DDR queue, and Ethernet TX. Channel tests place noise, phase/frequency offsets, and sample-rate offsets between actual TX/RX RTL I/Q samples. Some vendor FIFO, PLL, and DDR blocks use behavioral models; these tests do not replace hardware interface or timing validation.

Run host protocol tests from `Software/python_SDR/`:

```powershell
python -m unittest discover -s tests -v
```

With RRC, Costas, and Gardner enabled together, 16 RTL runs and 9 channel scenarios pass. Each scenario sends 16 frames of 1033 payload bytes, covering no noise, 15 dB noise, a 45-degree phase offset, ±500 ppm sampling offsets, ±30 kHz carrier offsets, and noisy ±10 kHz offsets. All tested payloads match byte for byte. See the [joint baseband validation](./docs/baseband_validation.md) for conditions and results.

See the [regression guide](./FPGA/GoWinSDRv2/tests/README.md) for parameters, primitives, and output files, and the [hardware validation record](./docs/hardware_validation_eth_rf.md) for measurement conditions and raw records.

## PCB and RF safety

1. The board carries RF, high-speed digital, and Gigabit-Ethernet signals. Use impedance-controlled fabrication. Earlier boards used the JLC `JLC06161H-3313` stack-up; validate the actual Gerber, stack-up, and impedance calculation before ordering.
2. If BGA, DDR3, or RF assembly is new to you, use the debugger board to validate power, Ethernet, and AD936x blocks first.
3. **The local VDDIO ferrite beads must be removed before the core board is inserted into the SDR baseboard.** Both boards must not supply the same bank's VDDIO simultaneously. Locate the beads using the core-board schematic.
4. RF transmission must comply with local regulations. Do not transmit at unknown frequency or power; use an appropriate antenna, attenuator, or dummy load.
5. Use cable-fed external antennas with adequate TX/RX separation to reduce close-range coupling between adjacent directly mounted antennas.

### Core-board VDDIO connections

The core board connects VDDIO to its local 3.3 V rail through ferrite beads, while the SDR baseboard also supplies the affected banks. **Remove FB14, FB15, and FB16 on the matching core board before connecting the two boards.** Verify the disconnected supply paths with a multimeter before powering the assembly. For another core-board model or revision, identify the equivalent connections from its schematic rather than reusing these component numbers.

![VDDIO schematic](./Image/som1.png)

![Core-board ferrite bead locations](./Image/som2.png)

## Measurements and examples

### Host application

These connected-device screenshots use one-board over-the-air TX/RX loopback. The file page shows a completed 40 MiB transfer; the video page shows camera capture and the received image. The audio page shows microphone capture, received waveforms, and playback enabled.

![Completed 40 MiB loopback transfer](./Image/ui_files.png)

![Camera video loopback](./Image/ui_video.png)

![Microphone capture and received waveforms](./Image/ui_audio.png)

### Complete-chain hardware validation

The one-board over-the-air loopback used separate TX/RX antennas about 1 cm apart, 30.72 MSPS, 7.68 Mbaud, RRC/Gardner/Costas enabled, TX attenuation of 10 dB, and slow RX AGC. The main carrier was 2470 MHz. Current source defaults enable RRC, Gardner, and Costas; protocol-worker tests and EXE GUI tests are reported separately below.

```mermaid
flowchart LR
    A[PC file chunks] --> B[UDP / RGMII]
    B --> C[DDR complete-frame queue]
    C --> D[DQPSK / TX RRC]
    D --> E[AD936x TX]
    E --> F[Over-the-air antenna loopback]
    F --> G[AD936x RX]
    G --> H[RX RRC / Costas / Gardner]
    H --> I[Differential detection / deframing]
    I --> J[Complete-packet buffer / UDP return]
    J --> K[PC CRC / ACK / file hash]
```

| Test | Result |
| --- | --- |
| 1 MiB, protocol worker | 0.628 s, 13.37 Mbit/s, one retransmission, matching hash |
| 40 MiB, protocol worker | 22.74 s, 14.75 Mbit/s, zero retransmissions and application CRC errors, matching hash, zero CRED timeouts |
| 40 MiB, EXE GUI | 23.94 s, TX 14.02 Mbit/s, seven retransmissions, zero CRED timeouts; both sides completed, saved-file hash not separately checked |
| Retune to 2410 / 2450 / 2470 MHz | No FPGA reload; all three 256 KiB tests passed with zero retransmissions and matching file hashes |
| 65537 bytes, first final ACK deliberately dropped | Receiver re-acknowledged the completed file; sender finished successfully |
| Ethernet-only bidirectional loopback | 30000 random packets matched byte for byte; zero timeouts and NIC errors |
| Ethernet-only long packets, 30 s | 299985 packets; no sequence gaps, damaged payloads, or additional NIC errors |

Throughput uses decimal Mbit/s and useful file bytes divided by end-to-end elapsed time, including waits and retries. GUI status/progress updates are coalesced to about 10 Hz; protocol credit and ACK handling remain per packet. TX and RX measure different time intervals, so their displayed rates can differ. Earlier long-file and final-ACK tests increased NIC error and discard counters by 55 each; the current screenshots also contain application CRC errors. Matching file hashes establish end-to-end integrity, not an error-free physical link. Near-field loopback on one board does not establish independent-device or range performance. One-hour operation, BER, EVM, and range have not been measured.

See the [current default-configuration record](./docs/default_configuration_validation.md) for GUI/worker comparisons and the [hardware validation record](./docs/hardware_validation_eth_rf.md) for Ethernet-specific and earlier results.

## Hardware and enclosure gallery

`Struct/` contains SolidWorks and STL files for the base, side panels, and other enclosure parts. These can be used as a starting point for fabrication or a modified enclosure design.

![Hardware assembly 1](./Image/bare2.jpg)

![Hardware assembly 2](./Image/bare.jpg)

![Enclosure front](./Image/struct_front.jpg)

![Enclosure view 4](./Image/shell3.jpg)

![Enclosure view 4](./Image/shell2.jpg)

![Enclosure view 5](./Image/shell1.jpg)

## Current limitations and future work

- RRC, Gardner, and Costas have been jointly tested on hardware; independent clocks, larger offsets, multipath, temperature changes, and long-duration operation need further testing.
- The radio payload path does not include Hamming or other forward-error-correction coding. Integrity checks and retransmission are implemented at the application layer; the 4-byte radio-frame trailer is reserved.
- Long transfers still show occasional CRC errors, retransmissions, and NIC errors. Full board-level timing sign-off and instrument performance measurements remain pending.
- See `todo.md`, commit history, and source comments for the latest development detail.

## Acknowledgements

- Costas and Gardner timing-recovery work references [FPGA_QPSK-modem](https://github.com/lauchinyuan/FPGA_QPSK-modem).
- Early Ethernet work references the [Sipeed Tang Mega example](https://github.com/sipeed/TangMega-138K-example).

Thanks to everyone who contributed to hardware, FPGA, firmware, host-application testing, and validation.

## Reporting issues

Include the core-board model, source revision, FPGA top-level parameters, AD936x settings, network addresses, and reproduction steps. For transfer issues, attach host logs, packet/file sizes, throughput, and error counts. For RTL issues, attach simulation logs or ILA captures.

## Contact

- 3207235590@qq.com
- conststrings@gmail.com
