# Windows 落地差异

读它，是因为 Windows 有两个不同形态，走错路线会白干半天：
**WSL2 里的 Linux（按 references/linux.md 办）** 和 **原生 Windows**。本文件只讲后者。

原生 Windows 是这套部署**唯一被真机完整验证过的形态**：下面所有 GPU 参数是在
一台 RTX 4090 / 24 GB 上一条条量出来的（见 `docs/MiniCPM-OCR_DEPLOYMENT.md`，
那份文档带真实主机名和内网 IP，**读数值，别把地址抄进任何可分享的东西**）。
先看 SKILL.md 的「GPU boxes: the parameters that decide whether it works」，
那六条是这里所有命令行取值的来由。

## 形态判定

```powershell
$PSVersionTable.PSVersion        # 有输出 = 原生 PowerShell
uname -s                          # bash 里跑出来 Linux = 在 WSL 里
```

原生 Windows 上三个进程全是 Windows 进程，用 NSSM 托管，不下 bash 参与。

## 前提：C 盘

llama.cpp 编译和模型都会在临时目录写几个 GB。**先把 TMP/TEMP 挪出 C 盘**
（系统 → 高级系统设置 → 环境变量），否则 16 GB 的 C 盘会在中途满掉，
表现是编译报莫名其妙的错而不是"磁盘不足"。

## 二进制：版本有下限，这是第一件事

MiniCPM-OCR 的投影层类型是 `minicpm_ocr_1_0`，Jev 的架构字符串是
`openbmb-minicpm-ocr-jev`。**旧版 llama.cpp 一个都不认识**，启动时直接报
`unknown projector type` / `unsupported decision model type`，看起来像权重坏了，
其实是二进制太旧 —— 真机上 8 个旧二进制全部不支持。

- **推荐官方预编译 `b12034` 或更新**（release 里带 `win-cuda-cu12.x-x64` 的那个），
  解压即用，实测可用下限就是 `b12034`。
- 自己编：VS 2022 + CMake，`cmake -B build -DGGML_CUDA=ON -A x64`，
  编完 `llama-server --list-devices` 必须列出 `CUDA0`。

先确认版本和 CUDA 两件事再往下走 —— 否则后面每一步排障都白排，因为失败现象
长得像权重或显存问题。

## 字体

```powershell
Test-Path C:\Windows\Fonts\msyh.ttc     # 微软雅黑，多数中文 Windows 有
```

设 `CJK_FONT_PATH=C:\Windows\Fonts\msyh.ttc`。在 WSL 里则写 `/mnt/c/Windows/Fonts/msyh.ttc`。
缺它不报错，只是 Jev 的复核分全变成噪声。

## 先手工跑通，再注册服务

服务化之后排障成本高一个数量级。开两个 PowerShell 窗口，直接敲下面两条命令
（不依赖 bash，所以也不受 `start_*.sh` 缺 flag 的影响）：

**窗口 1 — OCR backend（8080）**

```powershell
D:\llama.cpp\bin-b12034\llama-server.exe `
  -m D:\models\minicpm-ocr\MiniCPM-OCR-1_0-Q8_0.gguf `
  --mmproj D:\models\minicpm-ocr\mmproj-model-f16-4x.gguf `
  --host 127.0.0.1 --port 8080 `
  -c 24576 -np 4 -cb -t 16 -ngl 99 --image-max-tokens 1024 `
  --metrics --slots --props --no-webui
```

**窗口 2 — Jev backend（8081）**

```powershell
D:\llama.cpp\bin-b12034\llama-server.exe `
  -m D:\models\minicpm-ocr-jev\MiniCPM-OCR-Jev-Q8_0.gguf `
  --mmproj D:\models\minicpm-ocr-jev\mmproj-model-f16.gguf `
  --host 127.0.0.1 --port 8081 `
  -c 8192 -np 2 -t 16 -ngl 99 --image-max-tokens 1024 `
  --metrics --slots --props --no-webui
```

**窗口 3 — 验证**

```powershell
curl.exe -s http://127.0.0.1:8080/health
curl.exe -s http://127.0.0.1:8081/health
curl.exe -s http://127.0.0.1:8080/props      # 找 n_ctx_slot，这是每槽上下文
curl.exe -s http://127.0.0.1:8080/slots
nvidia-smi --query-gpu=memory.used --format=csv,noheader
```

两个 `/health` 通、`/props` 里每槽 ≥ 4096、显存被实际占用，才算真起来。
**只 listening 不算数**：加载失败的服务照样监听、照样回 200。

上面命令行里每一个值都是量出来的，不是凑出来的：

| 参数 | 值 | 为什么 |
|---|---|---|
| `--image-max-tokens 1024` | **两个后端都要** | 不设时一张图能占 12 万 token，上下文和显存一起撑爆 |
| `-c 24576` / `-np 4`（OCR） | 池 / 槽 | **每槽 = `-c ÷ -np` = 6144**。只加 `-np` 不加 `-c`，`-np 8 -c 8192` 每槽只剩 1024，长文档静默截断 |
| `-c 8192` / `-np 2`（Jev） | 同上 | 每槽 4096。decision model 单槽很占显存，再加大收益递减 |
| `-t 16` | 物理核心数 | GPU 上瓶颈在 GPU，线程给足但别超配到超线程数（无收益） |
| `--metrics --slots --props` | 开监控端点 | 不开 `/slots`、`/props` 全是 404，`doctor.sh` §4 就无从报每槽上下文 |
| `--no-webui` | 关自带 UI | 体验站点由网关自己提供，不需要第二套 |

