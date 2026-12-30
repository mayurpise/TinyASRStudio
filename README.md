<p align="center">
  <img src="Resources/AppIcon-1024.png" width="112" height="112" alt="TinyASR Studio App Icon" />
</p>

<h1 align="center">TinyASR Studio</h1>

<p align="center">
  <strong>Fast, 100% local speech-to-text studio &amp; menu bar dictation for macOS.</strong><br />
  Powered by <a href="https://huggingface.co/TelegramMessenger/TinyASR">TelegramMessenger/TinyASR</a> — zero cloud APIs, ~120 MB RAM per model, up to ~120× faster than real time on Apple Silicon.
</p>

<p align="center">
  <a href="https://github.com/mayurpise/TinyASRStudio/releases/latest/download/TinyASR-Studio.dmg">
    <img src="https://img.shields.io/badge/Download-macOS%20DMG-0A84FF?style=for-the-badge&logo=apple&logoColor=white" alt="Download macOS DMG" />
  </a>
  <a href="https://mayurpise.github.io/TinyASRStudio/">
    <img src="https://img.shields.io/badge/Website-Live%20Page-1D1D1F?style=for-the-badge&logo=githubpages&logoColor=white" alt="TinyASR Studio Website" />
  </a>
  <a href="https://github.com/mayurpise/TinyASRStudio/releases/latest">
    <img src="https://img.shields.io/github/v/release/mayurpise/TinyASRStudio?style=for-the-badge&label=Release" alt="Latest Release" />
  </a>
  <a href="LICENSE">
    <img src="https://img.shields.io/badge/License-Apache--2.0-blue?style=for-the-badge" alt="License: Apache-2.0" />
  </a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-14.0%2B-black?logo=apple" alt="macOS 14.0+" />
  <img src="https://img.shields.io/badge/Built%20with-SwiftUI%20%2B%20Rust-orange" alt="Built with SwiftUI + Rust" />
  <img src="https://img.shields.io/badge/Languages-75%20%2F%2037%20Packs-brightgreen" alt="75 Languages across 37 Packs" />
  <img src="https://img.shields.io/badge/Privacy-100%25%20Offline-success" alt="100% Offline" />
</p>

---

## Why TinyASR Studio?

| | |
| :--- | :--- |
| **100% Offline & Private** | All speech recognition runs locally on your Mac. No cloud APIs, no subscriptions, no accounts, and audio never leaves your device. |
| **Tiny Footprint** | ~2.7 MB app installer and only **~120 MB RAM** per loaded INT4 language model — a fraction of typical multi-gigabyte ASR models. |
| **Blazing Fast** | Native Rust inference (`libtinyasr`) bridged directly into SwiftUI + AppKit, reaching up to **~120× faster than real time** on Apple Silicon. |
| **75 Languages & Script Variants** | Download only the regional packs you need from **37 INT4 packs**, with automatic 78-language detection (**TinyLID**) and paragraph formatting (**TinyPar**). |
| **Native macOS Design** | Built with SwiftUI + AppKit featuring **Liquid Glass** on macOS 26 (and translucent frosted material on macOS 14–15). |

---

## Download & Install

