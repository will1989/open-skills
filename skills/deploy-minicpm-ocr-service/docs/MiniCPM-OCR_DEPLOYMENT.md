# MiniCPM-OCR 服务 · 部署手册（OCR-GPU-01）

> **脱敏说明（公开仓库）**：`OCR-GPU-01` 为示例主机名；
> `192.0.2.0/24`、`198.51.100.0/24`、`203.0.113.0/24` 均为 RFC 5737 文档示例网段，
> **不可路由，也不是任何真实环境的地址**；`C:\Users\<user>\` 与 `/home/<user>/` 为占位路径。
> 文中的硬件规格与性能数字来自一次历史实测，仅供参数选型参考。
> 部署到真实机器时，按 §17 移植清单把示例地址换成自己的主机 IP 与办公网段；
> **禁止把真实内网地址、主机名或本地用户名写进公开仓库**。

面向**运维**。从一台空机器到可对外提供服务，按顺序做即可。

本文主目标是 **OCR-GPU-01**（Windows 11 + RTX 4090）。在此之前服务跑在一台
WSL2 / 纯 CPU 的开发机上作为验证环境，两者差异会明确标出——**§A 那部分是
现在已经在跑的环境，如果你只需要维护它，直接跳到那里。**

> **要迁到另一台服务器？** 直接看 **§17 移植清单**——那里把「哪些是这台机器
> 特有的、必须改」逐项列了出来，照着改一遍即可，不用重读全文。

| 文档 | 面向 | 在哪 |
|---|---|---|
| **本文档** | **运维** | `DEPLOYMENT.md` |
| 接入文档（体验 + 文档站点） | 接入方开发者 | 服务自带，`http://<host>:8000/guide` |
| API 参考（Swagger） | 接入方开发者 | 服务自带，`http://<host>:8000/docs` |
| 异步任务系统设计 | 架构决策留档 | `D:\ocr-service\docs\async-jobs-design.md`（**未实施**） |
| 服务启停脚本 | 运维日常 | `MiniCPM-OCR-Service.bat` / `.ps1`（见 §10.8） |

> 早期版本这里列的 `docs/USAGE.md` / `docs/INTEGRATION.md` / `docs/jev-calibration.md`
> **在仓库里并不存在**，接入文档实际由服务自己提供（网关的 `/guide` 页面）。
> 已按实际情况更正，避免有人去找不存在的文件。
> 复核阈值（`jev_margin`）的说明并入了本文 §14.4。

---

## 0. 结论先行：这台机器够不够

| 项目 | OCR-GPU-01 | 需求 | 判定 |
|---|---|---|---|
| GPU | RTX 4090 24 GB（服务加载后占 17.6 GB） | 权重 ~4.4 GB + KV cache | ✅ 够，余量充足 |
| CPU | Ryzen 9 9950X 16C/32T | 预处理 / 批处理 | ✅ 过剩 |
| 内存 | 128 GB | ~8 GB | ✅ 过剩 |
| 磁盘 | C: 剩 82 GB、D: 剩 191 GB（实测） | ~10 GB | ✅ 充足 |
| 真实瓶颈 | —— | —— | **CPU 时代的分钟级延迟不存在了。4090 上实测单次 P50 ≈ 2.7 s，并发 4 约 5 s** |

**唯一需要注意的硬件风险是 C 盘。** Python、CUDA 工具链、llama.cpp 源码、
模型权重、日志全部默认往 C 盘写。**本文所有路径强制 D 盘**，见 §2。
（本机 C 盘实测剩 82 GB，不构成风险。）

> 关于 GPU 共存：4090 上日常还跑着桌面程序（Chrome / LM Studio 等，合计约
> 5 GB）。本服务加载后总计约 17.6 GB，实测共存无问题，但**没有余量再跑一个
> 大模型**。要跑别的模型时先停本服务。

---

## 0.1 本次部署踩过的坑（先读这段能省两小时）

按踩坑代价排序，都是从"服务起不来"倒查出来的：

1. **llama.cpp 版本必须够新。** MiniCPM-OCR 的 mmproj 投影层类型是
   `minicpm_ocr_1_0`，Jev 的模型架构是 `openbmb-minicpm-ocr-jev`。**旧版
   llama.cpp 完全不认识这两个字符串**，报 `unknown projector type` /
   `unsupported decision model type`。本机 8 个旧二进制全部不支持。
   最终用官方预编译 `b12034`。→ §5.2
2. **Jev 是 decision model，不是 chat model。** `/v1/chat/completions` 会 501，
   加 `--reranking` 进程直接崩（`GGML_ASSERT`），`/v1/embeddings` 能返回但
   分数不随输入变化。唯一正确的入口是 `POST /v1/systemone`，且**必须给两张图**。
   → §10.9
3. **`-c` 是被 `-np` 均分的。** 只加 `-np` 不加 `-c`，每槽上下文会被摊薄到
   截断长文档。实测 `-np 8 -c 8192` 每槽只剩 1024。→ §9.1
4. **`--image-max-tokens` 不设会撑爆上下文。** 一张图能占 12 万 token。
   → §7
5. **`-mmdev cuda` 这个 flag 在本机所有二进制上都解析失败**，去掉即可
   （新版默认就把投影层放 GPU）。→ §7
6. **PowerShell 脚本要存成 UTF-8 with BOM**，否则 5.1 下中文全乱，报一堆
   "字符串缺少终止符""缺少右 }"。→ §10.8
7. **`nssm set AppEnvironmentExtra` 多条调用会互相覆盖**，多个变量要空格分隔
   写在同一条命令里。→ §10.4
8. **改 `webui.py` 后必须重启网关**，HTML 是 import 时读进内存的常量。→ §14.2

---

## 1. 部署后的形态

```
                         OCR-GPU-01 (Windows 11, 192.0.2.10)
  ┌───────────────────────────────────────────────────────────┐
  │  :8000  MiniCPM-OCR-Gateway   (NSSM, Python/uvicorn)      │  ← 对外唯一入口
  │     │                                                     │
  │     │   限流: MAX_INFLIGHT=10, 排队 QUEUE_WAIT_MS=3000     │
  │     │   批量: POST /ocr/batch（单批 ≤20，不触发 429）      │
  │     ├──> :8080  llama-server  OCR  (NSSM) -np 4 -c 24576  │
  │     └──> :8081  llama-server  Jev  (NSSM) -np 2 -c 8192   │
  └───────────────────────────────────────────────────────────┘
        三个 Windows 服务，启动顺序：OCR → Jev → Gateway
```

| 服务名 | 端口 | 进程 | 是否对外 |
|---|---|---|---|
| `MiniCPM-OCR-Server` | 8080 | `llama-server.exe` | 否，仅 127.0.0.1 |
| `MiniCPM-OCR-Jev-Server` | 8081 | `llama-server.exe` | 否，仅 127.0.0.1 |
| `MiniCPM-OCR-Gateway` | 8000 | `python.exe -m uvicorn` | **是** |

一个模型一个进程。llama.cpp 一个 server 只能绑一个模型，这是硬约束。

对外只有 `:8000` 一个端口，体验站点和文档站点都挂在它上面（`/` 和 `/guide`），
所以只有一条防火墙规则、一个可能填错的 URL。

---

## 2. 目录规划（全部在 D 盘）

```powershell
$Root = "D:\ocr-service"          # 代码
$Model= "D:\models"               # 权重，~4.4 GB
$Log  = "D:\ocr-service\logs"
New-Item -ItemType Directory -Force -Path $Root,$Model,"$Model\minicpm-ocr","$Model\minicpm-ocr-jev",$Log
```

| 路径 | 内容 | 体积 |
|---|---|---|
| `D:\ocr-service\src\ocr_service\` | 网关源码（含 `webui.py` 两个站点页面） | ~60 KB |
| `D:\ocr-service\task_registry.yaml` | 任务配置（提示词 / schema / 阈值） | 4 KB |
| `D:\ocr-service\.venv\` | Python 3.13 虚拟环境 | ~200 MB |
| `D:\models\minicpm-ocr\` | MiniCPM-OCR-1.0 Q8_0 + mmproj | ~1.6 GB |
| `D:\models\minicpm-ocr-jev\` | MiniCPM-OCR-Jev Q8_0 + mmproj | ~2.7 GB |
| `D:\llama.cpp\bin-b12034\` | llama.cpp 预编译产物（**本次用这个**） | ~280 MB |
| `D:\Tools\nssm-2.24\win64\nssm.exe` | NSSM 服务管理器 | 300 KB |
| `D:\ocr-service\logs\` | 三个服务的日志 | 增长（已配 100 MB 轮转） |
| `C:\Users\<user>\Desktop\MiniCPM-OCR-Service.*` | 桌面启停脚本 | 6 KB |

> §5.1 的源码编译产物在 `D:\llama.cpp\build\`，**本次部署没用**（旧版本不支持
> 这两个模型，见 §5.2）。可以留着，也可以删掉腾空间。

**磁盘水位检查（做完每一步都跑一次）：**

```powershell
Get-PSDrive C,D | Select-Object Name,@{n='FreeGB';e={[math]::Round($_.Free/1GB,1)}}
```

C 盘剩余 < 10 GB 时立刻停手排查——不要等到某一步报 "disk full" 才发现
有东西写到了 C 盘。**尤其注意：默认 `%TEMP%`、`pip` 缓存、`$HOME\.cache`
都在 C 盘，见 §3.2。**

---

## 3. 前置条件

### 3.1 显卡

```powershell
nvidia-smi
```

确认驱动版本（当前 610.88）与 CUDA Runtime 版本。**如果上面还跑着 qwen3.8:27b
或其他模型，先停掉**——本服务需要独占显存：

```powershell
# 找出占用显存的进程
nvidia-smi --query-compute-apps=pid,used_memory --format=csv
# 停掉 Ollama / 其他推理服务的 Windows 服务后再次确认接近 0 MB 占用
nvidia-smi --query-gpu=memory.used,memory.total --format=csv
```

目标：部署前显存占用 < 1 GB。

### 3.2 网络与代理

权重从 `hf-mirror.com` 拉取（**不要用 huggingface.co，构建机连不通**）。

```powershell
curl.exe -sI https://hf-mirror.com/openbmb/MiniCPM-OCR-1.0-gguf/resolve/main/README.md
# 期望：HTTP/1.1 200 或 302
```

若公司网络需要代理：

```powershell
$env:HTTPS_PROXY = "http://<proxy>:<port>"
[Environment]::SetEnvironmentVariable("HTTPS_PROXY", $env:HTTPS_PROXY, "Machine")
```

### 3.3 把临时目录挪出 C 盘

这一步经常被跳过，然后 C 盘在编译阶段爆掉：

```powershell
[Environment]::SetEnvironmentVariable("TEMP", "D:\tmp", "Machine")
[Environment]::SetEnvironmentVariable("TMP",  "D:\tmp", "Machine")
New-Item -ItemType Directory -Force -Path D:\tmp
$env:TEMP = "D:\tmp"; $env:TMP = "D:\tmp"
```

---

## 4. 步骤一：Python 环境

需要 **Python 3.12**（3.11 亦可，<3.10 不行——代码用了 `X | None` 语法）。

```powershell
# 安装时务必勾选 "Add python.exe to PATH"；或用 winget
winget install Python.Python.3.12
python --version          # 期望 Python 3.12.x
```

建虚拟环境（**装在 D 盘**）：

```powershell
cd D:\ocr-service
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install --upgrade pip
pip install --cache-dir D:\tmp\pipcache -r requirements.txt
```

> `--cache-dir` 不是可选项。pip 默认缓存到 `%LOCALAPPDATA%`，在 C 盘。

依赖（`requirements.txt`）：`fastapi` `uvicorn[standard]` `httpx`
`pydantic>=2` `PyYAML` `Pillow` `pypdfium2`（+ 测试用 `pytest`）。
全部是纯 CPU 的 Python 包，**不需要 CUDA 版 PyTorch**。

验证：

```powershell
python -c "import fastapi, uvicorn, httpx, yaml, PIL, pypdfium2; print('ok')"
```

### 4.1 中文字体（Windows 上必配）

复核环节要把识别文本渲染成图片再比对，需要 CJK 字体。仓库默认值是 Linux 的
Noto 路径，**Windows 上必须覆盖**，否则会静默回退到无中文的默认字体，
渲染图变成一片空白方块，复核结果全是噪声。

```powershell
Test-Path C:\Windows\Fonts\msyh.ttc     # 微软雅黑，通常存在
```

设置环境变量（§6 的 NSSM 配置里会固化）：

```powershell
$env:CJK_FONT_PATH = "C:\Windows\Fonts\msyh.ttc"
```

字体本身很小，在 C 盘的 Fonts 目录无妨——它不会被写入，只读。

---

## 5. 步骤二：llama.cpp（CUDA）

两条路，选一条。

### 5.1 路线 A：源码编译

需要 **Visual Studio 2022**（工作负载「使用 C++ 的桌面开发」）+ **CUDA Toolkit**。

```powershell
winget install Microsoft.VisualStudio.2022.Community
winget install Nvidia.CUDA
```

编译（**Developer PowerShell for VS 2022** 里执行，否则找不到 MSVC）：

```powershell
cd D:\
git clone https://github.com/ggml-org/llama.cpp
cd llama.cpp
cmake -B build -DGGML_CUDA=ON -DCMAKE_BUILD_TYPE=Release
cmake --build build --config Release -j 16
```

产物：`D:\llama.cpp\build\bin\Release\llama-server.exe`

> `-DGGML_NATIVE=OFF` 可让产物兼容所有 CUDA GPU，代价是本机略慢。
> 只在要把这份二进制搬到别的机器上时才加。
>
> **本次部署没走这条路**，原因见 §5.2：编译出来的版本必须足够新才认识
> 这两个模型，而拉最新 master 再编译比直接下预编译包慢得多。真要编译，
> 先确认 `git log -1` 的日期不早于 2026-10。

验证它真的链接了 CUDA：

```powershell
D:\llama.cpp\build\bin\Release\llama-server.exe --list-devices
# 期望输出里出现 CUDA0: NVIDIA GeForce RTX 4090
```

**如果这里没有 CUDA 设备，停。** 后面所有性能假设都不成立，先解决驱动/工具链。

### 5.2 路线 B：下载预编译包（本次部署走的是这条）

```powershell
curl.exe -L -o D:\tmp\llama.zip `
  https://github.com/ggml-org/llama.cpp/releases/download/b12034/llama-b12034-bin-win-cuda-12.4-x64.zip
Expand-Archive D:\tmp\llama.zip -DestinationPath D:\llama.cpp\bin-b12034 -Force
D:\llama.cpp\bin-b12034\llama-server.exe --list-devices
# 期望：CUDA0: NVIDIA GeForce RTX 4090
```

