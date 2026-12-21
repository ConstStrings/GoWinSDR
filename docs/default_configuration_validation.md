# 默认配置验证记录

## 配置与构建产物

使用 GW5AT-LV60 核心板、RTL8211F-CG 和 AD936x，默认启用 TX/RX RRC、Gardner 定时恢复、Costas 载波恢复及复数差分判决。采样率为 30.72 MSPS，符号率为 7.68 Mbaud。RRC 为 25 抽头、4 点/符号、滚降系数 0.25。

- [FPGA 位流](../FPGA/GoWinSDRv2/bitstream/GoWinSDRv2.fs)由当前源码默认参数构建，没有额外覆盖启用参数；工具为 Gowin V1.9.12.01。
- [位流构建清单](../FPGA/GoWinSDRv2/bitstream/build_manifest.json)记录源码与位流 SHA256；User Code 为 `0x00002F36`。当前位流已固化到外部 Flash，并通过读回校验及 JTAG 触发的 Flash 重载，重载后用户码为 `0x00002F36`；尚未执行物理断电重启验证。详见[固化记录](../FPGA/GoWinSDRv2/tests/results/default_configuration/flash_programming.json)。本次重载后 PC 有线网卡显示未连接，文件回环未完成。
- [上位机 EXE](../Software/exe/GoWinSDR.exe)及其[构建清单](../Software/exe/build_manifest.json)记录依赖、源码哈希与打包模块一致性。截图中的文件、视频业务使用音频重启修正前的 EXE；当前 EXE 的音频回调已修正，用户已补充新的音频运行截图；截图显示收发波形及播放开启状态。

默认配置 RTL 回归共 16 项运行通过，包括 RRC、Costas、差分判决、插值、额度反馈、DDR 队列、RF 回环、DDR 到 RF 回环及 Ethernet 帧处理。各次运行日志见[记录目录](../FPGA/GoWinSDRv2/tests/results/default_configuration/rtl)。9 组带噪声、频偏和采样偏差的联合测试见[基带联合验证](baseband_validation.md)。上位机共 13 项回归通过：11 项协议/显示刷新测试，2 项模拟音频设备测试。

| 实现检查 | 结果 |
| --- | --- |
| 逻辑资源 | 10548 / 59904（约 18%） |
| 寄存器 | 11402 / 60780（约 19%） |
| RF 数据域最高频率估计 | 50.325 MHz，工作频率 30.72 MHz |
| Ethernet RX / TX 域最高频率估计 | 126.133 / 127.115 MHz，工作频率 125 MHz |

频率来自布局布线报告的相应时钟域，不是整个系统的最高频率。工具仍报告跨域、复位与外部 I/O 相关告警，尚未完成板级时序签核。

## 文件空口回环

同一板卡的 TX、RX 各接天线，相距约 1 cm；载频 2470 MHz，TX1 衰减 10 dB，RX 使用慢速 AGC，射频带宽配置 18 MHz。PC 有线地址为 `192.168.3.3/24`，FPGA 为 `192.168.3.2`，UDP 端口均为 `32768`。测试无需打开 Wireshark。

| 运行方式 | 文件大小 | 耗时 | 有效吞吐 | 重传 / CRED 超时 | 完整性证据 |
| --- | --- | --- | --- | --- | --- |
| 协议工作线程，不显示 GUI | 1 MiB | 0.628 s | 13.37 Mbit/s | 1 / 0 | 收发 SHA256 一致 |
| 协议工作线程，不显示 GUI | 40 MiB | 22.745 s | 14.75 Mbit/s | 0 / 0 | 收发 SHA256 一致；应用 CRC 错误 0 |
| EXE 界面，第一次限频显示测试 | 40 MiB | 23.15 s | 14.49 Mbit/s | 9 / 0 | 界面收发完成，未另存核对哈希 |
| EXE 界面，用户提供的文件截图 | 40 MiB | 23.94 s | 14.02 Mbit/s | 7 / 0 | 界面收发完成，未另存核对哈希 |

