# TinyASR Studio for macOS

A native macOS 14+ **SwiftUI + AppKit** speech recognition studio and global menu bar dictation app powered by [TelegramMessenger/TinyASR](https://huggingface.co/TelegramMessenger/TinyASR) (`dkaraush/tinyasr`, commit `39021c5372df3d311c9968583c60331e03ab097b`).

Everything runs **100% locally on your MacBook** with zero cloud APIs, zero runtime dependencies, and ~46 MB RAM per loaded INT4 model — reaching up to **~120× faster than real time** on Apple Silicon.

## Features

- **Menu Bar Push-to-Talk & Toggle Dictation**
  - Global hotkey anywhere on macOS (default `⌥ Space`; presets include `⌃ Space`, `⌥ D`, `⌘⇧ D`, `⌥⇧ Space`, plus optional Right-Option hold PTT).
  - Floating non-activating Liquid Glass HUD (frosted material before macOS 26) with live audio waveform, streaming text preview, and language pill.
  - Auto-pastes finished text into the active app via Accessibility (`⌘V`) and safely restores your previous clipboard contents.
  - Optional context biasing using the active app name and your custom vocabulary.
- **Full Studio Window**
  - **Live Studio**: Real-time streaming transcription with full-context second-pass refinement on stop, live **TinyLID** top-5 confidence breakdown, automatic paragraphs via **TinyPar**, and instant copy/export.
  - **File Transcriber**: Drag-and-drop audio/video batch queue (`AVAssetReader` + automatic `ffmpeg` fallback for Ogg/Opus/WebM/MKV), embedded `AVPlayer` with **clickable word-level timestamps**, realtime multiplier readout, and missing-pack auto-detection.
  - **History**: Searchable, source-filtered transcript archive persisted privately on disk.
  - **Models Manager**: On-demand Hugging Face downloads (with GitHub raw fallback and streaming zlib decompression) for all **37 regional INT4 packs (75 languages & script variants)** plus core assets (`silero_vad.onnx`, `tinylid.bin`, `tinypar.tpar`).
- **Multi-Format Export**: Plain Text (`.txt`), Markdown (`.md`), SubRip (`.srt`), WebVTT (`.vtt`), and structured JSON (`.json`).

## Architecture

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

## Build on macOS (1 Command)

Prerequisites on your MacBook:
- macOS 14.0+ (Apple Silicon recommended; Intel supported)
- Xcode Command Line Tools (`xcode-select --install`); version 26 or later to include Liquid Glass
- Rust toolchain (`curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh`)

```bash
# Build native library, run tests, bundle TinyASR Studio.app, and create DMG
./scripts/build-app.sh --dmg

# Or build a Universal Binary (arm64 + x86_64)
./scripts/build-app.sh --universal --dmg
```

> `scripts/build-tinyasr.sh` uses a sparse git clone so it skips the 1.36 GB `models/` folder and only compiles the Rust `libtinyasr.a` library. You can also build a `.dmg` automatically in GitHub Actions via `.github/workflows/build-macos.yml`.

## Optional: Telegram Voice Notes (`.ogg` / `.opus` / `.webm`)

Standard macOS formats (`m4a`, `mp3`, `wav`, `aiff`, `mp4`, `mov`, etc.) use native `AVAssetReader`. For Ogg/Opus/WebM/MKV containers, install `ffmpeg` and TinyASR Studio will detect it automatically:

```bash
brew install ffmpeg
```

## Permissions

- **Microphone** (required): Used locally for dictation and Live Studio.
- **Accessibility** (optional): Enables automatic `⌘V` pasting into the focused app. Without Accessibility, finished dictations are copied directly to your clipboard.

## Keyboard Shortcuts

- `⌥ Space` (default, customizable in **Settings → General**): Toggle or Push-to-Talk dictation from any app.
- `⌘ O`: Open audio or video files in the File Transcriber.
- `⌘ ,`: Open Settings.

## License & Attribution

- **TinyASR Studio** is licensed under the **GNU General Public License v3.0 or later (GPL-3.0-or-later)** — see [LICENSE](LICENSE).
- Powered by [dkaraush/tinyasr](https://github.com/dkaraush/tinyasr) and [TelegramMessenger/TinyASR](https://huggingface.co/TelegramMessenger/TinyASR) (GPL-3.0-or-later), trained primarily on [YODAS v3](https://huggingface.co/datasets/espnet/yodas3) (CC BY 3.0).
- Voice activity detection uses [Silero VAD](https://github.com/snakers4/silero-vad) (MIT).
