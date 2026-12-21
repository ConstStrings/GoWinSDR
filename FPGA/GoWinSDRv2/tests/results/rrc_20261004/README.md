# RRC 联合验证记录（2026-10-04）

结论、限制及启用方式见仓库 `docs/rrc_validation_20261004.md`。本目录记录仿真与工具实现结果，不是板卡实测数据。

| 文件 | 内容 |
|---|---|
| `seed101.json`、`seed202.json`、`seed303.json` | 三个种子的长帧信道测试，每场景发送 16 帧、每帧 1033 字节 |
| `final_strict101.json` | 最终源码的八场景严格复测；对应 manifest 中全部源码 SHA-256 已与工作区核对一致 |
| `idle_prbs.json` | 修复空闲序列后的短帧联合测试 |
| `idle_prbs_phase45_trace.txt` | 45° 初相下的环路跟踪数据：cycle、Gardner wn、Gardner error、Costas frequency、Costas error、Costas phase |
| `burst.json` | 关闭空闲发送时的四个突发测试场景 |
| `bypass_ab101.json` | Costas 开启、RRC 旁路的 10 dB 对照 |
| `*_manifest.json` | 各次信道测试参数和源码指纹；诊断版本不能当作最终源码 |
| `before_rf_process.v.txt` | 本轮 RRC 修改前的 RF 处理模块备份，含先前已经完成的修复 |
| `coefficient_check.log` | 解析 RRC、原始系数文件和 RTL 常量的一致性及幅度界限检查 |
| `implementation.rpt.txt` | 最终 RRC+Costas 配置的高云布局布线资源报告 |
| `implementation_timing.html` | 同次实现的时序报告内容页 |

八个共同场景在三个种子下分别为 48/48 帧正确，每场景比较 396672 bit，未发现错误或截幅。10 dB 场景为 45/48 帧正确、3/396672 bit 错误。`seed101` 最初包含 10 dB 的严格运行返回失败，原因是该场景存在 2 个比特错误；随后 `final_strict101` 对八个无错场景单独严格复测通过。`seed303` 为测量运行，未传入严格模式，不能只根据进程退出码判断全部场景无错。

`conditional_ber` 的分母是成功对齐且可比较的载荷比特数，不能把缺失帧算成无误码。SNR 按每种配置实际 ADC 信号功率计算，RRC 与旁路对照不代表相同绝对噪声功率或相同板上发射功率。

## 未能归档的历史临时日志

以下运行已完成，结果已记录在验证说明中，但收尾复制时 Windows 返回访问被拒绝；申请读取权限后仍无法读取，故这些文件不在本目录内：

- `gowinsdr-channel-c0zsqr_j`：仅正确接通 FIR，保留旧空闲/训练序列的诊断。
- `gowinsdr-channel-84cqowsm`：仅替换帧前训练序列的诊断。
- `gowinsdr-channel-2_c4xrtt`：旧空闲序列的两帧诊断与环路跟踪。
- `gowinsdr-channel-dr45nuvn`：RRC 开启、Costas 关闭的诊断。
- `gowinsdr-regression-2bqdjqhz`：RRC+Costas 完整回归的 16 个运行场景。
- `gowinsdr-regression-wvywk5ln`：默认旁路配置完整回归的 16 个运行场景。

这些目录位于 `C:\Users\Const\AppData\Local\Temp`。不保证临时目录长期保留；复现命令和测试入口见上级 `tests/README.md`。本目录没有补造缺失日志。
