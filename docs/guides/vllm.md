---
tags:
  - ROCm
  - CUDA
  - LLM inference
---

# Serve models with vLLM on Gentoo

[vLLM](https://docs.vllm.ai/) is the high-throughput serving option in `stuff`:
continuous batching, concurrent requests, a Python API, and an
OpenAI-compatible HTTP server. The ebuild supports three mutually exclusive
inference targets — **CPU**, **NVIDIA CUDA**, and **AMD ROCm** — selected by USE
flag.

vLLM has no Vulkan backend. For Vulkan, broader consumer-GPU support, GGUF
models, or a substantially lighter build, use the
[llama.cpp, Ollama, and llama-swap guide](llama-setup.md).

## Choose a backend

| Hardware | Package setting | Notes |
|---|---|---|
| CPU | `dev-python/vllm cpu` | Builds the native CPU inference target. |
| NVIDIA GPU | `dev-python/vllm cuda` | Builds CUDA extensions with the system CUDA toolkit. |
| AMD GPU | `dev-python/vllm rocm` | Builds HIP extensions for `AMDGPU_TARGETS`; CDNA is the strongest fit. |
| Vulkan-capable GPU | Not supported by vLLM | Use the [llama setup](llama-setup.md) instead. |

The three backend flags are mutually exclusive. Leaving all three disabled
builds vLLM's device-agnostic API surface (`VLLM_TARGET_DEVICE=empty`), which is
useful for development but cannot load a model for inference.

The current overlay ebuild is keyworded `~amd64`. On arm64, use llama.cpp or
Ollama from the [llama setup](llama-setup.md), and check current keywording with
`eix` before installing.

## Quickstart

With the overlay enabled ([Setup](../setup.md)), choose exactly one backend in
`/etc/portage/package.use/vllm`. Every backend needs `sci-ml/caffe2` built with
`distributed` and `gloo`, and the GPU backends need the same backend flag on
the PyTorch packages vLLM depends on, plus a few non-default flags that
`sci-ml/caffe2` requires; the blocks below include those lines. With the
source-built `dev-python/triton` as the `virtual/triton` provider, also
enable `dev-python/triton cuda` for NVIDIA.

vLLM needs the overlay's `sci-ml/transformers`, which matches the overlay's
single-implementation `sci-ml/tokenizers`. The `::gentoo` copy asks for the
`::gentoo` tokenizers instead and the two cannot be installed together, so mask
it:

```text title="/etc/portage/package.mask/vllm"
sci-ml/transformers::gentoo
```

### CPU

```text title="/etc/portage/package.use/vllm"
dev-python/vllm cpu
sci-ml/caffe2 distributed gloo
dev-python/mistral-common image
media-libs/opencv python
```

### NVIDIA CUDA

First follow
[Check the GPU hardware version](hardware-targets.md#nvidia-find-the-compute-capability)
and set `TORCH_CUDA_ARCH_LIST` for the installed GPU. With `package.env`,
apply the environment to both `dev-python/vllm` and `sci-ml/caffe2`;
the latter builds PyTorch's CUDA core.

```text title="/etc/portage/package.use/vllm"
dev-python/vllm cuda
sci-ml/caffe2 cuda distributed gloo
sci-ml/gloo cuda
sci-ml/tensorpipe cuda
sci-ml/torchvision cuda
sci-ml/torchcodec cuda
dev-python/xgrammar cuda
dev-util/nvidia-cuda-toolkit profiler
dev-libs/cutlass tools
dev-python/mistral-common image
media-libs/opencv python
sci-mathematics/z3 python
```

### AMD ROCm

First follow
[Check the GPU hardware version](hardware-targets.md#amd-find-the-gfx-target)
and set `AMDGPU_TARGETS` for the installed GPU.

Then select the ROCm backend:

```text title="/etc/portage/package.use/vllm"
dev-python/vllm rocm
sci-ml/caffe2 rocm distributed gloo
sci-ml/gloo rocm
sci-libs/hipBLAS rocsolver
sci-ml/torchvision rocm
dev-python/tilelang -cuda rocm
dev-python/mistral-common image
media-libs/opencv python
sci-mathematics/z3 python
```

### Build and serve

Install vLLM as root. CUDA and ROCm compile large accelerator extensions; the
ebuild defaults their build to `MAX_JOBS=4`. Lower it when memory is tight.

```bash title="root #"
emerge -av dev-python/vllm
```

Run the server as your regular user. If your ROCm build of PyTorch lacks
libuv, set `USE_LIBUV=0` for this command. The first run downloads the
model unless it is already cached.

```bash title="user $"
vllm serve facebook/opt-125m --host 127.0.0.1 --port 8000
```

On a ROCm build, start it with `USE_LIBUV=0`. The overlay's ROCm PyTorch has
no libuv support, and without the variable vLLM aborts at engine start with
`DistStoreError: use_libuv was requested but PyTorch was built without libuv
support`:

```bash title="user $"
USE_LIBUV=0 vllm serve facebook/opt-125m --host 127.0.0.1 --port 8000
```

The API is then available at `http://127.0.0.1:8000`. Keep it on loopback
unless authentication, TLS, and deliberate network access controls are in
place.

From another terminal, confirm that the server advertises the loaded model:

```bash title="user $"
curl -fsS http://127.0.0.1:8000/v1/models
```

## CPU setup

`USE=cpu` builds vLLM's native CPU target and pulls the matching source-built
PyTorch/LibTorch stack plus its CPU dependencies. This is the correct setting
for actual CPU inference; the empty target described above is not a lightweight
substitute.

CPU avoids a vendor GPU stack but vLLM remains a large Python and C++ build. For
interactive use on modest hardware, `llama.cpp` is usually the simpler route;
see the [llama setup guide](llama-setup.md#llamacpp-direct-control).

## NVIDIA CUDA setup

`USE=cuda` pulls the system CUDA toolkit and builds vLLM's CUDA, attention, and
quantization extensions for the selected toolchain. The ebuild selects a host
compiler accepted by nvcc, but the build is still long and memory-intensive.
Set `TORCH_CUDA_ARCH_LIST` as described in the
[hardware-version guide](hardware-targets.md#nvidia-find-the-compute-capability)
before building.

```text title="/etc/portage/package.use/vllm"
dev-python/vllm cuda
sci-ml/caffe2 cuda distributed gloo
sci-ml/gloo cuda
sci-ml/tensorpipe cuda
sci-ml/torchvision cuda
sci-ml/torchcodec cuda
dev-python/xgrammar cuda
dev-util/nvidia-cuda-toolkit profiler
dev-libs/cutlass tools
dev-python/mistral-common image
media-libs/opencv python
sci-mathematics/z3 python
```

If the build runs out of memory, reduce parallelism and retry.

```bash title="root #"
MAX_JOBS=2 emerge -av dev-python/vllm
```

Runtime verification requires an NVIDIA GPU even when the CUDA sources can be
compiled on a system that only has the toolkit.

## AMD ROCm setup

The overlay carries the ROCm 10.2 stack, ahead of `::gentoo`'s 10.1 and
source-built under `/usr`; it retains selected 10.1 packages and forks, plus
the 10.0 and 7.2.4 lines. Enabling
`vllm[rocm]` pulls the required HIP and PyTorch components from that stack.

### Hardware and permissions

The kernel needs `CONFIG_DRM_AMDGPU`, `CONFIG_HSA_AMD` (the ROCm packages check
for it when they build) and `CONFIG_HSA_AMD_SVM`. The user running
vLLM must be able to access `/dev/kfd` and `/dev/dri`, normally through the
`video` and `render` groups.

Check device permissions as the account running vLLM.

```bash title="user $"
ls -l /dev/kfd /dev/dri/renderD*
id
rocminfo
```

If access is denied, check which group owns the affected device. For
example, if it belongs to `render`, an administrator can run
`gpasswd -a alice render` with the correct login name. Log out and back
in after changing group membership.

### `AMDGPU_TARGETS`

ROCm packages compile for the GPU architectures listed in `AMDGPU_TARGETS`.
Detect the token, configure single- or multi-GPU hosts, and understand the
portability tradeoff in
[Check the GPU hardware version](hardware-targets.md#amd-find-the-gfx-target).

### Build cost and hardware fit

ROCm 10.2 pulls AMD's LLVM fork (`llvm-core/rocm-llvm`), whose ebuild requires
at least **30 GiB** of free build space before compilation; the overlay's 10.0
rollback pulls it too. ROCm 10.1 from `::gentoo` builds with the system LLVM.
vLLM then compiles its own HIP kernels,
whose template instantiations can each consume several GiB of RAM. Reduce
`MAX_JOBS` before retrying an OOM-killed build.

vLLM's ROCm path is strongest on **CDNA** data-center GPUs. It can build and run
on supported consumer **RDNA** hardware, but single-user local inference often
fits the llama stack better.

!!! note "Vulkan can beat ROCm on some AMD GPUs"
    vLLM itself cannot use Vulkan, but this affects the choice of server. On the
    recorded Strix Point llama.cpp workload, Vulkan was faster than ROCm. This
    is hardware- and workload-dependent, not a general ranking. Benchmark both
    paths on the target machine; the
    [llama setup guide](llama-setup.md#vulkan-versus-rocm-on-amd) records the
    measured result, upstream limitation, and relevant USE choices.

### Unsupported architecture overrides

`HSA_OVERRIDE_GFX_VERSION` can sometimes map a close same-family ISA variant to
a supported target. It cannot make a GPU from an unsupported architecture
family compatible with the selected ROCm release. For older or unsupported AMD
GPUs, Vulkan through llama.cpp or Ollama is the safer route.

## Optional vLLM features

Two non-backend USE flags expose more specialized paths:

- `USE=rust` builds the optional `vllm-rs` serving frontend. It is orthogonal
  to the selected inference backend and is enabled at runtime with
  `VLLM_USE_RUST_FRONTEND=1`.
- `USE=humming` adds Humming CUDA kernels and therefore requires `USE=cuda`.
  Leave it disabled unless the intended model and quantization path use those
  kernels.

## Troubleshooting

- **FlashInfer reports “unsupported GNU version”** — CUDA can compile kernels
  on the first request. Use the compiler path printed by the ebuild for
  your toolkit, for example
  `NVCC_PREPEND_FLAGS="-ccbin /path/to/supported/g++" vllm serve MODEL --host 127.0.0.1`.
- **ROCm fails with a libuv DistStoreError** — even a single GPU uses
  PyTorch's TCPStore. For builds without libuv, run
  `USE_LIBUV=0 vllm serve MODEL --host 127.0.0.1` to select the legacy socket backend.
- **No model loads after a default build** — enable exactly one of `cpu`,
  `cuda`, or `rocm`; the no-flag build is the empty target.
- **Build runs out of memory** — lower `MAX_JOBS`, especially for CUDA or
  ROCm builds.
- **ROCm reports no device** — confirm `rocminfo` lists the GPU, `amdgpu` is
  loaded, `CONFIG_HSA_AMD` and `CONFIG_HSA_AMD_SVM` are enabled, and the user
  has `video` and `render` access.
- **ROCm server aborts with `DistStoreError: use_libuv was requested`** —
  start it with `USE_LIBUV=0 vllm serve …`, as in
  [Build and serve](#build-and-serve).
- **CUDA kernel compilation fails with `unsupported GNU version`** — use the
  `NVCC_PREPEND_FLAGS` command printed after installation to select a
  supported GCC for nvcc.
- **ROCm REQUIRED_USE failure** — set at least one supported `AMDGPU_TARGETS`
  value in `make.conf`; the [hardware-version guide](hardware-targets.md)
  shows how to detect it.
- **A consumer Radeon works poorly with vLLM** — try llama.cpp or Ollama with
  both Vulkan and ROCm builds and compare on the same model and workload.

Versions move quickly. After synchronizing and refreshing the eix cache,
`eix --in-overlay stuff --and --exact dev-python/vllm` shows the versions
currently provided by the overlay.

## See also

- [vLLM documentation](https://docs.vllm.ai/) — serving, models, and runtime
  configuration.
- [vLLM on GitHub](https://github.com/vllm-project/vllm) — source and upstream
  issue tracker.
- [Check the GPU hardware version](hardware-targets.md) — configure AMD and
  NVIDIA compilation targets before emerging the stack.
- [llama.cpp, Ollama, and llama-swap](llama-setup.md) — lighter serving and the
  Vulkan fallback.
