# GoWinSDRv2 上板验证记录

主要故障为 Ethernet CRC 异步复位毛刺、RGMII 时序边界、DDR 地址配置错误，以及上位机完成文件后的重传确认错误。大量文件损坏和降速的主要缓存故障已修复；长包测试仍有少量错误，不能宣称零误码或长期验证已完成。

## 条件

GW5AT-LV60、RTL8211F-CG，Tang Mega 60K 板载 x16 DDR3。TX/RX 各接天线，用户确认间距约 1 cm。主要测试为 2470 MHz、30.72 MHz 采样、7.68 Msymbol/s、TX 衰减 10 dB、RX 慢速 AGC，启用 RRC、Gardner 和 Costas。

PC 有线接口为192.168.3.3/24，板卡为192.168.3.2:32768，并配置到板卡的有线 /32 路由。系统重启后已恢复临时网络。最终业务测试关闭 Wireshark，不打开 Npcap 句柄。上述历史测试未烧写 STM32 固件及外部 Flash。

## 故障及修改

### Ethernet 与 RGMII

CRC 原异步复位包含 tx_state == TX_PREAMBLE 的组合译码，状态 3→4 时可能产生复位毛刺。改为寄存 crc_frame_reset，避免组合状态译码直接驱动异步复位。回传上一帧内部 CRC 低16位，独立重算捕获数据：

| 配置 | 相邻报文对 | 匹配完整帧 CRC | 匹配跳过前13 Byte后的 CRC |
|---|---:|---:|---:|
| 修复前 | 2997 | 0 | 2991 |
| 修复后 | 9998 | 9979 | 0 |

计算包含位反射、取反转换。少数不匹配样本可能含捕获丢失；该表不等同于所有帧完整 FCS 验证。注入相同50 ps译码毛刺的仿真中，旧路径失败、修复路径通过。

RX 数据/控制采用96 tap IODELAY。TX 使用 ODDR 转发时钟并分离内部 user_tx_clk；实扫转发时钟8～32 tap区间连续收包，最终采用16 tap，数据0 tap。增加约41.9 ms启动复位保持，保留AD936x外部物理复位控制。

此前 Wireshark 依赖符合正常网卡过滤坏 FCS、抓包模式行为变化的现象；捕获中包含目的 MAC 正确的单播包，不能简单归因为 Windows 拦截广播。

### DDR 地址别名和串帧

157个坏包中，146个包含其他业务分片的完整数据片段；111个坏包的首错位置与16 Byte DDR用户字边界对齐。此前将这些错误笼统归为“空口错误”应予更正，它们包含明确的缓存串帧。

官方 IP 参数接口确认原列地址为11位，实际应为10位。错误配置产生与2 KiB地址重叠相符的数据覆盖。重新生成 IP 时唯一配置变化是 COL_ADDR=1→0（IPC菜单索引，对应11→10位），保留15位行地址、200 MHz、1:4、128 bit用户接口和其余参数。[高云地址映射说明](https://cdn.gowinsemi.com.cn/IPUG281E.pdf)、[板卡规格](https://wiki.sipeed.com/hardware/en/tang/tang-mega-60k/mega-60k.html)。

同时补齐原顶层截掉的 A14：顶层及队列地址输出改为15位，A14连接D1；用户地址改为新 IP 的29位。环形队列仍使用256 MiB地址空间。新增 tests/check_ddr_config.py 检查几何、总线宽度及A14连接。

### 上位机

文件接收完成后立即清空窗口，会使末包重传无法再次获得ACK；重复文件头还可能重置接收内容。修复后保留已完成文件的接收窗口，直到新文件头到达；相同文件头只重新确认。UDP started 信号移至成功绑定套接字后发出。

## 结果

文件成功要求哈希一致且发送方成功结束。吞吐采用十进制 Mbit/s，包含协议等待和重传。

| 测试 | 结果 |
|---|---|
| 重启后旧DDR，256 KiB | 230次重传、144个应用CRC错误；1.34 Mbit/s |
| 地址修复后，256 KiB | 哈希一致，0重传、0应用CRC错误、0 CRED超时；14.52 Mbit/s |
| 修复后，1 MiB | 哈希一致，1次重传、1个应用CRC错误；13.60 Mbit/s |
| 修复后，40 MiB | 跨32 MiB地址范围，哈希一致；52次重传、24个应用CRC错误、0 CRED超时；24.35 s，13.78 Mbit/s |
| 65537 Byte，强制丢首次末包ACK | 哈希一致，补ACK后发送成功；仅1次预期重传 |
| 不重载FPGA，改到2410/2450/2470 MHz | 三次256 KiB均哈希一致、0重传、0应用CRC错误、0 CRED超时；14.42/14.51/14.57 Mbit/s |
| 纯Ethernet长包，16 tap，30 s | 299985包，无序号缺口、无损坏载荷，网卡错误增量0 |
| 纯Ethernet双向回环 | 30000个随机报文逐字节一致，零超时、零网卡错误；覆盖9/17/1033/1472 Byte |

40 MiB及末包ACK测试合计，网卡错误和丢弃计数均增加55，故不能宣称最终完整链路所有负载下网口零错误。仍需继续验证接口裕量、线缆、温度和长期运行。此次未完成1 h测试，不报告仪器实测BER/EVM、灵敏度或距离。

临时I/Q采集显示：中等固定增益下未见ADC削顶，Gardner输出间隔为4个采样，发送缓存断流标志未置位。该结果不证明所有信道条件。未经证明有益的自动复位和TX_FRAME实验未加入生产工程。

## 复现与交付状态

测试记录、历史失败样本及构建清单在[硬件验证目录](../FPGA/GoWinSDRv2/tests/results/hardware_eth_rf)。旧配置记录用于对照，不作为修复后结论。

在 FPGA/GoWinSDRv2 下运行：

```powershell
python tests/check_ddr_config.py
python tests/run_regressions.py --vivado-bin D:/Program/Vivado22/Vivado/2022.2/bin --rrc --costas
python tests/check_rgmii_pins.py --gowin-ide D:/Program/Gowin/Gowin_V1.9.12.01_x64/IDE --vivado-bin D:/Program/Vivado22/Vivado/2022.2/bin
python tests/check_implementation.py --gowin-shell D:/Program/Gowin/Gowin_V1.9.12.01_x64/IDE/bin/gw_sh.exe --rrc --costas
```

当前源码默认启用 RRC 和 Costas；本文保留此前验证的数据。默认配置的新位流及 GUI 对照结果见 [默认配置验证](default_configuration_validation.md)。上位机当前 13 项自动回归通过，其中 2 项为模拟音频设备测试；实际 I/O 原语仿真通过 4 种包长字节次序及 FCS 检查。行为模型不替代真实 DDR PHY。

最终位流 User Code 为0x00002F36，对应board_ddr_col10_a14。布局布线报告RF域Fmax 50.325 MHz，Ethernet RX/TX为126.133/127.115 MHz；仍有跨域复位告警及需板级核对的外部约束，不能称为完整时序签核。

板上恢复为TX/RX 2470 MHz、TX衰减10 dB、慢速AGC。本文历史测试采用 SRAM 临时下载；当前位流已固化到外部 Flash，见[固化记录](../FPGA/GoWinSDRv2/tests/results/default_configuration/flash_programming.json)。本文历史业务测试使用 Python 源码；当前 Windows EXE 及源码哈希见 `Software/exe/build_manifest.json`。
