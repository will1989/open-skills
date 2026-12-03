---
name: deploy-minicpm-ocr-service
display_name: "MiniCPM-OCR部署"
description: Use when deploying the MiniCPM-OCR service (llama.cpp mmproj backends + Python gateway + browser test bench) onto a new Windows, Linux, WSL or macOS box — especially when choosing pure-CPU vs GPU vs hybrid placement, when a GPU box comes up slow, refuses to load a model, or silently truncates long documents, or when it works locally but colleagues are refused at "/" including after a reboot or from another subnet.
---

# Deploy MiniCPM-OCR Service

## Overview

One gateway, two `llama-server` processes, one browser page. Everything that
differs between a Windows box, a Linux server, a WSL distro and a Mac is
**which environment variables are set** — not different scripts. Two tools do the
work: `scripts/plan.sh` decides the variables and writes `deploy.env`;
`scripts/doctor.sh` checks the result layer by layer.

**Run plan first, always.** It never starts anything. Read its output before you
act on it — it prints the mode it chose, the device flags, the font it found, and
every weight file that is still missing.

Everything this file says about GPU parameters is **measured, not inferred**:
see `docs/MiniCPM-OCR_DEPLOYMENT.md`, a completed 4090 deployment. All hostnames,
LAN addresses and local user paths in that doc have been replaced with RFC 5737
example addresses and placeholders — substitute your own host IP, subnet and paths
at deploy time. Never commit real internal addresses to a shared repository.

## When to Use

- Deploying onto a new machine (any of Windows / Linux / WSL / macOS)
- Asked for "pure CPU", "GPU" or "hybrid" — see Mode below
- GPU box is up but slow, or answers `/health` and then fails on real input
- `unknown projector type` / `unsupported decision model type` at startup
- Long documents come back with missing fields only under concurrency
- Service is up locally but colleagues get nothing at `http://<host>:8000/`
- After moving weights to another disk or rebuilding llama.cpp

Already know it is a specific failure? Go straight to the relevant section of
`references/<os>.md` and to Common Mistakes.

## Prompts That Work

Name the symptom rather than the skill — that is what triggers this file. These
are what operators actually type; `<...>` is the only part to fill in.

| 场景 | 提示词 |
|---|---|
| 新机器 | 把 MiniCPM-OCR 服务部署到这台机器上，跑起来之后同事要能访问 `http://<这台机器>:8000/`。先给我方案再动手。 |
| 指定模式 | 这台是纯 CPU 开发机，用 `cpu` 模式部署，先跑 plan 不要直接起服务。 |
| 显存紧张 | 4090 上已经跑了别的服务占着 13GB 显存，用 `hybrid` 模式部署，别动 OCR 主模型。 |
| 起不来 | llama-server 起不来，报 `unknown projector type`，帮我确认是不是版本问题。 |
| 并发下丢字段 | 单张跑都对，一并发字段就缺，是不是上下文被摊薄了。 |
| 慢得像没用 GPU | 服务跑起来了但单次还是要一两分钟，确认到底跑在 CPU 还是 GPU 上。 |
| 同事访问不到 | 服务在这台机器上能打开，但同事访问 `http://<这台机器>:8000/` 连接被拒绝（带上同事的 IP），排查一下。 |
| 重启后失效 | 重启之后同事就打不开页面了，昨天还好好的。 |
| 跨网段 | 某个同事访问不到，我这台正常 —— 他在别的网段（带上他的 IP）。 |
| 换机器 / 重建 | llama.cpp 重新编译过了，重新部署一遍并确认真的跑在 GPU 上。 |
| 纯诊断 | 跑一遍 `doctor.sh`，把结果逐条解释一下。 |
| 确认设备 | 不确定这套部署到底跑在 CPU 还是 GPU 上，帮我确认。 |
| 验收 | 部署完之后用真实营业执照做一次上传验证，不要只看 `/health`。 |

## Mode

Three modes, one knob. Decide by **what the GPU is for**, not by whether one exists.

| mode | OCR model | Jev model | pick it when |
|---|---|---|---|
| `cpu` | CPU | CPU | no accelerator, or validating correctness |
| `gpu` | GPU | GPU | ≈17 GB VRAM free; default answer on a 24 GB card |
| `hybrid` | GPU | CPU | VRAM tight, or the GPU is shared with another service |

`hybrid` is not "GPU but slower". Jev answers **one short classification** at the
end of a request; giving it VRAM buys a caller nothing you can feel, so when VRAM
is the constraint this is the layer to give up first. Be realistic about how much
that buys: on the measured 4090 box both models together settle at **17.6 GB of
24 GB**, and the larger share is image-token KV on the OCR side, not Jev's
weights. `hybrid` frees Jev's share; it does not make the service fit in 8 GB.

