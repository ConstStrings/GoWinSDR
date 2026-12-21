# FPGA 与上位机验证

联合启用 RRC、Costas 与 Gardner 的条件、测试结果及原始 JSON 见[基带联合验证](../../../docs/baseband_validation.md)。

先执行 `python tests/check_ddr_config.py` 检查板载 DDR3 几何与 A14 连线。
本板使用 15 位行地址、10 位列地址、x16、200 MHz、1:4；Gowin IPC 中
`COL_ADDR=0` 表示 10 位。该检查核对几何参数、接口位宽和 A14 连接，
软件行为模型不能代替硬件配置检查。

在 `FPGA/GoWinSDRv2/` 目录运行，需要 Python 和 Vivado XSim；带噪信道测试另需 NumPy。以下示例中的工具路径需替换为本机安装位置，不需要连接 FPGA：

```powershell
python tests/run_regressions.py --vivado-bin "C:/path/to/Vivado/bin"
```

可用 `--only interpolate|credit|tx|ddr|loopback|system|ethernet|differential|costas|rrc` 单独运行一组。
脚本把源文件复制到新的临时目录，打印日志目录；不会覆盖工程的 `impl`。

| 测试 | 检查内容 |
|---|---|
| `tb_rrc` | 原始系数文件作为参考，3462 个定点样本；冲激、随机、插零、复位、尾迹和饱和 |
| `tb_costas` | 正弦表、49 组鉴相边界、缩放/饱和、复位/有效信号、积分限幅、21 组载波恢复场景 |
| `tb_differential_phase` | 1152 组相位、幅度、相邻符号相位差组合；包括坐标轴上的星座点 |
| `tb_interpolate` | 295 组有符号采样及变化的 μ，逐点比对 Farrow 定点参考 |
| `tb_credit` | 零额度恢复通知、快速更新时的字段一致性、空闲心跳 |
| `tb_tx_stream` | 64 字节对应 256 个有效符号；正常及流水线暂停两种情况 |
| `tb_ddr_queue` | 20 帧、10416 字节；短包、MTU、非对齐帧尾；命令和数据分别反压 |
| `tb_rf_loopback` | 每次 3 帧、3099 载荷字节；4 种采样延迟及连续帧 |
| `tb_system_loopback` | 实际 DDR 队列连接实际 RF 处理，控制器反压下恢复 3195 载荷字节 |
| `tb_ethernet_tx` | 不同 RX/TX 时钟，4 种 UDP 长度及 2 次 ARP；检查接收边界、地址快照、目的地址、IPv4 校验和、载荷、短帧填充及 Ethernet FCS |

注意：FIFO、乘法器、PLL、DDR 控制器和物理接口使用行为模型。乘法器流水延迟和 FIFO 读延迟按仓库内 IP 配置建模；这些测试不能替代厂商 IP 仿真、CDC 检查、布局布线时序或板上测试。上表的 RF 回归使用当前默认的 4 倍采样及启用的 RRC、Costas，在理想数字信道下运行；频偏、噪声及采样偏差由下节的带噪回环单独测试。

`run_regressions.py` 和隔离构建脚本默认沿用源码配置，RRC、Costas 已开启；`--rrc --costas` 可显式强制启用，重复指定不会报错。RRC 为本仓库可综合 RTL，不使用 `tb_tx_stream` 中旧 IP 的未启用占位模块。

上位机测试在 `Software/python_SDR` 目录另行运行：

```powershell
$env:PYTHONDONTWRITEBYTECODE='1'
python -m unittest discover -s tests -v
```

需要安装上位机本身依赖的 PyQt6、NumPy 和 sounddevice。共 13 项测试，其中 11 项覆盖 ACK 先于 CRED 到达、重传等待不占 ACK 锁、额度序号回绕、过期状态、丢失入口报文后的恢复、探测限速、LAN 模式、停止操作，以及显示刷新合并不延迟协议状态、起止进度仍可见。另外 2 项使用模拟音频设备检查只读网络数据下的连续播放重启、空队列静音与停止接收；不会打开真实音频设备。

真实顶层的隔离综合/布局布线（采用仓库中的 CST/SDC，关闭 GAO，SSPI 复用配置与原工程一致）：

```powershell
python tests/check_implementation.py --gowin-shell "C:/path/to/Gowin/IDE/bin/gw_sh.exe"
```

