"""Sandboxed local speech worker. Only framed WAV chunks go to stdout."""
import io
from itertools import groupby
import json
import re
import struct
import sys
import wave
from pathlib import Path

VOICES = {"Heart": ("af_heart", "en-us"), "Emma": ("bf_emma", "en-gb"),
          "Michael": ("am_michael", "en-us")}


def spoken(text):
    text = re.sub(r"(?ms)^(?: {0,3})(```|~~~).*?(?:^ {0,3}\1[^\n]*|\Z)",
                  "Code block skipped.\n", text)
    output = []
    for table, group in groupby(text.splitlines(), key=lambda line: line.count("|") >= 2):
        lines = list(group)
        output.extend(["Table skipped."] if table and len(lines) >= 4 else lines)
    text = "\n".join(output)
    text = re.sub(r"\[([^\]]+)\]\(https?://[^)]+\)", r"\1", text)
    text = re.sub(r"(?i)\b(?:https?://|www\.)\S+", "Link skipped.", text)
    return re.sub(r"\s+", " ", text).strip()


def chunks(text, limit=240):
    while len(text) > limit:
        stops = list(re.finditer(r"(?<=[.!?;:])\s+", text[:limit]))
        end = stops[-1].start() if stops else text.rfind(" ", 0, limit)
        if end < 1:
            end = limit
        yield text[:end]
        text = text[end:].lstrip()
    if text:
        yield text


def render():
    sys.path.insert(0, str(Path(__file__).resolve().parent / "packages"))
    from kokoro_onnx import Kokoro
    import numpy as np
    root = Path(__file__).resolve().parent
    model = Kokoro(str(root / "kokoro.onnx"), str(root / "voices.bin"))
    session = "--session" in sys.argv
    while True:
        line = sys.stdin.buffer.readline(1048577)
        if not line or len(line) > 1048576:
            return
        if not respond(model, np, json.loads(line)) or not session:
            return
        del line


def respond(model, np, message):
    voice, language = VOICES[message["voice"]]
    for phrase in chunks(spoken(message["text"])):
        if not any(c.isalnum() for c in phrase):
            continue
        audio, rate = model.create(phrase, voice=voice, lang=language, speed=1.04)
        buf = io.BytesIO()
        with wave.open(buf, "wb") as wav:
            wav.setparams((1, 2, rate, 0, "NONE", ""))
            wav.writeframes((np.clip(audio, -1, 1)*32767).astype("<i2").tobytes())
            wav.writeframes(bytes(rate//4))
        data = buf.getvalue()
        sys.stdout.buffer.write(struct.pack(">I", len(data)) + data)
        sys.stdout.buffer.flush()
        if sys.stdin.buffer.readline(2) != b"+\n":
            return
    sys.stdout.buffer.write(bytes(4))
    sys.stdout.buffer.flush()
    return True


if __name__ == "__main__":
    try:
        render()
    except Exception:
        sys.exit(1)
