# 上位机

`python_SDR/` 为 PyQt6 上位机源码，`exe/GoWinSDR.exe` 为对应的 Windows 可执行文件。源码哈希、依赖版本与 EXE 校验值见[构建清单](exe/build_manifest.json)。

在 `python_SDR/` 目录运行：

```powershell
pip install PyQt6 numpy pyserial sounddevice opencv-python
python main.py
```

重新打包时，在同一目录安装 `pyinstaller`，运行：

```powershell
python -m PyInstaller --noconfirm --distpath ../exe --workpath build main.spec
```

输出为 `exe/GoWinSDR.exe`。修改源码后需重新构建。

界面提供 STM32 串口配置、AD936x 参数管理、UDP 通信、FPGA 接纳额度状态、文件与文本收发、实时音视频、IoT 状态和温度/风扇控制。文件分片使用 CRC32、确认和选择重传；实时媒体优先降低时延。

- 串口：115200 bit/s，8N1，命令以换行结束。
- FPGA：`192.168.3.2:32768`。
- PC 有线地址示例：`192.168.3.3/24`，UDP 监听端口 `32768`。
- 网络路由、基带配置和通信协议见[项目说明](../README.MD#快速开始)。

协议回归在同一目录运行：

```powershell
python -m unittest discover -s tests -v
```

# Host application

`python_SDR/` contains the PyQt6 source; `exe/GoWinSDR.exe` is the corresponding Windows binary. Source hashes, dependencies, and the EXE checksum are in the [build manifest](exe/build_manifest.json). Use the source for development and rebuild the executable after changes.

From `python_SDR/`, install the dependencies and run `python main.py` as shown above. The GUI provides STM32 serial control, AD936x parameters, UDP transport, FPGA admission-credit status, file/text transfer, real-time media, IoT status, and temperature/fan controls. File transfer uses CRC32, acknowledgements, and selective repeat.

Use 115200 bit/s, 8N1, with newline-terminated serial commands. The FPGA endpoint is `192.168.3.2:32768`; the example PC wired address is `192.168.3.3/24` with UDP port `32768`. See the [project guide](../README_EN.MD#quick-start) for network and baseband setup. Run host protocol tests with `python -m unittest discover -s tests -v`.
