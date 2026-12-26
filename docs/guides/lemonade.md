# Lemonade and AMD GAIA

Start `lemond` as your regular user. In a second terminal run `lemonade list`,
then `lemonade chat MODEL` with a name from that list. Model downloads use
network access and disk space under `~/.cache/lemonade` and
`~/.cache/huggingface`.

With `USE=webui`, open <http://127.0.0.1:13305/>. With `USE=tauri`, run
`lemonade-app`. Both clients need the daemon running.

!!! warning "Network visibility"
    Keep the default loopback listener. Use an SSH tunnel for remote access.
    The HTTP listener has no transport encryption. Configure
    `LEMONADE_API_KEY` before sharing access.

    Even on loopback the daemon announces itself over UDP on private LAN
    interfaces. To disable discovery, edit the daemon user's
    `~/.cache/lemonade/config.json`. Set `"broadcast": false` on 11.7 and
    later or `"no_broadcast": true` on older versions.

## Run a service

Choose one instance. Stop the foreground server first to free the port.

- **OpenRC** — set `LEMONADE_USER` in `/etc/conf.d/lemonade` to the user who
  owns the cache and has device access. Run `rc-service lemonade start`.
  To start at boot, run `rc-update add lemonade default`.
- **systemd** — run `systemctl enable --now lemond` for the system service
  or `systemctl --user enable --now lemond` for your account. The system
  service uses the dedicated `lemonade` account. Check its own configuration
  and model cache if models from your login session are missing. Set host
  and port in its `config.json`. The system unit reads secrets such as
  `HF_TOKEN` and `LEMONADE_API_KEY` from `/etc/default/lemond` on 11.9 and
  the 2026 releases, or `/etc/lemonade/conf.d/*.conf` on 10.10.

For container backends on the 2026 releases, the rootless Podman route needs
`crun` and subordinate IDs. For the system service, check that `lemonade`
has a non-overlapping range in both `/etc/subuid` and `/etc/subgid`.
Allocate 65,536 IDs in each if missing, using free ranges on this host.

## Use packaged backends

The `system-*` flags configure packaged executables for new installations.
Existing user configurations survive a rebuild. If an executable disappears
after removing its package, update the configured path before loading a model.

| USE flag | Executable |
| --- | --- |
| `system-llamacpp` | `/usr/bin/llama-server` |
| `system-whispercpp` | `/usr/bin/whisper-server` |
| `system-sdcpp` | `/usr/bin/sd-server` |
| `system-kokoro` | `/usr/bin/koko` |
| `system-fastflowlm` (11.9 and newer releases) | `/usr/bin/flm` |

For example, to point an existing configuration at a Vulkan llama.cpp build, run

```sh
lemonade config set llamacpp.backend=vulkan llamacpp.vulkan_bin=/usr/bin/llama-server
```

Check the USE flags of the executable itself. A ggml build with CUDA or HIP
and Vulkan can select the former first. For predictable Vulkan routing use a
Vulkan-only build. On Ryzen AI with the XRT OpenCL ICD, rebuild
`sci-misc/stable-diffusion-cpp` with `-opencl` if `sd-server` aborts at startup.

For the NPU, follow the [FastFlowLM setup](ryzen-ai-npu.md) and run
`flm validate`. On 11.9 and newer releases, a binary on PATH alone may
still trigger a runtime download. With `system-fastflowlm` and an existing
configuration, run `lemonade config set flm.npu_bin=/usr/bin/flm`.
The older 10.10 ebuild uses `USE=fastflowlm`.

## Avoid a second ROCm installation

Image and audio backends can fetch TheRock on first use (about 3 GB compressed,
over 7 GB unpacked, plus models). The packaged `system-sdcpp` route covers
images. Audio backends such as acestep and thinksound can still need ROCm.

On releases offering these flags, choose one runtime. The ebuild configures
the service environment. For a foreground launch use the matching command.

| USE flag | Foreground command |
| --- | --- |
| `system-rocm` | `ROCM_PATH=/usr lemond` |
| `system-therock` | `ROCM_PATH=/opt/therock-bin lemond` |

OpenRC defaults to `/usr` unless overridden. TheRock's major and minor
version must match the packaged server's requirement or it may fetch its
own copy. Reusing ROCm still allows smaller backend downloads.

## Connect AMD GAIA

`sci-ml/amd-gaia` uses `http://localhost:13305/api/v1` by default.
Set `LEMONADE_BASE_URL` to the server's API URL for a different endpoint.
Lemonade runs the speech and model backends. GAIA's `talk` flag provides
microphone and speaker support, `image` adds terminal images and `ui`
enables the document frontend with the API. For optional speaker diarization
see `sci-ml/sherpa-onnx`. Video links need `net-misc/yt-dlp`.