1 MiB 和 40 MiB 协议工作线程摘要分别见[1 MiB 结果](../FPGA/GoWinSDRv2/tests/results/default_configuration/file_1m_summary.json)和[40 MiB 结果](../FPGA/GoWinSDRv2/tests/results/default_configuration/file_40m_summary.json)。摘要保留原始记录 SHA256，省略逐包发送与额度采样数组。40 MiB 收发文件 SHA256 均为：

```text
19abcb6e0d9a733148bb492d2a666e87e28eb4b9651180688a4f109500001286
```

吞吐计算为 `8 × 有效文件字节数 / 耗时 / 1e6`，单位为十进制 Mbit/s。GUI 发送端与接收端计时起止点不同；截图中的接收速率为 14.33 Mbit/s，不能将两处显示差异解释为链路带宽不同。文件完成依靠 CRC 校验和重传，不等于空口无误码；本次截图中仍可见 CRC 校验失败日志。

### GUI 吞吐的影响因素

相同位流与射频配置下，逐次向界面发送 CRED 状态和进度时，40 MiB GUI 测试耗时 45.46 s，实际吞吐约 7.38 Mbit/s。原界面以 `1024 × 1024` 为除数却标为 Mbps，显示值为 7.04；该单位问题与性能下降是两件事。

40 MiB 协议工作线程测试在约 22.74 s 内收到 203066 次 CRED 状态，相当于约 8900 次/秒。逐次发出 Qt 界面信号造成大量刷新任务。界面更新现合并至约 10 Hz，起始、完成及连接状态切换仍立即更新；额度账本、等待唤醒、ACK 与重传不受显示限频影响。限频后的两次 GUI 测试为 14.49 和 14.02 Mbit/s，接近无 GUI 的 14.75 Mbit/s。这些结果支持界面刷新是此前吞吐下降的主要因素，不能据此排除其他信道或负载下的性能限制。

## 语音与视频证据

用户提供的三张原始截图已直接保存到 `Image/`，未进行图像编辑。截图 SHA256 与读数摘要见[GUI 与主机测试记录](../FPGA/GoWinSDRv2/tests/results/default_configuration/gui_and_host_summary.json)。

- [文件截图](../Image/ui_files.png)：40 MiB 收发完成，发送速率 14.02 Mbit/s，重传 7 次，CRED 超时 0 次。
- [视频截图](../Image/ui_video.png)：显示实际摄像头采集与无线接收画面；尚未量化帧率、时延和丢帧率。
- [语音截图](../Image/ui_audio.png)：用户补充的音频运行截图，输入设备为 HUAWEI FreeBuds Pro 4；收发波形可见，发射和播放按钮均处于开启状态。当前可见日志未出现此前的只读缓存启动错误，但仍有应用 CRC 校验失败记录。截图不能证明无丢包，也不用于评价听感或音质。

此前的 `assignment destination is read-only` 音频错误可由“播放一个网络音频块 → 停止 → 再次播放”复现：`np.frombuffer(bytes)` 返回只读视图，原回调将其赋给重启时需要清零的缓存。当前实现保留独立可写缓存并复制数据。回归测试通过模拟设备连续启停三次验证该路径，同时检查空队列静音；不访问真实扬声器。修正后的运行截图已补充；实际听到回传声音及音质尚未取得用户文字确认。

## 范围与复现

在 `Software/python_SDR/` 安装项目依赖后运行 `python -m unittest discover -s tests -v`。FPGA 回归与构建命令见[测试说明](../FPGA/GoWinSDRv2/tests/README.md)；当前源码默认已启用 RRC 和 Costas。

上述上板结果限于同板、极近距离、有限时长回环，不代表独立设备或远距离性能。尚未实测 1 h 连续传输、BER、EVM、频谱、占用带宽及独立时钟下的稳定性。较早的 Ethernet 专项测试、末包 ACK 丢失测试及网卡错误计数见[硬件验证记录](hardware_validation_eth_rf.md)。
