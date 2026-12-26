---
tags:
  - ROCm
  - CUDA
  - image and 3D
---

# ComfyUI and TRELLIS on Gentoo

[ComfyUI](https://www.comfy.org/) runs image workflows on CPU, CUDA or ROCm.
The optional [TRELLIS node](#trellis-image-to-3d) turns an image into a 3D
asset and requires an NVIDIA GPU. The overlay uses prebuilt wheels for
some CUDA components, including `spconv-cu126`.

## Quickstart

!!! tip "Quickstart"
    With the overlay enabled ([Setup](../setup.md)), select a GPU backend —
    neither `cuda` nor `rocm` is enabled by default. For NVIDIA, the flag
    must also be set on the PyTorch packages and the two Comfy wheel packages,
    and `sci-ml/caffe2[cuda]` needs two more non-default flags:

    ```text title="/etc/portage/package.use/comfyui"
    media-gfx/comfyui cuda
    sci-ml/caffe2 cuda
    sci-ml/pytorch cuda
    dev-python/comfy-kitchen-bin cuda
    dev-python/comfy-aimdo-bin cuda
    dev-util/nvidia-cuda-toolkit profiler
    dev-libs/cutlass tools
    ```

    For AMD, use `media-gfx/comfyui rocm`, `sci-ml/caffe2 rocm` and
    `sci-libs/hipBLAS rocsolver` instead. Then install ComfyUI, as root:

    ```bash title="root #"
    emerge -av media-gfx/comfyui
    ```

    Launch it as a normal user and open the UI at `http://127.0.0.1:8188`:

    ```bash title="user $"
    comfyui
    ```

    The UI starts empty — add a model checkpoint (see [Models](#models)) before
    generating anything.

## Prerequisites

### GPU backend

ComfyUI builds against one accelerator backend, set by USE flag (`cuda` and
`rocm` are mutually exclusive and both off by default; with neither, the
Comfy wheels use their Python fallbacks, which are slow):

| USE | Backend | Notes |
|---|---|---|
| `cuda` | NVIDIA | needs a CUDA 12.8+ runtime; the `comfy_aimdo` VRAM allocator + `comfy_kitchen` kernels use their CUDA wheels |
| `rocm` | AMD | builds `caffe2[rocm]`; `comfy_kitchen.apply_rope` runs on `virtual/triton`'s AMD Triton backend |
| neither | fallbacks | pure-Python fallbacks, no GPU offload — slow; the flags do not select the runtime device, so run `comfyui --cpu` for CPU execution |

Before emerging an accelerated build, follow
[Check the GPU hardware version](hardware-targets.md): set `AMDGPU_TARGETS` for
an AMD GPU or `TORCH_CUDA_ARCH_LIST` for the NVIDIA GPU that will run the
PyTorch stack. For NVIDIA, apply a package-specific environment to `sci-ml/caffe2` and
the relevant source-built CUDA extensions, not only to `media-gfx/comfyui`.
The guide also covers `CUDAARCHS` for CMake-built CUDA extensions; these
settings cannot retarget the prebuilt CUDA wheel components listed above.

!!! warning "TRELLIS requires CUDA"
    You can run ComfyUI on AMD with `USE=rocm`. The packaged TRELLIS node
    requires CUDA extensions including `nvdiffrast` and
    `diff-gaussian-rasterization`.

### Layout

`media-gfx/comfyui` installs the application **read-only under `/opt/comfyui`**.
The launcher creates `models/`, `custom_nodes/`, `input/`, `output/`, `user/`
and `temp/` under `$XDG_DATA_HOME/comfyui`, normally `~/.local/share/comfyui`.
Set `COMFYUI_BASE` to choose another directory. The launcher leaves existing
files in place. Adjust the example paths below if you use a custom location.

## Installing ComfyUI

Choose the USE flags for the nodes and backends you plan to use.

| USE | Effect |
|---|---|
| `cuda` | NVIDIA/CUDA torch backend (mutually exclusive with `rocm`) |
| `rocm` | AMD/ROCm backend (mutually exclusive with `cuda`) |
| `compile` | pull `virtual/triton` for `torch.compile` / inductor nodes |
| `+templates` | bundled example-workflow gallery (~330 MiB of preview assets) |
| `extra` | `spandrel` (upscalers) + `kornia` (CV nodes) |
| `opengl` | `comfy-angle` + `pyopengl` for GLSL shader nodes |

!!! tip "Faster sampling with `USE=compile`"
    `USE=compile` pulls `virtual/triton` (the source-built `dev-python/triton`
    or the `dev-python/triton-bin` wheel; for NVIDIA, enable
    `dev-python/triton cuda` when using the source provider), enabling
    `torch.compile` /
    Inductor custom nodes and `comfy_kitchen`'s Triton kernel backend — worth it
    on a capable GPU for repeated workflows.

The launcher passes ComfyUI's own flags straight through — for example, to
use a custom port:

```bash title="user $"
comfyui --port 8189
```

Open <http://127.0.0.1:8189/>. Adding a bare `--listen` would expose the
interface to other hosts.

### Custom nodes

ComfyUI loads packaged nodes from `/usr/share/comfyui/custom_nodes` and
personal nodes from the `custom_nodes` directory under your data directory.
Nodes run Python code as your user. Review their source and dependencies
before installing them. Check for packaged dependencies in Portage first.

For example, to install ComfyUI-GGUF for your account, run the following
in the same environment you use to launch ComfyUI.

```bash title="user $"
base=${COMFYUI_BASE:-${XDG_DATA_HOME:-$HOME/.local/share}/comfyui}
git clone https://github.com/city96/ComfyUI-GGUF "$base/custom_nodes/ComfyUI-GGUF"
```

This manually cloned node is outside portage and must be updated or removed by
the user. (`dev-python/gguf` is packaged but is not a dependency of
`media-gfx/comfyui`; emerge it for the `ComfyUI-GGUF` node.)

### Models

Choose checkpoints from trusted sources and prefer `.safetensors` when available.
ComfyUI loads models from per-type subdirectories of `$COMFYUI_BASE/models` —
`checkpoints/`, `loras/`, `vae/`, `clip/`, `controlnet/`, `upscale_models/`, and
so on. Drop a checkpoint in `~/.local/share/comfyui/models/checkpoints/` and it
appears in the loader node after a refresh.

To reuse an existing model collection (e.g. a shared Stable-Diffusion-WebUI tree)
instead of copying files, point ComfyUI at it with the launcher's pass-through
`--extra-model-paths-config` flag, as a normal user:

```bash title="user $"
comfyui --extra-model-paths-config ~/extra_model_paths.yaml
```

where the YAML maps each model type onto the external base directory:

```yaml title="~/extra_model_paths.yaml"
a1111:
    base_path: /data/stable-diffusion-webui/models
    checkpoints: Stable-diffusion
    vae: VAE
    loras: Lora
```

## TRELLIS image-to-3D

[TRELLIS](https://github.com/microsoft/TRELLIS) turns a single image into a 3D
asset (a Gaussian-splat `.ply`, optionally a textured `.glb` mesh). The overlay
ships it as a packaged custom node plus its CUDA dependency cluster
(`spconv-cu126`, `nvdiffrast`, `diff-gaussian-rasterization`, …).

TRELLIS is amd64-only and needs Python 3.13, because `spconv-cu126` ships only
a cp313 wheel. ComfyUI and its PyTorch stack are single-target packages, so
they must be built for Python 3.13 as well, while the default target is 3.14.
Set `PYTHON_SINGLE_TARGET: -* python3_13` in `package.use` for each
single-target package `emerge` reports, and `PYTHON_TARGETS: python3_13` for
the multi-target ones. The node also needs `media-libs/opencv python`. Then
install the node as root:

```bash title="root #"
emerge -av media-gfx/comfyui-if-trellis
```

The node installs to `/usr/share/comfyui/custom_nodes/ComfyUI-IF_Trellis`. Its
pretrained weights are **not** bundled — download `microsoft/TRELLIS-image-large`
(its `pipeline.json` + `ckpts/`) into the models tree with `hf`
(from `sci-ml/huggingface_hub`), as a normal user:

```bash title="user $"
hf download microsoft/TRELLIS-image-large \
  --local-dir ~/.local/share/comfyui/models/checkpoints/TRELLIS-image-large
```

Restart ComfyUI and open the example workflow supplied with the node.
Load an image with an alpha channel (a cut-out subject on a transparent
background) and run the workflow to produce a `.ply` file. Automatic
background removal for ordinary RGB images needs `rembg`, which is not
packaged.

!!! note "Gaussian `.ply` works out of the box; mesh `.glb` needs `USE=mesh`"
    The Gaussian-splat (`.ply`) export path works with the default build. Textured
    **mesh** (`.glb`) export needs the post-processing deps — rebuild with
    `USE=mesh`, which pulls `dev-python/xatlas`, `dev-python/pyvista`,
    `dev-python/igraph`, and `dev-python/pymeshfix` (note `pyvista` drags
    in the heavy `sci-libs/vtk`):

    ```bash title="root #"
    echo "media-gfx/comfyui-if-trellis mesh" \
      >> /etc/portage/package.use/comfyui
    emerge -av media-gfx/comfyui-if-trellis
    ```

## Troubleshooting

- **`comfyui` runs on CPU / no GPU detected** — confirm the build has a backend:
  `USE=cuda` needs an NVIDIA CUDA 12.8+ runtime, `USE=rocm` needs the ROCm stack
  (see the [vLLM ROCm setup](vllm.md#amd-rocm-setup)), and verify the configured
  target with the [hardware-version guide](hardware-targets.md). A
  build with both flags off uses the Comfy wheels' Python fallbacks; run
  `comfyui --cpu` for CPU execution.
- **TRELLIS nodes missing after install** — restart ComfyUI so it re-scans
  `/usr/share/comfyui/custom_nodes`, and confirm `media-gfx/comfyui-if-trellis`
  is installed (the node ships there, not under `$COMFYUI_BASE`).
- **TRELLIS fails to load the model** — the weights must sit at
  `$COMFYUI_BASE/models/checkpoints/TRELLIS-image-large/` with `pipeline.json`
  and `ckpts/` present; TRELLIS weights are `spconv`-format, which is why
  `dev-python/spconv-cu126` is a hard dependency.

## See also

- [The AI / ML stack in stuff](../ai-stack.md) — where ComfyUI fits among the
  AI packages.
- [ComfyUI](https://github.com/comfy-org/comfyui) ·
  [TRELLIS](https://github.com/microsoft/TRELLIS) ·
  [ComfyUI-IF_Trellis](https://github.com/if-ai/ComfyUI-IF_Trellis) — upstreams.