工具仍可能写入自身的全局缓存日志。脚本只检查流程是否完成，不把生成位流视作时序收敛；必须另外查看 `project.tr.html` 的 setup/hold 和跨域路径。

## 以太网引脚与硬件验证

`tb_ethernet_tx` 还会在 TX 状态译码中注入 50 ps 毛刺，检查 CRC 复位路径。
实际 IDDR、ODDR、IODELAY 原语的 TX 引脚测试使用高云仿真库，仅替换 PLL：

```powershell
python tests/check_rgmii_pins.py --gowin-ide "C:/path/to/Gowin/IDE" --vivado-bin "C:/path/to/Vivado/bin"
```

该测试检查 9、17、1033、1472 字节 UDP 载荷的物理 DDR 字节顺序和 FCS，不等同于板级时序验证。实际板卡延时扫描、无抓包工具收包、文件传输及其局限见 [硬件验证记录](../../../docs/hardware_validation_eth_rf.md)。

## 带噪声和定时偏差的收发回环

需要 NumPy。`tb_rf_channel` 先运行实际 TX RTL，把 DAC I/Q 保存下来；Python 只处理信道，再将采样逐点送入实际 RX RTL（含 Gardner 和 DQPSK 解帧）。不是用 Python 解调器代替 RTL。

```powershell
python tests/run_channel_tests.py --vivado-bin "C:/path/to/Vivado/bin"
python tests/run_channel_tests.py --vivado-bin "C:/path/to/Vivado/bin" --frames 16 --bytes 1033 --seed 101 --only snr20,snr15,phase45_snr20,phase45_snr15,cfo1000,snr20_ppm500,snr20_ppm_m500 --strict
python tests/run_channel_tests.py --vivado-bin "C:/path/to/Vivado/bin" --embedded-sync --only clean,snr20 --strict
python tests/run_channel_tests.py --vivado-bin "C:/path/to/Vivado/bin" --bad-length --only clean,snr20 --strict
```

- 噪声是独立 I/Q 高斯白噪声；SNR 指复数采样信号功率/噪声功率，不是 Eb/N0。先作线性分数延迟/采样率变换，再加噪声，最后量化并限幅为 12 bit。
- 默认扫描无噪声分数延迟、10/15/20/30 dB、±100/±500 ppm、45°/75° 相位旋转和 1 kHz 频偏。正 ppm 表示一个 RX 采样间隔跨越更多 TX 采样点。
- `--legacy-slicer` 选择先符号判决、后差分方式作 A/B 对照；帧处理逻辑保持不变。硬件等价开关为顶层 `DIFFERENTIAL_IQ_ENABLE=0`。默认 1 使用复数相邻符号差分。两种方式的低信噪比性能并不相同。
- `--strict` 要求选中用例全部合法帧逐字节正确；低 SNR 性能测量不要不加区分地使用这个选项。完整扫描默认只记录结果，不把信道造成的误码自动认定为 RTL 缺陷。
- 输出目录含 `manifest.json`（源码 SHA-256、参数）、`results.json`、各场景解帧事件和 NCO 步进轨迹。随机种子固定可复现。`first_good_sample` 是第一个正确帧的帧头检测采样位置，**不是定时环锁定时间**。
- BER 只统计成功对齐的完整帧，必须同时看 `matched`、`good` 和 `frame_error_rate`。`conditional_ber=null` 表示没有可比较载荷，不表示零误码。低噪声样本中零误码也不等于真实 BER 为零。

该测试仍不是硬件全系统签核：`run_channel_tests.py` 的独立测试台通过 `--rrc --costas` 选择完整链路；未传这两个选项时使用测试台的旁路对照配置，与工程源码默认值不同。FIFO/插值乘法器等厂商 IP 使用行为模型，Costas 使用与综合相同的 RTL 查表和混频器。不包含 PC 网络重传、实际 PHY、AD936x 模拟滤波、PA 非线性、多径或长期漂移模型。旁路测试见[数字信道报告](../../../docs/channel_validation_20261004.md)，载波恢复测试见[Costas 报告](../../../docs/costas_validation_20261004.md)。

通过 `--rrc` 开启 RRC；下文与 [RRC 报告](../../../docs/rrc_validation_20261004.md)说明联合启用 RRC/Costas 的测试配置。

## Costas 载波恢复