| Platform | Package | Direct Download |
| :--- | :--- | :--- |
| **macOS 14+ (Apple Silicon — `arm64`)** | DMG Installer (~2.7 MB) | [**Download TinyASR-Studio.dmg**](https://github.com/mayurpise/TinyASRStudio/releases/latest/download/TinyASR-Studio.dmg) |
| **All Versions & Release Notes** | GitHub Releases | [**View Releases**](https://github.com/mayurpise/TinyASRStudio/releases) |

> **Using an Intel Mac (`x86_64`)?** You can build a Universal or Intel binary locally in one command — see [Build from Source](#build-from-source) below.

### Installation Steps

1. Download [**TinyASR-Studio.dmg**](https://github.com/mayurpise/TinyASRStudio/releases/latest/download/TinyASR-Studio.dmg) and open it.
2. Drag **TinyASR Studio.app** into your **Applications** folder.
3. Clear the macOS download warning by running this in Terminal:
   ```bash
   xattr -cr "/Applications/TinyASR Studio.app"
   ```
4. Launch **TinyASR Studio** — the guided onboarding downloads the starter language pack (`en-ru-uk`, ~33 MB) and core assets (`Silero VAD`, `TinyLID`, `TinyPar`) directly from Hugging Face (with automatic GitHub fallback).

**Updating:** replace the app in **Applications** with the new version, then repeat step 3. macOS blocks every new version once, even if you opened an earlier one.

> **"Apple could not verify…" or "App is damaged"?**
> The app is not notarized by Apple, so macOS shows this until you do step 3. The command removes the downloaded-from-the-internet flag from this app only; use it only on a copy from this repository's [Releases](https://github.com/mayurpise/TinyASRStudio/releases) page.
>
> **Without Terminal** (for the "could not verify" message): try to open the app, click **Done** (not **Move to Trash**), then go to **System Settings → Privacy & Security**, scroll down, and click **Open Anyway**.
>
> **After an update**, auto-paste can stop working because macOS treats each ad-hoc signed build as a new app. Remove **TinyASR Studio** under **System Settings → Privacy & Security → Accessibility**, then add it again.

---

## Features

### Menu Bar Dictation (Push-to-Talk & Toggle)
- **Global Hotkey Anywhere on macOS**: Press `⌥ Space` (default) in any app to dictate. Includes presets (`⌃ Space`, `⌥ D`, `⌘⇧ D`, `⌥⇧ Space`) and optional **Right-Option hold** push-to-talk.
- **Floating Liquid Glass HUD**: Non-activating overlay with a live audio waveform, streaming text preview, and detected language indicator.
- **Seamless Auto-Paste**: Automatically pastes finished text into your focused app via Accessibility (`⌘V`) and safely restores your previous clipboard contents.
- **Smart Context Biasing**: Optionally bias recognition using the active app name and your custom vocabulary.

### Full Studio Window
- **Live Studio**: Real-time streaming transcription with full-context second-pass refinement when you stop, live **TinyLID** top-5 language confidence breakdown, automatic paragraphs via **TinyPar**, and one-click copy/export.
- **File Transcriber**: Drag-and-drop audio/video batch queue (`AVAssetReader` + automatic `ffmpeg` fallback for `.ogg`, `.opus`, `.webm`, `.mkv`), embedded `AVPlayer` with **clickable word-level timestamps**, realtime speed multiplier readout, and missing-pack auto-detection.
- **History**: Searchable, source-filtered transcript archive stored privately on disk.
- **Models Manager**: On-demand Hugging Face downloads (with GitHub raw fallback and streaming zlib decompression) for all **37 regional INT4 packs (75 languages & script variants)** plus core assets (`silero_vad.onnx`, `tinylid.bin`, `tinypar.tpar`).

### Multi-Format Export
Export any live or file transcript directly to:
- Plain Text (`.txt`)
- Markdown (`.md`)
- SubRip Subtitles (`.srt`)
- WebVTT Subtitles (`.vtt`)
- Structured JSON with timestamps (`.json`)

---

## Keyboard Shortcuts

| Shortcut | Action |
| :--- | :--- |
| `⌥ Space` | Toggle or Push-to-Talk dictation from any app *(customizable in **Settings → General**)* |
| `⌘ O` | Open audio or video files in the File Transcriber |
| `⌘ ,` | Open Settings |

## Permissions

| Permission | Requirement | Why It's Needed |
| :--- | :--- | :--- |
| **Microphone** | Required | Captures audio locally for Menu Bar dictation and Live Studio. |
| **Accessibility** | Optional | Enables automatic `⌘V` pasting into the focused app. Without it, finished dictations are copied directly to your clipboard. |

---

## Optional: Telegram Voice Notes & Extra Formats (`.ogg` / `.opus` / `.webm` / `.mkv`)

Standard macOS audio and video formats (`m4a`, `mp3`, `wav`, `aiff`, `mp4`, `mov`, etc.) work out of the box using native `AVAssetReader`. For Ogg/Opus/WebM/MKV containers, install `ffmpeg` and TinyASR Studio will detect it automatically:

```bash
brew install ffmpeg
```

---

## Build from Source

### Prerequisites
- macOS 14.0+ (Apple Silicon recommended; Intel supported)
- Xcode, the full app: the Command Line Tools alone lack XCTest, which the build's unit tests need. Xcode 26+ is recommended to compile with Liquid Glass APIs
- Rust toolchain (`curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh`); `--universal` needs `rustup` to add the Intel target

### One-Command Build

```bash
git clone https://github.com/mayurpise/TinyASRStudio.git
cd TinyASRStudio

# Build native Rust library, run Swift unit tests, bundle TinyASR Studio.app, and create DMG
./scripts/build-app.sh --dmg

# Or build a Universal Binary (Apple Silicon + Intel)
./scripts/build-app.sh --universal --dmg
```

> `scripts/build-tinyasr.sh` uses a sparse git clone of `dkaraush/tinyasr` (pinned to commit `ded454fb883c967cbb970a866170ada4b7f85fc9`) so it skips the 1.36 GB `models/` directory and only compiles `libtinyasr.a`. You can also build a `.dmg` in GitHub Actions via [`.github/workflows/build-macos.yml`](.github/workflows/build-macos.yml).

<details>
<summary><strong>Project Architecture</strong></summary>

```text
TinyASRStudio/
├── Sources/
│   ├── CTinyASR/                  # C API bridge (tinyasr.h, tinylid.h, GCD/zlib helpers)
│   └── TinyASRStudio/
│       ├── Engine/                # ModelCatalog, TranscriptModels, TinyASREngine, TinyLIDEngine
│       ├── Services/              # ModelManager, AudioCaptureService, MediaFileLoader,
│       │                          # GlobalHotkeyService, TextInjectionService, HistoryStore, PermissionsService
│       ├── App/                   # AppSettings, AppState, TinyASRStudioApp
│       └── UI/
│           ├── MenuBar/           # FloatingHUDPanel, MenuBarPopoverView
│           ├── Studio/            # StudioMainView, LiveStudioView, FileTranscriberView,
│           │                      # HistoryView, ModelManagerView, OnboardingSheetView
│           ├── Settings/          # SettingsView (General, Recognition, Audio, About)
│           └── DesignSystem.swift # Color, type, spacing tokens; buttons, glass, cards
├── Tests/
│   ├── c_integration/             # Native C API test run against real TinyASR models
│   └── TinyASRStudioTests/        # Swift XCTest unit tests
├── Resources/                     # Info.plist, AppIcon-1024.png
├── scripts/                       # build-tinyasr.sh, build-app.sh, generate-icon.py
└── .github/workflows/             # macOS Apple Silicon DMG build CI
```

</details>

---

## Contributing

Contributions, bug reports, and feature ideas are very welcome! Feel free to [open an issue](https://github.com/mayurpise/TinyASRStudio/issues) or submit a pull request.

## License & Attribution

**TinyASR Studio is an independent project, not affiliated with or endorsed by Telegram.**

- **TinyASR Studio** is licensed under the **Apache License 2.0** — see [LICENSE](LICENSE). Release v1.0.0 was published under GPL-3.0-or-later and remains under that license.
- Powered by [dkaraush/tinyasr](https://github.com/dkaraush/tinyasr) and [TelegramMessenger/TinyASR](https://huggingface.co/TelegramMessenger/TinyASR) (Apache-2.0), trained primarily on [YODAS v3](https://huggingface.co/datasets/espnet/yodas3) (CC BY 3.0).
- Voice activity detection uses [Silero VAD](https://github.com/snakers4/silero-vad) (MIT).
- Full third-party notices: [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
