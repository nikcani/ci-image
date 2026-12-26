# ci-image

A container image for [Forgejo Actions](https://forgejo.org/docs/latest/admin/actions/) runner
pods: the Forgejo runner and a fixed set of tools. Jobs run in the runner's host mode, straight
in this image, so the image is the whole tool set a job can use. It holds tools only, no project
code and no data.

```
ghcr.io/nikcani/ci-image:<commit sha>
ghcr.io/nikcani/ci-image:latest
```

## What is in it

Defined in [flake.nix](flake.nix), built with Nix from `nixos-unstable` at the locked revision:

- `forgejo-runner`
- `node` (Node.js 26) and `bun`
- Rust (`cargo`, `rustc`, `clippy`, `rustfmt`), a C compiler and `pkg-config`
- the libraries a Tauri 2 program on Linux builds against: WebKitGTK 4.1, GTK 3, libsoup 3,
  OpenSSL and their companions
- a virtual screen for checks that drive a built program: `Xvfb`, `xdotool`, ImageMagick, one
  font (DejaVu)
- `bash`, `git`, `curl`, `jq`, coreutils, findutils, grep, sed, awk, tar, gzip, zstd, procps,
  CA certificates

It runs as uid 1000 (`runner`) with `/data` as home and working directory. There is no Docker
and no Nix in it. The image is about 1.1 GB compressed.

**Libraries are found through `/etc/build-env.sh`.** Nix has no global library path, so that file
exports what a dev shell would set (`PKG_CONFIG_PATH`, the compiler wrapper's flags, GTK's data
directories). `BASH_ENV` points to it, so every `bash`, interactive or not, has these variables.
A program started without bash in between does not: `source /etc/build-env.sh` first.

**Prebuilt programs run.** `/lib64/ld-linux-x86-64.so.2` exists and `LD_LIBRARY_PATH` names
liblzma and libstdc++, so programs built for an ordinary Linux start: the Tauri CLI from npm,
and Claude Code after `bun install -g @anthropic-ai/claude-code` (tried on 2026-12-27; it is
not part of the image).

Tried on 2026-12-27 with a Tauri 2 prototype: `cargo test` passes, `tauri build --no-bundle`
builds in about 3 minutes, and the built program opens its window on `Xvfb`.

## Build

```sh
nix build .#image
docker load < result
```

Every push to `main` builds the image in GitHub Actions and pushes it to ghcr.io under the
commit's sha and `latest`. Pin the sha where a change of tools should be a deliberate step.

## Updates

Renovate refreshes `flake.lock` and the actions in the workflow. A new lock means new versions
of every tool at once.
