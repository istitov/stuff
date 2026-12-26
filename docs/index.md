---
title: local AI & GPU compute on Gentoo
---

# stuff overlay

A [Gentoo](https://wiki.gentoo.org/wiki/Main_Page) ebuild overlay that ships
hard-to-package software as first-class Portage citizens — dependency-resolved,
installed and tracked by Portage, and built from source where upstream permits.
Prebuilt components remain explicit in package metadata and these guides; many
use `-bin` names or binary-specific licenses instead of being hidden inside an
unmanaged environment.

`stuff` is a multi-niche overlay. Its primary focuses are: **local
AI & GPU compute** (AMD Ryzen-AI / NPU · AMD ROCm · NVIDIA CUDA, with LLM
runtimes and the PyTorch / ONNX ecosystem) · **materials science** (SAXS / SANS
/ XAFS / XRD / Rietveld · electron microscopy · SPM · micromagnetism) ·
**`pf-sources`** (the full pf-kernel patchset, plus a stable-tracking
`pf-sources-extended` tier) · **DeaDBeeF** plugins · **TeX Live** · a **Qt5**
revival mirror · a **Python 2** legacy preservation layer.

For readers coming from other distributions, the advantage is that the overlay
extends Gentoo's dependency graph instead of bypassing it. Source-capable
components build against the machine's selected hardware and libraries, with
optional features tailored through USE flags. Prebuilt payloads remain explicit
in package metadata and under Portage's control, but their upstream-fixed
feature sets naturally offer less build-time tailoring. Portage upgrades,
rebuilds, or removes the declared chain through the same interface as the main
Gentoo repository.

Every ebuild is build-tested before it lands, using the relevant supported
path: amd64 systems cover the ROCm and CUDA build configurations, while ebuilds
carrying `~arm64` are validated on arm64. Hardware-dependent runtime checks are
performed where matching devices are available.

**Get started:** [enable the overlay and accept its keywords](setup.md), then
pick a guide below. The Gentoo Wiki
[Overlay:Stuff](https://wiki.gentoo.org/wiki/Overlay:Stuff) page is the neutral
enable reference.

## Start here: Ryzen AI

On a Ryzen AI laptop or mini-PC (such as Strix Point, Krackan Point, Strix Halo
or Gorgon Point) this
route ends with a language model answering prompts on the NPU. It needs an
XDNA 2 NPU ([supported parts](guides/ryzen-ai-npu.md#hardware); Ryzen 7040 /
8040 are not) and a kernel with `CONFIG_DRM_ACCEL` and `CONFIG_AMD_IOMMU`.
`ulimit -l` must print `unlimited`; if not, create the
[locked-memory](guides/ryzen-ai-npu.md#locked-memory-required) limits file and
log in again. Then enable the overlay, as root:

```bash title="root #"
emerge --ask app-eselect/eselect-repository
eselect repository enable stuff
emerge --sync stuff
```

Accept the testing keyword for the four overlay packages in the chain and the
two licenses for the NPU firmware and the XRT driver plugin, then install the
runtime and load the kernel module:

```text title="/etc/portage/package.accept_keywords/stuff"
sci-ml/fastflowlm ~amd64
dev-libs/xdna-driver ~amd64
dev-util/xrt ~amd64
dev-libs/xrt-xdna ~amd64
```

```text title="/etc/portage/package.license/stuff"
dev-libs/xdna-driver linux-fw-redistributable
dev-libs/xrt-xdna AMD-Binary-Only
```

```bash title="root #"
emerge -av sci-ml/fastflowlm
modprobe amdxdna
```

If the kernel's own `amdxdna` module was already loaded, reboot instead of
running `modprobe`: switching to the packaged out-of-tree module needs a reboot.
FastFlowLM 1.0.16 and older also need `sci-ml/fastflowlm FastFlowLM-NPU-Binary`
in the license file; from 1.0.17 it is MIT.

As a normal user, `lsmod` should then show the module and `xrt-smi examine`
list the NPU and its firmware; `flm run` opens a chat, and an answer to a typed
prompt is the model running on the NPU:

```bash title="user $"
lsmod | grep amdxdna
xrt-smi examine
flm validate
flm pull llama3.2:3b
flm run llama3.2:3b
```

**Integrated GPU instead:** `sci-misc/llama-cpp` with `USE=vulkan` runs models
on the Radeon iGPU without the NPU stack; follow
[llama.cpp, Ollama & llama-swap](guides/llama-setup.md#vulkan). Everything
else: the [Ryzen AI NPU guide](guides/ryzen-ai-npu.md), [Setup](setup.md) and
the [AI / ML stack map](ai-stack.md).

## Guides

Step-by-step walkthroughs for the overlay's headline stacks:

- [**The AI / ML stack**](ai-stack.md) — orientation map: which runtime for
  which hardware (NPU / ROCm / CUDA / CPU).
- [**Check the GPU hardware version**](guides/hardware-targets.md) — detect the
  AMD `gfx*` target or NVIDIA compute capability and configure Portage's build
  variables.
- [**Mantid**](guides/mantid.md) — launch Workbench and run Python scripts.
- [**Lemonade and AMD GAIA**](guides/lemonade.md) — configure services,
  network visibility and packaged inference backends.
- [**AMD Ryzen AI NPU**](guides/ryzen-ai-npu.md) — the XDNA driver plus an
  NPU-first LLM runtime; from a stock install to a model running on the NPU.
- [**Fine-tunes on the NPU**](guides/npu-custom-models.md) — convert your own
  fine-tune to FastFlowLM's format and serve it on the NPU.
- [**vLLM**](guides/vllm.md) — high-throughput serving on CPU, NVIDIA CUDA, or
  AMD ROCm, with backend-specific build and host setup.
- [**llama.cpp, Ollama & llama-swap**](guides/llama-setup.md) — the lighter local
  inference path across CPU, CUDA, ROCm, and Vulkan, plus model routing with
  llama-swap.
- [**Fine-tuning, Unsloth & RAG**](guides/fine-tuning-rag.md) — QLoRA
  fine-tuning (bitsandbytes / peft / trl), packaged Unsloth + Studio, and a
  local Qdrant vector store.
- [**ComfyUI + TRELLIS**](guides/comfyui.md) — node-based generative-AI
  workflows, plus the TRELLIS image-to-3D pipeline (Gaussian-splat / mesh).
- [**Qt5 LTS**](guides/qt5-lts.md) — the 5.15.19 LTS mirror and KDE patch
  collection, so Qt5 apps keep building now that `::gentoo` has dropped the slot.
- [**TeX Live**](guides/texlive.md) — the current TL2025 / TL2026 collections
  kept ahead of `::gentoo`, with the LaTeX build tooling.

## What's in the overlay

An overview of the major areas. The
[README](https://github.com/istitov/stuff#readme) carries the authoritative,
current package list; this page is the orientation.

### AI & GPU compute

NPU-first LLM tooling for AMD Ryzen AI (`fastflowlm` and its open-kernel fork
`openflowlm`, `lemonade`, the `amdxdna` driver and XRT runtime);
backend-agnostic local LLM serving (`llama.cpp`, `ollama`, `vllm`,
`koboldcpp`, the `llama-swap` proxy, plus CLI and browser clients); and a
**fine-tuning + RAG stack** (`bitsandbytes`, `peft`, `trl`, `unsloth`, and the
`qdrant` vector database). Also included: a
speech / audio ML stack (Whisper, sherpa-onnx, pyannote diarization); the
surrounding PyTorch / ONNX ecosystem (Lightning, torchmetrics, onnxruntime,
FAISS); the source-built ROCm / HIP **10.2** stack, ahead of `::gentoo`'s
10.1, with selected 10.1 packages and forks plus the 10.0 and 7.2.4 lines
kept; and NVIDIA CUDA, RAPIDS GPU memory management and Dask-CUDA, and a
3D-generative (Gaussian-splat / mesh) cluster. Start with the [AI / ML stack map](ai-stack.md), the
[fine-tuning & RAG guide](guides/fine-tuning-rag.md), or the
[ComfyUI + TRELLIS guide](guides/comfyui.md) for image-to-3D.

### Materials science

Electron microscopy — the full HyperSpy / 4D-STEM stack, plus gwyddion for SPM
(AFM / STM); small-angle and X-ray-absorption analysis (`mantid`, `sasview`,
`bornagain`, `xraylarch`, `demeter`); micromagnetism (`mumax`, `oommf`,
`vampire`); and X-ray powder diffraction / Rietveld refinement (`bgmn`,
`profex`).

### Revival mirrors & extras

A **Qt5** 5.15.19-LTS mirror (excluding QtWebEngine) with the KDE Qt5 Patch
Collection, so Qt5 consumers
keep building — see the [Qt5 LTS guide](guides/qt5-lts.md); a current
**[TeX Live](guides/texlive.md)** kept ahead of `::gentoo`; a **Python 2** preservation layer for
gwyddion's `pygwy` bindings; twenty-six **DeaDBeeF** plugins; the
**`pf-sources`** kernel; and a long tail of niche tools (XMPP clients,
collaborative editing, 3D-printing, SuiteSparse, retro / fun). The full list
lives in the [README](https://github.com/istitov/stuff#readme).

## Overlay mirrors

- [github.com/istitov/stuff](https://github.com/istitov/stuff) (primary)

Auto-mirrored on every push:

- [gitlab.com/istitov/stuff](https://gitlab.com/istitov/stuff)
- [codeberg.org/istitov/stuff](https://codeberg.org/istitov/stuff)

*Versions move quickly. After synchronizing the repositories and refreshing the
eix cache, `eix --in-overlay stuff` shows the packages and versions currently
provided by the overlay.*
