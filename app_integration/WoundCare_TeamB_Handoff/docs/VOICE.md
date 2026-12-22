# Voice guidance (hybrid, offline)

`lib/services/voice_service.dart` — `HybridVoiceService`:

1. **Approved recording** for this sentence and language → played with
   Android's built-in MediaPlayer (small native channel in `MainActivity.kt`,
   no extra package).
2. Otherwise **phone text-to-speech** (offline once voice data is installed):
   English → en-IN; Hindi → hi-IN; Hinglish → hi-IN reading the Hindi
   (Devanagari) sentence; Chhattisgarhi → hi-IN reading the Chhattisgarhi
   text, **and the user is told** "A Hindi voice is reading the text".
3. No recording and no voice → a message says voice is unavailable.

Behaviour: whole sentences only; a new sentence stops the previous one;
speech stops when the page changes, the tab changes or the app goes to the
background; Listen buttons toggle Play/Stop and replay on the next tap.

## Source is always shown (v2.0.1)

While anything is speaking, a banner near the bottom of every screen
(`VoiceSourceBanner`, driven by `VoiceService.activeSource`) says which
source is playing, with a Stop button:

| Source | Banner text (English) |
|---|---|
| Approved recording | "Playing an approved recording." |
| Phone text-to-speech | "Phone voice (computer-generated) — not a human recording." |
| Chhattisgarhi without a recording | "There is no Chhattisgarhi recording for this yet. A Hindi voice is reading the text." (amber) |

This replaces the earlier once-per-run message, so the Chhattisgarhi
fallback is visible **every** time. The banner sits outside the page
Navigator, so its Stop button uses a screen-reader label instead of a
tooltip (tooltips need an Overlay).

**Today every sentence is phone text-to-speech** — `assets/audio/manifest.json`
lists no clips, and a test (`domain_test.dart`) fails if a clip is added
without going through the manifest. No recording may be generated
artificially or presented as a native speaker.

## Adding recordings

1. A native speaker records the sentence. Mono OGG (Vorbis/Opus),
   16–24 kHz, about 32 kbps (≈10–30 KB per sentence). No WAV.
2. Save as `assets/audio/<language code>/<clipKey>.ogg`
   (codes: `en`, `hi`, `hi-Latn`, `hne`).
3. Add to `assets/audio/manifest.json`:
   ```json
   { "language": "hne", "key": "homeVoice",
     "asset": "assets/audio/hne/homeVoice.ogg", "approved": true }
   ```
   Entries without `"approved": true` are ignored.
4. If the sentence text changes, re-record — clips are not updated
   automatically.

## Recordings still needed (Chhattisgarhi first)

Clip keys used by the app: `welcomeVoice`, `returningVoice`, `lockBody`,
`homeVoice`, `whichWoundVoice`, `locationVoice`, `cameraVoice`, `needRetake`.
Dynamic sentences (results, questions, Patient ID) use text-to-speech.

No recordings exist yet. None may be generated artificially and presented as
a native speaker.

Test on a real Android phone: emulators often have no Hindi voice installed.
