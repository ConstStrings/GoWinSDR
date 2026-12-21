# GoWinSDRv2

> 基于高云 FPGA 与 ADI AD936x 的开源软件无线电（SDR）平台。

GoWinSDRv2 是 GoWinSDR 的第二代版本，软硬件均经过大幅度优化完善。项目将射频收发器控制、FPGA 基带处理、千兆以太网数据通路、DDR3 缓冲以及 Python 图形化上位机整合在同一平台中，用于学习、验证和扩展端到端数字无线通信系统。

![GoWinSDRv2 实物](./Image/struct_side.jpg)

![GoWinSDRv2 内部结构与散热风扇](./Image/assembly_open.jpg)

**语言：** [English README](./README_EN.MD)

**立创开源：** [GoWinSDRv2 项目主页](https://oshwhub.com/eda_grnajpsfg/project_xhrftmbq)

[系统架构](#系统架构) · [硬件与工具链](#硬件与工具链) · [接口与指示灯](#接口与指示灯) · [快速开始](#快速开始) · [关键实现说明](#关键实现说明) · [验证方法](#验证方法) · [测试与展示](#测试与展示) · [已知限制与后续工作](#已知限制与后续工作)

## 项目整体介绍

FPGA 负责千兆以太网、DDR3 缓存和实时基带；STM32 负责 AD936x 初始化、参数配置和板级控制；Python 上位机负责配置界面和业务数据。仓库提供硬件制造文件、FPGA 和 STM32 工程、上位机源码及外壳模型。

在 RRC、Costas 和 Gardner 均启用的同板近距离空口回环测试中，上位机传输 40 MiB 文件约需 24 s，有效吞吐约 14 Mbit/s；平台还支持实时语音与摄像头视频回环。测试条件与结果见[测试与展示](#测试与展示)。

从系统视角看，项目由三条相互配合的链路组成：

1. **控制链路**：PC 通过串口向 STM32 发送命令，STM32 经 SPI 和 GPIO 初始化、配置 AD936x。可读写收发本振、采样率、带宽、增益、衰减、FIR/DDS 等参数，并读取温度、风扇和其他板级状态。该链路只传递配置和状态，不承载业务数据。
2. **发送数据链路**：PC 将文本、文件、音频或视频封装为 UDP 数据，经千兆以太网送入 FPGA。FPGA 解析网络数据并缓存待发内容，生成供 AD936x DAC 输出的 DQPSK I/Q 基带；AD936x 完成数模转换、上变频和发射。
3. **接收数据链路**：AD936x 下变频后输出 I/Q 采样。FPGA 完成匹配滤波、Costas 载波恢复、Gardner 定时恢复、DQPSK 差分判决、解帧和跨时钟域缓存，再将完整数据包封装为 UDP 回传给 PC。滤波和载波恢复保留参数开关，完整链路测试时均开启。

连续文件和视频会使以太网输入速率短时高于无线基带的发送速率。v2 在以太网与调制器之间使用 DDR3 环形包队列：一帧数据写入完成后才提交给发射侧，避免读取半帧；FPGA 根据入口 FIFO、DDR3 和描述符余量上报可接纳的包额度（credit），上位机在发送前预约额度，并独立维护可靠传输窗口。该机制用于协调突发网络输入与连续基带发送。

上位机提供串口日志、AD936x 参数设置、以太网配置、缓存额度状态、文件传输、文本/录音、实时语音、实时视频、网络视频监控、433 MHz IoT 状态、温度和风扇控制等功能。文件传输使用 CRC、确认和重传；实时音视频优先降低时延。这些功能用于测试同一无线链路在可靠性、吞吐和实时性上的表现。

本项目适合用于学习 AD936x 与 FPGA CMOS I/Q 接口、DQPSK 调制解调和同步算法，也可用于实现自定义空口帧、可靠传输协议、无线传感或遥测应用，并继续扩展信道编码、高阶 QAM 和外设功能。实际性能取决于板卡、时钟、射频校准、信道条件和 FPGA 配置。

## 核心特性

- **软硬件分工**：GW5AT-LV60 FPGA 负责高速基带与网络逻辑；STM32F411 负责 AD936x 初始化、参数配置和板级控制；PC 上位机负责交互与业务数据。
- **无线数据链路**：发送侧完成 DQPSK 编码、RRC 成形及 DAC 输出；接收侧完成匹配滤波、Costas 载波恢复、Gardner 定时恢复、差分判决和以太网回传。完整组合已通过 RTL 回归与同板空口文件测试。
- **千兆以太网接入**：RGMII MAC/PHY 通路支持 UDP 业务数据和 ARP 应答，可与上位机直接连接。
- **DDR3 队列与额度流控**：以太网入射频数据先进入 DDR3 环形队列，完成整帧提交后才交由发射侧读取；FPGA 向上位机反馈可用包额度，减少连续大流量下的缓存溢出。
- **可交互的桌面上位机**：基于 Python + PyQt6，提供串口配置、AD936x 参数面板、UDP 配置、文件收发、实时音视频、网络视频监控、无线 IoT 演示、温度与风扇控制等功能。
- **工程资料**：仓库包含 FPGA、STM32、PCB Gerber、Matlab 滤波器脚本、上位机源代码/可执行文件和外壳模型。

## 系统架构

```mermaid
flowchart LR
    PC["PC 上位机<br/>PyQt6"]
    MCU["STM32F411<br/>AD936x 初始化与板级控制"]
    ETH["千兆以太网<br/>UDP / ARP"]
    FPGA["GW5AT-LV60 FPGA<br/>网络协议、DDR3 队列、基带处理"]
    DDR["DDR3<br/>发送数据缓冲"]
    RF["AD936x<br/>射频收发器"]
    AIR((无线链路))

    PC <-- 串口 --> MCU
    MCU <-- SPI / GPIO --> RF
    PC <-- UDP --> ETH <--> FPGA
    FPGA <--> DDR
    FPGA <-- CMOS I/Q --> RF
    RF <--> AIR
```

串口承担配置和状态管理；业务数据经以太网进入 FPGA，再由射频链路发送或回传。控制平面与数据平面分开后，射频时序、网络传输和 GUI 交互可分别调试。

## v1 到 v2 的主要变化

| 方向 | v2 改进 |
| --- | --- |
| 硬件 | 优化射频和以太网布局、接口排布与状态指示；提供可安装在核心底板上的板载烧录器接口；新增 40-pin 扩展能力、温补时钟和外壳模型。 |
| 网络 | 加入 ARP 应答；发送路径加入 DDR3 环形队列、描述符提交机制和包额度（credit）反馈；上位机根据额度进行发送节流。 |
| 基带 | DQPSK 调制解调、TX/RX RRC 滤波、Gardner 定时恢复与 Costas 载波恢复，支持定点流水处理及参数化旁路。 |
| 上位机 | 从基础参数与数据传输扩展为文件、文本、录音、实时音频、实时视频、视频监控、IoT、温度和风扇控制的一体化界面。 |
| 结构 | 增加 `Struct/` 外壳模型；FPGA 工程统一为 `GoWinSDRv2`，并在仓库中保留可烧录产物和调试配置。 |

## 工程结构

```text
GoWinSDRv2/
├── FPGA/
│   └── GoWinSDRv2/              # 高云 FPGA 工程（顶层、约束、IP、实现结果）
│       ├── src/                 # 以太网、DDR3、AD936x CMOS 接口与基带 Verilog
│       ├── bitstream/           # 默认完整链路位流及构建清单
│       └── tests/               # RTL 回归、DDR 配置检查与验证结果
├── Firmware/
│   └── GoWinSDR_STM32/          # STM32F411 工程，负责 AD936x 控制与板级管理
├── Hardware/
│   ├── Gerber/                  # SDR Base v2.0 与 Debugger 的 PCB 制版文件
│   └── *.epro                   # 嘉立创 EDA PCB 工程
├── Software/
│   ├── exe/                     # Windows 上位机可执行文件（功能以对应构建版本为准）
│   └── python_SDR/              # PyQt6 上位机源代码及测试工具
├── Matlab/                      # RRC 滤波器系数生成与辅助脚本
├── Struct/                      # 外壳 SolidWorks/STL 模型
├── Image/                       # README 图片与测试截图
├── docs/                        # 上板记录、吞吐诊断与基带仿真报告
├── README.MD                    # 中文说明
└── README_EN.MD                 # English documentation
```

## 硬件与工具链

PCB 工程包含三块板：

| 板名 | 用途 |
| --- | --- |
| `SDR_Base` | SDR 底板，实现 SDR 功能。 |
| `Debugger` | JTAG 调试器，可焊接在底板上，通过一根 USB 线完成 FPGA 烧录与调试。 |
| `Extend_DACBase` | 模拟扩展板，**未经过验证，请勿使用**。 |

| 项目 | 当前工程依据 |
| --- | --- |
| FPGA | Gowin GW5AT-60B，封装/料号见 `FPGA/GoWinSDRv2/GoWinSDRv2.gprj`（GW5AT-LV60PG484AC1/I0）。 |
| 射频前端 | ADI AD936x 系列；FPGA 为 CMOS I/Q 接口，STM32 通过 SPI/GPIO 完成初始化和配置。 |
| 控制 MCU | STM32F411，Keil MDK 工程位于 `Firmware/GoWinSDR_STM32/MDK-ARM/GoWinSDR.uvprojx`。 |
| 验证用核心板 | Tang Mega 60K，GW5AT-LV60，RTL8211F-CG 以太网 PHY，板载 x16 DDR3。 |
| 网络与缓存 | RGMII 千兆以太网；DDR3 用户接口 128 bit，控制器 200 MHz、1:4。 |
| FPGA 工具 | Gowin EDA：打开 `FPGA/GoWinSDRv2/GoWinSDRv2.gprj`。 |
| MCU 工具 | Keil MDK-ARM：打开 `Firmware/GoWinSDR_STM32/MDK-ARM/GoWinSDR.uvprojx`。 |
| 上位机环境 | Python 3、PyQt6、NumPy、PySerial、SoundDevice、OpenCV。 |

## 接口与指示灯

![接口侧示意图](./Image/interfaces_side.png)

图中方向为正对接口侧面板：从 RJ45 向 Type-C 依次是 POWER、STATUS、RX、TX 四个灯窗，散热孔位于上方。示意图对应外壳布局，非加工尺寸图；可编辑矢量文件见 [SVG](./Image/interfaces_side.svg)。

| 接口 | 用途 |
| --- | --- |
| RJ45 | 千兆以太网业务通路，传输 UDP 数据、ARP 和 CRED 状态报文。PC 文件、音视频等业务经此接口进出 FPGA。 |
| Type-C | 板载 USB 调试接口，一根 USB 线同时提供 FPGA JTAG 下载/调试和 STM32 UART 配置通道。JTAG 使用 Gowin Programmer，串口使用 115200 bit/s、8N1。高速业务数据仍通过 RJ45 传输。 |
| 散热孔 | 外壳通风，保持无遮挡以利散热。 |

面板指示灯由 `phy_led.v` 驱动，其含义与当前顶层连接对应：

| 面板灯 | RTL / FPGA 管脚 | 含义 |
| --- | --- | --- |
| POWER | `led[1]` / AA14 | FPGA 逻辑复位释放后常亮。表示逻辑进入运行状态，不能替代电源测量。 |
| STATUS | `led[2]` / V14 | 正常时周期闪烁；30.72 MHz 数据时钟下约 0.55 s 一周期。入口暂不可接纳报文时显示长短闪，可能由 DDR 初始化、入口空间不足等引起；不是 Gardner/Costas 锁定指示。 |
| RX | `led[3]` / U15 | 无线解帧器输出载荷字节时点亮，并保留短暂余亮；不表示应用 CRC 或文件哈希已通过。 |
| TX | `led[4]` / W14 | DDR 队列向调制器交付帧数据时点亮，并保留余亮。采用较低 PWM 亮度；不代表射频输出功率。 |

RTL 另有 `led[0]` / AA18 的 ACT 输出，表示以太网收发活动，不对应图中的四个面板灯窗。ARP 和 CRED 报文也会触发 ACT，不能据此判断无线业务是否正常。

## 快速开始

### 1. 硬件准备

1. 使用 `Hardware/Gerber/SDRBasev20_2026-07-24.zip` 制作 SDR 核心底板；调试板资料位于同一目录。
2. **先焊接并验证底板电源。** 确认各路电源无短路、输出电压正确后，再安装射频和控制器件；FPGA、DDR3 与以太网 PHY 使用核心板上的器件。
3. **插入 FPGA 核心板前，必须移除核心板上的 VDDIO 供电磁珠。** 配套核心板为 FB14、FB15、FB16，位置见下文“核心板 VDDIO 冲突说明”。
4. 使用 SWD 烧录 STM32，使用高云下载器将 FPGA bitstream 下载或固化。

### 2. 编译和烧录固件

1. 在 Keil 中打开 `Firmware/GoWinSDR_STM32/MDK-ARM/GoWinSDR.uvprojx`，编译并通过 SWD 下载。
2. 在 Gowin EDA 中打开 `FPGA/GoWinSDRv2/GoWinSDRv2.gprj`，综合、布局布线后下载/固化 FPGA。
3. 若自定义底板、射频芯片连接或 SPI 引脚，请同步检查 STM32 硬件接口配置与 FPGA 约束文件 `src/sdr_base.cst`。

源码默认启用 TX/RX RRC、Costas 和 Gardner。可下载 [GoWinSDRv2.fs](./FPGA/GoWinSDRv2/bitstream/GoWinSDRv2.fs)，对应参数及源码哈希见[位流构建清单](./FPGA/GoWinSDRv2/bitstream/build_manifest.json)。重新构建时，在 `FPGA/GoWinSDRv2` 下运行：

```powershell
python tests/check_ddr_config.py
python tests/check_implementation.py --gowin-shell "C:/path/to/gw_sh.exe"
```

将示例中的 `gw_sh.exe` 路径替换为本机 Gowin EDA 的实际路径。脚本会打印新的构建目录，不覆盖原工程 `impl`。下载至 SRAM 的位流断电后失效；固化至 Flash 是独立操作。

### 3. 启动上位机

Windows 可直接运行 `Software/exe/GoWinSDR.exe`。该文件由仓库上位机源码构建，源码哈希、依赖版本和 EXE 校验值见[构建清单](./Software/exe/build_manifest.json)。

开发时在 `Software/python_SDR/` 目录安装依赖并启动：

```bash
pip install PyQt6 numpy pyserial sounddevice opencv-python
python main.py
```

需要重新打包时，在同一目录安装 PyInstaller 并使用仓库中的 spec：

```powershell
python -m pip install pyinstaller
python -m PyInstaller --noconfirm --distpath ../exe --workpath build main.spec
```

输出文件为 `Software/exe/GoWinSDR.exe`；修改源码后需重新构建可执行文件。

上位机启动后，连接 STM32 串口，再设置 UDP 监听地址和 FPGA 目标地址：

| 接口 | 配置 |
| --- | --- |
| STM32 串口 | 115200 bit/s，8 数据位，1 停止位，无校验；命令以换行符结束 |
| FPGA IPv4 / UDP | `192.168.3.2:32768` |
| PC 有线 IPv4 / 掩码 | `192.168.3.3/24`（示例） |
| PC UDP 监听端口 | `32768`；RTL 中 `16'h8000` 的十进制值 |
| UDP 载荷上限 | 1472 Byte，对应 MTU 1500 的 IPv4/UDP 报文 |

将 PC 有线网卡与 FPGA 置于同一网段。若多张网卡使用相同网段，应确认到 FPGA 的路由走有线接口；Windows 防火墙需允许该 Python 进程接收 UDP。Wireshark 仅用于抓包分析。

STM32 的采样率配置须与 FPGA 的采样时钟和符号率配置一致；仅通过串口改变 AD936x 采样率，不会自动重配置 FPGA 时钟或 RRC 系数。

### 4. 推荐联调顺序

1. 验证电源、电流和时钟；确认 STM32 串口能输出 AD936x 初始化日志。
2. 在上位机中读取/设置本振、采样率、带宽、增益等参数。
3. 检查以太网 ARP 和 UDP 连通性，再进行短文本回环。
4. 观察 DDR3 credit 状态，在稳定后测试文件传输和连续数据流。
5. 最后在合规频段、合规功率与正确负载/天线条件下进行空口测试。

## 关键实现说明

### FPGA 数据通路

**发送方向**：PC UDP 数据 → FPGA 以太网接收 → `eth2rf_ddr_queue` DDR3 队列 → DQPSK 编码 →（可选 RRC）→ AD936x DAC。

`eth2rf_ddr_queue.v` 使用 128-bit DDR3 接口保存输入数据，在最后一次写入被接受并经过写通路等待后提交帧描述符。包额度同时受入口 FIFO、DDR 环形空间和描述符余量约束，经 `CRED` 状态包上报；`ethernet_worker.py` 在发送前预约额度，避免只按大容量 DDR 空间放行突发流量。

**接收方向**：AD936x ADC → RRC 匹配滤波 → Costas 载波恢复 → Gardner 定时恢复 → DQPSK 差分判决与解帧 → `rf2eth_processor` 跨时钟域队列 → UDP 回传。`rf2eth_processor` 缓存完整包后才发起以太网发送，向 MAC 连续输出载荷字节。

### 基带与射频接口

- `phy_ad9361_cmos_dev.v` 完成 AD936x CMOS I/Q 采样与 DAC 交替输出的时序接口。
- `rf_dqpsk_encoder.v`、`rf_dqpsk_decoder.v` 实现差分 QPSK 的编解码。
- `rf_costas_top.v`、`rf_gardner_sync.v`、`rf_gardner_ted.v` 和 `rf_gradner_nco.v` 实现载波与定时恢复；Gardner 自适应跟踪默认开启，Costas 通过顶层参数选择。
- `rf_rrc_filter.v` 实现 25 抽头对称定点 RRC，滚降系数 0.25、跨度 6 个符号、4 点/符号；I/Q 输入输出为 12 bit，系数为 16 bit Q1.15。`Matlab/rrc_filter.m` 用于生成系数。
- 顶层默认参数为 **30.72 MSPS** 采样率、**7.68 Mbaud** 符号率。

源码默认参数与完整链路上板配置一致；旁路参数用于分项调试和对照测试。

| 参数 | 源码默认值 | 完整链路测试值 |
| --- | --- | --- |
| `RRC_BYPASS_ENABLE` | `0`，启用 TX/RX RRC | `0` |
| `COSTAS_ENABLE` | `1`，启用载波恢复 | `1` |
| `TIMING_TRACK_ENABLE` | `1` | `1` |
| `DIFFERENTIAL_IQ_ENABLE` | `1` | `1` |

当前 RRC 固定为 4 点/符号。DQPSK 每符号携带 2 bit，在 7.68 Mbaud 下的调制比特率为 15.36 Mbit/s；有效业务吞吐还需扣除训练、空口帧、应用协议和重传开销。更改速率或滤波系数后，应同步检查时钟、同步环参数和实现时序。

### FPGA 核心模块说明

v2 的 FPGA 主要代码位于 `FPGA/GoWinSDRv2/src/`。下表列出阅读工程和定位问题时最常用的入口。

| 类别 | 主要文件 | 职责 |
| --- | --- | --- |
| 顶层与约束 | `top_sdr.v`、`sdr_base.cst`、`sdr.sdc`、`ila_sdr.rao` | 连接时钟、AD936x、RGMII、DDR3、LED 和各业务模块；定义管脚、时序约束与片内逻辑分析仪。 |
| AD936x 接口 | `phy_ad9361_cmos_dev.v`、`pll_init.v` | 以 IDDR/ODDR 方式处理 12-bit CMOS I/Q 数据及收发帧时序，生成/分发工作时钟和接口控制信号。 |
| Ethernet | `eth_transceiver.v`、`eth_arp.v`、`eth_crc.v` | RGMII 接口、以太网帧处理、UDP 用户数据接口、ARP 应答和 CRC 计算。 |
| Ethernet → RF | `eth2rf_ddr_queue.v`、`eth_credit_status.v` | 从 UDP 用户数据生成空口帧，使用 DDR3 队列缓存完整帧，计算并上报可用包额度。 |
| RF → Ethernet | `rf2eth_process.v`、`eth_tx_arbiter.v` | 将解调得到的完整无线数据包跨时钟域缓存，和 credit 状态包在包边界仲裁后发送到以太网。 |
| 发射基带 | `rf_process.v`、`rf_dqpsk_encoder.v`、`rf_rrc_filter.v` | 处理字节、符号与采样时钟之间的数据传递，完成 DQPSK 映射、插零、RRC 成形及 DAC FIFO 控制。 |
| 接收基带 | `rf_process.v`、`rf_dqpsk_decoder.v`、`rf_gardner_*`、`rf_costas_*` | 完成 RRC 匹配滤波、Costas 载波恢复、Gardner 定时恢复、复数差分判决与解帧。 |
| 调试与指示 | `phy_led.v`、`ila_sdr.rao` | 以收发有效负载活动驱动状态灯；通过 ILA 观察以太网、DDR3、基带和同步信号。 |

#### Ethernet 与 DDR3 数据保护

`eth2rf_ddr_queue.v` 将以太网载荷组织为空口帧，经入口 FIFO 写入 128-bit DDR3 用户接口；最后一个字（含掩码字节）被控制器接受并经过写通路等待后，才提交描述符。读端只消费已提交描述符，因此不会读取尚未写完的数据包。

队列使用环形地址空间和完整帧描述符管理包边界。入口 FIFO 为 2048 Byte，当前配置每次授予 0 或 1 个最大长度包的额度。DDR 读写由同一接口仲裁；射频侧读缓存低于补水阈值时优先读出已提交帧，其他情况下优先写入。额度变化和周期心跳通知主机恢复发送。

当前 DDR IP 使用 **15 位行地址、10 位列地址、x16、200 MHz、1:4**，并连接全部 15 位物理地址线。Gowin IPC 的 `COL_ADDR=0` 对应 10 位列地址。环形空间为 256 MiB，描述符 FIFO 为 2048 Byte，每个帧长度描述符占 2 Byte，实际接纳量受近满阈值限制；末尾不足 16 Byte 的用户字通过字节掩码写入。更换核心板或重新生成 IP 时，应同时核对 DDR 几何、地址总线宽度和 A14 管脚，编译前运行 `tests/check_ddr_config.py` 检查配置。

#### 调制、同步与时钟域

发送数据从以太网时钟域进入字节时钟域，再经过异步 FIFO 和字节保持逻辑送到 DQPSK 编码器；每个字节对应四个双比特符号。符号数据在采样域通过 FIFO 交给 DAC 接口，FIFO 水位控制用于对编码器施加反压；突发开始时默认发送 128 个训练符号，空闲发送由 `IDLE_CARRIER_ENABLE` 控制。RRC 模式使用 PRBS 训练和空闲符号，为同步环提供激励。

接收侧的 Costas、Gardner TED、NCO 和插值器已经接入数据通路。Gardner 后保留有符号 I/Q，通过相邻符号的复数差分恢复数据。完整组合已通过带噪 RTL 回环与同板空口测试；独立收发时钟、更大频偏、多径和长期漂移仍需分别验证。

### 数据格式与流控

空口帧由 `eth2rf_ddr_queue.v` 生成，接收端由 `rf_dqpsk_decoder.v` 滑动检测同步字，并按长度字段输出载荷。多字节字段使用大端字节序。

| 空口帧字段 | 长度 | 定义 |
| --- | --- | --- |
| 同步字 | 4 Byte | `0xEB90CAD3` |
| 载荷长度 | 2 Byte | UDP 载荷字节数，最大 1472 |
| 载荷 | 可变 | PC 应用层报文 |
| 预留校验字段 | 4 Byte | 当前发送全零；接收端跳过，未进行空口帧级 CRC 校验 |

文本、文件和音频等通用应用层报文使用“类型 1 Byte + 序号 4 Byte + 数据 + CRC32 4 Byte”格式，CRC32 覆盖类型、序号和数据。文件分片数据默认 1024 Byte，形成 1033 Byte UDP 载荷；选择重传窗口为 16，重传超时为 50 ms。接收端校验 CRC32、按序重组并确认分片；已完成文件仍保留末包重传所需的确认状态。应用层 CRC32、以太网 FCS 和预留空口校验字段属于不同层次。

实时视频采用独立分片格式：“类型、帧号、分片序号、分片总数各 1 Byte + WebP 分片 + CRC32 4 Byte”。接收端收齐后解码显示，超时不完整帧丢弃。

FPGA 直接发送 9 Byte 的 `CRED` UDP 载荷，该状态包不使用上述应用层报文封装：

| 偏移 / Byte | 字段 | 含义 |
| --- | --- | --- |
| 0–3 | `CRED` | 状态报文标识 |
| 4 | 版本 | `1` |
| 5–6 | 可用额度 | 可接纳的最大长度包数 |
| 7–8 | 接收计数 | 16 bit UDP 接收计数，回绕递增；包含因容量不足被拒绝的报文 |

额度限制 FPGA 入口的接纳量，应用层 ACK 则确认接收结果，两者独立工作。`CRED` 接收计数不代表 DDR 写入完成或无线送达。状态变化时发送快照，空闲时约每 1 ms 刷新；主机在额度不足时等待，超过 200 ms 后限速发送恢复探测包并重新同步状态。ACK 由接收线程直接回复，避免阻塞状态报文的接收。

### STM32 控制固件

AD936x 初始化与运行时参数控制由 STM32 执行，FPGA 专注于数据通路。固件移植并封装了 AD936x 驱动，提供串口命令接口，可用于查询和设置 TX/RX 本振频率、采样率、射频带宽、增益控制、衰减、FIR 与 DDS 等参数；另提供 `query_temp?` 和 `fan_state_set=` 等板级命令。

主工程位于 `Firmware/GoWinSDR_STM32/MDK-ARM/`，业务与驱动接口位于 `Firmware/GoWinSDR_STM32/Hardware/`。使用匹配的板卡和引脚配置编译固件；更换底板或控制引脚时，检查 `Hardware/api/softspi.h` 中的 SPI/GPIO 映射。更细的 AD936x 默认初始化参数可在主程序的 `AD9361_InitParam default_init_param` 中调整。

上位机发送命令时自动附加换行；使用其他串口终端时需自行设置行结束符。以下命令表直接对应当前 `Hardware/ad9361/command.c` 中的命令表；带 `?` 的命令用于查询，带 `=` 的命令用于设置。数值单位以命令说明为准。

```text
help?                         显示全部命令
register?                     当前为占位命令，尚未实现寄存器读取

tx_lo_freq? / tx_lo_freq=     TX 本振频率（MHz）
tx_samp_freq? / tx_samp_freq= TX 采样率（Hz）
tx_rf_bandwidth? / tx_rf_bandwidth=  TX 射频带宽（Hz）
tx1_attenuation? / tx1_attenuation=  TX1 衰减（mdB）
tx2_attenuation? / tx2_attenuation=  TX2 衰减（mdB）
tx_fir_en? / tx_fir_en=       TX FIR 开关

rx_lo_freq? / rx_lo_freq=     RX 本振频率（MHz）
rx_samp_freq? / rx_samp_freq= RX 采样率（Hz）
rx_rf_bandwidth? / rx_rf_bandwidth=  RX 射频带宽（Hz）
rx1_gc_mode? / rx1_gc_mode=   RX1 增益控制模式
rx2_gc_mode? / rx2_gc_mode=   RX2 增益控制模式
rx1_rf_gain? / rx1_rf_gain=   RX1 射频增益
rx2_rf_gain? / rx2_rf_gain=   RX2 射频增益
rx_fir_en? / rx_fir_en=       RX FIR 开关

dds_tx1_tone1_freq? / dds_tx1_tone1_freq=    DDS TX1 tone1 频率（Hz）
dds_tx1_tone2_freq? / dds_tx1_tone2_freq=    DDS TX1 tone2 频率（Hz）
dds_tx1_tone1_phase? / dds_tx1_tone1_phase=  DDS TX1 tone1 相位（度）
dds_tx1_tone2_phase? / dds_tx1_tone2_phase=  DDS TX1 tone2 相位（度）
dds_tx1_tone1_scale? / dds_tx1_tone1_scale=  DDS TX1 tone1 幅度
dds_tx1_tone2_scale? / dds_tx1_tone2_scale=  DDS TX1 tone2 幅度
dds_tx2_tone1_freq? / dds_tx2_tone1_freq=    DDS TX2 tone1 频率（Hz）
dds_tx2_tone2_freq? / dds_tx2_tone2_freq=    DDS TX2 tone2 频率（Hz）
dds_tx2_tone1_phase? / dds_tx2_tone1_phase=  DDS TX2 tone1 相位（度）
dds_tx2_tone2_phase? / dds_tx2_tone2_phase=  DDS TX2 tone2 相位（度）
dds_tx2_tone1_scale? / dds_tx2_tone1_scale=  DDS TX2 tone1 幅度
dds_tx2_tone2_scale? / dds_tx2_tone2_scale=  DDS TX2 tone2 幅度

calibration? / calibration=   查询/校准本振频差
rx_lo_up= / rx_lo_down=       增加/减小 RX 本振频率
query_led_state? / query_led_state=  查询/设置 IoT LED 状态
query_temp?                    查询板卡温度
fan_state_set=                 设置风扇开关
```

### 上位机功能

| 模块 | 功能 |
| --- | --- |
| 串口与参数 | 端口枚举、连接管理、日志显示、AD936x 参数批量查询与设置。 |
| UDP 与流控 | FPGA/本机地址配置、UDP 收发、DDR3 可用包额度展示与发送节流。 |
| 文件与文本 | 文本、录音和文件收发；文件传输带 ACK、CRC32、重传和选择重传窗口。 |
| 实时媒体 | 麦克风/系统音频采集与播放、摄像头 WebP 编码传输、网络视频监控与波形显示。 |
| IoT 与板级状态 | 433 MHz IoT 状态演示、温度轮询与风扇控制。 |

#### 上位机模块说明

`main_window.py` 采用左右分栏和多选项卡布局。左侧用于串口、UDP、AD936x 参数以及温度/风扇配置；右侧用于数据业务和日志。串口、UDP、音频输入、音频输出和摄像头均放在独立 `QThread` 或工作线程中，模块之间通过 Qt 信号槽传递数据，避免阻塞界面。

- `serial_worker.py` 支持端口枚举、连接/断开和异步收发。形如 `key=value` 的串口回包会被解析为参数响应，其余内容进入日志窗口。
- `ethernet_worker.py` 是 UDP 业务协议的实现。短消息和文件头使用确认/重传；文件数据使用带 CRC32 的选择重传窗口；实时视频以分片方式发送并允许丢帧，实时音频直接发送 PCM 块以优先保持低延迟。该模块同时处理 DDR3 credit 状态和发送额度预约。
- `params_widget.py` 按 TX/RX 分类提供本振、采样率、带宽、增益控制、FIR 和 DDS 参数的读取、设置和批量查询。命令集合定义在 `ad9363_config.py`。
- `file_send_widget.py` 与 `file_receive_widget.py` 负责文件选择、进度、速率、预计时间、接收列表和本地保存；传输失败会由协议层重传或给出错误信息。
- `realtime_audio_widget.py`、`audio_stream_worker.py` 和 `waveform_widget.py` 用于音频输入设备选择、PCM 采集/播放和实时波形绘制。输入可包含系统提供的 WASAPI 回采设备，实际可用性取决于操作系统和声卡驱动。
- `realtime_video_widget.py`、`camera_worker.py` 和 `video_widget.py` 分别提供双向实时视频、摄像头采集/编码和单向 UDP 视频监控显示。摄像头帧编码为 WebP 字节流，接收端解码后渲染。
- `iot_widget.py` 提供 433 MHz 无线状态演示：启动后切换到相应 RX 本振，并定时查询 `query_led_state?`，再以灯泡控件显示状态。
- `temperature_fan_widget.py` 每秒查询 `query_temp?`，并通过 `fan_state_set=1` 或 `fan_state_set=0` 控制风扇。

## 验证方法

在 `FPGA/GoWinSDRv2/` 目录运行 RTL 回归，需要 Python、NumPy 和 Vivado XSim；将工具路径替换为本机安装位置：

```powershell
python tests/check_ddr_config.py
python tests/run_regressions.py --vivado-bin "C:/path/to/Vivado/bin" --rrc --costas
python tests/run_channel_tests.py --vivado-bin "C:/path/to/Vivado/bin" --rrc --costas --only clean,snr15,cfo10000_snr20 --strict
```

回归覆盖 RRC、Costas、Gardner 插值、差分判决、帧处理、额度反馈、DDR 队列及以太网发送。带噪回环使用实际 TX/RX RTL，在数字 I/Q 采样之间加入噪声、相位/频率偏差和采样率偏差。厂商 FIFO、PLL、DDR 等模块在部分测试中使用行为模型，仿真不替代板级接口和时序验证。

在 `Software/python_SDR/` 目录运行上位机协议测试：

```powershell
python -m unittest discover -s tests -v
```

RRC、Costas 与 Gardner 联合启用时，16 项 RTL 回归和 9 组信道测试通过。信道测试每组发送 16 帧、每帧 1033 Byte，覆盖无噪声、15 dB 噪声、45°相位偏移、±500 ppm 采样偏差、±30 kHz 频偏及带噪 ±10 kHz 频偏，测试载荷均逐字节一致。条件与结果见[基带联合验证](./docs/baseband_validation.md)。

完整参数、场景、原语仿真和输出文件说明见[回归测试说明](./FPGA/GoWinSDRv2/tests/README.md)，实测条件与原始记录见[硬件验证记录](./docs/hardware_validation_eth_rf.md)。

## PCB 与射频注意事项

1. 本设计包含射频、高速数字和千兆以太网信号。PCB 制作应进行阻抗控制；历史板卡使用过嘉立创 `JLC06161H-3313` 层压方案，实际打样前请以当前 Gerber/叠层和阻抗计算结果为准。
2. 不熟悉 BGA、DDR3 和射频焊接时，建议先在调试板完成电源、以太网和 AD936x 单项验证。
3. **核心板需要移除相关 VDDIO 供电磁珠后才能插入 SDR 底板。** 底板和核心板不能同时给同一 I/O Bank 的 VDDIO 供电；器件位置以所用核心板原理图为准。
4. 空口发射必须遵守当地无线电法规，并使用合适的天线、衰减器或假负载。调试时不要在未知功率或频段下直接发射。
5. 建议使用带馈线的外置天线并拉开收发间距，减少相邻直插式天线的近场互耦影响。

### 核心板 VDDIO 冲突说明

核心板将 VDDIO 通过磁珠连接至本地 3.3 V，SDR 底板也为对应 Bank 提供 I/O 电源。**配套核心板必须移除 FB14、FB15、FB16，断开这三路本地 VDDIO 供电后再插入 SDR 底板。** 移除后用万用表确认断开状态，再连接底板上电。更换其他型号或修订版核心板时，应按原理图定位对应的供电连接，不能直接沿用器件编号。

![核心板 VDDIO 原理图位置](./Image/som1.png)

![核心板背面磁珠位置](./Image/som2.png)

## 测试与展示

### 上位机界面

以下为连接设备后的实际业务截图，使用同板 TX/RX 天线空口回环。文件图显示 40 MiB 文件收发完成；视频图显示摄像头采集画面与无线接收画面。语音图展示麦克风采集与无线接收波形，以及播放开启状态。

![40 MiB 文件自发自收完成](./Image/ui_files.png)

![摄像头视频自发自收](./Image/ui_video.png)

![麦克风采集与接收波形](./Image/ui_audio.png)

### 完整链路上板验证

测试使用同板 TX/RX 天线空口回环，天线间距约 1 cm，采样率 30.72 MSPS、符号率 7.68 Mbaud，开启 RRC、Gardner 与 Costas。主要载频为 2470 MHz，TX 衰减 10 dB，RX 使用慢速 AGC。当前源码默认启用 RRC、Gardner 和 Costas；下表分别记录协议工作线程测试与 EXE 界面测试。

```mermaid
flowchart LR
    A[PC 文件分片] --> B[UDP / RGMII]
    B --> C[DDR 完整帧队列]
    C --> D[DQPSK / TX RRC]
    D --> E[AD936x TX]
    E --> F[天线空口回环]
    F --> G[AD936x RX]
    G --> H[RX RRC / Costas / Gardner]
    H --> I[差分判决 / 解帧]
    I --> J[完整包缓存 / UDP 回传]
    J --> K[PC CRC / ACK / 文件哈希]
```

| 项目 | 实测结果 |
| --- | --- |
| 1 MiB 文件，协议工作线程 | 0.628 s，约 13.37 Mbit/s，1 次重传，文件哈希一致 |
| 40 MiB 文件，协议工作线程 | 22.74 s，约 14.75 Mbit/s，零重传、零应用 CRC 错误，文件哈希一致，CRED 超时为 0 |
| 40 MiB 文件，EXE 界面 | 23.94 s，发送端 14.02 Mbit/s，7 次重传，CRED 超时为 0；界面收发完成，尚未另行保存核对哈希 |
| 改频至 2410 / 2450 / 2470 MHz | 无需重载 FPGA，三次 256 KiB 文件均零重传、哈希一致 |
| 65537 Byte 文件，强制丢弃首次末包 ACK | 接收完成后仍能补 ACK，发送方正常结束 |
| 纯以太网双向回环 | 30000 个随机报文逐字节一致，零超时、零网卡错误 |
| 纯以太网长包，30 s | 299985 包，无序号缺口、无损坏载荷，网卡错误增量为 0 |

吞吐按有效文件字节数除以端到端耗时计算，单位为十进制 Mbit/s，包含协议等待和重传。界面状态和进度合并至约 10 Hz 刷新，协议额度与确认仍逐包处理；发送端和接收端的计时区间不同，两处速率不必完全相等。较早的长文件与末包 ACK 测试中，网卡错误计数和丢弃计数各增加 55；当前截图日志仍有应用 CRC 错误，不能据文件完成推断链路无误码。文件哈希一致说明端到端数据完整，不等同于物理链路无误码。同板近距离回环结果不代表独立设备或远距离通信性能；1 h 连续运行、BER、EVM 和通信距离尚未实测。

当前默认配置、GUI 与协议工作线程的对比见[默认配置验证记录](./docs/default_configuration_validation.md)；以太网专项测试及较早的原始结果见[硬件验证记录](./docs/hardware_validation_eth_rf.md)。

## 成品与外壳展示

`Struct/` 中提供底座、左右侧板等 SolidWorks 和 STL 文件，可作为外壳加工或二次设计的起点。

![成品展示 1](./Image/bare2.jpg)

![成品展示 2](./Image/bare.jpg)

![成品展示 3](./Image/struct_front.jpg)

![成品展示 4](./Image/shell3.jpg)

![成品展示 4](./Image/shell2.jpg)![成品展示5](./Image/shell1.jpg)

## 已知限制与后续工作

- RRC、Gardner 和 Costas 已联合上板验证；独立时钟、大频偏、多径、温度变化及长时间运行仍需继续测试。
- 当前无线数据通路未集成汉明等前向纠错编码；完整性校验和重传由应用层实现。空口帧尾 4 Byte 为预留字段。
- 长包测试仍有少量 CRC 错误、重传和网卡错误增量；尚未完成完整板级时序签核与仪器性能测量。
- 请以 `todo.md`、提交记录和源码注释作为最新开发状态的补充信息。

## 致谢

- Costas 环与 Gardner 定时同步的设计参考了 [FPGA_QPSK-modem](https://github.com/lauchinyuan/FPGA_QPSK-modem)。
- 以太网实现早期参考了 [Sipeed Tang Mega 示例](https://github.com/sipeed/TangMega-138K-example)。

感谢所有参与硬件、FPGA、固件、上位机测试和验证的成员。

## 问题反馈与开发

反馈问题时，请提供核心板型号、源码提交、FPGA 顶层参数、AD936x 配置、网络地址和复现步骤。涉及数据传输时，附上位机日志、包长、文件大小、吞吐和错误计数；涉及 RTL 时，附仿真日志或 ILA 波形。

## 联系方式

- 3207235590@qq.com
- conststrings@gmail.com