路线 B 快得多，代价是版本要自己盯。**本次部署用的是 `b12034`**，
`--version` 显示 `0.8.0-dev (build 12034)`。

> **版本不是随便选的 —— 这是本次部署最关键的一个坑。**
>
> MiniCPM-OCR 的 mmproj 里 `clip.projector_type` 是 `minicpm_ocr_1_0`，
> Jev 的模型架构是 `openbmb-minicpm-ocr-jev`。**旧版 llama.cpp 根本不认识
> 这两个字符串**，加载时会报：
>
> ```
> load_hparams: unknown projector type: minicpm_ocr_1_0
> failed to init decision model: unsupported decision model type: openbmb-minicpm-ocr-jev
> ```
>
> 实测本机所有旧二进制都装不上这两个模型：
> `D:\pythonWork\llama.cpp-master`（自编译，无 CUDA）、以及 LM Studio 自带的
> `2.13.0 / 2.27.1 / 2.28.2 / 2.33.0 / 2.34.0 / 2.40.0 / 2.57.0`。
> 逐个 grep 二进制里的 `minicpm_ocr_1_0` 字符串，全部没有。
>
> **换模型或换机器前，先确认目标二进制认得这两个类型**，否则会浪费很多时间在
> "为什么模型加载不了"上。最快的检查方式：
>
> ```powershell
> # 在 llama.dll / mtmd.dll 里搜这个串，有就支持
> Select-String -Path D:\llama.cpp\bin-b12034\*.dll -Pattern "minicpm_ocr_1_0" -Quiet
> ```

### 5.3 验证

```powershell
D:\llama.cpp\bin-b12034\llama-server.exe --list-devices
# 期望输出里出现 CUDA0: NVIDIA GeForce RTX 4090
```

**如果这里没有 CUDA 设备，停。** 后面所有性能假设都不成立，先解决驱动/工具链。

---

## 6. 步骤三：下载模型权重

**必须这四个文件**，一个都不能少（mmproj 是视觉投影层，缺了图片进不去模型）：

| 文件 | 目录 | 字节 | 用途 |
|---|---|---|---|
| `MiniCPM-OCR-1_0-Q8_0.gguf` | `D:\models\minicpm-ocr\` | 811,598,432 (774 MiB) | OCR 主模型 |
| `mmproj-model-f16-4x.gguf` | 同上 | 901,017,536 (859 MiB) | OCR 视觉投影 |
| `MiniCPM-OCR-Jev-Q8_0.gguf` | `D:\models\minicpm-ocr-jev\` | 2,012,021,120 (1918 MiB) | 复核模型 |
| `mmproj-model-f16.gguf` | 同上 | 671,372,416 (640 MiB) | 复核视觉投影 |
| | | **合计 ≈ 4.4 GB** | |

（仓库里还有一个 `MiniCPM-OCR-Jev-F16.gguf` 3.5 GB，是早期探索残留，
**服务不用它**，不要下。）

PowerShell 拉取：

```powershell
$Base = "https://hf-mirror.com"
function Get-Weight($repo, $file, $dest) {
  $url = "$Base/$repo/resolve/main/$file"
  if (Test-Path "$dest\$file") { Write-Host "skip $file"; return }
  Write-Host "downloading $file ..."
  curl.exe -L --retry 3 --retry-delay 5 -o "$dest\$file.partial" $url
  Move-Item "$dest\$file.partial" "$dest\$file" -Force
}
Get-Weight "openbmb/MiniCPM-OCR-1.0-gguf"    "MiniCPM-OCR-1_0-Q8_0.gguf"  "D:\models\minicpm-ocr"
Get-Weight "openbmb/MiniCPM-OCR-1.0-gguf"    "mmproj-model-f16-4x.gguf"   "D:\models\minicpm-ocr"
Get-Weight "openbmb/MiniCPM-OCR-Jev-gguf"    "MiniCPM-OCR-Jev-Q8_0.gguf"  "D:\models\minicpm-ocr-jev"
Get-Weight "openbmb/MiniCPM-OCR-Jev-gguf"    "mmproj-model-f16.gguf"      "D:\models\minicpm-ocr-jev"
```

下载慢的话先把四个文件拷到别的介质，直接放好即可——脚本会跳过已存在的文件。

**但注意：上面的函数不校验大小，也不支持断点续传。** 本次部署实测
`hf-mirror.com` 单线程只有 ~1 MB/s，四个文件要下一小时，中途断一次就得重来。
用这个带校验和续传的版本（已放在 `D:\ocr-service\scripts\dl2.ps1`）：

```powershell
# 四个文件并行下，各自断点续传，下完校验字节数
$exe = "C:\WINDOWS\System32\WindowsPowerShell\v1.0\powershell.exe"
Start-Process $exe -ArgumentList "-File","D:\ocr-service\scripts\dl2.ps1",
  "openbmb/MiniCPM-OCR-1.0-gguf","MiniCPM-OCR-1_0-Q8_0.gguf","D:\models\minicpm-ocr" -WindowStyle Hidden
# ... 其余三个同理，见脚本里的目标字节数常量
```

关键点是 `curl.exe -C -` 续传，以及下完比对 `Length` 与 §6 表格里的字节数——
**字节数不对的权重文件会让 llama-server 加载失败或输出乱码，一定要核。**

核对大小：

```powershell
Get-ChildItem -Recurse D:\models\*.gguf | Select-Object Name,Length
```

---

## 7. 步骤四：手工验证两个后端

**在注册成服务之前先手工跑通。** 服务化之后排障成本高一个数量级。

开三个 PowerShell 窗口（或用 §8 的服务方式之前的临时验证）：

**窗口 1 — OCR backend**

```powershell
D:\llama.cpp\bin-b12034\llama-server.exe `
  -m D:\models\minicpm-ocr\MiniCPM-OCR-1_0-Q8_0.gguf `
  --mmproj D:\models\minicpm-ocr\mmproj-model-f16-4x.gguf `
  --host 127.0.0.1 --port 8080 `
  -c 24576 -np 4 -cb -t 16 -ngl 99 `
  --metrics --slots --props --no-webui
```

**窗口 2 — Jev backend**

```powershell
D:\llama.cpp\bin-b12034\llama-server.exe `
  -m D:\models\minicpm-ocr-jev\MiniCPM-OCR-Jev-Q8_0.gguf `
  --mmproj D:\models\minicpm-ocr-jev\mmproj-model-f16.gguf `
  --host 127.0.0.1 --port 8081 `
  -c 8192 -np 2 -t 16 -ngl 99 --image-max-tokens 1024 `
  --metrics --slots --props --no-webui
```

**关键启动参数为什么这么定：**

| 参数 | 值 | 理由 |
|---|---|---|
| `-ngl 99` | 全量上 GPU | 两个模型加起来才 4.4 GB，4090 有 24 GB，没有理由留层在 CPU |
| `-t 16` | 物理核心数 | 4090 上瓶颈在 GPU，CPU 线程给足但不超配到 32（超线程无收益） |
| `-np 4`（OCR） | 4 路并行 | 见 §9 并发表。**加大必须同步加大 `-c`** |
| `-np 2`（Jev） | 2 路 | decision model 单槽很占显存；再加大收益递减 |
| `-c 24576`（OCR） | 上下文池 | **被 `-np` 均分**：`24576 / 4 = 6144` 每槽 |
| `-c 8192`（Jev） | 上下文池 | `8192 / 2 = 4096` 每槽 |
| `--image-max-tokens 1024` | 限制图像 token | 不限制时一张图能占 12 万 token，直接撑爆上下文 |
| `--metrics --slots --props` | 开监控端点 | §12 要用；不开 `/slots` 和 `/metrics` 都是 404 |
| `--no-webui` | 关自带 UI | 体验站点由网关自己提供，不需要第二套 |

> **原文档里的 `-mmdev cuda` / `--mmproj-offload` 已去掉。** `-mmdev cuda`
> 在本机所有二进制上都报 `invalid device: cuda`（该 flag 期望的是 `--list-devices`
> 输出里的设备名，但传 `CUDA0` 也失败）；`--mmproj-offload` 在新版是默认行为。
> 视觉层是否真在 GPU 上，看启动日志里的
> `load_model: loaded multimodal model, '<mmproj 路径>'`，以及显存占用。

**窗口 3 — 验证**

```powershell
# 两个后端都该立刻返回 200（加载完模型后）
curl.exe -s http://127.0.0.1:8080/health
curl.exe -s http://127.0.0.1:8081/health
# 期望：{"status":"ok"}

# 确认真的跑在 GPU 上：加载日志里应有 CUDA 相关行，且显存被占用
nvidia-smi --query-gpu=memory.used --format=csv
# 期望：两个进程起来后显存占用 ≈ 17.6 GB（权重 + KV cache，实测值）

