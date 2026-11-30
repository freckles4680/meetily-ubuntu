# Security audit and hardening notes

A read-only audit of upstream Meetily at commit `2166bc6` (November 2026), followed by a
recheck of each finding against this fork and a set of fixes. The audit covered the runtime
app code (Rust core, Next.js UI, `llama-helper`) and the build/supply chain (build scripts,
dependencies, committed binaries, CI workflows, installer script).

**Verdict:** no backdoor and no malicious code were found. Nothing executes remote code or
remote configuration, there are no hidden listeners, no obfuscated code, and no clipboard,
keystroke or screen capture. The issues found were unwanted network contact and missing
integrity checks, listed below with their status in this fork.

## What contacted the network, and what this fork does now

| Behaviour upstream | Status in this fork |
| --- | --- |
| **PostHog analytics.** Off by default, opt-in, and the opt-out is honoured in code. When enabled it sent usage events; error events could include file paths containing meeting titles and the OS user name. | **Removed.** `init_analytics` never creates a client, so no tracking command can reach the network. The hardcoded project key is gone and the consent toggle is no longer shown. |
| **Update check** two seconds after every launch. | **Changed.** No check at launch; it runs only when the user asks (tray or About). See "Left as is" for the signing key. |
| **Unverified ffmpeg download at runtime** from third-party sites if the bundled binary was missing; on macOS it also edited shell profiles. | **Removed.** If no bundled or system ffmpeg is found, the app reports an error. The `ffmpeg-sidecar` dependency (tracked a moving `main` branch) is dropped. |
| **Daily "doodle" image fetch.** | **Off.** The URL is a compile-time variable that only upstream's CI sets; builds of this fork do not contain it as long as the `MEETILY_DOODLE_URL` repository variable stays unset. |
| **Model downloads** from Hugging Face. | Unchanged: they happen only when the user downloads a model. |
| **Summary / transcription providers.** | Unchanged: transcripts go only to the provider or endpoint the user configures. |

## Other fixes in this fork

- **ffmpeg build download is now verified.** `frontend/src-tauri/build/ffmpeg.rs` pins each
  platform archive to a SHA-256 and rejects a mismatch before anything is extracted or run.
  The pins record the archives as they were when the pins were added (trust on first use).
  That prevents later tampering; it does not prove the original archives match the official
  ffmpeg builds they are re-hosted from.
- **`read_audio_file` no longer reads arbitrary files.** It resolves symlinks and only
  returns files with an audio/video extension.
- **`save_transcript` removed.** The command could write any path and had no caller.
- **The app no longer trusts an `ffmpeg` in the current working directory.**
- **`frontend/vs_buildtools.exe` deleted.** It was a genuine Microsoft-signed installer that
  nothing referenced.
- **CSP:** the unused `https://api.ollama.ai` entry was dropped from `connect-src`.

## Left as is (known limitations)

- **Updater signing key.** `tauri.conf.json` still carries upstream's public key, so a
  manual update check can only accept packages signed by upstream. To ship updates from this
  fork, generate a key pair, replace `plugins.updater.pubkey`, and sign releases with it.
- **`scripts/install-linux.sh`** still points at upstream's releases, installs with `sudo`,
  and verifies no checksum or signature. Do not use it to install this fork.
- **API keys** are stored unencrypted in the app's SQLite database. They are only sent to
  the provider they belong to. Rely on disk encryption, or move them to the OS keyring.
- **Model downloads** have no hash check (Whisper and GGUF use a size check only).
- **CI workflows** pin third-party actions by tag rather than commit SHA, in jobs that hold
  signing secrets. The upstream build workflows also pass secrets this repo never reads.
- **AppImage bundling** makes the Tauri CLI download helper tools from mutable references.
  Building with `--bundles deb` avoids this.
- **`backend/`** is a legacy archive that is not shipped. Its Windows scripts run remote
  installers, and its server binds all interfaces without authentication. Do not run it on
  an untrusted network; consider deleting the directory.
- **Next.js build telemetry.** The `next build` step reports anonymous usage data unless
  `NEXT_TELEMETRY_DISABLED=1` is set in the build environment.
- **Long transcripts with a custom OpenAI-compatible summary server** are sent in one
  request (chunking applies only to Ollama and the built-in model), so a small local model
  can run out of context. This is a functional gap, not a security issue.

## Supply chain, as audited

- npm: all packages come from the public registry with integrity hashes; none runs install
  scripts.
- Cargo: all crates come from crates.io except pinned git revisions (`silero-rs`, and
  `cidre` on macOS).
- ONNX Runtime for Linux is downloaded by `ort-sys` from `cdn.pyke.io` with a SHA-256 check.
- No committed secrets; no workflow can be triggered by outside contributors.

## Building in a clean container

`scripts/cloud-setup.sh` installs the Ubuntu 24.04 build dependencies, pins Rust 1.99.1 and
pnpm 9.15.9 (matching CI), installs repository dependencies and stages the `llama-helper`
sidecar. Beyond package registries and GitHub, the build needs `cdn.pyke.io`.

## Verification

Run on Ubuntu 24.04 (x86_64, CPU only, no audio hardware) after the changes above:

- `cargo build -p llama-helper` and `cargo build -p meetily`: passed, including a fresh
  ffmpeg download that matched its pinned checksum.
- `cargo test -p meetily --lib`: 371 passed, 0 failed, 7 ignored (includes two new tests
  for the `read_audio_file` restriction).
- Frontend tests (`bun test`, one file per process, plus one `node --test` file): 69 passed.
- `pnpm build` (Next.js production build): passed.

Not exercised: audio capture, GPU builds, the packaged app's UI, and macOS/Windows builds.
The Windows and macOS ffmpeg checksum pins were computed from the published archives but
those builds were not run.
