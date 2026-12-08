<p align="center">
  <img src="assets/app-icon.svg" width="128" alt="Omni Code">
</p>

<h1 align="center">Omni Code Client</h1>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT License"></a>
  <a href="https://flutter.dev"><img src="https://img.shields.io/badge/Flutter-3.5+-02569B?logo=flutter" alt="Flutter"></a>
  <img src="https://img.shields.io/badge/platform-Android%20%7C%20iOS%20%7C%20Web%20%7C%20Desktop-4CAF50?logo=googleplay&logoColor=white" alt="Platforms">
  <a href="https://github.com/omni-stream-ai/omni-code/releases"><img src="https://img.shields.io/github/v/release/omni-stream-ai/omni-code" alt="Release"></a>
</p>

<p align="center">
  <a href="docs/zh/README.md">中文文档</a>
</p>

---

A cross-platform Flutter client for desktop agent sessions. Available on both desktop and mobile, its core goal is to let you complete product design, development, and testing workflows from mobile or via voice input.

Connects to [omni-code-bridge](https://github.com/omni-stream-ai/omni-code-bridge), extending desktop agent capabilities to multiple devices and voice interaction.

See also: [Plugin Writing Guide](https://github.com/omni-stream-ai/omni-code-plugins/blob/main/docs/en/plugin-manifest-guide.md) | [Plugin Repository](https://github.com/omni-stream-ai/omni-code-plugins)

## Preview

| Workspace | Conversation | Commands |
| :---: | :---: | :---: |
| <a href="designs/current/README.md"><img src="designs/current/previews/mobile-home-light.png" width="240" alt="Workspace"></a> | <a href="designs/current/README.md"><img src="designs/current/previews/mobile-session-markdown-dark.png" width="240" alt="Conversation"></a> | <a href="designs/current/README.md"><img src="designs/current/previews/mobile-session-commands-light.png" width="240" alt="Commands"></a> |

Current Flutter screens · Mobile and desktop · Light and dark themes

[Explore the full screenshot gallery →](designs/current/README.md)

## Roadmap (V1)

1. **Refine core interactions** — Improve sessions, approvals, notifications, and other key workflows
2. **Cross-project and cross-session voice interaction** — Seamlessly switch between multiple projects and sessions by voice
3. **Task orchestration** — Support multi-step task orchestration and automated execution

## Install

On desktop, the welcome screen offers **Install and enable auto-start** or
**Connect to an existing Bridge**. One click downloads and verifies the official
Bridge release, installs it for the current user, enables startup at sign-in,
starts it, and authorizes and connects the desktop client. Bridge keeps running
when the client closes. No separate Bridge download or terminal command is needed.
Mobile and web clients connect to a Bridge running on a computer.

If setup fails, **Continue with Agent** offers local assistance. Without an
available model configuration, it prompts for one first and continues after save.

See [Desktop Bridge setup](docs/desktop-bridge-setup.md) for service locations,
logs, and how to disable auto-start.
See [Client setup](docs/client-setup.md) for push notifications and app update endpoints.

| Platform | Download |
| --- | --- |
| Android | [APK (arm64)](https://github.com/omni-stream-ai/omni-code/releases/latest/download/omni-code-android-arm64-v8a.apk) · [APK (arm)](https://github.com/omni-stream-ai/omni-code/releases/latest/download/omni-code-android-armeabi-v7a.apk) · [APK (x86_64)](https://github.com/omni-stream-ai/omni-code/releases/latest/download/omni-code-android-x86_64.apk) |
| Windows | [zip](https://github.com/omni-stream-ai/omni-code/releases/latest/download/omni-code-windows-x86_64.zip) |
| Linux | [AppImage](https://github.com/omni-stream-ai/omni-code/releases/latest/download/omni-code-linux-x86_64.AppImage) · [tar.gz](https://github.com/omni-stream-ai/omni-code/releases/latest/download/omni-code-linux-x86_64.tar.gz) |
| macOS | Homebrew ↓ |
| iOS | Build from source |

Linux downloads target x86_64 systems with glibc 2.35 or newer and a working
X11/Wayland desktop and graphics drivers. GTK, WebKit helpers, audio libraries
and GStreamer plugins are included in both formats. The host's glibc, standard
C/C++ runtime and graphics drivers are not bundled.

Microphone recording from the AppImage or archive uses the host's `parecord`,
`pactl` and `ffmpeg`. On Debian or Ubuntu, install `pulseaudio-utils` and `ffmpeg`.
A PulseAudio-compatible server such as PipeWire's `pipewire-pulse` provides the audio devices.

For AppImage, make the download executable and run it. On systems without FUSE,
use `./omni-code-linux-x86_64.AppImage --appimage-extract-and-run`. For the archive,
extract it and run `./omni-code-linux-x86_64/AppRun`. Keep the complete directory.
NixOS users should use the project's Nix packages below; ordinary Linux release
binaries assume a conventional system dynamic loader.

**Homebrew (macOS):**

```bash
brew install omni-stream-ai/omni-code/omni-code
```

**Arch Linux (AUR):**

```bash
yay -S omni-code-bin
```

**Nix / NixOS (x86_64 Linux, built from source by default):**

```bash
nix run github:omni-stream-ai/omni-code
```

Select either package explicitly:

```bash
nix run github:omni-stream-ai/omni-code#omni-code-bin
nix run github:omni-stream-ai/omni-code#omni-code
```

Install either package into your profile:

```bash
nix profile install github:omni-stream-ai/omni-code#omni-code-bin
# Or build and install from source
nix profile install github:omni-stream-ai/omni-code#omni-code
```

## Development

```bash
flutter pub get
flutter run
```

On Nix / NixOS, use the development shell to include the native Linux dependencies:

```bash
nix develop --command flutter run -d linux
```

With direnv enabled in your shell, run `direnv allow` once at the project root.
When you enter the project, direnv loads the same environment for `flutter run -d linux`.

`nix develop --command flutter build linux --release` fixes the native libraries
in the installed bundle too, so the result can run outside the development shell
on NixOS. This is a Nix build, not a portable release for other distributions.
For microphone recording outside the development shell, use the Nix package
launcher, which also supplies the recording tools.

To produce both portable formats on the Ubuntu 22.04 build baseline:

```bash
bash scripts/install-linux-build-deps.sh
flutter pub get
flutter build linux --release
bash scripts/download-linux-packaging-tools.sh
bash scripts/package-linux.sh
bash scripts/test-linux-release.sh
```

CI audits every ELF library, rejects glibc requirements newer than the baseline,
and tests both formats in Ubuntu 22.04 and Debian 12 containers with only desktop
platform packages. A smoke test must render the first Flutter frame in Xvfb.

Sentry error and performance monitoring is enabled only when a DSN is supplied:

```bash
flutter run \
  --dart-define=SENTRY_DSN=https://examplePublicKey@o0.ingest.sentry.io/0 \
  --dart-define=SENTRY_ENVIRONMENT=development \
  --dart-define=SENTRY_TRACES_SAMPLE_RATE=0.1 \
  --dart-define=SENTRY_PROFILES_SAMPLE_RATE=0.1 \
  --dart-define=SENTRY_MEMORY_THRESHOLD_MB=1024
```

Request bodies, console breadcrumbs, UI text, credentials, URL query strings,
and project/session identifiers are excluded from Sentry events.

Release builds read `SENTRY_DSN` from the GitHub repository variable with the
same name. `SENTRY_TRACES_SAMPLE_RATE` controls transaction sampling and
`SENTRY_PROFILES_SAMPLE_RATE` controls profiling; both default to `0.1`.
`SENTRY_MEMORY_THRESHOLD_MB` controls the sustained-memory alert threshold and
defaults to `1024`. The app samples process CPU and memory once per minute and
reports only sustained threshold breaches or recovered main-isolate stalls.
Configure these under **Settings > Secrets and variables > Actions > Variables**;
no Sentry auth token is needed. All monitoring stops when error reporting is
disabled in the app settings.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). The project TODO board is at [GitHub Projects](https://github.com/orgs/omni-stream-ai/projects/2).

## License

[MIT](LICENSE)
