> Historical proposal for the Accessibility prototype. The current [overlay reader](../README.md) uses ScreenCaptureKit and requires screen recording permission.

# Skyvoice · Design 1

A separate Mac menu bar app reads Skydive’s new replies aloud. It works with typed or spoken requests, independently of Skywake. The existing helper, login settings and microphone permissions stay untouched.

## What you hear

    Skydive shows a new answer
                ↓
    Verify the reply belongs to this turn
                ↓
    Local Kokoro voice → selected audio output
                ↓
    Stop immediately from the menu

Start paused. Choose Enable to hear new answers, Preview to hear a fixed example, or Stop to interrupt. Use Heart by default, with Emma and Michael available. Preserve the answer’s wording. Skip raw URLs, code blocks and large tables with a short audible cue. Never speak an existing reply just because the app launched or a window reopened.

## How it gets the right words

Use macOS Accessibility to inspect only the Skydive process. Prove the reply surface with a controlled exchange before enabling automatic speech. Look for a distinct answer, evidence it is new and finished, and a stable association with the active task. An unchanged string alone is insufficient. Skip prompts, draft fields, status labels, tool output and history. Track identity in memory so the same text can be spoken again on a new turn.

If Skydive exposes an answer but no dependable completion signal, offer a manual Read Answer action and clearly indicate automatic mode is unavailable. If no reliable answer surface exists, stop and explain the blocker. Do not silently expand to screen capture or private storage.

## Privacy and playback

The companion needs its own Accessibility permission. No microphone, screen recording, cloud key, paid requests or database access. Pin the local model and dependencies at setup. Pass text to a local speech worker through a private pipe. No answer text or audio in logs, command arguments, caches or files. Persist only voice and playback settings. Keep preview files separate and synthetic.

Use headphones for automatic playback during voice conversations so Skydive and Skywake cannot hear their own replies. With speakers, make playback explicit while either listener may be active and warn about feedback. Never toggle someone’s microphone. Stop playback and drop buffered text on pause, lock, app exit, a new task, permission loss or output-device change. After a context change, wait for a fresh reply.

## Evidence and release checks

Local audition used Kokoro ONNX 0.6.1 with the quantized v1.0 model and three English voices. One fictional sentence per voice took 0.44–0.96 seconds to synthesize after loading the model. This measures synthesis alone. No cloud comparison was run.

Verify typed and spoken replies, a long streaming pause, two identical answers, switching tasks and returning to history. Test a distractor in the prompt, a response containing the wake phrase, lock during speech, unplugging headphones, loss of permission and worker failure. Confirm offline playback with network disabled and measure time to first audible speech. Do not claim live success until the app speaks a fresh controlled answer exactly once.

[Local model](https://huggingface.co/hexgrad/Kokoro-82M) · [ONNX runtime and model files](https://github.com/thewh1teagle/kokoro-onnx) · [OpenAI Skydive controls](https://help.openai.com/en/articles/20001745-using-skydive-on-your-mac)
