# macOS 落地差异

读它，是因为脚本和文档都是照 Linux/Windows 写的，mac 上有三处会**静默错**，
不是报错 —— 报错反而好办。

mac 是这套部署里唯一没有真机数据的平台。下面凡是标"实测"的都来自 Windows/4090，
mac 上请照抄结论、自己确认数值。

## 先过这两条（不分平台）

1. **llama.cpp 有版本下限。** 投影层类型 `minicpm_ocr_1_0`、Jev 架构
   `openbmb-minicpm-ocr-jev`，旧版一个都不认识，启动报 `unknown projector type`
   / `unsupported decision model type`。实测可用下限是官方预编译 **`b12034`**。
2. **`--image-max-tokens 1024` 两个后端都要给。** 不设一张图能占 12 万 token。
   它管的是上下文不是加速器，Metal 一样会撑爆。
   **打包的 `start_*.sh` 不会传这个 flag**，mac 上要手工带或用完整命令。

## 三个静默错误

1. **`-mmdev` 干脆别写。** start 脚本里 GPU 走 `-ngl 99 -mmdev cuda --mmproj-offload`；
   macOS 没有 CUDA 所以 `cuda` 一定不对，而 `-mmdev` 期望的是 `--list-devices` 输出
   里的设备名，这个值在真机上连 `CUDA0` 都解析失败。**省掉这条 flag** —— 新版默认
   就把投影层放到可用加速器上，`--mmproj-offload` 也是默认行为。
   （若坚持指定：`OCR_MMDEV=metal` / `JEV_MMDEV=metal`。）
2. **`start_all.sh` 的 `listening()` 依赖 `ss`**，macOS 没有。原来的实现恒返回假，
   于是每次重跑都会再启一个后端抢同一个端口。skill 里已改成 `ss → lsof → /dev/tcp` 三级回落，
   但**如果你用的是旧版脚本，先确认已经有这个回落**，否则别用 `start_all.sh`。
3. **字体路径是 Linux 的 apt 路径。** 缺 CJK 字体不会报错，只会让 Jev 的渲染图变成空白方块，
   于是每个复核分数都是噪声但看起来是个数字 —— 这是本项目最难发现的一类故障。

## 二进制

- **推荐**：下预编译 `llama-b<ver>-bin-macos-arm64.zip`，本身就带 Metal。
- 要自己编：`cmake -B build -DGGML_METAL=ON -DCMAKE_BUILD_TYPE=Release && cmake --build build -j`
- 放到或软链到 `~/llama.cpp/build/bin/llama-server` —— 脚本硬编码这个路径。

## 字体

按序试：

```bash
ls /System/Library/Fonts/PingFang.ttc          # 多数中文 mac 有
brew install --cask font-noto-sans-cjk         # 落到 ~/Library/Fonts/
ls /System/Library/Fonts/STHeiti\ Light.ttc
```

找到哪个设哪个：`export CJK_FONT_PATH=...`。plan.sh 会按这个顺序自己找。

## 起三个进程

`start_*.sh` 缺 `--image-max-tokens`，且 `-c` 是硬编码的 8192（改不了）：

```bash
OCR_GPU=1 PORT=8080 bash scripts/start_ocr_server.sh &
```

注意默认 `-np 2`，而每槽上下文 = `-c ÷ -np` = `8192 ÷ 2` = 4096，刚好卡在实测下限。

更好的做法是别走脚本，敲完整命令（`-t` 用 plan.sh 打出来的值）：

```bash
~/llama.cpp/build/bin/llama-server \
  -m ~/models/minicpm-ocr/MiniCPM-OCR-1_0-Q8_0.gguf \
  --mmproj ~/models/minicpm-ocr/mmproj-model-f16-4x.gguf \
  --host 127.0.0.1 --port 8080 \
  -c 8192 -np 2 -cb -t 8 -ngl 99 --image-max-tokens 1024 \
  --metrics --slots --props --no-webui &
```

Jev 同构（`-c 8192 -np 2`、`--image-max-tokens 1024`、**不加 `--reranking`**），
网关：

```bash
HOST=0.0.0.0 PORT=8000 CJK_FONT_PATH=<字体> bash scripts/start_gateway.sh &
```

`-np` 和 `-c` 是一对：每槽上下文 = `-c ÷ -np`，4090 上实测 **不能低于 4096**，
否则长文档静默截断。`MAX_INFLIGHT` 取 OCR 的 `-np`（mac 上按你实际给的填）。

**不要跑 `scripts/expose_lan.sh`** —— 那是 netsh/powershell，纯 Windows 的。
macOS 上没有 NAT 要穿透，绑 `0.0.0.0` 就够了。同事开 `http://<mac的局域网IP>:8000/`。

## 自启动

`~/Library/LaunchAgents/com.ocr.service.plist`：

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>com.ocr.service</string>
  <key>ProgramArguments</key>
  <array><string>/bin/bash</string><string>/path/to/ocr-service/scripts/start_all.sh</string></array>
  <key>WorkingDirectory</key><string>/path/to/ocr-service</string>
  <key>EnvironmentVariables</key>
  <dict>
    <key>OCR_MMDEV</key><string>metal</string>
    <key>JEV_MMDEV</key><string>metal</string>
    <key>OCR_GPU</key><string>1</string>
    <key>JEV_GPU</key><string>1</string>
    <key>CJK_FONT_PATH</key><string>/System/Library/Fonts/PingFang.ttc</string>
  </dict>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>StandardOutPath</key><string>/tmp/ocr-service.log</string>
  <key>StandardErrorPath</key><string>/tmp/ocr-service.log</string>
</dict>
</plist>
```

`launchctl load ~/Library/LaunchAgents/com.ocr.service.plist`。

**LaunchAgent 只在登录后跑。** 要无人值守请用 LaunchDaemon（`/Library/LaunchDaemons/`）——
但那部分未经实测，先验证再承诺可用性。

## 未验证 / 你得上机确认的

- 上面字体三个候选哪个真存在（`ls` 一下，别猜）
- macOS 应用层防火墙是否拦 :8000 的局域网入站（可能要在"安全性与隐私"里放行）
- 上一节的 LaunchDaemon 路径

## 其他

- 线程：Apple Silicon 上 plan.sh 封顶 8，多给反而拖慢（能效核参与同步的代价）
- 统一内存没有"独立 VRAM"可读，所以 plan.sh 的 VRAM 检查在 mac 上不报，别当成 GPU 没生效