# 确认槽位数
curl.exe -s http://127.0.0.1:8080/slots   # 应有 4 条
curl.exe -s http://127.0.0.1:8081/slots   # 应有 2 条
```

**如果 `nvidia-smi` 显示显存几乎没动，说明 `-ngl` 没生效**，检查是否用了 CPU
版二进制、`--list-devices` 是否看得到 CUDA。

**如果报 `unknown projector type` 或 `unsupported decision model type`，
是 llama.cpp 版本太旧**，见 §5.2 的说明。

---

## 8. 步骤五：网关代码与配置

把代码放到 `D:\ocr-service\`（结构保持不变）：

```
D:\ocr-service\
  src\ocr_service\        # 网关源码
    entrypoint.py         # FastAPI app + 限流/排队
    backends.py           # 两个后端的 HTTP client + 并发闸门
    jev.py                # 复核（/v1/systemone，含负样本对照）
    task_registry.py      # 读 task_registry.yaml
    image_utils.py        # 图片解码 / 缩放 / data URL
    webui.py              # 体验站点 + 文档站点页面（HTML 常量）
    settings.py           # 环境变量
  task_registry.yaml      # 任务配置（提示词 / 字段 / 阈值）
  requirements.txt
  scripts\                # 部署与验收脚本，见 §16.1
  logs\
  .venv\
```

### 8.0 网关做了什么（理解这几点才好调参）

一次 `/ocr/{task}` 调用内部是：

```
1. 解码图片 → 缩放到最长边 1600 → JPEG data URL
2. 准入：MAX_INFLIGHT 有空位就过；没空位排队 QUEUE_WAIT_MS；还等不到 → 429
3. OCR 字段抽取   ── 受 OCR_CONCURRENCY 闸门约束
4. OCR 全文转写   ── 同上（在途请求 > BUSY_THRESHOLD 时跳过）
5. Jev 复核       ── 受 JEV_CONCURRENCY 闸门约束
   ├─ 提交「原图 + 字段渲染图」        → score
   └─ 提交「原图 + 打乱字段渲染图」    → control（负样本）
      accept ⟺ score ≥ (1 + jev_margin) × control
6. 返回 JSON，HTTP 恒为 200（业务成败看 status / qa）
```

两个并发闸门（步骤 3/4/5）存在的理由：**llama-server 内部的排队不可观测**——
请求堆在里面和正在计算看起来一模一样。把并发上限设在网关，排队就变成
可观测（`/ready` 的 `load.*_waiting`）、可限时的了。两个后端各一把锁，
Jev 慢不会拖死 OCR。

### 8.1 网关环境变量

| 变量 | OCR-GPU-01 建议值 | 说明 |
|---|---|---|
| `OCR_BACKEND_URL` | `http://127.0.0.1:8080` | OCR 后端 |
| `JEV_BACKEND_URL` | `http://127.0.0.1:8081` | 复核后端 |
| `HOST` / `PORT` | `0.0.0.0` / `8000` | 对外监听。**内网服务才用 0.0.0.0**，且务必配防火墙 |
| `REGISTRY_PATH` | `D:\ocr-service\task_registry.yaml` | 任务配置 |
| `CJK_FONT_PATH` | `C:\Windows\Fonts\msyh.ttc` | **必配**，见 §4.1 |
| `OCR_API_KEYS` | 逗号分隔 | 不设则不校验；生产环境建议设 |
| `MAX_INFLIGHT` | `10` | 同时放行几个请求，见 §9 |
| `QUEUE_WAIT_MS` | `3000` | 超额请求排队多久才 429，见 §9 |
| `OCR_CONCURRENCY` | `4` | 发往 OCR 后端的并发上限，应等于其 `-np` |
| `JEV_CONCURRENCY` | `2` | 发往 Jev 后端的并发上限，应等于其 `-np` |
| `BUSY_THRESHOLD` | `4` | 在途请求超过此数时跳过全文转写 |
| `BATCH_MAX_ITEMS` | `20` | `POST /ocr/batch` 单批条目上限，见 §8.3 |
| `RATE_LIMIT_ENABLED` | `1` | 按 IP 限流开关，见 §8.4 |
| `RATE_LIMIT_RPS` | `1` | 每个 IP 的稳态速率（请求/秒） |
| `RATE_LIMIT_BURST` | `10` | 每个 IP 的突发额度（桶容量，建议 = `MAX_INFLIGHT`） |
| `RATE_LIMIT_EXEMPT` | `127.0.0.1,::1` | 不限流的来源（回环/本地工具） |
| `OCR_TIMEOUT_S` | `120` | 实测单次 2.7 s，120 s 余量充足 |
| `JEV_TIMEOUT_S` | `120` | 同上 |
| `LOG_LEVEL` | `INFO` | 每条请求一行，见 §12 |
| `MAX_IMAGE_SIDE` | `1600` | 图片最长边上限，超过才缩放 |
| `MAX_IMAGE_BYTES` | `6291456` | 原图超过 6 MB 才重新编码（见 §14.6） |
| `REENCODE_QUALITY` | `95` | 必须重编码时的 JPEG 质量（**别调回 90**，见 §14.6） |
| `OCR_MAX_TOKENS` | `1024` | 默认输出预算；`table` 任务在 yaml 里单独覆盖 |

### 8.2 手工启动一次

```powershell
cd D:\ocr-service
.\.venv\Scripts\Activate.ps1
$env:PYTHONPATH = "D:\ocr-service\src"
$env:OCR_BACKEND_URL = "http://127.0.0.1:8080"
$env:JEV_BACKEND_URL = "http://127.0.0.1:8081"
$env:CJK_FONT_PATH = "C:\Windows\Fonts\msyh.ttc"
$env:MAX_INFLIGHT = "10"
$env:QUEUE_WAIT_MS = "3000"
$env:OCR_CONCURRENCY = "4"
$env:JEV_CONCURRENCY = "2"
python -m uvicorn ocr_service.entrypoint:app --host 0.0.0.0 --port 8000 --workers 1
```

另开一个窗口验证：

```powershell
curl.exe -s http://127.0.0.1:8000/ready
# 期望：{"ocr":true,"jev":true,"tasks":5,"limits":{...},"load":{...},"stats":{...}}
#       ← 这里是唯一能确认后端真的通的地方

curl.exe -s http://127.0.0.1:8000/tasks
# 期望：{"tasks":["business_license","idcard","bankcard","invoice","table"]}
```

> **`/health` 只表示网关进程活着，不探测后端。** 排障时永远看 `/ready`。

`/ready` 现在还会回报限流与队列状态，排障时先看这两块：

```json
"limits": {"max_inflight":10, "queue_wait_ms":3000,
           "ocr_concurrency":4, "jev_concurrency":2},
"load":   {"ocr_busy":0, "ocr_waiting":0, "jev_busy":0, "jev_waiting":0},
"stats":  {"accepted":157, "queued":0, "rejected":0, "done":157}
```

- `*_waiting` 长期 > 0 → 后端槽位不够，请求在网关排队
- `stats.rejected` 持续增长 → 并发长期压过上限，需要调用方退避或扩容

再跑一张真实图片（见 §11 验收）。

### 8.3 批量接口 `POST /ocr/batch`

**为什么需要它**：单条接口受 `MAX_INFLIGHT=10` 限制，同时提交 15 条会有 5 条
排队 3 秒后拿到 429（实测）。批量接口**只占用一个准入槽位、内部串行处理所有
条目**，所以 15 条、20 条都能全部成功，同时不会把交互式流量挤掉。

```http
POST /ocr/batch
Content-Type: application/json

{
  "task": "business_license",
  "items": [
    {"ref": "m1", "image": "data:image/jpeg;base64,..."},
    {"ref": "m2", "image": "data:image/jpeg;base64,..."}
  ],
  "jev": true
}
```

响应 **HTTP 恒为 200**，逐条看 `status`：

```json
{
  "batch_id": "3f9a1c2b7e10",
  "task": "business_license",
  "total": 2, "succeeded": 1, "failed": 1,
  "elapsed_ms": 4200,
  "items": [
    {"ref": "m1", "status": "ok", "data": {...}, "qa": {...}, "timing_ms": {...}},
    {"ref": "m2", "status": "failed", "data": {}, "qa": {"reason": "output_truncated", "retryable": false}}
  ]
}
```

| 约束 | 值 | 超限 |
|---|---|---|
| 单批条目上限 | `BATCH_MAX_ITEMS`（默认 20） | `400` |
| 条目图片坏掉 | —— | 该条 `failed`，其余照常处理 |
| 总耗时 | ≈ 条数 × 2.5 s | **调用方 timeout 要按条数放宽** |

**设计取舍（改之前先读）**：

- 一个 batch 只拿 **1 个** `_sem` 槽位，**不会**再申请更多槽位。
  这样既不会饿死交互流量，也不可能出现「持有 1 个槽位又等更多槽位」的死锁。
- 因此 batch **不提吞吐**：20 条仍然是 20 × 2 s。它解决的是「别丢请求」，
  不是「跑得更快」。
- 如果你需要「提交后不管、稍后来取结果」，那要另一套异步任务系统，
  设计见 `docs/async-jobs-design.md`。

**实测对比**（2026-11-04）：

| 提交方式 | 结果 |
|---|---|
| 15 条走 `/ocr --task`（单条并发） | 11 × 200 + **4 × 429**，10.3 s |
| 15 条走 `/ocr/batch` | **全部 15 条成功，0 失败**，26.7 s |
| 20 条走 `/ocr/batch` | **全部 20 条成功，0 失败**，35.5 s |

### 8.4 按 IP 限流

**为什么加这个**：日志统计发现一个真实问题——`198.51.100.26` 在 1 小时内发了
1,806 次请求，产生 476 个 429。**它不是攻击者，是合法调用方**，但它的突发会
把配额吃满，让其他 5 个调用方一起变慢。

| 方案 | 能否解决 | 代价 |
|---|---|---|
| 鉴权 | ❌ 对方合法，有 key 也照样突发 | 需要改接口契约 |
| 防火墙 | ❌ 且会断掉 4 个其他网段的调用方 | 机器级开关 |
| **按 IP 限流** | ✅ 直接限制单个来源的占用 | **不改契约，调用方无感** |

**实现**：每个客户端 IP 一个令牌桶。

```
突发额度 = RATE_LIMIT_BURST（默认 10，等于 MAX_INFLIGHT）
稳态速率 = RATE_LIMIT_RPS  （默认 1 请求/秒，约等于本机实际吞吐）
```

超限返回 **429**，body 与排队 429 不同，便于区分：

```json
{
  "status": "rate_limited",
  "detail": "too many requests from this client; retry with backoff",
  "retry_after_ms": 1002,
  "limit": {"rps": 1.0, "burst": 10}
}
```

带 `Retry-After` 头。**调用方现有的 429 退避逻辑不需要改**——两者都返回 429。

**几个关键设计点（改之前先读）**：

- **限流在准入控制之前**。被限流的请求**不占准入槽位**，否则限流本身就会拖慢别人。
- **`/ocr/batch` 只算 1 次请求**（不管多少条）。批量本来是推荐路径，就该最便宜。
- **`/health` `/ready` `/tasks` 和页面不限流**。健康探针每 15 秒打一次，限它没意义
  还会误伤监控。
- **回环地址默认豁免**（`RATE_LIMIT_EXEMPT=127.0.0.1,::1`）。
  否则运维脚本和自己测试会把自己限死。
- **只对并发突发生效**。单次 OCR 要 1.3 秒，顺序调用的速率天然低于 1 req/s，
  根本碰不到限流——这正是想要的：惩罚突发，不惩罚正常使用。

**实测**（默认配置）：