三个 flag **不要写**，写了要么起不来要么调不通：

- **`-mmdev cuda`** —— 该 flag 期望 `--list-devices` 输出里的设备名，真机上所有
  二进制都报 `invalid device: cuda`（传 `CUDA0` 也失败）。新版默认就把投影层放
  GPU，`--mmproj-offload` 同样是默认行为。视觉层是否真在 GPU 上，看启动日志里的
  `load_model: loaded multimodal model, '<mmproj 路径>'` 和 `nvidia-smi` 占用。
- **`--reranking`（Jev）** —— Jev 是 decision model，加这个 flag 在加载阶段直接
  `GGML_ASSERT(ggml_can_mul_mat(a, b)) failed` 崩溃，多种 `-c` / `-ngl` / `-b`
  组合无一例外。正确入口是网关走 `POST /v1/systemone`，body 必须两张图。
- **`--jinja`** —— 实测落地那套命令没带它；网关自己拼 prompt，不需要它。

## NSSM 注册三个服务

跑通之后，把上面两条命令原样搬进 AppParameters。

```powershell
nssm install ocr-backend "D:\llama.cpp\bin-b12034\llama-server.exe"
nssm set ocr-backend AppParameters `
  "-m D:\models\minicpm-ocr\MiniCPM-OCR-1_0-Q8_0.gguf --mmproj D:\models\minicpm-ocr\mmproj-model-f16-4x.gguf --host 127.0.0.1 --port 8080 -c 24576 -np 4 -cb -t 16 -ngl 99 --image-max-tokens 1024 --metrics --slots --props --no-webui"
nssm set ocr-backend AppDirectory "D:\ocr-service"
nssm set ocr-backend AppStdout  "D:\ocr-service\logs\ocr-backend.log"
nssm set ocr-backend AppStderr  "D:\ocr-service\logs\ocr-backend.log"
nssm set ocr-backend AppRestartDelay 10000
nssm set ocr-backend AppExit Default Restart
nssm set ocr-backend AppRotateFiles 1
nssm set ocr-backend AppRotateBytes 104857600
```

```powershell
nssm install jev-backend "D:\llama.cpp\bin-b12034\llama-server.exe"
nssm set jev-backend AppParameters `
  "-m D:\models\minicpm-ocr-jev\MiniCPM-OCR-Jev-Q8_0.gguf --mmproj D:\models\minicpm-ocr-jev\mmproj-model-f16.gguf --host 127.0.0.1 --port 8081 -c 8192 -np 2 -t 16 -ngl 99 --image-max-tokens 1024 --metrics --slots --props --no-webui"
nssm set jev-backend AppDirectory "D:\ocr-service"
nssm set jev-backend AppStdout "D:\ocr-service\logs\jev-backend.log"
nssm set jev-backend AppStderr "D:\ocr-service\logs\jev-backend.log"
nssm set jev-backend AppRestartDelay 10000
nssm set jev-backend AppExit Default Restart
nssm set jev-backend AppRotateFiles 1
nssm set jev-backend AppRotateBytes 104857600
```

注意 jev 的 mmproj 是 `mmproj-model-f16.gguf`（无 `-4x` 后缀），OCR 的才是 `-4x`。
`-t` 用 `bash scripts/plan.sh --dry-run` 打出来的 THREADS，别照抄这里的 16。
改了 `-np` 就同步改 `-c`，改完重启对应服务再看一遍 `/props`。

网关（8000）：

```powershell
nssm install ocr-gateway "D:\ocr-service\.venv\Scripts\python.exe"
nssm set ocr-gateway AppParameters `
  "-m uvicorn ocr_service.entrypoint:app --host 0.0.0.0 --port 8000 --workers 1"