顶层及 `rf_process` 的 `COSTAS_ENABLE` 默认 1。置 0 可用于受控旁路对照；下列独立信道测试仍用 `--costas` 明确选择配置：

```powershell
python tests/run_regressions.py --vivado-bin "C:/path/to/Vivado/bin" --only costas
python tests/run_regressions.py --vivado-bin "C:/path/to/Vivado/bin" --costas --only loopback
python tests/run_regressions.py --vivado-bin "C:/path/to/Vivado/bin" --costas --only system
python tests/run_channel_tests.py --vivado-bin "C:/path/to/Vivado/bin" --costas --frames 16 --bytes 1033 --seed 101 --only snr15,phase45_snr15,snr20_ppm500,snr20_ppm_m500,cfo30000,cfo_m30000,cfo10000_snr20,cfo_m10000_snr20 --strict
python tests/check_implementation.py --gowin-shell "C:/path/to/Gowin/IDE/bin/gw_sh.exe" --costas
```

- 可重复使用种子 202、303；`--rx-gain 0.1` 测较弱输入（默认 0.5）。
- 频偏用例包含 `cfo_m1000`、`cfo10000`、`cfo_m10000`、`cfo30000`、`cfo_m30000`、`cfo10000_snr20`、`cfo_m10000_snr20` 及 ±50/±100 kHz 的 `cfo50000`、`cfo_m50000`、`cfo100000`、`cfo_m100000`。未指定 `--only` 时完整扫描含 10 dB 等性能探索用例，不保证全部无错。
- `carrier_estimate_hz`、`carrier_estimate_std_hz` 是后半段 NCO 频率字的均值/标准差，包含该段内的帧间空闲；不是锁定时间。`timing_trace` 第 4、5 列为频率字和鉴相误差。
- `--costas --strict` 除帧完整正确外，还要求频率估计均值与注入值之差不超过 250 Hz。独立单测另检查模 90° 残余相位 RMS，不能仅靠 DQPSK 解码正确证明 Costas 锁定。
- `--costas --legacy-slicer` 可用于固定判决方式的载波恢复 A/B 实验；并不改变工程 `DIFFERENTIAL_IQ_ENABLE=1` 默认值。

## RRC 成形与匹配滤波

源码默认及上板配置均为 `RRC_BYPASS_ENABLE=0`、`COSTAS_ENABLE=1`。RRC FIR 支持 4 点/符号、25 抽头、alpha=0.25、6 符号跨度。

```powershell
python tests/check_rrc_response.py
python tests/run_regressions.py --vivado-bin "C:/path/to/Vivado/bin" --only rrc
python tests/run_regressions.py --vivado-bin "C:/path/to/Vivado/bin" --rrc --costas
python tests/run_channel_tests.py --vivado-bin "C:/path/to/Vivado/bin" --rrc --costas --frames 16 --bytes 1033 --seed 101 --only snr15,phase45_snr15,snr20_ppm500,snr20_ppm_m500,cfo30000,cfo_m30000,cfo10000_snr20,cfo_m10000_snr20 --strict
python tests/run_channel_tests.py --vivado-bin "C:/path/to/Vivado/bin" --rrc --costas --burst --only clean,phase45_snr20,cfo10000,snr10
python tests/check_implementation.py --gowin-shell "C:/path/to/Gowin/IDE/bin/gw_sh.exe" --rrc --costas
```

- 种子 202、303 可重复长帧扫描；10 dB 有剩余误码，性能测量应单独执行 `--only snr10`，不假定严格无错。
- `--burst` 关闭帧间空闲发送，保留每次突发的 128 符号训练。`--rrc` 下空闲和训练采用 PRBS，矩形旁路保留原方式。
- TX 在符号 FIFO 后插零并滤波，RX 在 Costas 前匹配滤波。`tx_rrc_clipped_components` / `rx_rrc_clipped_components` 记录内部截幅；`--rrc --strict` 要求两者为零。ADC 截幅单独记录。
- 轨迹第 6 列为 Costas 的 32 bit 相位字。功率与每路噪声标准差保存为 `channel_signal_power`、`noise_sigma_per_component`。
- 相同 10 dB 表示相同采样 SNR，不是相同绝对噪声底。单位能量 RRC+插零的随机业务平均数字功率约比矩形重复低 6.02 dB；需上板重新核对功率，不能用本仿真直接宣称距离或实际吞吐提升。
