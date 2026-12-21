# Costas 测试归档（2026-10-04）

说明与结论：项目 `docs/costas_validation_20261004.md`。这里的成功均为仿真或工具实现结果，不是板上测试。

| 文件前缀 | 内容 |
|---|---|
| strict_seed101 | 15 个长帧场景，16×1033 字节 |
| strict_seed202 / strict_seed303 | 各 8 个长帧场景，16×1033 字节 |
| first_sweep | 初轮 8 个场景，含失败的 10 dB 测量 |
| legacy_on / legacy_bypass | 固定旧符号判决，仅改变 Costas 开关；不是旧 Costas 实现对照 |
| weak_gain | 输入增益 0.1，6 个场景 |
| extended_cfo | ±50 kHz、±100 kHz |
| final_strict | 最终源码，4 个短帧场景；帧正确并检查估频均值误差 ≤250 Hz |
| costas_unit.log | 独立 RTL：查表、鉴相、混频、限幅、复位/有效信号、21 个载波场景 |
| regression_* | 全部 15 个回归运行日志，RF 链路保持旁路默认；Costas 独立单测实际运行 |
| enabled_loopback_* / enabled_system.log | 明确开启 Costas 的 RF/DDR→RF 回归 |
| before_rf_costas_*.v.txt | 修改前的两个 Costas 文件，仅用于代码/算术追溯 |
| implementation.rpt.txt / implementation_timing.html | 启用 Costas 的隔离高云构建资源与完整时序内容页 |

每个信道结果的同名 `_manifest.json` 保存种子、参数与 RTL/TB 的 SHA-256。默认增益 0.5，弱输入测量为 0.1。中途只给 `rf_process.v` 增加过开关注释，指纹因此变化，Costas 运算 RTL 从初轮到最终复测未改变。

早期长帧 `--strict` 只断言帧正确；对应 JSON 的估频结果已经记录并核查。最终脚本增加估频误差断言，`final_strict` 在该断言下再次通过。21 个独立载波场景始终同时验证估频与残余相位。

未归档大体积 I/Q 文本与波形；可按 tests/README.md 用固定种子重建。BER 为成功对齐完整帧的条件统计，需同时检查发送/正确帧数和 FER；没有可比较帧时 BER=null，不是零错误。报告不将有限样本零误码外推为真实 BER=0。