| 场景 | 结果 |
|---|---|
| 并发 8 次 | 7–8 × 200 + 0–1 × 429 |
| 等 1.2 秒后重试 | 200，立即恢复 |
| `/health` `/ready` `/tasks` 各连打 20 次 | 全 200 |
| `/ocr/batch` 5 条 | 1 次请求额度，5 条全成功 |
| 灌 500 个不同 IP | 桶数量被 LRU 压在上限内，内存不会涨 |

**调整建议**：

| 现象 | 调整 |
|---|---|
| 正常客户被误伤 | 调高 `RATE_LIMIT_BURST`（放宽突发），别急着降 `RPS` |
| 单个客户仍能吃满 | 降低 `RATE_LIMIT_RPS` |
| 想完全关掉 | `RATE_LIMIT_ENABLED=0` |
| 某台机器不能被限 | 加进 `RATE_LIMIT_EXEMPT` |

#### 怎么改（两种方式）

**方式一：用启停脚本的菜单（推荐）**

双击 `MiniCPM-OCR-Service.bat` → `[5] 按 IP 限流设置`：

```
     [1] 查看当前限流配置
     [2] 开启 / 关闭限流
     [3] 设置速率(RPS)与突发(BURST)
     [4] 设置豁免 IP 名单
     [0] 返回
```

脚本会**读出现有的全部环境变量、只替换你要改的那一项、再整体写回**，
不会把其它变量弄丢。改完会问「现在重启网关让它生效？」——
网关单独重启只要 3–5 秒（模型不动），比整机重启快得多。

命令行也可以，不点菜单：

```powershell
powershell -ExecutionPolicy Bypass -File "D:\MiniCPM-OCR\MiniCPM-OCR-Service.ps1" -Action ratelimit
```

**方式二：手工改 NSSM（脚本坏了时兜底）**

```powershell
# 1. 先看当前值（注意 nssm 输出是 UTF-16，管道里会夹空字节）
nssm get MiniCPM-OCR-Gateway AppEnvironmentExtra

# 2. 整串重写，把要改的那项换掉
nssm set MiniCPM-OCR-Gateway AppEnvironmentExtra "PYTHONPATH=... RATE_LIMIT_EXEMPT=127.0.0.1,::1,192.0.2.50 ..."

# 3. 只重启网关
nssm restart MiniCPM-OCR-Gateway
```

> **`AppEnvironmentExtra` 必须一次性整体写入。** 分多条 `nssm set` 会互相覆盖，
> 第一条之后的全部丢失——这是最容易把服务配坏的操作。

#### 生效时机（很重要）

**环境变量是网关进程启动时读的，所以改完必须重启网关才生效。**

| 动作 | 是否立即生效 |
|---|---|
| 用脚本改配置 | 脚本会问你要不要立刻重启，选 Y 就 3–5 秒后生效 |
| 手工改 NSSM | **不会**。必须 `nssm restart MiniCPM-OCR-Gateway` |
| 只重启网关 | ✅ 后端模型不受影响，秒级恢复 |
| 重启整机 | 也能生效，但没必要 |

脚本的「查看当前限流配置」会同时显示**配置值**和**运行值**，
两边不一致时会明确提示"配置已改但尚未重启"——不用自己记有没有重启过。

> 改配置期间正在处理的请求会中断（最多 10 个在途）。避开业务高峰改。

> **局限：只认 TCP 源地址。** 这台机器是直连，没有反向代理，所以够用；
> **将来若在前面加 nginx/SLB，所有请求的源 IP 会变成代理地址，
> 必须改成读 `X-Forwarded-For`，否则等于给所有人共用一个桶。**

#### 调用方视角：怎么判断被限流了

```bash
# 连发 12 次，前面的通过，后面的会拿到 429
for i in $(seq 1 12); do
  curl -s -o /dev/null -w "%{http_code} " \
    -X POST http://192.0.2.10:8000/ocr/bankcard \
    -H 'Content-Type: application/json' \
    -d '{"image":"data:image/jpeg;base64,...."}'
done
```

被限流时 body 长这样（注意 `status` 是 `rate_limited`，与排队满的 `busy` 不同）：

```json
{
  "status": "rate_limited",
  "detail": "too many requests from this client; retry with backoff",
  "retry_after_ms": 1002,
  "limit": {"rps": 1.0, "burst": 10}
}
```

**推荐的处理方式不是傻等，而是把多个单条合并成一次批量**：

```python
import httpx, time

def submit(images, task="business_license", base="http://192.0.2.10:8000"):
    """20 张以内一次提交，只算 1 次请求额度，不会触发限流。"""
    payload = {"task": task, "items": [{"ref": str(i), "image": im} for i, im in enumerate(images)]}
    for attempt in range(5):
        r = httpx.post(f"{base}/ocr/batch", json=payload, timeout=len(images) * 3 + 30)
        if r.status_code == 200:
            return r.json()["items"]
        if r.status_code != 429:
            r.raise_for_status()
        wait = r.json().get("retry_after_ms", 1000) / 1000
        time.sleep(max(wait, 2 ** attempt))
    raise RuntimeError("still rate limited after 5 attempts")
```

---

## 9. 并发与容量

### 9.1 参数之间的关系

```
单次调用 = 3 次模型推理（忙时跳过全文转写 = 2 次）
   OCR 字段抽取  → -np 决定的并行槽
   OCR 全文转写  → 同上（在途请求 > BUSY_THRESHOLD 时跳过）
   Jev 复核      → Jev 后端的 -np
```

三个旋钮必须匹配，配错任意一个都会变成瓶颈：

| 参数 | 位置 | 含义 | 配错的后果 |
|---|---|---|---|
| `-np` | llama-server | 该进程同时处理几个请求 | 太小 → 请求在里面排队，表现为整体变慢而非报错 |
| `MAX_INFLIGHT` | 网关 | 网关同时放行几个请求 | 大于后端 `-np` → 请求堆在后端，无收益 |
| `QUEUE_WAIT_MS` | 网关 | 超额请求在网关排队多久 | 太大 → 队列里堆满注定超时的请求；太小 → 突发直接 429 |
| `-c` | llama-server | **被 `-np` 均分**的上下文池 | 每槽实际上下文 = `-c` / `-np`。`-np` 加大而 `-c` 不变，每槽会缩水 |

### 9.2 OCR-GPU-01 实测值（2026-11-03，已回填）

| 项 | 值 | 说明 |
|---|---|---|
| 单请求耗时（串行） | **P50 2.6–2.9 s / P95 3.3 s** | 含字段抽取 + 全文转写 + Jev 复核 |
| OCR `-np` | `4`（`-c 24576`，每槽 6144） | 再往上加到 6/8 会让每槽缩到 4096/3072，表格类会截断 |
| Jev `-np` | `2`（`-c 8192`，每槽 4096） | Jev 是 decision model，单槽已占 ~5 GB |
| 网关 `MAX_INFLIGHT` | `10` | 与后端总槽位同量级 |
| 网关 `QUEUE_WAIT_MS` | `3000` | 突发先排队 3 s，不是立刻 429 |
| `OCR_CONCURRENCY` / `JEV_CONCURRENCY` | `4` / `2` | 网关发往后端的并发上限，等于各后端 `-np` |
| 实测并发 4 | P50 5.1 s，全 200 |  |
| 实测并发 8 | P50 ~10 s，全 200 | 排队开始生效 |
| 实测并发 12 / 16 | 出现 429 | 符合预期，需调用方退避 |
| 显存占用 | 约 17.6 GB / 24 GB | 两个后端加载后稳定值 |

**`429` 是限流的正常表现，不是故障。** 网关最多同时放行 10 个请求，超出的
先在网关排队 `QUEUE_WAIT_MS`（3 s）；只有排队也没等到空位才返回 `429`。
短时间的集中提交会被排队吸收掉，不会一上来就失败。持续压过上限时接入方
必须做指数退避。

### 9.3 什么时候调

- `429` 频繁且业务量确实在涨 → 先确认 GPU 利用率是否已满；满了就横向加机器，
  不要再往上堆 `-np`
- `-np` 加大后延迟线性上升、吞吐没涨 → 说明已经打满算力，回退
- 出现 OOM → 减小 `-c` 或 `-np`
- **加大 `-np` 必须同步加大 `-c`**，否则每槽上下文会被摊薄导致截断

---

## 10. 步骤六：注册为 Windows 服务（NSSM）

Windows 没有 systemd，用 NSSM。

### 10.1 安装 NSSM

```powershell
winget install NSSM.NSSM
# 或 chocolatey: choco install nssm
nssm version
```

### 10.2 注册 OCR 后端

```powershell
nssm install MiniCPM-OCR-Server "D:\llama.cpp\bin-b12034\llama-server.exe"
nssm set MiniCPM-OCR-Server AppParameters `
  "-m D:\models\minicpm-ocr\MiniCPM-OCR-1_0-Q8_0.gguf --mmproj D:\models\minicpm-ocr\mmproj-model-f16-4x.gguf --host 127.0.0.1 --port 8080 -c 24576 -np 4 -cb -t 16 -ngl 99 --metrics --slots --props --no-webui"
nssm set MiniCPM-OCR-Server AppDirectory "D:\ocr-service"
nssm set MiniCPM-OCR-Server AppStdout  "D:\ocr-service\logs\ocr.log"
nssm set MiniCPM-OCR-Server AppStderr  "D:\ocr-service\logs\ocr.log"
nssm set MiniCPM-OCR-Server AppRestartDelay 10000
nssm set MiniCPM-OCR-Server AppExit Default Restart
nssm set MiniCPM-OCR-Server AppRotateFiles 1
nssm set MiniCPM-OCR-Server AppRotateBytes 104857600
```

> **不要用 `-mmdev cuda`。** 这个 flag 在本机所有可用二进制上都解析失败
> （`invalid device: cuda`）。新版 llama.cpp 默认就会把视觉投影层放到 GPU，
> 不需要显式指定 —— 用 `--list-devices` 确认能看到 `CUDA0` 即可。

### 10.3 注册 Jev 后端

```powershell
nssm install MiniCPM-OCR-Jev-Server "D:\llama.cpp\bin-b12034\llama-server.exe"
nssm set MiniCPM-OCR-Jev-Server AppParameters `
  "-m D:\models\minicpm-ocr-jev\MiniCPM-OCR-Jev-Q8_0.gguf --mmproj D:\models\minicpm-ocr-jev\mmproj-model-f16.gguf --host 127.0.0.1 --port 8081 -c 8192 -np 2 -t 16 -ngl 99 --image-max-tokens 1024 --metrics --slots --props --no-webui"
nssm set MiniCPM-OCR-Jev-Server AppDirectory "D:\ocr-service"
nssm set MiniCPM-OCR-Jev-Server AppStdout "D:\ocr-service\logs\jev.log"
nssm set MiniCPM-OCR-Jev-Server AppStderr "D:\ocr-service\logs\jev.log"
nssm set MiniCPM-OCR-Jev-Server AppRestartDelay 10000
nssm set MiniCPM-OCR-Jev-Server AppRotateFiles 1
nssm set MiniCPM-OCR-Jev-Server AppRotateBytes 104857600
```

> **不要加 `--reranking`。** Jev 是 decision model，加这个 flag 会在加载阶段
> 直接 `GGML_ASSERT(ggml_can_mul_mat(a, b)) failed` 崩溃（多种 `-c` / `-ngl`
> / `-b` 组合都试过，无一例外）。正确的调用方式是网关走
> `POST /v1/systemone`，见 §10.8。

### 10.4 注册网关

用启动脚本，环境变量在脚本内固化（NSSM 的 `AppEnvironmentExtra` 也可以，
但脚本更好排障）：

