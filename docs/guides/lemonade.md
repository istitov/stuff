# Lemonade and AMD GAIA

Use `sci-ml/lemonade` to serve models on your machine. The default HTTP
address is `127.0.0.1:13305`.

!!! warning "LAN discovery is on by default"
    Even when the HTTP server listens only on loopback, `lemond` sends UDP
    announcements on private networks. To disable discovery permanently,
    edit the [active configuration file](#find-the-active-configuration).
    Use `"broadcast": false` on 11.7 and later or `"no_broadcast": true`
    on older versions.
    Restart the server after editing the file.

## Start a local session

Start one server as your regular user. Use `lemond --no-broadcast` on
2026.51.5 and 2026.52.0 to keep discovery off, or `lemond` for the defaults.
In a second terminal, run `lemonade list`
and choose a model name from the output. Substitute that name for `MODEL`
in `lemonade chat MODEL`. The first run may download model files.

With `USE=webui`, open <http://127.0.0.1:13305/>. With `USE=tauri`, run
`lemonade-app`. Both clients need the daemon running.

For remote access, keep the listener on loopback and use an SSH tunnel.
Set `LEMONADE_API_KEY` to require authentication. The HTTP connection itself
is unencrypted.

## Find the active configuration

Check the **Config dir** line in the server startup log. The following
defaults apply to 2026.51.5 and 2026.52.0. OpenRC passes a cache directory
on the command line, which also selects the configuration directory.

| Launch method | Default configuration file |
| --- | --- |
| Foreground or systemd user unit | `~/.config/lemonade/config.json` under the user's home, subject to `XDG_CONFIG_HOME` |
| OpenRC | `~/.cache/lemonade/config.json` under the home of `LEMONADE_USER`, or `config.json` under `LEMONADE_CACHE` if set |
| systemd system unit | `/var/lib/lemonade/config.json` |

The system unit stores its cache in `/var/cache/lemonade`. A foreground
session normally uses `~/.cache/lemonade`. Older versions can also keep
`config.json` there.

## Run a service

Choose one instance. Stop the foreground server first to free the port.

- **OpenRC** — set `LEMONADE_USER` in `/etc/conf.d/lemonade` to the user who
  owns the cache and has device access. To disable discovery before first
  start on 2026.51.5 and 2026.52.0, add `--no-broadcast` to
  `LEMONADE_EXTRA_OPTS`. Run `rc-service lemonade start`.
  To start at boot, run `rc-update add lemonade default`.
- **systemd** — run `systemctl enable --now lemond` for the system service
  or `systemctl --user enable --now lemond` for your account. The system
  service runs as `lemonade`. If needed, set the host and port in the active
  `config.json`. The system unit reads environment variables such as
  `HF_TOKEN` and `LEMONADE_API_KEY` from `/etc/default/lemond` on 11.9 and
  the 2026 releases, or `/etc/lemonade/conf.d/*.conf` on 10.10.

For the systemd user unit on 2026.52.0, the environment file defaults to
`~/.config/lemonade/lemond.conf`. Restrict access to any file containing keys.

For container backends on the 2026 releases, rootless Podman needs
`crun` and subordinate IDs. For the system service, check that `lemonade`
has a non-overlapping range in both `/etc/subuid` and `/etc/subgid`.
Allocate 65,536 IDs in each if missing, using free ranges on this host.

## Use packaged backends

These USE flags select packaged executables when Lemonade creates a configuration.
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

Check the USE flags of the backend package. If ggml supports both Vulkan
and CUDA or HIP, it can select CUDA or HIP first. For predictable Vulkan
selection, enable Vulkan alone. On Ryzen AI with the XRT OpenCL ICD, rebuild
`sci-misc/stable-diffusion-cpp` with `-opencl` if `sd-server` aborts at startup.

For the NPU, follow the [FastFlowLM setup](ryzen-ai-npu.md) and run
`flm validate`. On 11.9 and newer releases, having `flm` on PATH may
still trigger a runtime download. With `system-fastflowlm` and an existing
configuration, run `lemonade config set flm.npu_bin=/usr/bin/flm`.
The older 10.10 ebuild uses `USE=fastflowlm`.

## Avoid a second ROCm installation

Image and audio backends can fetch TheRock on first use (about 3 GB compressed,
over 7 GB unpacked, plus models). Enable `system-sdcpp` to use the packaged
`sd-server` for images. Audio backends such as acestep and thinksound can still need ROCm.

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

To connect `sci-ml/amd-gaia` to a running Lemonade instance, set
`LEMONADE_BASE_URL` before starting GAIA. For the standard local address, use

```sh
export LEMONADE_BASE_URL=http://localhost:13305/api/v1
```

GAIA 0.28.1 can also use its own embedded server on a different port.

Lemonade runs the speech and model backends. GAIA's `talk` flag provides
microphone and speaker support, `image` adds terminal images and `ui`
enables the document frontend with the API. For optional speaker diarization
see `sci-ml/sherpa-onnx`. Video links need `net-misc/yt-dlp`.
