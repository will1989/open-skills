# Linux（含 WSL）落地差异

读它，是因为 Linux 是这套东西的默认形态，而 WSL 又是唯一一个
**同事访问不到 127.0.0.1 的 Linux**。两者差别只有最后一步，但那一步错了就是
"我这边都好，他们都说打不开"。

## 判断是哪一种

```bash
grep -qi microsoft /proc/version && echo WSL || echo native
```

## GPU 上真正决定能不能跑的几条

Linux 上 GPU 形态**不是在 Windows 之外有另一套答案**，是同一套：这些都来自真机
4090 实测（`docs/MiniCPM-OCR_DEPLOYMENT.md`，文档带真实主机名和内网 IP，
**读数值别抄地址**），完整版在 SKILL.md 同名小节。

1. **llama.cpp 有版本下限**：投影层 `minicpm_ocr_1_0`、Jev 架构
   `openbmb-minicpm-ocr-jev`，旧版不认识，启动报 `unknown projector type` /
   `unsupported decision model type`。实测可用下限是官方预编译 **`b12034`**。
   这条最先查 —— 它长得像权重坏了，是丢一个下午最贵的方式。
2. **`--image-max-tokens 1024` 两个后端都要**：不设一张图占 12 万 token，
   上下文和显存一起爆。它管的是上下文，跟 CPU/GPU 无关。
3. **`-c` 是被 `-np` 均分的**：每槽 = `-c ÷ -np`，实测**不能低于 4096**。
   `-np 8 -c 8192` 每槽只剩 1024，长文档静默截断 —— 单张测试照样过，
   一并发才丢字段，很容易误判成模型退化。实测 OCR `-c 24576 -np 4`（6144/槽）、
   Jev `-c 8192 -np 2`（4096/槽）。
4. **`MAX_INFLIGHT` 取 OCR 的 `-np`**（实测 4）。真机那份网关还有
   `QUEUE_WAIT_MS` / `OCR_CONCURRENCY` / `JEV_CONCURRENCY`，**本仓库没有**，
   满了是立即 429。
5. **不要写 `-mmdev`**（期望 `--list-devices` 的设备名，`cuda` 在所有现代构建上
   都 `invalid device: cuda`）；`--mmproj-offload` 已是默认。
6. **Jev 是 decision model**：`/v1/chat/completions` 501，`--reranking` 崩进程，
   只有 `POST /v1/systemone` + 两张图能用。

**打包的 `start_*.sh` 落后于这份清单**（硬编码 `-c 8192`、带 `-mmdev` /
`--mmproj-offload`、不传 `--image-max-tokens`），所以 GPU 机器上直接敲：

```bash
llama-server \
  -m ~/models/minicpm-ocr/MiniCPM-OCR-1_0-Q8_0.gguf \
  --mmproj ~/models/minicpm-ocr/mmproj-model-f16-4x.gguf \
  --host 127.0.0.1 --port 8080 \
  -c 24576 -np 4 -cb -t "$THREADS" -ngl 99 --image-max-tokens 1024 \
  --metrics --slots --props --no-webui &
```

Jev 同构换成 `-c 8192 -np 2`（不加 `--reranking`、不加 `--jinja`）。
`--metrics --slots --props` 要带，否则 `/slots`、`/props` 全是 404，
`doctor.sh` §4 就没法报每槽上下文。网关 `MAX_INFLIGHT=4`。

## 都一样的部分

| 项 | 做法 |
|---|---|
| llama-server | **优先下官方预编译 `b12034`+**（比自己编省得多，见上）；要自己编就 `cmake -B build -DGGML_CUDA=ON -DCMAKE_BUILD_TYPE=Release && cmake --build build -j$(nproc)`；`llama-server --list-devices` 必须出现 `CUDA0` |
| 中文字体 | `sudo apt install -y fonts-noto-cjk`，路径 `/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc` |
| Python | `python3 -m venv .venv && .venv/bin/pip install -r requirements.txt` |
| 网关绑定 | `HOST=0.0.0.0`（默认值 `127.0.0.1` 只给本机） |
| 自启动 | systemd，见下 |

**先确认二进制真带 CUDA**：`llama-server --version` 输出里没有 CUDA 字样就是 CPU 构建，
`GPU=1` 会被静默忽略 —— 表现为"开了 GPU 但没变快"，很难往这个方向想。

## systemd 单元

`/etc/systemd/system/ocr-backend.service`：

