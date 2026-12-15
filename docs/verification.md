# Skydive reply surface checks

On December 15 the controlled Skydive test used the sentence “The blue door is open.” The user confirmed the answer appeared. In the installed build, the foreground launcher exposed a text entry named Instructions and a static Control computer placeholder. The other visible windows were a backdrop and an overlay. No separate reply appeared in the sampled window tree.

A second check subscribed to window creation, layout changes, value changes, live region changes and announcements from the Skydive process. The test produced layout changes and input events. Neither a new answer with reliable attribution nor a completed-turn signal was established. The fixed example probe is diagnostic only. Matching the sentence alone would not qualify arbitrary content for speech.

## Local playback

    Fictional preview text → private pipe → Kokoro Heart → in-memory WAV → audio player

The speech process uses a sandbox profile blocking networking and restricting writes to scratch space and the null device. It can read local libraries and model files. The worker test runs separate network denial checks and verifies two audio chunks per voice. No user replies were supplied to these tests.

The synthetic turn tests cover a sequence of generating and completed events. They cannot establish that Skydive provides these events. Real answer playback remains unverified.

## Speed experiment with fabricated text only

Apple Vision fast recognition with language correction disabled took 5.7 ms median and 9.6 ms p95 on a rendered 512 × 140 image, and 6.2 ms median and 8.9 ms p95 on the same panel at double resolution. All 30 repeats of each size matched the same three lines. The first fast request took 113 ms. The accurate mode did not return within 36 seconds and was stopped.

With Heart loaded, synthesis medians for 20, 43 and 96 characters were 131, 216 and 423 ms over 10 trials each. Loading took 730 ms and the first short synthesis took another 690 ms. The original one-off worker was cold on every request. The overlay reader now reuses its local model between completed turns. These isolated timings exclude actual window capture, answer attribution, completion detection, app scheduling and output startup. No screen pixels were acquired by these experiments.

## Direct reply investigation on build 26.1213.1002518

Read-only diagnostics on December 15, 2026 used the fixed blue-door phrase. No reply reader was connected to private storage. The results are specific to the installed version and these three typed turns.

- The installed executable includes history_entries, history_assistant_chunks, assistant_text and user_text. The running process had primary.sqlite3 open. Its schema exposes history_items and tasks, without either of those two chunk and entry tables.
- Matching the known request and grouping associated history items by task and kind yielded three user_text records, three commands, five command results, three reasoning records and zero assistant_text records. Each turn had exactly one command. The phrase matched in all three user inputs. A keyword listener would mistake the prompt for the answer. Command records had a ciphertext field. No decryption was attempted.
- Skydive includes DesktopDrawingOverlay and drawing instructions for text labels. Rendering an answer as a drawing would explain the observations. The command contents remain unknown.
- The helper exposes lifecycle operations including register, hello and retire. No reply subscription was identified in those interfaces or the generated local Codex app-server schema. No matching phrase surfaced in the last two hours of Skydive unified logs. The live app menu did not expose a transcript or session log action. Existing Accessibility event checks found no attributable reply.
- Drawing diagnostics explicitly include screenshots. Task recording includes a movie. Both fall outside the approved scope. Neither was enabled for these checks.

A distinct experiment could ask Skydive to explicitly deliver a synthetic answer to a dedicated Skyvoice input. This would change how Skydive responds and would require separate approval. The ability to send an answer consistently, avoid disrupting focus, and distinguish a new completed reply remains unverified.

## Screen and speech trial

Run `bash Tests/mirror.sh` after building Skyvoice for a terminal-owned trial, or use `bash Tests/mirror.sh --install` for a standalone first install. The receiver stays open until quit. Closing the field pauses delivery. Use Skyvoice Test → Show receiver to bring it back. It accepts the blue-door sentence repeatedly, ignoring case, surrounding whitespace and an optional final period. It clears the input after 350 ms of inactivity and keeps a separate copy of the matched test sentence. Locking clears the field and stops playback. The field cannot authenticate who typed the sentence. A successful test requires observation of Skydive performing the input and leaving its own answer visible. A match alone cannot establish that both occurred.

