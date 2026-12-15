# Skydive reply surface checks

On December 15 the controlled Skydive test used the sentence “The blue door is open.” The user confirmed the answer appeared. In the installed build, the foreground launcher exposed a text entry named Instructions and a static Control computer placeholder. The other visible windows were a backdrop and an overlay. No separate reply appeared in the sampled window tree.

A second check subscribed to window creation, layout changes, value changes, live region changes and announcements from the Skydive process. The test produced layout changes and input events. Neither a new answer with reliable attribution nor a completed-turn signal was established. The fixed example probe is diagnostic only. Matching the sentence alone would not qualify arbitrary content for speech.

## Local playback

    Fictional preview text → private pipe → Kokoro Heart → in-memory WAV → audio player

The speech process uses a sandbox profile blocking networking and restricting writes to scratch space and the null device. It can read local libraries and model files. The worker test runs separate network denial checks and verifies two audio chunks per voice. No user replies were supplied to these tests.

The synthetic turn tests cover a sequence of generating and completed events. They cannot establish that Skydive provides these events. Real answer playback remains unverified.