```ini
[Unit]
Description=MiniCPM-OCR backend
After=network-online.target

[Service]
Type=simple
Environment=BIN=/opt/llama.cpp/build/bin/llama-server
Environment=MODEL_DIR=/data/models/minicpm-ocr
Environment=PORT=8080
Environment=OCR_GPU=1
Environment=THREADS=8
ExecStart=/srv/ocr-service/scripts/start_ocr_server.sh
Restart=on-failure

[Install]
WantedBy=multi-user.target
```

> `start_ocr_server.sh` 少了 `--image-max-tokens`、`-c` 又是硬编码 8192，
> **GPU 机器上别让它当长期答案**：要么把上面那节的手工命令写进 `ExecStart`
> （一堆 `Environment=` 配一条完整 `ExecStart=`），要么先去改脚本。
> 两种都行，但要说清楚你用了哪种 —— 否则下次换机器又踩一遍。

`/etc/systemd/system/ocr-gateway.service` 关键点（其余同构）：

```ini
Environment=HOST=0.0.0.0
Environment=PORT=8000
Environment=OCR_BACKEND_URL=http://127.0.0.1:8080
Environment=JEV_BACKEND_URL=http://127.0.0.1:8081
Environment=REGISTRY_PATH=/srv/ocr-service/task_registry.yaml
Environment=CJK_FONT_PATH=/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc
Environment=MAX_INFLIGHT=4
ExecStart=/srv/ocr-service/.venv/bin/python -m uvicorn ocr_service.entrypoint:app \
  --host 0.0.0.0 --port 8000 --workers 1
```

`MAX_INFLIGHT` 取 OCR 后端的 `-np`（`-np 4` 就写 4）；见上一节。

`systemctl enable --now ocr-backend jev-backend ocr-gateway`。

**`After=` 只排了进程启动顺序，没排模型加载。** 两个后端各要几十秒才回答 `/health`；
网关起来得早，所以开机后头一两分钟调用会失败 —— 这是预期的，不是故障，
让调用方退避重试即可。别为了消除它去加 sleep，那只会把重启变慢。

## WSL 专属：发布到办公网

WSL2 在自己的 NAT 后面（VM 拿到的是私有地址 `<WSL_IP>`，宿主 vSwitch 是另一个私有段），
同事连的是**宿主**地址。网关绑 0.0.0.0 也救不了。靠 Windows 端两条东西打通：

```powershell
netsh interface portproxy add v4tov4 `
  listenaddress=<宿主LAN地址> listenport=8000 connectaddress=<WSL_IP> connectport=8000
New-NetFirewallRule -DisplayName "MiniCPM-OCR Gateway (TCP 8000)" -Direction Inbound `
  -Protocol TCP -LocalPort 8000 -RemoteAddress <办公网段>/24 -Action Allow -Profile Any
```

`scripts/expose_lan.sh` 就是干这个的（先 delete 再 add，所以可重复跑）。
它**在 WSL 里通过 netsh.exe / powershell.exe 调宿主**，所以必须在 WSL 内执行，
不是开个 PowerShell 窗口。`LAN_IP` 和 `SUBNET` 都不填时它会自己探测，
`SUBNET` 默认取宿主所在 /24。

两件事它扛不住，必须重跑：宿主重启或 `wsl --shutdown`（VM IP 重新分配，旧规则指向死地址）、
宿主换了网段。所以要么每次登录跑一次，要么挂计划任务。

## WSL 上的磁盘

`/mnt/c`、`/mnt/f` 是 9p/drvfs 挂载，读几 GB 的 gguf 慢且不稳。
**权重放发行版自己的 ext4（如 `~/models/`）**，不要用 Windows 路径。
`MODEL_DIR` 是唯一需要改的变量。

## 纯 CPU 的 Linux

`--mode cpu` 即可。注意 `-t` 给满核（plan.sh 就是这么定的），
单次调用约 2–3 分钟，页面上的"约 2 分钟"文案是照这个写的——
真上了 GPU 要把 `MAX_INFLIGHT` 调到 OCR 的 `-np` 并把文案一起改掉，别只改一边。

CPU 模式下上面那六条里只有两条还咬人：`--image-max-tokens` 照样必须给
（撑爆的是上下文不是显存），llama.cpp 版本下限也一样 ——
**起不来是不分模式的**。`-c`/`-np`、`-mmdev` 那几条只在 GPU 上才显形。