The first custom-instruction attempt produced no observed new task, no matched input, and no user-confirmed output. The standalone Settings command was disabled and the host settings could not be inspected. Whether the instruction was saved and applied is unknown. A per-request instruction tests the delivery mechanism separately.


The original one-shot fixture received the exact sentence from a live test but its voice worker failed. Foundation normalized the scratch path to /var while the sandbox required the physical /private/var path. Using realpath fixed the worker and a local audio replay completed. The native regression test runs the real worker and vetoes playback after receiving audio.

The later 17:12:50 request arrived over ten minutes after the original fixture launched around 17:01:51. That fixture had a ten-minute lifetime and exited with no match. The separate installed Skyvoice menu app had no receiver. The new standalone test build has no expiry timer and does not need Accessibility or screen recording. It still needs a visible target for Skydive to type into.

The user confirmed “Reply 1” and audible Heart playback from a fresh Skydive request with the standalone receiver. This verifies a fixed test sentence. Persistent custom instructions, arbitrary answers and preservation of Skydive’s own overlay remain unverified.

## Background reader

The approved experiment uses only large, untitled layer 102 windows belonging to the running Skydive process, one independent stream per eligible overlay. The diagnostic observed a transparent layer while idle and detected the controlled phrase in a 226 × 44 region twice. It never reads a whole display. The application uses a window-only ScreenCaptureKit stream with audio disabled. Apple Vision receives only the cropped isolated bubble. No images, replies or speech are written to files. Heart reads locally through the existing sandboxed worker. Speaker output is enabled, with potential microphone feedback.

Run `make build` then `bash overlay.sh --install` for the standalone app. macOS can invalidate Screen Recording approval when a locally signed binary changes. The installer enables reading for that launch. Normal relaunches start paused. Use the Skyvoice menu to enable, pause, stop or quit. No test window or custom instructions are required.

The reader uses a stability delay and geometry as heuristics. It cannot identify final messages definitively, and can skip or misread responses, including diagrams, mixed overlays, repeated replies and multi-display transitions. Each display tracks its own first frame and suppresses that text. A replacement can qualify without an intervening blank. Two displays showing the same answer within two seconds trigger a single playback. The reader waits 600 ms for a stable candidate before starting speech. Tentative text does not interrupt the voice. A wake phrase in the text is skipped to reduce feedback.

Synthetic tests cover two display scales, a non-test sentence, blank frames, disconnected annotations and opaque full-frame rejection, as well as timing, deduplication and rearming. The multi-display harness injects synthetic observations and checks duplicate suppression, display removal, cancellation and replacement of an existing bubble. It does not prove real-world detection rates.

## Recognition regression for “talk”

The original Fast Vision pipeline reproduced “we can tslk more naturally now.” on synthetic bubbles. The local pronunciation engine maps “tslk” to the individual letters and “talk” to the expected word. Both correct and incorrect lines returned confidence 0.50. The original live frame and text were never stored.

The test varies system font size from 12 to 22 points, font weight, pixel alignment and background polarity. The original pipeline missed the standalone word in 14 of 132 synthetic cases. Double resolution alone missed two. The updated recognizer checks suspicious lowercase consonant sequences at additional scales, caps the resized image size, and requires agreement before substituting another reading. It recovered the word in 132 of 132 cases on this Mac. This is a regression fixture for one word, not a general accuracy estimate.

## Mission Control transitions

The status log showed repeated overlay disappearances and speech starts after reconnects. It does not contain the recognized characters. The reader remembers up to 16 detached window IDs and a hash of the previous reply in memory. It suppresses a matching reply when a window returns and allows a new reply on the first frame. New windows can still deliver an answer immediately. The reader skips single ASCII letters with optional surrounding punctuation, including a real single-letter answer. The display regression test covers a restored reply, a stray H, Hi, and a single digit with a simulated playback sink.
