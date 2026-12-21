# 基带联合验证

## 配置与范围

实际 TX RTL → 数字信道模型 → 实际 RX RTL。启用发送 RRC 成形、接收 RRC 匹配滤波、Costas 载波恢复、Gardner 定时恢复与复数差分判决；采样率 30.72 MSPS、符号率 7.68 Mbaud。使用 Vivado XSim 2022.2，Python/NumPy 负责信道处理和结果统计。

测试参数为 `--rrc --costas --frames 16 --bytes 1033 --seed 101 --strict`，接收幅度系数为 0.5。RRC 为 25 抽头、滚降系数 0.25、4 点/符号；`TIMING_TRACK_ENABLE=1`、`DIFFERENTIAL_IQ_ENABLE=1`。信道分数延迟除无噪声基准为 0 外均为 0.37 个采样。SNR 指复数采样信号功率与噪声功率之比，不是 Eb/N0。

## 联合信道结果

| 场景 | 采样 SNR | 正确帧 / 发送帧 | 比较载荷中的错误 bit |
| --- | --- | --- | --- |
| 无噪声 | 不加噪声 | 16 / 16 | 0 |
| AWGN | 15 dB | 16 / 16 | 0 |
| 45°固定相位偏移 + AWGN | 15 dB | 16 / 16 | 0 |
| +500 ppm 采样率偏差 | 20 dB | 16 / 16 | 0 |
| −500 ppm 采样率偏差 | 20 dB | 16 / 16 | 0 |
| +30 kHz 载波频偏 | 30 dB | 16 / 16 | 0 |
| −30 kHz 载波频偏 | 30 dB | 16 / 16 | 0 |
| +10 kHz 载波频偏 | 20 dB | 16 / 16 | 0 |
| −10 kHz 载波频偏 | 20 dB | 16 / 16 | 0 |

每组比较 132224 bit，9 组共比较 1190016 bit。所有帧均完整对齐，未出现不完整帧或 RRC 内部截幅。Costas 在 ±30 kHz 注入场景中的后半段频率估计均值分别为 +29997.6 Hz 和 −30001.3 Hz；严格检查要求估计均值距注入频偏不超过 250 Hz。该统计用于检查载波跟踪，不作为锁定时间。

有限样本中未观察到载荷错误，不代表任意信道或长期运行下的 BER 为零。该测试不包含 AD936x 模拟前端、多径、实际以太网 PHY 或长期漂移；部分厂商 IP 使用行为模型。硬件结果另见[上板验证记录](hardware_validation_eth_rf.md)。

## RTL 与主机回归

源码默认启用 RRC/Costas 的 RTL 回归共 16 项运行通过：RRC、Costas、差分判决、Gardner 插值、CRED、TX 正常/暂停、DDR 正常/反压、RF 4 种采样延迟及连续帧、DDR 到 RF 系统回环和 Ethernet 帧处理。上位机 13 项回归通过，其中 11 项覆盖额度同步、超时恢复、确认/重传、显示刷新及文件完成状态，2 项覆盖只读网络音频数据的播放重启与空队列静音。音频回调使用模拟输出设备，不替代实际扬声器验证。

## 复现

在 `FPGA/GoWinSDRv2/` 目录运行，将工具路径替换为实际安装位置：

```powershell
python tests/run_regressions.py --vivado-bin "C:/path/to/Vivado/bin" --rrc --costas
python tests/run_channel_tests.py --vivado-bin "C:/path/to/Vivado/bin" --rrc --costas --frames 16 --bytes 1033 --seed 101 --only clean,snr15,phase45_snr15,snr20_ppm500,snr20_ppm_m500,cfo30000,cfo_m30000,cfo10000_snr20,cfo_m10000_snr20 --strict
```

在 `Software/python_SDR/` 目录运行 `python -m unittest discover -s tests -v` 检查主机协议。

原始结果：[信道结果](../FPGA/GoWinSDRv2/tests/results/joint_validation/channel_results.json)、[配置与源码哈希](../FPGA/GoWinSDRv2/tests/results/joint_validation/channel_manifest.json)、[回归摘要及日志索引](../FPGA/GoWinSDRv2/tests/results/joint_validation/summary.json)。
