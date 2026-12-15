# Skyvoice

Hear Skydive’s on-screen replies while you keep working on another display. Skyvoice is an unofficial macOS menu bar app. It reads the visible answer with Apple Vision and speaks it with Kokoro’s **Heart** voice. The original answer stays on screen.

You can type a request or speak it. [Skywake](https://github.com/wjayesh/skywake) adds a wake word if you want one. Skyvoice works independently.

**Experimental.** Skydive does not give this reader a completion signal. A changing or crowded overlay can cause silence, a partial reply or a misread word. Use the on-screen answer for anything important.

## Install from source

Use an Apple silicon Mac running macOS 14.2 or newer, with Skydive available in ChatGPT, Apple Command Line Tools and Homebrew in its default location. The speech worker launches Homebrew’s Python 3.12 directly.

```sh
git clone https://github.com/wjayesh/skyvoice.git
cd skyvoice
brew install uv python@3.12
make build
mkdir -p ~/Applications
bash overlay.sh --install
```

The first build downloads [Kokoro ONNX and its voices](https://github.com/thewh1teagle/kokoro-onnx/releases/tag/model-files-v1.0) and pinned [Python packages](requirements.txt). The build checks their hashes. The installer builds and opens **Skyvoice Overlay** in `~/Applications`. The plain Skyvoice app in `.build` is a development tool.

1. Allow **Skyvoice Overlay** in **System Settings → Privacy & Security → Screen & System Audio Recording**. Reopen the app if macOS asks. A local rebuild can require approval again.
2. Click the speaker in the menu bar. The installer enables reading for its first launch. If paused, choose **Enable reading**.
3. Ask Skydive for a short sentence. Leave the reply visible. The menu shows the number of connected overlays and replies this session.

Choose **Stop speaking** to interrupt playback or **Pause reading** to stop watching for replies. Headphones help prevent the microphone from picking up spoken answers.

## What runs locally

| Stage | How it works |
| --- | --- |
| Find the reply | [ScreenCaptureKit](Sources/Overlay.mm) watches eligible Skydive windows on each display with audio capture disabled. |
| Read it | [Panel detection](Sources/Panel.hpp) isolates a bubble. [Apple Vision](Sources/Recognition.h) reads the crop and checks suspicious words at additional scales. |
| Decide when to speak | [Bubble state](Sources/Bubble.hpp) tracks changes per window. The reader waits about 600 ms for stability and suppresses duplicates across displays. |
| Speak | [Playback](Sources/Playback.mm) sends text through a private pipe to a [local worker](Sources/speak.py). It reuses the loaded model and streams audio back in chunks. |

Screen recording is a broad macOS permission. The overlay reader targets Skydive windows and processes their pixels in memory. It does not save the images, replies or audio. The [worker sandbox](Sources/worker.sb) blocks networking. Skyvoice needs no microphone, Accessibility permission or speech API key. Skydive itself has its own data settings.

## Troubleshooting and tests

If you hear nothing, check the speaker menu. Zero connected overlays means there is no eligible window to read. **Skipped uncertain layout** means the reader could not identify a suitable answer. Try a short, plain-text reply with no other annotations visible. A connected window alone does not establish successful playback.

```sh
make chk
make tst
```

The tests cover synthetic panels at two display scales, duplicate replies, reconnection, local synthesis and sandbox restrictions. See [verification notes](docs/verification.md#background-reader) for live limitations and the earlier Accessibility experiments.
