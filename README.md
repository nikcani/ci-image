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
- `bash`, `git`, `curl`, `jq`, coreutils, findutils, grep, sed, awk, tar, gzip, zstd, CA certificates

It runs as uid 1000 (`runner`) with `/data` as home and working directory. There is no Rust
toolchain, no browser engine and no Docker.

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