```powershell
nssm install MiniCPM-OCR-Gateway "D:\ocr-service\.venv\Scripts\python.exe"
nssm set MiniCPM-OCR-Gateway AppParameters `
  "-m uvicorn ocr_service.entrypoint:app --host 0.0.0.0 --port 8000 --workers 1"
nssm set MiniCPM-OCR-Gateway AppDirectory "D:\ocr-service"
nssm set MiniCPM-OCR-Gateway AppEnvironmentExtra PYTHONPATH=D:\ocr-service\src OCR_BACKEND_URL=http://127.0.0.1:8080 JEV_BACKEND_URL=http://127.0.0.1:8081 REGISTRY_PATH=D:\ocr-service\task_registry.yaml CJK_FONT_PATH=C:\Windows\Fonts\msyh.ttc MAX_INFLIGHT=10 QUEUE_WAIT_MS=3000 OCR_CONCURRENCY=4 JEV_CONCURRENCY=2 BUSY_THRESHOLD=4 BATCH_MAX_ITEMS=20 RATE_LIMIT_ENABLED=1 RATE_LIMIT_RPS=1 RATE_LIMIT_BURST=10 RATE_LIMIT_EXEMPT=127.0.0.1,::1 OCR_TIMEOUT_S=120 JEV_TIMEOUT_S=120 LOG_LEVEL=INFO
nssm set MiniCPM-OCR-Gateway AppStdout "D:\ocr-service\logs\gateway.log"
nssm set MiniCPM-OCR-Gateway AppStderr "D:\ocr-service\logs\gateway.log"
nssm set MiniCPM-OCR-Gateway AppRestartDelay 10000
nssm set MiniCPM-OCR-Gateway AppRotateFiles 1
nssm set MiniCPM-OCR-Gateway AppRotateBytes 104857600
```

> `AppEnvironmentExtra` 的多个变量**用空格分隔写在同一条命令里**。
> 如果分多条 `nssm set ... AppEnvironmentExtra` 调用，后面的会覆盖前面的。

**网关环境变量说明：**

| 变量 | 值 | 说明 |
|---|---|---|
| `MAX_INFLIGHT` | `10` | 同时放行几个请求 |
| `QUEUE_WAIT_MS` | `3000` | 超额请求在网关排队多久才 429 |
| `OCR_CONCURRENCY` | `4` | 发往 OCR 后端的并发上限，应等于其 `-np` |
| `JEV_CONCURRENCY` | `2` | 发往 Jev 后端的并发上限，应等于其 `-np` |
| `BUSY_THRESHOLD` | `4` | 在途请求超过此数时跳过全文转写 |
| `BATCH_MAX_ITEMS` | `20` | `POST /ocr/batch` 单批上限，见 §8.3 |
| `RATE_LIMIT_ENABLED` / `RPS` / `BURST` / `EXEMPT` | `1` / `1` / `10` / `127.0.0.1,::1` | 按 IP 限流，见 §8.4 |

### 10.5 启动顺序与依赖

```powershell
nssm set MiniCPM-OCR-Gateway DependOnService MiniCPM-OCR-Server MiniCPM-OCR-Jev-Server