nssm set ocr-gateway AppDirectory "D:\ocr-service"
nssm set ocr-gateway AppEnvironmentExtra PYTHONPATH=D:\ocr-service\src OCR_BACKEND_URL=http://127.0.0.1:8080 JEV_BACKEND_URL=http://127.0.0.1:8081 REGISTRY_PATH=D:\ocr-service\task_registry.yaml CJK_FONT_PATH=C:\Windows\Fonts\msyh.ttc MAX_INFLIGHT=4 OCR_TIMEOUT_S=120 JEV_TIMEOUT_S=120 LOG_LEVEL=INFO
nssm set ocr-gateway AppStdout "D:\ocr-service\logs\gateway.log"
nssm set ocr-gateway AppStderr "D:\ocr-service\logs\gateway.log"
```

没有 venv 就把第一行的 python.exe 换成 `python`。三个服务都要先建 `D:\ocr-service\logs`。

> **`AppEnvironmentExtra` 必须一次性整体写入，多个变量之间用空格分隔。**
> 分多条 `nssm set ... AppEnvironmentExtra` 调用时，后面的会覆盖前面的 ——
> 真机上表现为"明明改了环境变量，服务起来还是旧行为"，极难往这个方向想。
> 查当前值：`nssm get ocr-gateway AppEnvironmentExtra`。

`MAX_INFLIGHT` 取 OCR 后端的 `-np`（这里是 4）：比它大是让请求堆在网关里，
比它小是在 GPU 还有余量时拒活。

> 真机那份网关上还有 `QUEUE_WAIT_MS` / `OCR_CONCURRENCY` / `JEV_CONCURRENCY` /
> `BUSY_THRESHOLD` —— **本仓库没有这些**。这里满了是立即 429，调用方指数退避。
> 别在部署说明里承诺它们。

`nssm start ocr-backend` 逐个起。**注意 NSSM 不管加载顺序**：网关会在模型还在加载
时就起来，开机后头一两分钟调用失败是正常的，让调用方退避重试，别加 sleep。

改了 `src/ocr_service/webui.py` 之后**必须重启网关**：HTML 是 import 时读进内存的
常量，不重启页面不会变。

## WINDOWS 上 MODEL_DIR 的默认位置是错的

`start_*.sh` 和 `plan.sh` 的 `MODEL_DIR` 默认 `$HOME/models`（git-bash 里就是
`C:\Users\<你>\models`）。**C 盘只有 16 GB 时这里必炸**，而且炸在编译或加载中途，
报错像"奇怪的 IO 错"而不是"磁盘不足"。每台 Windows 机器第一步都是：

```powershell
$env:MODEL_DIR='D:\models\minicpm-ocr'; $env:JEV_MODEL_DIR='D:\models\minicpm-ocr-jev'
```

或者干脆先设成系统级环境变量再跑任何脚本。

## 防火墙

```powershell
New-NetFirewallRule -DisplayName "MiniCPM-OCR Gateway (TCP 8000)" -Direction Inbound `
  -Protocol TCP -LocalPort 8000 -RemoteAddress <办公网段>/24 -Action Allow -Profile Any
```

`-RemoteAddress` 限定允许的来源网段，因为默认没有鉴权。别省这个参数，也别图省事写
`Any` —— 在没有鉴权的服务上那等于对整网开放。同事换了网段或加了 VPN 之后被拒，
几乎总是这一条没跟上，用 `Set-NetFirewallRule -RemoteAddress` 原地改，不要删了重建。

## 混合模式的 Windows 形态

先看 **空闲**显存，不看总显存（`nvidia-smi --query-gpu=memory.used,memory.total`）：

| 空闲显存 | 模式 | 后端命令 |
|---|---|---|
| ≥ ~18 GB | `gpu` | 带 `-ngl 99` |
| ~8–18 GB | `hybrid` | Jev **删掉** `-ngl 99`（`--image-max-tokens 1024` 保留） |
| < ~8 GB | `cpu` | 两个后端都删掉 `-ngl 99` |

这与 SKILL.md 的模式表一致：GPU 上已经跑了别的服务就用 `hybrid`。24 GB 且**空闲**
时 `gpu` 没错 —— 判断依据是剩余，不是型号。实测两个模型全上 GPU 稳定在
**17.6 GB / 24 GB**，其中大头是 OCR 侧图像 token 的 KV，不是 Jev 的权重，
所以 `hybrid` 省下的是 Jev 那一份，**不会让服务挤进 8 GB**。

NSSM 下"混合"就是一条命令删几个参数，不是改代码。改完 `nssm restart jev-backend`。

**`--image-max-tokens 1024` 在任何模式下都不要删** —— 它管的不是 GPU 而是上下文，
纯 CPU 一样会撑爆。

## 脚本编码：UTF-8 with BOM

所有 `.ps1` 必须存成 **UTF-8 with BOM**。存成无 BOM 的 UTF-8 时，PowerShell 5.1
按本地代码页读中文，报"字符串缺少终止符""缺少右 }"这类跟实际语法毫无关系的错，
而脚本本身的语法一点问题都没有。

## WSL 形态下的计划任务

`scripts/register_task.ps1` 那条路（AtLogOn + 30 秒延迟）是给 **WSL** 用的，
不是给原生 Windows 的：它调的是 `wsl.exe bash -lc`，原生 Windows 没有 wsl 这层。
两个坑记一下：

- 触发器是 **AtLogOn 不是 AtStartup** —— 无人登录的机器不会起来
- 日志重定向**必须写在发行版内部路径**（`/home/.../logs/logon.log`），
  写 `C:\...` 会被 bash 当成没有父目录的相对路径，重定向先失败，
  于是任务返回 1 且任何地方都没有日志

## 未验证

- 预编译 Windows CUDA 包的具体文件名随 release 变，下之前先看当次 release 的 assets
- NSSM 在无人登录下跑 CUDA 进程的稳定性（部分环境需要勾选"允许服务与桌面交互"或改用计划任务）
- `b12034` 是实测可用下限，不是唯一可用；更新的 release 尚未逐条复测
