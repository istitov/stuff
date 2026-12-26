---
tags:
  - NPU
  - LLM inference
  - speech-to-text
---

# Run FastFlowLM on an AMD Ryzen AI NPU

This guide covers the `amdxdna` kernel driver, the default XRT runtime and
`sci-ml/fastflowlm`. Check [hardware support](#hardware) and
[kernel configuration](#kernel) before installing the packages.

## Quickstart

**Requires a supported XDNA 2 NPU** (see [Hardware](#hardware)); XDNA 1
parts (Ryzen 7040 / 8040) are not supported.

With the overlay enabled ([Setup](../setup.md)), accept the licenses for the
NPU firmware and the XRT driver plugin, which a default profile does not:

```text title="/etc/portage/package.license/stuff"
dev-libs/xdna-driver linux-fw-redistributable
dev-libs/xrt-xdna AMD-Binary-Only
```

Then install the NPU LLM runtime — which pulls the `amdxdna` driver (plus
firmware) and the XRT runtime in as dependencies — and load the kernel module,
as root:

```bash title="root #"
emerge -av sci-ml/fastflowlm
modprobe amdxdna
```

If the kernel's own `amdxdna` module was already loaded, reboot instead of
running `modprobe`; switching to the packaged module needs a reboot.

Check [locked memory](#locked-memory-required) before loading a model.
If you changed the limit, log out and back in first.

Then validate the stack, pull a model, and run it on the NPU, as a normal
user:

```bash title="user $"
flm validate
flm pull llama3.2:3b
flm run llama3.2:3b
```

## Prerequisites

### Hardware

`fastflowlm` requires AMD's **XDNA 2** NPU. Its current
[upstream support statement](https://github.com/ROCm/FastFlowLM#readme) names
Strix, Strix Halo, Kraken, and Gorgon Point. Product branding spans Ryzen AI 300
/ Max 300 and newer parts, so confirm an individual SKU against the current
upstream support list rather than inferring support from the marketing series
alone:

| Upstream family label | Typical series |
|---|---|
| Strix | Ryzen AI 300 |
| Strix Halo | Ryzen AI Max 300 |
| Kraken (AMD: Krackan Point) | Ryzen AI 300 |
| Gorgon Point | Ryzen AI 400 |

!!! warning "XDNA 1 is not supported"
    The first-generation XDNA NPU in **Ryzen 7000 / 8000** parts (Phoenix
    `7040`, Hawk Point `8040`) is **not** supported by `fastflowlm`, which needs
    XDNA 2. Those chips do carry an NPU that the `amdxdna` driver binds, but no
    LLM-runtime path here uses it. On those machines, run LLMs on the CPU or
    the iGPU instead — `llama.cpp` (CPU by default, `USE=vulkan` for the iGPU);
    see the [AI stack map](../ai-stack.md#runtimes-and-servers).

The stack here is run-verified on **Strix Point** (Ryzen AI 9 HX 370). The
other rows are upstream-supported, not independently tested by this overlay.

`dev-libs/xdna-driver` installs both the out-of-tree kernel module and its
matching NPU firmware under `/lib/firmware/amdnpu`; emerging
`sci-ml/fastflowlm` pulls that package in automatically.

### Kernel

`dev-libs/xdna-driver` builds the `amdxdna` module **out of tree** and installs
it with priority over any in-tree copy. So the in-tree driver
(`CONFIG_DRM_ACCEL_AMDXDNA`) is optional. The packaged out-of-tree module keeps
the driver and firmware pairing tested by this stack; mixing another module or
firmware can expose a different `vbnv` string that XRT rejects. It needs only the
subsystem and the IOMMU from the kernel:

- `CONFIG_DRM_ACCEL` — the compute-accelerator subsystem the NPU registers under
- `CONFIG_AMD_IOMMU` — required for the NPU's DMA

If either option is missing, the kernel must be reconfigured, rebuilt, and the
machine rebooted **before** `modprobe amdxdna` can succeed — the module fails
to load (or the device never appears) on a kernel without them. Switching a
running system between the in-tree and out-of-tree module likewise requires a
reboot.

## The stack, bottom up

`emerge sci-ml/fastflowlm` pulls every lower layer automatically. What it brings
in, and why:

| Package | Role |
|---|---|
| `dev-libs/xdna-driver` | The `amdxdna` kernel module **and** the NPU firmware. |
| `dev-util/xrt` | AMD/Xilinx Runtime (XRT) — the user-space runtime; ships the `xrt-smi` management tool. |
| `dev-libs/xrt-xdna` | The XDNA plugin that teaches XRT to talk to the NPU. |
| `sci-ml/fastflowlm` | **NPU-first LLM runtime** (`flm`) — the piece that actually executes models on the NPU. |

Two optional layers sit on top:

- **`sci-ml/lemonade`** — a local, OpenAI-compatible inference *server*
  (`lemond`, default port **13305**). Built with `USE=system-fastflowlm` it
  routes NPU inference through the packaged fastflowlm, giving any
  OpenAI-style client a local NPU endpoint.
- **`sci-ml/amd-gaia`** — AMD's agent framework. Its default backend is
  lemonade at lemond's default address (`http://localhost:13305/api/v1`); set
  `LEMONADE_BASE_URL` to point it at another lemonade server.

!!! note "What about `onnxruntime` / `amd-quark`?"
    `sci-libs/onnxruntime` in this overlay builds for the CPU, optionally with
    CUDA (`USE=cuda`) — it has no NPU (VitisAI) execution provider, so it is
    **not** an NPU inference path.
    `dev-python/amd-quark-bin` is a model-*quantization* toolkit, not a runtime.
    Neither is needed for the NPU LLM path above.

## Locked memory (required)

For interactive use, run `ulimit -l` as the account that will run `flm`.
If it already reports `unlimited`, skip this step. Otherwise, on systems
using PAM limits, set the limit for that account. Replace `alice` with
the login name.

```text title="/etc/security/limits.d/99-amdxdna.conf"
alice  soft  memlock  unlimited
alice  hard  memlock  unlimited
```

Log out and back in for it to take effect (check with `ulimit -l`). The
`fastflowlm` service units (`USE=openrc` / `USE=systemd`) already raise this for
the daemon; the limits file is what covers interactive `flm run`.

## Running a model

Confirm the NPU stack is healthy, download a model, and chat with it — as a
normal user:

```bash title="user $"
flm validate
flm pull llama3.2:3b
flm run llama3.2:3b
```

With the default XRT runtime, use `xrt-smi` to list the device and firmware
and run the basic NPU tests. Skip these XRT checks on an HRX build.

```bash title="user $"
xrt-smi examine
xrt-smi validate
```

For speech recognition, use a build with audio support (`USE=audio` on
1.0.16 and 1.0.17). To serve Whisper alongside the chat model, run

```bash title="user $"
flm pull whisper-v3:turbo
flm serve llama3.2:3b --asr 1
```

In the maintainer's measurements this path was slower and less accurate than
whisper.cpp on the Radeon 890M of the same laptop, especially for Russian; see
[Whisper accuracy and speed on FLEURS](../benchmarks/whisper-on-fleurs.md).

### Use FastFlowLM through Lemonade

For the OpenAI-compatible API, add this line to your package USE settings.

```text title="/etc/portage/package.use/lemonade"
sci-ml/lemonade system-fastflowlm
```

Install `sci-ml/lemonade` as root with `emerge -av sci-ml/lemonade`.
Check the [LAN discovery settings](lemonade.md) before starting the server.
If you already use Lemonade, check the
[configured FastFlowLM executable](lemonade.md#use-packaged-backends).

Run `lemond` as your regular user. Leave it running and open a second
terminal. Run `lemonade list` and choose a model from **Lemonade's** catalog
for `lemonade chat MODEL`. Names can differ from those in `flm list`.
The default API base URL is `http://127.0.0.1:13305/api/v1`.

!!! note "NPU versus the integrated GPU"
    In the [NPU versus Radeon 890M study](../benchmarks/npu-vs-890m.md) on a
    Ryzen AI 9 HX 370, median request time was lower through
    `llama.cpp[vulkan]` on the 890M in all twelve model/input comparisons. The
    NPU drew less socket power in every comparison, but not consistently less
    energy per request, and reached the first answer sooner in three
    longer-context comparisons. FastFlowLM changes both its runtime and weight
    formats quickly, so benchmark the installed version instead of treating
    those results as a hardware constant.

## Upgrading FastFlowLM

If you use [converted models](npu-custom-models.md), run `flm-custom-sync`
as each user who maintains a registry; the registry includes a copy of the
packaged model list. Then restart any service using that registry.

### Client changes in 1.0.17

- Use `/v1/chat/completions` for chat. The `/v1/completions` endpoint
  now passes prompts through unchanged and returns HTTP 400 for decision
  and transcription models.
- For forced tool calls, switch from `qwen3vl-flash:4b` to `qwen3vl-it:4b`.
- Only Muse Glimmer tags accept `video_url`. Other models now return
  HTTP 400 for that input.

### Model changes in 1.0.16

- Gemma 4 models may appear outdated in `flm list`. The next pull or run
  updates the configuration and tokenizer, about 32 MB, and keeps the weights.
- Gemma 4 and Nemotron 3.5 Bolt reject malformed tool arguments with HTTP 400.
  For `gemma4-it`, encode the arguments object as a JSON string once.
- `whisper-v3:turbo` changed its long-audio decoder. Transcripts of long
  recordings can differ from earlier versions.

### Older model caches

If you still have Qwen3.5 or Qwen3.6-MoE weights from before 1.0.3,
run `flm pull MODEL` for each affected tag. The old Q4_1 weights are
incompatible with the Q4_K versions.

### Switching runtimes

If you enabled the HRX preview and want to switch back to XRT, rebuild
with `USE=-hrx`.

### Through Lemonade

For service and download settings when using FastFlowLM through Lemonade,
see [Lemonade and AMD GAIA](lemonade.md).

## Running as a service

The OpenRC and systemd services set the locked-memory limit for the daemon.
Both listen on `127.0.0.1` by default. Check `FLM_HOST` if you previously
changed the listener. Stop any foreground server using the same port first.

**OpenRC** — enable `USE=openrc` and set `FLM_USER` in
`/etc/conf.d/fastflowlm` to the account that owns the models. The service runs
as `FLM_USER:FLM_USER`, so that account needs a group of the same name. As
root, run

```bash title="root #"
rc-service fastflowlm start
rc-update add fastflowlm default
```

**systemd** — enable `USE=systemd`. The system unit runs as the named user
and a group of the same name. Override `FLM_MODEL` / `FLM_HOST`
/ `FLM_PORT` / `FLM_PMODE` / `FLM_ASR` / `FLM_EMBED` / `FLM_EXTRA_OPTS` in
`/etc/default/fastflowlm@alice` (replacing `alice` with the serving user) if
the defaults don't fit, then enable it, as root:

```bash title="root #"
systemctl enable --now fastflowlm@alice.service
```

Models live under `~/.config/flm/` (override with `FLM_MODEL_PATH`); the catalog
`flm pull` draws from is `/opt/fastflowlm/share/flm/model_list.json`.
Model files are user data rather than portage-owned distfiles. Read the elog
after FastFlowLM upgrades: an upstream quantization-format change can require a
re-pull before an existing model will load.

A fine-tune of a catalog model can be converted and registered beside the
catalog; see [Running a fine-tune on the NPU](npu-custom-models.md), which
also lists ready-made conversions.

## Open kernels: OpenFlowLM

`sci-ml/openflowlm` packages
[OpenFlowLM](https://github.com/Atomic-Germ/OpenFlowLM-Next), a community fork
of FastFlowLM that replaces the closed NPU kernels with open AIE designs
compiled from source. It installs alongside fastflowlm (under
`/opt/openflowlm`, command `oflm`) and needs the same driver, XRT and
[locked-memory](#locked-memory-required) setup.

Upstream has not tagged a release yet, so the package is a live ebuild with no
keywords and has to be accepted explicitly:

```text title="/etc/portage/package.accept_keywords/openflowlm"
sci-ml/openflowlm **
```

```bash title="root #"
emerge -av sci-ml/openflowlm
```

The build compiles the open kernels in a Python virtual environment holding the
mlir-aie and Peano toolchain wheels, so it needs network access and adds a
long kernel-compile step. Two parts are left out:

- the open BERT embedding kernels, whose export needs the NPU itself, so
  `bge-*`, `all-minilm`, `nomic-embed-text` and `gte-multilingual` do not load;
- the `granite42-3b` and `phi4-mini-4b` kernel sets, which currently fail to
  build upstream.

Usage mirrors `flm`, as a normal user:

```bash title="user $"
oflm validate
oflm pull lfm2:1.2b
oflm run lfm2:1.2b
```

Open kernel sets are matched per model, so not every model uses them — Qwen3
4B has one, Qwen3 0.6B does not. Those models, and the families without an
open design (vision, audio, Gemma 4, GPT-OSS, Whisper), run on the closed
FastFlowLM kernels that OpenFlowLM still ships. The open path announces itself
when the model loads, for example
`[OFLM]  LFM2 on the open kernels (…/open_kernels)`; without that line the
closed path ran.

Unless `OFLM_MODEL_PATH` (or fastflowlm's `FLM_MODEL_PATH`) is set, `oflm`
keeps its models in `~/.config/oflm/` if that exists and otherwise in
fastflowlm's `~/.config/flm/`, so models pulled with `flm` serve both
runtimes. Moving that directory to `~/.config/oflm/`, as `oflm`'s notice
suggests, would hide the models from `flm`. The installed `oflm` wrapper also
sets `OFLM_CONFIG_PATH`; leave it set, because `oflm` honours fastflowlm's
`FLM_CONFIG_PATH` too and would otherwise read FastFlowLM's model catalog.
There are no service units yet; `oflm serve MODEL` runs the
OpenAI-compatible server in the foreground.

## Troubleshooting

- **`flm` fails immediately / the NPU isn't found** — check that `ulimit -l`
  reports `unlimited` (see above) and that `lsmod | grep amdxdna` shows the
  module loaded. On an XRT build (`USE=-hrx`), confirm XRT sees the NPU
  device directly with `xrt-smi examine`; the NPU should be listed. The
  kernel-side driver probe shows in `journalctl -kg xdna`.
- **The module won't load after a kernel change** — rebuild it
  (`emerge --oneshot dev-libs/xdna-driver`) and reload with
  `modprobe -r amdxdna && modprobe amdxdna`. Switching between the in-tree and
  out-of-tree module needs a full reboot.
- **`xrt-smi validate` sees the device but every test fails** — the system is
  probably on the stock in-tree module and/or stock firmware. Confirm
  `dev-libs/xdna-driver` is installed (it ships the newer module plus the
  `npu.dev.sbin` firmware the tools expect), then reboot so the packaged
  module replaces the in-tree one.
- **`emerge --sync stuff` reports nothing to do** — make sure the overlay was
  added first with `eselect repository enable stuff` (which needs
  `app-eselect/eselect-repository` installed).

## See also

- [fastflowlm.com](https://fastflowlm.com/) — the NPU LLM runtime
- [Atomic-Germ/OpenFlowLM-Next](https://github.com/Atomic-Germ/OpenFlowLM-Next)
  — the open-kernel fork
- [lemonade-server.ai](https://lemonade-server.ai/) — the local AI server
- [amd/xdna-driver](https://github.com/amd/xdna-driver) and
  [Xilinx/XRT](https://github.com/Xilinx/XRT) — driver and runtime upstreams
- [Linux `amdxdna` driver docs](https://docs.kernel.org/accel/amdxdna/amdnpu.html)
  — the kernel-side NPU driver reference
- [Arch Wiki: Neural processing unit](https://wiki.archlinux.org/title/Neural_processing_unit)
  — distro-neutral NPU detection / verification reference
