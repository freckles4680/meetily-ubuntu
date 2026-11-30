#!/bin/bash
# Meetily (Tauri 2 + Next.js) build setup for a fresh Ubuntu 24.04 container:
# Linux build deps, pinned toolchains, repo deps, and the llama-helper sidecar.
#
# Run as root from the directory that CONTAINS the checkout (not from inside it).
# Assumes rustup and Node.js/npm are already installed.
# Network: package registries, github.com, and cdn.pyke.io (ONNX Runtime for ort-sys).
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
export PATH="$HOME/.cargo/bin:$PATH"   # rustup/cargo aren't on the bare PATH

# WebKitGTK/Tauri, ALSA + PulseAudio/PipeWire capture, OpenBLAS, libclang for bindgen
for i in 1 2 3; do apt-get update -qq && break || sleep 5; done
apt-get install -y -qq --no-install-recommends \
  libwebkit2gtk-4.1-dev libappindicator3-dev librsvg2-dev patchelf \
  libasound2-dev libpulse-dev libopenblas-dev libxtst-dev libxrandr-dev \
  libclang-dev file xdg-utils

# Same pins as upstream CI: Rust 1.100+ breaks tauri-build 2.6.1 / ort-sys rc.10
rustup toolchain install 1.99.1 --profile minimal
rustup default 1.99.1
npm install -g pnpm@9.15.9
export PATH="$(npm prefix -g)/bin:$PATH"

# Any checkout that looks like Meetily (works for a renamed fork)
for d in */; do
  d=${d%/}
  [ -f "$d/frontend/src-tauri/tauri.conf.json" ] && [ -d "$d/llama-helper" ] || continue
  # Best effort: a stale lockfile in the fork must not stop the session from starting
  (cd "$d" && cargo fetch --locked) || echo "WARN: cargo fetch failed in $d"
  (cd "$d/frontend" && pnpm install --frozen-lockfile) || echo "WARN: pnpm install failed in $d"
  # Stage the llama-helper sidecar that tauri dev/build expect (docs/BUILDING.md)
  (cd "$d" && cargo build -p llama-helper --locked \
    && mkdir -p frontend/src-tauri/binaries \
    && cp target/debug/llama-helper \
       "frontend/src-tauri/binaries/llama-helper-$(rustc -vV | sed -n 's/^host: //p')") \
    || echo "WARN: llama-helper sidecar not staged in $d"
done