`auto` (default) picks `gpu` only when **both** the device and the binary can do
it — a CPU-only `llama-server` accepts `-ngl 99` and ignores it, which presents as
"GPU enabled but nothing got faster".

## GPU boxes: the parameters that decide whether it works

Everything below was a real startup failure on a 4090, not a tuning preference.
The bundled `scripts/start_*.sh` do **not** pass all of these — see the warning at
the end.

**1. llama.cpp has a version floor.** The projector type is `minicpm_ocr_1_0`
and the Jev architecture string is `openbmb-minicpm-ocr-jev`. Old builds
recognise neither and fail at startup with `unknown projector type` /
`unsupported decision model type`. Measured working floor is the official
prebuilt **`b12034`**. Check before anything else — this is the single most
expensive way to lose an afternoon, because it looks like bad weights.

**2. `--image-max-tokens` is mandatory on both backends.** Unset, one image can
claim ~120 000 tokens and blow the context (and the VRAM budget) on its own.
Measured value: `1024`.

**3. `-c` is a pool divided by `-np`.** Per-slot context = `-c` / `-np`. Raising
`-np` without raising `-c` shrinks every slot: `-np 8 -c 8192` gives 1024 tokens
per slot, and long documents then truncate **silently** — single-image tests keep
passing while concurrent ones lose fields. Measured: OCR `-np 4 -c 24576`
(6144/slot), Jev `-np 2 -c 8192` (4096/slot). Keep per-slot ≥ 4096.

**4. `MAX_INFLIGHT` should sit at the OCR backend's `-np`** (measured 4). Above
that you are queueing inside the gateway; below it you are rejecting work the GPU
could be doing. Note the deployed fork also exposes a gateway wait queue
(`QUEUE_WAIT_MS`) and per-backend caps (`OCR_CONCURRENCY` / `JEV_CONCURRENCY`);
**this repo has none of those** — being full returns 429 immediately and callers
must back off exponentially. Do not document or promise those knobs here.

**5. Do not pass `-mmdev`.** It expects a device name from `--list-devices` and
the value `cuda` fails to parse on every modern build (`invalid device: cuda`).
Modern builds put the projector on the GPU by default; `--mmproj-offload` is also
default now. Passing either buys nothing and can stop the process from starting.

**6. Jev is a decision model, not a chat model.** `POST /v1/chat/completions`
returns 501, `--reranking` crashes the process, and `/v1/embeddings` returns a
score that does not vary with the input. The only working entry point is
`POST /v1/systemone` with **exactly two images**. Its `/health` being 200 proves
nothing about whether it can score.

> **The bundled `scripts/start_ocr_server.sh` / `start_jev_server.sh` are behind
> this list.** They hardcode `-c 8192`, pass `-mmdev ... --mmproj-offload`, and
> never pass `--image-max-tokens`; `start_jev_server.sh` also pins `-np 1` where
> measurement says 2. On `cpu` mode none of this bites, because the GPU flag
> block is empty there. On a GPU box either run the flags by hand using the full
> command in `references/<os>.md`, or fix the scripts first — and say which you
> did.

## Sequence

```bash
bash scripts/plan.sh --mode gpu        # writes deploy.env; use --dry-run to look first
. ./deploy.env
bash scripts/start_all.sh              # idempotent: re-running recovers a half-started box
bash scripts/doctor.sh                 # exits non-zero if anything actually FAILs
```

`start_all.sh` waits on each stage's HTTP probe before starting the next. A
"process exists" check is useless here: a server still loading answers on the
port but cannot serve, so ordering without waiting produces a gateway that is up
and a service that is not.

`plan.sh` only ever prints what is **missing**. Silence after it is not
confirmation that anything is present — verify, do not assume. Use
`--dry-run` plus `ENVFILE=/tmp/plan-check.env` (an env prefix, not an argument)
when you want to look without disturbing the real `deploy.env`.

Then open `http://<this box>:8000/` — the test bench is mounted at `/` inside the
gateway itself, same origin, so there is no second port to publish. **Upload a
real document**: on CPU the first call is ~2–3 min; on the measured 4090 it is
P50 2.6–2.9 s single, 5.1 s at concurrency 4, ~10 s at concurrency 8.

Per-OS differences (NSSM vs systemd vs launchd, Metal vs CUDA, font paths, WSL
portproxy) are in:

- `references/linux.md` — native Linux **and WSL**
- `references/macos.md`
- `references/windows.md`

Read the one that matches before you touch anything OS-specific.

## Common Mistakes

Every one of these was a real failure, not a hypothetical.