nssm start MiniCPM-OCR-Server
nssm start MiniCPM-OCR-Jev-Server
# 等两个后端 /health 都返回 ok 再起网关 —— 不要用固定 sleep，
# 模型大小/磁盘速度不同，这台机器约 30 s，别的机器可能更久。
$sw = [Diagnostics.Stopwatch]::StartNew()
do {
  Start-Sleep -Seconds 2
  $ocr = try { (Invoke-RestMethod http://127.0.0.1:8080/health -TimeoutSec 3).status } catch { '' }
  $jev = try { (Invoke-RestMethod http://127.0.0.1:8081/health -TimeoutSec 3).status } catch { '' }
} while (($ocr -ne 'ok' -or $jev -ne 'ok') -and $sw.Elapsed.TotalSeconds -lt 240)
"后端就绪用时 $([int]$sw.Elapsed.TotalSeconds) 秒 (ocr=$ocr jev=$jev)"
nssm start MiniCPM-OCR-Gateway

Get-Service MiniCPM-OCR-* | Select-Object Name,Status
```

> 上面那段轮询已经封装进桌面/目录下的启停脚本（§10.8），日常直接用脚本
> 更省事；这里写出来是为了让你知道**它到底在等什么**。

> `DependOnService` 只保证服务"启动"，不保证模型"加载完"。
> 网关启动时不等待后端（它只构造 HTTP client），所以顺序错了不会报错，
> 只会让第一批请求失败。**所以启动后一定要看 `/ready`。**

### 10.6 一键安装脚本

上面这些已经固化成脚本，重新部署时直接跑：

```powershell
# 需要管理员权限
D:\ocr-service\scripts\install_services.bat
```

它会：删掉旧的三个服务 → 按 §10.2–10.4 的参数重新注册 → 设 delayed-auto
→ 重建防火墙规则。幂等，可反复跑。

对应的启动脚本（日常用得更多）：

```
D:\ocr-service\scripts\restart_all.bat     # 停 → 起 → curl /ready
```

### 10.7 常用运维命令

```powershell
nssm status MiniCPM-OCR-Gateway
nssm restart MiniCPM-OCR-Gateway
nssm edit MiniCPM-OCR-Gateway          # 图形界面改配置
nssm remove MiniCPM-OCR-Gateway confirm
Get-Content D:\ocr-service\logs\gateway.log -Tail 50 -Wait
```

### 10.8 服务启停脚本（日常停/启/重启就用这个）

和 `DEPLOYMENT.md` 放在同一个目录（当前是 `D:\MiniCPM-OCR\`）：

| 文件 | 用途 |
|---|---|
| `MiniCPM-OCR-Service.bat` | **双击这个**（只是启动器，转发参数给 ps1） |
| `MiniCPM-OCR-Service.ps1` | 实际控制逻辑 |

双击后出菜单：

```
    [1] 启动服务
    [2] 停止服务
    [3] 重启服务
    [4] 查看状态
    [5] 按 IP 限流设置
    [0] 退出
```

也可以命令行直接跑，不用点菜单：

```powershell
powershell -ExecutionPolicy Bypass -File "D:\MiniCPM-OCR\MiniCPM-OCR-Service.ps1" -Action status
# Action: start | stop | restart | status | ratelimit | menu
# 可选：-ModelWaitSec 240   等模型加载的最长秒数
```

**设计要点（改这个脚本时要保留）：**

- **自己申请管理员权限。** 脚本检测不是管理员就 `Start-Process -Verb RunAs`
  重新拉起自己。停/启 Windows 服务必须管理员，别指望用户记得右键。
- **启动顺序强制**：OCR → Jev → 等后端就绪 → Gateway。
- **等后端就绪用轮询，不用固定 sleep**（重要）：`Wait-Backends` 每秒打一次
  `:8080/health` 和 `:8081/health`，两个都 `ok` 才继续，默认最多等 240 秒。
  固定 sleep 在换机器后会出问题——不同显卡、不同磁盘、是否首次加载，
  加载时间差别很大；等太早网关会起来但首批请求全失败。
- **站点 IP 自动探测**（重要）：`Get-LanIp` 按默认路由取本机 IP，
  **不写死**。换服务器后站点地址自动是新的，不用改脚本。
- **停止顺序反过来**：Gateway → Jev → OCR，先掐入口再收后端。
- **幂等**：已在运行就跳过不停；没在跑就跳过不报错。
- **`status` 输出**：三个服务状态 + 两个后端 `/health` + **每槽上下文**
  （用来确认 `-c/-np` 是否生效）+ 网关 `/ready` + 限流/批量上限/累计计数
  + 显存 + 磁盘 + 站点地址。排障时先看这个。

> **脚本必须存成 UTF-8 with BOM。** 存成无 BOM 的 UTF-8 时，PowerShell 5.1
> 会把中文按 ANSI 解析，直接报"字符串缺少终止符"和一堆"缺少右 }"。
> 改完脚本如果解析报错，先查这个。

> **换服务器只需要改脚本顶部那几个常量**（服务名、端口），
> 其余全部自适应。详见 §17。

### 10.9 Jev 后端的正确调用方式

Jev 是 **decision model**，不是 chat model。这一点很容易踩错：

| 错误做法 | 现象 |
|---|---|
| `POST /v1/chat/completions` | 501 `This model is a decision model without text generation, use /v1/systemone` |
| `POST /v1/rerank` | 501，除非加 `--reranking`；而加了 `--reranking` 进程会崩 |
| `POST /v1/embeddings` | 能返回，但**分数不随输入变化**（实测不同图片、纯噪声、空白图得分完全一致），不能用于复核 |

正确做法是 `POST {jev}/v1/systemone`，body 必须带两张图：

```json
{
  "state": "判断第二张图里的文字是否与第一张图一致",
  "images": ["<原图 data URL>", "<抽取字段渲染图 data URL>"],
  "questions": { "q": { "type": "choice", "criteria": {"0": null, "1": null} } }
}
```

响应：

```json
{"answers": {"q": {"type": "choice", "choice": "0",
  "probabilities": {"0": 0.9994, "1": 0.0006}, "confidence": 0.9988}}}
```

要点：

1. **必须正好两张图**，顺序是"原图 → 渲染图"。给 0 张或 1 张会 400
   `this model needs exactly 2 images (the original, then the rendered one)`。
2. `criteria` 必须是 `{"0": null, "1": null}`，其他写法都会 400。
3. `score` 类型的 question 不被支持（`only choice and noul questions are supported`）。
4. **绝对分数很小且随图片漂移**（0.0001 ~ 0.26 都见过），不能设固定阈值。
   网关的做法是**相对比较**：同时提交一份"把字段字符随机打乱"的渲染图作负样本，
   要求正样本的得分达到负样本的 `1 + jev_margin` 倍才算通过。见 §14.4。

### 10.10 防火墙

只需放行网关端口，且**限制来源网段**（内网服务，别对全网开口）：

```powershell
New-NetFirewallRule -DisplayName "MiniCPM-OCR Gateway" `
  -Direction Inbound -Protocol TCP -LocalPort 8000 `
  -RemoteAddress 192.0.2.0/24 -Action Allow
```

8080 / 8081 已绑 127.0.0.1，不要放行。

**注意**：本机防火墙三个 profile 默认都是关闭状态（`Get-NetFirewallProfile`
显示 `Enabled=False`），所以即使规则没生效内网也通。这不代表规则可以省略 ——
一旦有人打开 Windows 防火墙，没有这条规则服务就立刻对同事不可见。

---

## 11. 验收清单

部署完必须逐项确认，**不要只看 `/health` 通过就交付**。

### 11.1 基础

- [x] `/ready` 返回 `{"ocr":true,"jev":true,"tasks":5,...}`（并附限流/队列状态）
- [x] `nvidia-smi` 显示显存占用 ≈ 17.6 GB（**不是 0** → `-ngl` 没生效）
- [x] `C:\Windows\Fonts\msyh.ttc` 存在且 `CJK_FONT_PATH` 已设
- [x] C 盘剩余空间 > 10 GB（确认没东西泄漏到 C 盘）→ C 82 GB / D 191 GB
- [x] 三个服务都设为自动启动（delayed-auto）
- [x] 防火墙只放行 8000，且限源网段 `192.0.2.0/24`

### 11.2 功能：每类文档各测 5 张真实图片

| 任务 | 至少要确认的字段 | 通过标准 |
|---|---|---|
| `business_license` | `credit_code`, `name` | 有标注的图里全部逐字正确 |
| `idcard` | `id_number`, `name` | 同上 |
| `bankcard` | `card_number` | 同上 |
| `invoice` | `invoice_number`, `total` | 同上 |
| `table` | `markdown` | 结构可读，行列不串行 |

**2026-11-03 实测记录**（`D:\MiniCPM-OCR\test` 语料，脚本
`D:\ocr-service\scripts\acceptance.py`，结果落盘
`D:\ocr-service\logs\acceptance.json`）：

| 任务 | 图片 | 关键字段 | 结果 |
|---|---|---|---|
| business_license | 0001 / 0002 / 0003 / 0004 | credit_code + name | ✅ 4/4 逐字正确 |
| idcard | 20261030-091616 / 20261030-104635 | id_number + name | ✅ 2/2 逐字正确 |
| bankcard | 0005 | card_number | ✅ 正确 |
| invoice | —— | —— | ⚠️ 语料内无发票样本，未测 |
| table | —— | —— | ⚠️ 无标注基线，仅验证返回可读 markdown |

> 语料里 `0005.jpg` 实为**开户许可证**（不是营业执照），`20261030-091447 /
> 091623 / 103820 / 144258` 是后台表格截图与身份证边角，均非干净样本。
> 上面按"真实类型"标注后跑的，不是"每张图对每类任务"的笛卡尔积——后者
> 大部分是非匹配类型，只要求 HTTP 200 不崩（已验证）。

基线表落盘：`D:\ocr-service\logs\acceptance.json`

### 11.3 性能

一键跑完整验收（脚本 `D:\ocr-service\scripts\acceptance.py`，13 项，含下面
这些性能断言）：

```powershell
D:\ocr-service\.venv\Scripts\python.exe D:\ocr-service\scripts\acceptance.py `
  --base http://192.0.2.10:8000
```

或手工量：

```powershell
# 连续 10 次，记录 P50 / P95
1..10 | ForEach-Object {
  $sw = [Diagnostics.Stopwatch]::StartNew()
  curl.exe -s -X POST http://127.0.0.1:8000/ocr/business_license `
    -H "Content-Type: application/json" -d "@sample.json" | Out-Null
  $sw.ElapsedMilliseconds
}
```

- [x] 单次 P50 记录进本文档 → **P50 2.6–2.9 s，P95 3.3 s**（见 §9.2）
- [x] 并发 4 时无 5xx → 全 200，P50 5.1 s
- [x] 并发 8 时允许出现 429，但不应有 500 → 全 200，P50 ~10 s
- [x] 并发 12 / 16 → 出现 429（预期），无 5xx

### 11.4 降级路径

- [x] Jev 后端不可用时：HTTP 仍 200，`data` 正常返回、`qa.degraded=true`、
      `qa.reason="jev_error"`（已用指向死端口的网关实例验证）
- [ ] OCR 后端不可用时：期望 `status="failed"`、`data` 为空（需停服务，本次未做）
- [x] 恢复两个服务后 `/ready` 回到全 `true`

### 11.5 站点自检

服务自带的两个页面也走真实链路，任何一个坏了页面都有对应表现：

| 页面 | 依赖 | 坏了的表现 |
|---|---|---|
| `/`（体验站点） | `/tasks` `/ready` `/ocr/{task}/upload` | 状态灯灭 / 调用报错 / 任务下拉空 |
| `/guide`（文档站点） | 纯静态 | 打不开就是网关挂了 |

```powershell
Invoke-WebRequest http://192.0.2.10:8000/        # 体验站点
Invoke-WebRequest http://192.0.2.10:8000/guide   # 文档站点
Invoke-WebRequest http://192.0.2.10:8000/docs    # API 文档
```

页面代码在 `src/ocr_service/webui.py`，改完**必须重启网关服务**才生效
（HTML 是 import 时读进内存的常量）。

### 11.6 批量接口验收

一键跑（6 组用例，含逐条失败隔离与边界）：

```powershell
D:\ocr-service\.venv\Scripts\python.exe D:\ocr-service\scripts\acceptance_batch.py `
  http://<host>:8000
```

- [x] `/ocr/batch` 3 条全部 `ok`
- [x] 混入坏图时**只有那一条 failed**，其余照常 `ok`
- [x] 空 `items` → 400
- [x] 超 `BATCH_MAX_ITEMS` → 400
- [x] 未知 task → 404
- [x] **15 条走 batch 全部成功（0 个 429）**，而同样 15 条走单发会掉 4 条

---

## 12. 监控

### 12.1 探针

| 端点 | 用途 | 判 healthy |
|---|---|---|
| `GET :8000/health` | 网关存活，**不探后端** | `{"status":"ok"}` |
| `GET :8000/ready` | 网关可用性，逐个探后端 | `ocr` 与 `jev` 均为 true |
| `GET :8080/health` | OCR 后端 | `{"status":"ok"}` |
| `GET :8081/health` | Jev 后端 | `{"status":"ok"}` |

**注意 `jev: false` 不代表服务不可用**——只是结果会带 `degraded`。
告警规则要对两者区别对待，别因为复核模型抖动就把整个服务摘掉。

`/ready` 额外回报限流/队列状态（见 §8.2），`load.*_waiting` 长期 > 0 说明
后端槽位不够，`stats.rejected` 持续增长说明并发长期压过上限。

`limits` 里现在还有 `batch_max_items`（批量上限），排查「批量报 400」时先看它。
`stats` 里的四个计数器**重启网关即清零**（无持久化），要长期趋势请从日志统计。

### 12.2 llama-server 自带端点

这些端点默认**不全是开的** —— 启动时必须带 `--metrics --slots --props`，
否则访问会 404 / 501。

| 端点 | 看什么 |
|---|---|
| `GET :8080/metrics` | Prometheus 指标：请求数、token 吞吐 |
| `GET :8080/slots` | 并行槽占用 + **每槽 `n_ctx`**（确认 `-c/-np` 是否按预期生效） |
| `GET :8080/props` | 模型与运行时属性，用来确认确实走的 CUDA |

```powershell
# 槽位数量 与 每槽上下文 —— 换机器后必看这两项
curl.exe -s http://127.0.0.1:8080/slots | ConvertFrom-Json |
  ForEach-Object { "slots=$($_.Count) n_ctx=$($_[0].n_ctx)" }
```

`/metrics` 的指标名前缀是 `llamacpp:` 而不是 `tokens_per_second`，上面那条
`Select-String` 可能匹配不到；直接看前几行即可：

```powershell
curl.exe -s http://127.0.0.1:8080/metrics | Select-String "^llamacpp:"
```

### 12.3 网关日志

每条请求一行，包含 `task` `request_id` `status` `verdict` `degraded`
`reason` 与各阶段耗时。这是把调用方投诉对应到具体调用的唯一手段。

```powershell
Get-Content D:\ocr-service\logs\gateway.log -Tail 100
```

建议关注：
- `status=failed` 突然升高 → OCR 后端有问题
- `degraded=true` 持续出现 → Jev 挂了或超时
- `total_ms` 趋势上涨 → 显存/并发压力
- `event=queued` 频繁出现 → 并发开始压过上限，排队已生效
- `status=rejected reason=busy` → 排队 3 s 仍未拿到槽位，已返回 429
- `error=output_truncated` → 模型输出撞上下文上限，**重试无效**，见 §14.5
- `error=empty_extraction` → 模型没返回可解析 JSON，可考虑重试
- `client_ip=...` → 每条请求都记了来源 IP，压测/异常流量可据此定位
- `finish_reason=length` → 同上，输出被截断
- `ratio=...` → 复核得分倍率，持续偏低说明抽取质量下降

### 12.4 系统面

```powershell
nvidia-smi --query-gpu=memory.used,utilization.gpu --format=csv
Get-PSDrive C,D | Select-Object Name,@{n='FreeGB';e={[math]::Round($_.Free/1GB,1)}}
```

或者直接用桌面脚本的第 4 项「查看状态」，上面这些它一次性全打出来。

### 12.5 日志轮转

三个服务的日志都会长。NSSM 自带轮转：

```powershell
nssm set MiniCPM-OCR-Gateway AppRotateFiles 1
nssm set MiniCPM-OCR-Gateway AppRotateBytes 104857600     # 100 MB
```

---

## 13. 故障手册

| 现象 | 首先看 | 原因与处置 |
|---|---|---|
| `/ready` 里 `ocr: false` | `logs\ocr.log` 尾部、`Get-Service` | OCR 进程崩了或还在加载。`nssm restart`；反复崩多半是权重文件损坏（核对 §6 字节数） |
| `/ready` 里 `jev: false`，但 OCR 正常 | `logs\jev.log` | **服务仍可用**，结果会带 `degraded`。重启 Jev 服务 |
| 大量 `429` | 网关日志 | 并发打满。降低调用方并发；不是故障，见 §9.2。**批量场景改用 `/ocr/batch`（§8.3）** |
| 某个调用方持续 `429`，其他正常 | `logs\gateway.log` 搜 `reason=rate_limited` | 它触发了按 IP 限流（§8.4）。调高 `RATE_LIMIT_RPS/BURST`，或让它改用 `/ocr/batch` |
| 所有调用方一起 `429` | `/ready` 的 `stats.rejected` | 不是限流，是全局准入队列满。看 `load.*_waiting` 与 GPU |
| 运维脚本自己被限流 | `RATE_LIMIT_EXEMPT` | 把运维机 IP 加进豁免列表（默认只豁免回环） |
| `status=failed, reason=output_truncated` | `qa.detail` | 模型输出撞上下文上限。**重试无用**——加大 `-c` 或先裁出表格区域（§14.5） |
| `status=failed, reason=empty_extraction` | —— | 模型没返回可解析 JSON。可以先重试一次；持续出现则查提示词是否被照抄 |
| `table` 输出里出现 `表格字符串` / `rows=60` 这类值 | `task_registry.yaml` | 提示词里写了可照抄的字面模板或数字。改成抽象描述（§14.5） |
| 批量接口 400 `too many items` | —— | 单批超过 `BATCH_MAX_ITEMS`（默认 20）。拆成多个 batch 或调高配置 |
| 批量接口超时 | 调用方 timeout | 总耗时 ≈ 条数 × 2.5 s，20 条约 40–60 s。**按条数放宽调用方 timeout**（§8.3） |
| `table` 任务在密集截图上总截断 | —— | 已知限制：16 张语料 8 成 8 败。先裁出表格区域再提交（§14.5） |
| 全部 `status: failed` | `logs\ocr.log` | OCR 后端不可达或超时。检查 8080；若为超时上调 `OCR_TIMEOUT_S` |
| 全部 `status: failed` | `logs\ocr.log` | OCR 后端不可达或超时。检查 8080；若为超时上调 `OCR_TIMEOUT_S` |
| `degraded=true, reason=jev_timeout` 常态化 | `nvidia-smi` 利用率 | GPU 被别的进程抢了。`nvidia-smi --query-compute-apps=pid,used_memory` 找出并停掉 |
| 中文结果是乱码 / 字段全空 | `CJK_FONT_PATH` | 字体没配对，渲染图成了方块，复核失效。见 §4.1 |
| 响应很慢，像回到 CPU 时代 | `nvidia-smi` 显存占用 | `-ngl` 没生效，模型跑在 CPU。用 `--list-devices` 确认二进制带 CUDA |
| CUDA out of memory | `logs\*.log` | `-np` 或 `-c` 过大，或有别的进程占显存。先清理其他租户，再降 `-np` |
| 磁盘满 | `Get-PSDrive C,D` | 多半是 C 盘。检查 `%TEMP%`、pip 缓存是否在 C 盘（§3.3） |
| 服务开机没起来 | `Get-Service MiniCPM-OCR-*` | 依赖顺序 / 启动延迟。确认 `DependOnService` 已设，并确认 StartupType 是 Automatic |
| 调用方报 401 | —— | 配了 `OCR_API_KEYS` 而对方没带 `X-API-Key`。key 由运维分配 |
| `unknown projector type: minicpm_ocr_1_0` | `llama-server --version` | **llama.cpp 版本太旧**，不认识这个投影层类型。见 §5.2 |
| `unsupported decision model type: openbmb-minicpm-ocr-jev` | 同上 | 同上。这个 GGUF 是 decision model，旧版不认 |
| 加载即崩 `GGML_ASSERT(ggml_can_mul_mat(a,b)) failed` | Jev 启动参数 | 启动 Jev 时加了 `--reranking`。这个 flag 与 decision model 冲突，去掉即可（§10.3） |
| `error while handling argument "-mmdev": invalid device: cuda` | 启动参数 | 去掉 `-mmdev`。新版默认就把投影层放 GPU（§7） |
| `POST /v1/chat/completions` 返回 501 | 调用方式 | Jev 是 decision model，要走 `/v1/systemone`（§10.9） |
| `this model needs exactly 2 images` | `/v1/systemone` body | 必须给两张图：原图 + 渲染图，顺序不能反（§10.9） |
| Jev 分数对所有输入都一样 | —— | 用了 `/v1/embeddings`。那个端点返回的分数不随输入变化，不能用（§10.9） |
| 改了 `webui.py` 页面没变化 | —— | HTML 是 import 时读进内存的常量，必须重启网关服务 |
| 桌面脚本报"字符串缺少终止符"/"缺少右 }" | 脚本编码 | ps1 不是 UTF-8 **with BOM**。用 BOM 重存（§10.8） |

**排障顺序固定为：**
`Get-Service` → `/ready` → 三个日志尾部 → `nvidia-smi` → 磁盘。

日常排查直接用桌面脚本的第 4 项「查看状态」，前四步它一次打完。

---

## 14. 升级与回滚

### 14.1 改任务配置（最常见）

改 `task_registry.yaml`（加字段、加新文档类型、调 `jev_margin`）：

```powershell
nssm restart MiniCPM-OCR-Gateway      # 只需重启网关，后端不用动
curl.exe -s http://127.0.0.1:8000/tasks
```

**改 `jev_margin` 之前先读 §14.4。** 那个数字不是随便定的，
调低会让错的结果自动通过。

### 14.2 升级网关代码

```powershell
nssm stop MiniCPM-OCR-Gateway
# 备份并替换 D:\ocr-service\src\
nssm start MiniCPM-OCR-Gateway
curl.exe -s http://127.0.0.1:8000/ready
```

回滚就是把上一版代码放回去重启。网关无状态，回滚没有任何数据代价。

> 注意：改 `src/ocr_service/webui.py`（体验站点 / 文档站点页面）也必须重启，
> 不能只改文件——页面 HTML 是模块 import 时读进内存的常量。

### 14.3 换模型

```powershell
nssm stop MiniCPM-OCR-Gateway
nssm stop MiniCPM-OCR-Server
# 替换 gguf，核对字节数
nssm start MiniCPM-OCR-Server
Start-Sleep 30
nssm start MiniCPM-OCR-Gateway
```

**换模型后必须重跑 §11.2 的功能验收。** 抽取质量会变，
`jev_margin` 也可能不再适用。

### 14.4 调 `jev_margin`（复核阈值）

`jev_margin` 不是"绝对分数阈值"，而是**相对倍率**：

```
accept  ⟺  score(渲染图) ≥ (1 + jev_margin) × score(打乱的渲染图)
```

每次复核都会额外提交一份"把抽取字段的字符随机打乱"的渲染图作为负样本，
要求真实渲染图的得分显著高于它。这样设计是因为 **Jev 的绝对分数会随图片
漂移**（实测同一张图 0.0006，另一张 0.26），设固定阈值必然误判。

| `jev_margin` | 效果 |
|---|---|
| 调高 | 更严格，更多结果被标 `jev_reject` |
| 调低 | 更宽松，**错的结果会自动通过** |

当前值 `0.5`（即要求正样本得分达到负样本的 1.5 倍）。调这个数字之前先在
测试语料上跑一遍，看 `reject` 率的变化。

调完只需重启网关（后端不动）：

```powershell
nssm restart MiniCPM-OCR-Gateway
```

### 14.5 调 `table` 任务的输出预算

`table` 是唯一需要单独配 `max_tokens` 的任务（在 `task_registry.yaml` 里），
因为它的输出是整张 markdown 表格，远大于其他任务的字段 JSON。

```
可用输出预算 = 每槽上下文 − prompt_tokens
             = 6144 − ~1150 ≈ 5000
```

当前 `max_tokens: 4096`，留了余量。**调这个值有两条硬约束：**

1. **不能超过上面算出的预算**，否则会撞上下文而不是撞 `max_tokens`，
   表现为 `finish_reason=length` → `output_truncated`。
2. **提示词里绝对不能出现具体数字或字面 JSON 模板**。实测模型会照抄：
   写了 `60` 就会得到 `rows=60`，写了 `"markdown": "表格字符串"` 就会
   得到整段占位符。约束只能用抽象表述（"表格很长时只输出前面一部分"）。

> 已知限制：密集截图类表格（几百个单元格）仍会截断，实测语料 16 张里
> 8 张成功、8 张 `output_truncated`。这类图片目前的可靠做法是**先裁出表格区域
> 再提交**，而不是整图送进去。

### 14.6 图片预处理（别随便改，实测很敏感）

网关对进来的图做三件事：EXIF 矫正 → 超过 1600px 才缩放 → **必要时**重编码成 JPEG。
最后那条「必要时」是重点，调错了会显著影响识别质量。

**实测证据**（同一张 `20261030-091447.jpg`，同一提示词，temperature=0）：

| 输入 | 结果 |
|---|---|
| 原始 JPEG 字节 | 1530 tokens，正常结束 ✅ |
| 缩放 1600 + q92 / q95 / q97 | 1542–1550 tokens，正常结束 ✅ |
| **只重编码、不缩放，q92** | **跑到 4096 上限被截断，JSON 解析失败** ❌ |
| 旧版本：缩放 1600 + **q90** | 截断 ❌ |

**一个像素、两点 JPEG 质量的差异就能让结果翻转。** 所以现在的策略是：

1. 原图已经是 **≤1600px 的 JPEG**、且没有 EXIF 旋转、且 <6 MB → **原样透传**，
   不做任何重编码（省 CPU 也保精度）。
2. 必须重编码时，质量默认 **95**（`REENCODE_QUALITY`），
   **不要调回 90**——旧版本就是 90，正好落在失败点上。
3. 缩放上限 1600（`MAX_IMAGE_SIDE`）本身是有效的，不要因为上面那条就取消缩放。

> 这一条也解释了「为什么调提示词在 table 上时好时坏」：变量太多且互相干扰。
> 定位问题时请**先固定图片预处理**，再动提示词。

---

## 15. 部署后请回填本文档

以下数字**已在 2026-11-03/04 于 OCR-GPU-01 实测并回填**（见 §9.2）：

| 待回填项 | 位置 | 状态 |
|---|---|---|
| 单次调用 P50 / P95 耗时 | §9.2、§11.3 | ✅ P50 2.6–2.9 s / P95 3.3 s |
| 两个服务起来后的实际显存占用 | §7 | ✅ 约 17.6 GB（OCR `-c` 提到 24576 后约 6.2 GB，见 §15.2） |
| 4090 上的最优 `-np` / `MAX_INFLIGHT` | §9.2 | ✅ OCR `-np 4 -c 24576` / Jev `-np 2` / `MAX_INFLIGHT=10` |
| 每类文档 5 张图的准确率基线 | §11.2 | ⚠️ 语料只有 4 张营业执照 + 2 张身份证 + 1 张银行卡，见 §11.2 实测记录 |
| 批量接口是否解决 429 | §8.3 | ✅ 15 条批量全部成功（单发时 4 条 429） |

**下次部署照着 §0.1 的踩坑清单走一遍，能省掉绝大部分排查时间。**

### 15.1 容量结论（面向"要不要加机器"这个问题）

业务量按"一天 500 户、集中在 2 小时内提交"估算 ≈ **每分钟 4 个请求**。
实测单机在并发 4 时 P50 约 5 s，远低于这个到达率所需的服务能力。
**一台 4090 专用足够，不需要集群、不需要双卡 TP。**

真正需要处理的不是"算力总量不够"，而是**突发到达时的排队**：
单次请求内含 3 次模型推理，若后端 `-np` 太小，突发会在 llama-server 内部
排队且不可观测。本部署已通过三件事解决：

1. 后端 `-np` 从 2/1 提到 **4/2**（并同步加大 `-c`，避免每槽上下文被摊薄）
2. 网关按后端槽位设 `OCR_CONCURRENCY=4` / `JEV_CONCURRENCY=2`，
   把排队留在网关这一层（可观测、可限时）
3. 网关 `MAX_INFLIGHT=10` + `QUEUE_WAIT_MS=3000`：突发先排队 3 s 再 429
4. **批量场景改用 `POST /ocr/batch`**：一次提交多条只占 1 个槽位，
   15 / 20 条实测全部成功、0 个 429（见 §8.3）

> 单发超过 10 条仍会 429——这是**刻意保留**的：交互场景需要快速失败，
> 批量场景应该用 batch。两条路径按场景分开，而不是把上限一味调高。

---

## 16. 附：脚本与文件清单

### 16.1 部署与运维脚本

| 路径 | 用途 |
|---|---|
| `D:\ocr-service\scripts\install_services.bat` | **一键重新注册三个服务** + 防火墙规则（需管理员）。幂等，可反复跑 |
| `D:\ocr-service\scripts\restart_all.bat` | 停 → 起 → `curl /ready`（需管理员） |
| `D:\ocr-service\scripts\dl2.ps1` | 下载模型权重，带断点续传 + 字节数校验 |
| `D:\ocr-service\scripts\acceptance.py` | **基础验收**，13 项断言，结果落盘 `logs\acceptance.json` |
| `D:\ocr-service\scripts\acceptance_batch.py` | **批量接口 + 截断检测验收**（6 组用例） |
| `D:\ocr-service\scripts\acceptance_ratelimit.py` | **按 IP 限流验收**（突发/恢复/豁免/批量计数） |
| `D:\ocr-service\scripts\diag_table_sweep.py` | `table` 任务全语料扫描，看哪些图会截断 |
| `D:\ocr-service\scripts\diag_concurrency.py` | 并发扫描，定位 429 边界与容量曲线 |
| `D:\ocr-service\scripts\gguf_meta2.py` | 扫 gguf 的 KV 键，排查权重文件版本问题 |
| `D:\ocr-service\scripts\probe_jev*.py` | Jev 接口探测（摸清 `/v1/systemone` 用法的脚本，留档备查） |
| `docs/async-jobs-design.md` | 异步任务系统设计（**已评估，暂不实施**） |

日常控制脚本（见 §10.8），与本文档同目录：

| 路径 | 用途 |
|---|---|
| `D:\MiniCPM-OCR\MiniCPM-OCR-Service.bat` | **双击这个** |
| `D:\MiniCPM-OCR\MiniCPM-OCR-Service.ps1` | 实际控制逻辑 |

### 16.2 一键冒烟

```powershell
$ErrorActionPreference = "Stop"
$h = "http://127.0.0.1:8000"

Write-Host "== ready =="
curl.exe -s "$h/ready"; ""

Write-Host "== tasks =="
curl.exe -s "$h/tasks"; ""

Write-Host "== backends =="
"ocr: " + (curl.exe -s http://127.0.0.1:8080/health)
"jev: " + (curl.exe -s http://127.0.0.1:8081/health)

Write-Host "== slots =="
"ocr slots: " + ((curl.exe -s http://127.0.0.1:8080/slots | ConvertFrom-Json).Count)
"jev slots: " + ((curl.exe -s http://127.0.0.1:8081/slots | ConvertFrom-Json).Count)

Write-Host "== gpu =="
nvidia-smi --query-gpu=memory.used,memory.total --format=csv

Write-Host "== disk =="
Get-PSDrive C,D | Select-Object Name,@{n='FreeGB';e={[math]::Round($_.Free/1GB,1)}}
```

不过日常直接用桌面脚本的第 4 项更省事，上面这些它全包了。

### 16.3 对外地址

| 站点 | 地址 |
|---|---|
| 体验站点 | http://192.0.2.10:8000/ |
| 文档站点 | http://192.0.2.10:8000/guide |
| API 文档 | http://192.0.2.10:8000/docs |

两个页面都由网关自己挂在 `/` 和 `/guide` 上——**同源，所以只有一个端口、
一条防火墙规则、一个可能填错的 URL**。页面代码在 `src/ocr_service/webui.py`。

> 上面三个地址里的 `192.0.2.10` 是**示例地址**（RFC 5737），换服务器后自己改；
> 启停脚本的 `status` 会自动探测并打印正确的地址（§10.8）。

---

## 17. 移植清单（部署到另一台服务器）

本文大部分内容是**这台机器**的实测记录。迁到新机器时，**下面这些必须改**，
其余可以直接沿用。

### 17.1 必须改（写死的这台机器的值）

| 位置 | 现值 | 怎么改 |
|---|---|---|
| `DEPLOYMENT.md` 各处的 IP | `192.0.2.10` | 换成新机器 IP（或统一改成 `<host>`） |
| 防火墙规则源网段 | `192.0.2.0/24` | 换新机器的办公网段（`install_services.bat` 里） |
| NSSM 的 `AppParameters` | `D:\llama.cpp\bin-b12034\...` | 换新机器的 llama.cpp 路径（**版本必须够新，见 §5.2**） |
| 网关 `AppEnvironmentExtra` | `D:\ocr-service\...` | 换新机器的部署路径 |
| `REGISTRY_PATH` | `D:\ocr-service\task_registry.yaml` | 同上 |
| `CJK_FONT_PATH` | `C:\Windows\Fonts\msyh.ttc` | Windows 通用；Linux 换 Noto 路径（§4.1） |
| 启停脚本顶部常量 | 服务名 / 端口 | 改了服务名或端口才需要改；**IP 不用改，脚本自适应** |

### 17.2 必须重新实测（数字会变）

| 项 | 为什么 | 怎么测 |
|---|---|---|
| `-np` / `-c` | 显存和算力不同。**每槽上下文 = `-c` / `-np`，一般保持 6144 不要低于 4096** | 起后端看 `/slots` 的 `n_ctx` |
| `MAX_INFLIGHT` / `QUEUE_WAIT_MS` | 吞吐不同 | `scripts\diag_concurrency.py` 扫一遍 |
| `OCR_CONCURRENCY` / `JEV_CONCURRENCY` | **必须等于对应后端 `-np`** | 看 `/ready` 的 `load` |
| 单次耗时 P50/P95 | 换 GPU 必变 | `scripts\acceptance.py` |
| `table` 的 `max_tokens` | 受每槽上下文限制 | §14.5 的公式 |
| `jev_margin` | 复核分数分布会变 | 测试语料跑一遍看 reject 率（§14.4） |
| `RATE_LIMIT_RPS` / `BURST` | 吞吐不同，公平份额也不同 | `scripts\acceptance_ratelimit.py` |

### 17.3 必须验证（不做会踩坑）

- [ ] `llama-server.exe --list-devices` 能看到 CUDA 设备
- [ ] **llama.cpp 版本认这两个模型**：`minicpm_ocr_1_0` 投影层 + `openbmb-minicpm-ocr-jev`
      决策模型（§5.2，**这是最容易卡住的一步**）
- [ ] 两个 gguf 的字节数与 §6 表格一致
- [ ] `/ready` 返回 `ocr:true jev:true tasks:5`
- [ ] `/slots` 的 `n_ctx` 符合预期
- [ ] `nvidia-smi` 显存占用**不是 0**（是 0 说明模型在 CPU）
- [ ] 跑 `scripts\acceptance.py` 13/13
- [ ] 跑 `scripts\acceptance_batch.py` 全通
- [ ] 跑 `scripts\acceptance_ratelimit.py` 全通（限流生效且探测端点不受限）
- [ ] 防火墙：源网段对、端口只开 8000

### 17.4 可以直接沿用（与机器无关）

- 全部源码（`src\ocr_service\`）、`requirements.txt`
- `task_registry.yaml` 的结构与提示词（**但 `max_tokens` 要按 §14.5 重算**）
- 全部脚本：`install_services.bat`、`restart_all.bat`、验收/诊断脚本
- 启停脚本 `MiniCPM-OCR-Service.ps1`（只改顶部常量，IP 自适应）
- 本文档的**排障思路**（§13）和**踩坑清单**（§0.1）

### 17.5 换机器时最容易漏的四件事

1. **llama.cpp 版本**——旧版不认这两个模型，会花很久在「为什么加载不了」上（§5.2）
2. **`-c` 被 `-np` 均分**——只加 `-np` 会摊薄每槽上下文（§9.1）
3. **防火墙 profile 可能是关的**——这台机器三个 profile 全关，规则形同虚设，
   换机器后务必用 `Get-NetFirewallProfile` 确认到底开没开（§10.10）
4. **前面加了反向代理就必须改限流取 IP 的方式**——否则所有请求共用一个桶（§8.4）

---

## A. 当前验证环境（WSL2 + 纯 CPU，办公网 192.0.2.11）

**如果你要维护的是现在已经在跑的这套，看这一节就够了。** 上面 §1–§16 是
迁到 OCR-GPU-01 用的。

### A.1 拓扑：为什么同事访问不到 127.0.0.1

```
同事机器 192.0.2.x
      │
      ▼
Windows 宿主  192.0.2.11 : 8000   ← netsh portproxy + 防火墙（限 192.0.2.0/24）
      │
      ▼
WSL2 虚拟机   198.51.100.229 : 8000  ← 网关进程（必须绑 0.0.0.0）
      ├──> 127.0.0.1:8080  llama-server (OCR)
      └──> 127.0.0.1:8081  llama-server (Jev)
```

WSL2 跑在 NAT 后面的独立子网（宿主 `vEthernet (WSL)` 是 203.0.113.1，
虚拟机是 198.51.100.x）。**虚拟机的 IP 宿主外面的机器根本路由不到**，
所以网关无论绑什么都只有宿主机看得到。让同事访问到，靠的是宿主机上的
`netsh interface portproxy` 转发 + 一条入站防火墙规则。

三件事必须同时成立，缺一个就访问不到：

| 必要条件 | 怎么确认 |
|---|---|
| 网关绑 `0.0.0.0`（不是默认的 `127.0.0.1`） | `ss -ltnp \| grep 8000` 看到 `0.0.0.0:8000` |
| 宿主机 portproxy 规则指向**当前的** WSL IP | `netsh interface portproxy show all` |
| 防火墙放行 8000（限源网段） | `netsh advfirewall firewall show rule name="MiniCPM-OCR Gateway (TCP 8000)"` |

### A.2 开机后做什么

**什么都不用做。** 已经注册了 Windows 计划任务 `MiniCPM-OCR Service`，
用户每次登录时自动执行，延迟 30 s（等网卡拿到地址，`expose_lan.sh`
要读它）：

```powershell
Start-ScheduledTask -TaskName 'MiniCPM-OCR Service'          # 手工补一次
Get-ScheduledTaskInfo -TaskName 'MiniCPM-OCR Service' `
  | Select-Object LastRunTime, LastTaskResult                # 0 = 上次成功
```

它跑的是 `scripts/start_all.sh`，一个脚本做完下面四件事并按顺序等待——
**顺序是被强制的，不是靠 sleep**：llama-server 加载完模型之前端口会应答但
不能服务，所以每个阶段都 block 在自己的 HTTP 探测上（每个最多等 6 分钟）。

| 阶段 | 幂等行为 |
|---|---|
| 两个后端 | 端口已在监听 → 原样保留，不重启（模型加载很贵） |
| 网关 | 端口被占 → 先 `pkill` 再起，保证能吃到代码改动 |
| `expose_lan.sh` | 删旧规则加新规则，最后 curl `/ready` 自检 |

启动日志：`~/ocr-service/logs/logon.log`（三个进程各自还有一份日志）。

注册脚本是 `scripts/register_task.ps1`，改完 `start_all.sh` 重新跑一次即可
覆盖（`-Force`，不提问）：

```powershell
powershell -ExecutionPolicy Bypass -File scripts\register_task.ps1
powershell -ExecutionPolicy Bypass -File scripts\register_task.ps1 -Uninstall
```

> 踩过的坑：任务的 stdout 重定向**不能写 `C:\...`**。重定向由 bash 处理，
> 它把 `C:\Users\<user>\...` 当相对路径（`\` 后跟中文目录名不存在），
> 脚本还没跑就失败退出 1，且任何地方都看不到日志。日志路径留在发行版
> 内部（`/home/<user>/ocr-service/logs/logon.log`）才行。

要手工起（调试时），等价的三步是：

```bash
~/ocr-service/scripts/start_ocr_server.sh
~/ocr-service/scripts/start_jev_server.sh
cd ~/ocr-service && HOST=0.0.0.0 ./scripts/start_gateway.sh
LAN_IP=192.0.2.11 ./scripts/expose_lan.sh
```

### A.3 为什么重启后要重跑

**WSL2 的 IP 是动态分配的**（`/etc/resolv.conf` 每次生成、`.wslconfig` 里
`networkingMode=nat`）。`wsl --shutdown` 或宿主重启之后虚拟机拿到新 IP，
portproxy 规则还指向旧地址——连接会超时而不是报错，很难一眼看出原因。

这正是那个计划任务存在的理由，也是它每次登录都跑一遍的原因。手工重跑
`scripts/start_all.sh` 效果相同。

注意计划任务是 **AtLogOn** 不是 AtStartup：开机时还没有属于这个用户的 WSL
会话，也没有网络地址可读。

### A.4 浏览器测试台

`http://192.0.2.11:8000`（和 `/ui`）是服务自带的测试页面，由网关自己
挂在 `/` 上——同源，所以不需要第二个端口、第二条转发规则、第二个同事可能
填错的 URL。

它是真实调用，不是演示：用户上传的文件走完整 OCR + 复核链路，原始 JSON
原样展示。给同事试用直接发这个地址即可。页面代码在 `src/ocr_service/webui.py`，
它需要 `/tasks`、`/ready`、`/ocr/{task}/upload` 三个接口，其中任何一个坏了
页面都会有对应表现（状态灯灭 / 调用报错）。

### A.5 性能现实（纯 CPU）

| 阶段 | 实测 |
|---|---|
| OCR 字段抽取 | ~76 s |
| Jev 复核（两次调用） | ~50 s |
| **单次合计** | **~126 s** |
| 并发 | `MAX_INFLIGHT=4`，再高只会排队 |

**调用方 timeout 必须 ≥ 180 s**（这是为什么 `Settings.ocr_timeout_s` 定成
180 而不是 30）。迁到 4090 后预计降到 ~10 s，届时 §9 的表格才适用。

测试台页面上写了"约 2 分钟"，就是为了让人不要在 90 s 时以为卡死而关页面。

### A.6 这套环境不能承诺什么

接入方在 `/guide` 页面上看到的四条限制，运维也要知道：

1. **宿主机关机或无人登录即服务中断**，且无告警（计划任务只在登录时触发）
2. **IP 变了转发规则就失效**（见 A.3）
3. **无鉴权**（`X-API-Key` 已实现未启用）
4. **CPU 推理慢**，不适合批量

所以它是**联调 / 准确率验证 / 演示**环境。接生产链路前必须先迁 OCR-GPU-01。