| Mistake | Symptom | Fix |
|---|---|---|
| llama.cpp older than `b12034` | refuses to start: `unknown projector type` / `unsupported decision model type` | use the official prebuilt `b12034` or newer |
| No `--image-max-tokens` | context blown by a single image; VRAM far above estimate | `--image-max-tokens 1024` on **both** backends |
| Raising `-np` without raising `-c` | fine single-threaded, missing fields under concurrency | per-slot = `-c` / `-np`; keep ≥ 4096 |
| Passing `-mmdev cuda` | `invalid device: cuda`, process will not start | drop `-mmdev`; modern builds default to GPU |
| Treating Jev as a chat model | 501 on `/v1/chat/completions`; crash with `--reranking`; constant score from `/v1/embeddings` | `POST /v1/systemone`, exactly two images |
| `MAX_INFLIGHT` far from backend `-np` | either 429s with an idle GPU, or latency hidden in the gateway | set it to the OCR `-np` |
| Gateway left on its default `127.0.0.1` | works locally, refused from another machine | `HOST=0.0.0.0` |
| WSL without a portproxy | same, and no amount of rebinding helps — the VM is behind the host's NAT | `scripts/expose_lan.sh` from inside WSL |
| Firewall scope too narrow (WSL portproxy is up, gateway is `0.0.0.0`, still refused) | works for some colleagues, refused for others on another subnet | get their IP **first**, then `SUBNET=<their subnet>/<bits> bash scripts/expose_lan.sh` — it updates the rule, it does not skip it |
| Portproxy pointing at a stale VM IP | worked yesterday, refused after `wsl --shutdown` | re-run `expose_lan.sh`; `doctor.sh` §7 names this |
| No CJK font (or Linux path left on another OS) | **no error**; every `qa` score becomes a meaningless number | set `CJK_FONT_PATH`, check `doctor.sh` §6 |
| CPU-only `llama-server` with `GPU=1` | flags accepted, ignored, still slow | `doctor.sh` flags ~idle VRAM alongside listening backends |
| Trusting that the models loaded | gateway answers `/health`, calls fail | block on `GET /ready`; it probes both backends |
| Weights on a Windows mount in WSL (`/mnt/c`, `/mnt/f`) | slow, flaky loads; 9p is not for multi-GB reads | put them on the distro's ext4 |
| Running `expose_lan.sh` on macOS/Linux | netsh/powershell do not exist there | never; bind `0.0.0.0` instead |
| Assuming a service manager handles load order | first minutes after boot fail | `After=` orders process start, not model load — retry, don't sleep |
| `AppEnvironmentExtra` in several `nssm set` calls (Windows) | env change looks applied, service behaves the old way | one call, space-separated; `nssm get ... AppEnvironmentExtra` to confirm |
| `.ps1` saved as UTF-8 without BOM | "字符串缺少终止符" / "缺少右 }" in a syntactically fine script | re-save as UTF-8 **with** BOM (PowerShell 5.1) |
| Editing `webui.py` and expecting the page to change | page unchanged after a correct edit | HTML is read at import — restart the gateway |

## Verification

`doctor.sh` is the check, and its exit status is the contract. It reports in this
order, so the first FAIL is the layer that broke: weights → binary → accelerator
→ **backends: listening, `/health`, slot count, per-slot context** → HTTP
(`/ready`, `/tasks`, `GET /`) → font → reachability.

Two GPU-specific checks: a backend whose per-slot context is under 4096 is
reported as a failure risk (silent truncation), and VRAM near zero while both
backends listen means `-ngl` never applied. `/slots` only exists when the backend
was started with `--metrics --slots --props`; when it 404s doctor says which flag
is missing rather than implying the backend is down.

WARNs are survivable but mean something will bite later. A missing CJK font is a
WARN, not a FAIL, because the service genuinely answers — with QA numbers that
mean nothing. Treat that one as blocking anyway.

**This copy of `doctor.sh` has diverged from `scripts/doctor.sh` in the repo** —
the §4 backend checks above (slot count, per-slot context, ~idle VRAM) exist only
here. If you copy the skill's scripts into a checkout, say so: an operator who
later diffs against the repo will otherwise see an unexplained fork. `plan.sh` is
still identical.

## Real-World Impact

Measured on the CPU-only WSL validation box: a real business-licence upload
returned correct fields, `ratio 3.49`, `auto_pass`, in 176 s. One silent
rendering failure and that `3.49` would have been a different meaningless number
— hence the font check being louder than the service's own error handling.

Measured after moving to a 4090: the same call is P50 2.6–2.9 s, both models
settle at 17.6 GB of 24 GB, and every one of the six GPU items above cost real
debugging time to find. They are listed in the order they were discovered, which
is roughly the order they will bite you.
