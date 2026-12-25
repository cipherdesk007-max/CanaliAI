## SPEC: Italian neural voice for CanaliAI (read-only; nothing in /home/user/canaliai was changed)

### 0. Ground truth checked this run
- **Voice code location.** The voice code is `CanaliAI/Render/VoiceEngine.swift`, not `Agents/`. It is called from `CanaliAI/Store/AppStore.swift:415` inside `render()`, right after `await MLXEngine.shared.unload()` at line 410.
- **Caption timing today is a guess.** `CanaliAI/Resources/Scene/lib/main.js:298-306` splits `caption` (the narration) on whitespace. It then spreads each word over `speechDur` in proportion to `2 + word.length`. Real per-word timings must therefore be indexed by **original whitespace tokens of the narration**.
- **Existing switches.**
  - `Shot.speech` lives at `Models.swift:135`.
  - `SpecShot` builds `speechStart: RuleBook.speechLead` (0.12 s) and `speechDur`.
  - The lite build is gated with `#if canImport(MLXLLM)`.
  - The LLM unload calls `Memory.clearCache()`, and the load sets `Memory.cacheLimit = 64 MB` (`Agents/LLMEngine.swift:194-208`).
- **Tag/commit pins, checked with `git ls-remote`.**
  - mlx-audio-swift `v0.2.0` = `aeff9383c587470b0cdbd575c3008d230780eec7` (github.com/Neywa-Labs/mlx-audio-swift).
  - eSpeakNGSwift `1.0.1` = `abcdb0da7cd31a1f09c7a6830ba4447289685833`.
  - mlx-swift has 0.33.0 and 0.33.1; mlx-swift-lm has 3.32.3 and 3.33.0.
- **mlx-audio-swift v0.2.0 `Package.swift`.**
  - swift-tools 6.2.
  - Dependencies: mlx-swift `upToNextMajor(0.33.0)`, swift-transformers `upToNextMajor(1.1.6)`, swift-huggingface `upToNextMajor(0.8.1)`, facebook/zstd ≥1.5.7.
  - Has `.unsafeFlags(... .when(configuration: .debug))` at line 80, which is why it must be pinned by revision.
  - Does not depend on mlx-swift-lm.
- **mlx-audio-swift v0.2.2 (latest)** needs swift-huggingface ≥1.0.1 and swift-transformers ≥1.4.0. Using it would force bumping the app's pins, so do not use it.
- **mlx-swift-lm main** needs mlx-swift `upToNextMinor(0.33.1)`. This is compatible with mlx-audio's `≥0.33.0 <1`.
- **`KokoroModel` at v0.2.0.**
  - Has `public var speed: Float`, `generateWithDurations(text:voice:refAudio:refText:language:generationParameters:)` returning `(audio, phonemes, durations)`, and `fromPretrained(_:textProcessor:cache:)`.
  - `maxTokenCount = 510`.
  - Tokens are padded with a 0 at each end, so `durations.count = tokens + 2`.
  - `config.vocab` is **internal**, so read `vocab` from the downloaded `config.json` yourself.
  - The doc comment says `secondsPerFrame = (audio.count/sampleRate)/durations.sum()`.
- **Name clash.** `GenerateParameters` exists in both `MLXAudioCore` and `MLXLMCommon`. Write `MLXAudioCore.GenerateParameters` explicitly, and do not import MLXLMCommon in the TTS file.
- **`ESpeakNG.xcframework` (eSpeakNGSwift).**
  - Contains `espeak-ng-data/it_dict` and `lang/roa/it` in both the device and simulator slices.
  - Bundle id is `com.kokoro.espeakng`.
  - **`MinimumOSVersion` is 18.2.** The app targets 18.0.
  - The ios-arm64 slice is 26 MB.
  - Licence is GPL-3.0.
  - The Swift wrapper only offers `.enUS`/`.enGB`, plus an English-only post-process.

### 1. Engine decision
**Primary: Kokoro-82M** (Apache-2.0), repo `mlx-community/Kokoro-82M-bf16`, run on MLX through mlx-audio-swift v0.2.0 (`MLXAudioTTS`, MIT).
- **Voices:** `im_nicola` (male) and `if_sara` (female).
- **Phonemes:** our own Italian espeak-ng processor (§4).

Why:
- It uses the app's existing MLX stack.
- It is about 355 MB.
- It is non-autoregressive.
- It is the **only candidate that returns per-phoneme durations**, which gives real word timings for captions and cuts.
- Measured results: im_nicola with espeak phonemes had WER 1.8% and 0 real errors. The built-in lexicon processor had 4 errors, dropped digits, and passed unknown words through as raw letters.

**Fallback (always available, and the only path in `project-lite.yml`):** AVSpeechSynthesizer, upgraded per §6.

**Phase 2, optional, decide after listening:**
- **Supertonic 3** (ONNX, MIT code plus OpenRAIL-M weights; 5 female and 5 male voices; best DNSMOS M1 3.58; 0.26 cpuRTF).
  - Needs onnxruntime-swift-package-manager and gives no timings.
  - The repo is archived.
  - OpenRAIL-M Attachment A(e) requires an AI-generated disclosure.
  - Adopt it only if the user prefers its samples by ear.
- **Qwen3-TTS-12Hz-0.6B** (same package, about 2 GB).
  - More expressive.
  - Autoregressive, with no timings.
  - No native Italian preset speaker.

### 2. `project.yml` changes (exact)
```yaml
options:
  deploymentTarget:
    iOS: "18.2"        # ESpeakNG.xcframework MinimumOSVersion = 18.2 (was 18.0)
packages:
  # existing pins unchanged: mlx-swift-lm from 3.32.3, mlx-swift from 0.33.0,
  # swift-huggingface from 0.9.0 (<1.0), swift-transformers from 1.3.0
  MLXAudio:
    url: https://github.com/Neywa-Labs/mlx-audio-swift
    revision: aeff9383c587470b0cdbd575c3008d230780eec7   # v0.2.0; revision pin required (unsafeFlags)
  ItalianG2P:
    path: Packages/ItalianG2P                             # local package, see below
targets:
  CanaliAI:
    dependencies:
      - package: MLXAudio
        product: MLXAudioTTS
      - package: MLXAudio
        product: MLXAudioCore
      - package: ItalianG2P
        product: ItalianG2P
```
- **Why these versions do not conflict.** The resolver needs mlx-swift in [0.33.1, 0.34) for mlx-swift-lm and in [0.33.0, 1) for mlx-audio. Other overlaps:
  - swift-huggingface: app [0.9.0, 1.0), mlx-audio [0.8.1, 1.0).
  - swift-transformers: app [1.3.0, 2), mlx-audio [1.1.6, 2).
- **Local package `Packages/ItalianG2P`:**
  - `Package.swift` (tools 6.2, iOS 18) with `.binaryTarget(name: "ESpeakNG", path: "ESpeakNG.xcframework")`. Copy the xcframework from eSpeakNGSwift tag 1.0.1, both slices, about 52 MB in the repo; Git LFS is optional.
  - A Swift target `ItalianG2P` holding `ItalianEspeakProcessor` and `ItalianNormalizer`.
  - The app imports only `ItalianG2P`, which avoids relying on transitive binary-module visibility.
- **`project-lite.yml`:** no changes; it stays AVSpeech-only.
- **`build-ipa.sh` / CI:** keep `-skipMacroValidation -skipPackagePluginValidation`.

### 3. New and changed Swift API
**New file `CanaliAI/Render/NeuralVoice.swift`, whole file inside `#if canImport(MLXAudioTTS)`:**
```swift
import MLXAudioTTS; import MLXAudioCore; import MLX; import ItalianG2P
actor NeuralVoice {
  static let shared = NeuralVoice()
  static let repo = "mlx-community/Kokoro-82M-bf16"
  enum Narrator: String, Codable, CaseIterable { case nicola = "im_nicola", sara = "if_sara" }
  struct Line { let samples24k: [Float]; let wordStarts: [Double] /* s, one per ORIGINAL whitespace token */ }
  func isDownloaded() -> Bool          // HubCache.default has config.json + kokoro-v1_0.safetensors + voices/{im_nicola,if_sara}
  func load(progress: @Sendable (Double)->Void) async throws   // Memory.cacheLimit = 64 MB; KokoroModel.fromPretrained(repo, textProcessor: ItalianEspeakProcessor())
  func say(_ text: String, narrator: Narrator, speed: Float) async throws -> Line
  func unload()                        // model = nil; Memory.clearCache()
}
```
`say` algorithm:
1. `ItalianNormalizer.tokens(text)` returns `[(sourceIndex: Int, spoken: String)]`. One original token can expand to several spoken words: "100" becomes "cento"; "2026" becomes "duemila ventisei"; "AI" becomes "intelligenza artificiale"; "%" becomes "per cento"; "€" becomes "euro". Emojis are dropped.
2. The processor phonemizes per spoken word, joins the words with " ", and re-appends `, . ! ? : ;`.
3. If the line has more than about 480 tokens, split it at punctuation into several calls and concatenate.
4. Call `generateWithDurations(..., language: "it", generationParameters: MLXAudioCore.GenerateParameters())`.
5. Build timings:
   - Filter the phoneme scalars with the `vocab` read from `<modelDir>/config.json`, the same filter as `tokenize()`.
   - Walk `durations[1..<count-1]` and record a time at each first non-space token after a space.
   - Convert with `spf = (audio.count/24000)/durations.sum()`.
   - Map the times back to `sourceIndex` and keep the first start per source token.
6. Trim leading/trailing silence (below −45 dBFS, keeping 40 ms) and shift the word starts by the same amount.

**`VoiceEngine.swift` changes:**
- `buildNarration(lines:voice: VoiceChoice, style: NarrationStyle, music:seed:to:)`, where `VoiceChoice = .neural(Narrator) | .system(id: String, language: String)`.
- Per line:
  - `.neural`: `NeuralVoice.say`, then resample 24 kHz to 44.1 kHz with the existing `AVAudioConverter` path (wrap the samples in a 24 kHz `AVAudioPCMBuffer` and reuse `convertAndJoin`).
  - `.system`: `synthesize` with markers (§6).
- If the neural path throws (not downloaded, out of memory, error), fall back to `.system` for the **whole video**, never mixing voices, and write a `log("Voce", ...)` entry.
- `Narration` gains `wordStarts: [[Double]]` (per shot, in seconds from the speech start).
- Voice post-processing:
  - High-pass at 80 Hz (one-pole).
  - Loudness normalise the voice-only track to about −16 LUFS (an RMS approximation is fine).
  - Peak limit at 0.98. This step already exists.

**Models:**
- `Shot.wordStarts: [Double]? = nil`. Make it **optional**: `Shot` and `Channel` use synthesized Codable, so a new non-optional key would break decoding of saved projects.
- `Channel.narrator: String? = nil`, where nil means automatic.
- `Channel.voiceEngine: String? = nil`, where nil means neural if available, and "system" forces AVSpeech.

**`SpecShot` and the JS:**
- Add `wordStarts: [Double]?`, offset by `speechStart`.
- In `main.js:306`, when `s.wordStarts` has the same length as `words`, use `[start + ws[i], start + (ws[i+1] ?? dur)]`. Otherwise keep the current weighted estimate.
- Rebuild `scene.bundle.js` with `tools/build-scene.sh`.

**`AppStore.render()` order, which fixes peak memory:**
1. `await MLXEngine.shared.unload()` (already there).
2. `try await NeuralVoice.shared.load()`.
3. `buildNarration`.
4. `await NeuralVoice.shared.unload()`, inside a `defer` as well.
5. `SceneRenderer().render`.

There must never be an LLM and Kokoro in memory at the same time. The ChatStore and PC paths that call `MLXEngine.unload` need no change.

### 4. Italian G2P (`Packages/ItalianG2P`)
- Use the `ItalianEspeakProcessor` sketch from the swift study with these settings:
  - `espeak_Initialize(AUDIO_OUTPUT_SYNCHRONOUS, 0, <bundle com.kokoro.espeakng>/espeak-ng-data.bundle path, 0)`.
  - `espeak_SetVoiceByName("it")`.
  - Per-word `espeak_TextToPhonemes` with mode `0x02 | 0x80 | ('^' << 8)`, which means IPA output with `^` as the tie character.
  - The misaki e2m table (`t^ʃ→ʧ`, `d^ʒ→ʤ`, `t^s→ʦ`, `d^z→ʣ`, `a^ɪ→I` …), then strip `^` and `-`.
  - A process-wide `NSLock`; espeak is not thread-safe.
- `ItalianNormalizer`:
  - Integers up to 999,999,999 and decimals ("4,5" becomes "quattro virgola cinque").
  - Percent, euro and dollar signs.
  - Ordinals "1°/2ª".
  - An acronym map (AI, IA, USA, UE, PC, CEO, iPhone, YouTube, ...).
  - Strip emojis and hashtags.
- A user-editable pronunciation override (word → respelling) is an optional extra.

### 5. Voice per channel and style
| Use | Default narrator | Kokoro `speed` | Text shaping |
|---|---|---|---|
| Shorts 9:16 (`format == .vertical`) | `im_nicola`; `if_sara` if the channel tone is "calmo/elegante" or the user picks it | 1.12 (hook line, shot 0: 1.15) | Keep the `!`/`?` on the hook. Merge a 1–2 word line with the next one. `speechLead` stays 0.12 s. |
| Long-form 16:9 | Channel choice, default `if_sara` | 1.0 | Add commas at clause breaks from the LLM output. Lead 0.25 s at chapter starts. |
- Kokoro has no pitch or emotion control. Energy comes from speed, punctuation and short sentences; the LLM prompt rules on short narration lines already help.
- In `ChannelsView` the picker becomes:
  - "Voce: Nicola (uomo, neurale) / Sara (donna, neurale) / Voci di sistema…"
  - An "Ascolta" button calls `NeuralVoice.say` on a fixed sample sentence, and calls `unload` after 60 s idle.

### 6. AVSpeech fallback upgrade
- Switch to `synth.write(_:toBufferCallback:toMarkerCallback:)` (iOS 16+). Markers with `.word` give `byteSampleOffset / bytesPerFrame / sampleRate`, which provides real `wordStarts` here too.
- Exclude `voiceTraits.contains(.isNoveltyVoice)`.
- If the best `it-*` voice has `.default` quality, show this banner: "Scarica una voce Premium: Impostazioni › Accessibilità › Contenuto letto e pronunciato › Voci › Italiano".
- Keep `rate ×1.08` for Shorts and use ×1.0 for long-form.

### 7. First-run download UX (Italian strings)
- **Where:** a card in Impostazioni / ChannelsView, plus an automatic prompt at the first render if the model is missing.
  - Title: "Voce neurale italiana"
  - Body: "Per una voce naturale scarico il modello Kokoro (circa 360 MB, una sola volta). Funziona poi senza internet."
  - Buttons: "Scarica ora" / "Più tardi (usa voce di sistema)".
- **Progress:** "Scarico la voce… 42% (150 di 360 MB)"; the hub download progress handler maps to `AppStore.progress`.
- **Errors:**
  - "Download non riuscito: controlla la connessione e riprova."
  - "Spazio insufficiente: servono circa 400 MB liberi." Check `volumeAvailableCapacityForImportantUsage` first.
- **If it is not downloaded at render time:** log "Voce neurale non scaricata: uso la voce di sistema" and continue. Never block autopilot.
- **Delete option:** "Elimina voce neurale (libera 360 MB)".

### 8. Licensing notes
- Kokoro-82M weights: Apache-2.0. Commercial and monetized YouTube use is fine; no disclosure is required by the licence.
- mlx-audio-swift: MIT, "Copyright (c) 2025 Prince Canuma". Keep the notice in an "Informazioni / Licenze" screen.
- **espeak-ng xcframework: GPL-3.0.** Fine for this personal, sideloaded app. If the app is ever distributed (App Store or a public IPA), that would trigger GPL obligations: either release the source or swap in the no-GPL fallback (built-in lexicon plus normaliser plus a rule-based Italian G2P; not built or measured).
- **The public "ultima" release IPA built by `.github/workflows/build-ipa.yml` is a distribution.** If the repo is public, the source is already available; keep the GPL text inside `Packages/ItalianG2P`.
- Generated audio carries no licence restriction. Still set YouTube's "altered or synthetic content" flag where it applies. It is mandatory only for Supertonic (OpenRAIL-M), if adopted in Phase 2.
- Rejected on licence grounds: XTTS-v2 (CPML, non-commercial), F5-TTS and its Italian fine-tunes (CC-BY-NC-4.0), Voxtral-4B-TTS (CC-BY-NC-4.0).

### 9. CI risks (GitHub `macos-26`, `.github/workflows/build-ipa.yml`)
1. **Package versions float.** There is no committed `Package.resolved`, so every run resolves fresh and `from:` ranges move. mlx-audio is revision-pinned. Consider committing `CanaliAI.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`, or adding `-onlyUsePackageVersionsFromResolvedFile` after a first good build.
2. **Swift 6.3 toolchain.** mlx-swift 0.33.x is swift-tools 6.3. The workflow already picks the newest `Xcode_26*`; mlx-audio v0.2.0 at 6.2 is fine.
3. **Build time.** MLXAudioTTS compiles about 40 model families plus zstd C code. Expect +5–10 min, which matters for private-repo minutes.
4. **unsafeFlags.** These are debug-only and allowed because of the revision pin. Release CI is unaffected.
5. **xcframework minimum OS.** Its `MinimumOSVersion` 18.2 is above the 18.0 deployment target, so expect link warnings or a dyld failure on 18.0/18.1. That is why the target is bumped to 18.2.
6. **Repo size.** The xcframework adds about 52 MB. Checkout time goes up; LFS needs `lfs: true` in `actions/checkout`.
7. **Ambiguous type name.** `GenerateParameters` is ambiguous if `MLXLMCommon` is imported in the same file. Keep the TTS code in its own file.
8. **LiveContainer.** The dynamic framework and its resource bundle must be embedded; `xcodegen` does this for package binary targets. Verify that `CanaliAI.app/Frameworks/ESpeakNG.framework/espeak-ng-data.bundle` exists in the IPA, and add a workflow step: `test -d Payload/CanaliAI.app/Frameworks/ESpeakNG.framework`.
9. **Nothing has been built yet.** Do a first `xcodegen generate && xcodebuild -resolvePackageDependencies` on CI before merging.

### 10. Tests
**Runnable here (Linux, Python venv `/tmp/claude-0/s/504466622366/scratchpad/tts/venv` has kokoro, misaki and espeakng_loader; no Swift toolchain is available):**
- **T1 Golden phonemes.** Run the reference pipeline (`/tmp/claude-0/s/504466622366/scratchpad/tts/run_kokoro.py` logic, per-word espeak `it` plus e2m) on 20 fixed sentences, including numbers, %, €, apostrophes (l'intelligenza, c'è) and acronyms. Save the output as a JSON fixture, `Tests/Fixtures/it_phonemes.json`, for the Swift unit test.
- **T2 Timing.** Assert that `sum(pred_dur) × 0.025 s` equals the audio length (±1 frame). Assert that word starts are within ±0.15 s of Whisper-small word timestamps, using `/tmp/claude-0/s/504466622366/scratchpad/tts/asr.py`.
- **T3 Intelligibility.** Run Whisper-small WER on each narrator; it must be ≤5% after number normalisation.
- **T4 Normaliser.** Write a Python mirror of `ItalianNormalizer` with table tests ("2026", "37%", "4,5 €", "AI", "1°"). The same table becomes the Swift XCTest.

**On a Mac or on CI** (add an XCTest target `CanaliAITests` with scheme `test`, simulator `iPhone 16`; MLX needs a Metal device, so tests that run the model are device-only):
- Unit: normaliser table; the `ItalianEspeakProcessor` output equals the T1 fixture; the word-start mapper (synthetic durations to expected starts); silence trimming; Codable backward compatibility (decode an old `Channel`/`Shot` JSON without the new keys).
- Device smoke test (manual), on an iPhone 15 Pro Max under LiveContainer:
  - Time to load, real-time factor for a 10-line Short (target below 0.5× real time), and peak `os_proc_available_memory`.
  - Confirm that the LLM is unloaded before `load()` and that Kokoro is unloaded before `SceneRenderer`.

### 11. Samples to listen to before committing (no listening test was done; scores are proxies only)
Paragraph read by every sample: `/tmp/claude-0/s/504466622366/scratchpad/tts/text.txt`

Chosen engine:
- `/tmp/claude-0/s/504466622366/scratchpad/tts/wav/kokoro_im_nicola.wav`
- `/tmp/claude-0/s/504466622366/scratchpad/tts/wav/kokoro_if_sara.wav`
- `/tmp/claude-0/s/504466622366/scratchpad/tts/listen/kokoro_im_nicola.mp3` (espeak phonemes, 4 lines)
- `/tmp/claude-0/s/504466622366/scratchpad/tts/listen/kokoro_if_sara.mp3`
- `/tmp/claude-0/s/504466622366/scratchpad/tts/listen/kokorolexswift_im_nicola.mp3` (built-in lexicon; shows why espeak is needed)

Phase-2 candidates:
- Supertonic 3:
  - `/tmp/claude-0/s/504466622366/scratchpad/tts/wav/supertonic3_M1.wav`
  - `/tmp/claude-0/s/504466622366/scratchpad/tts/wav/supertonic3_M2.wav`
  - `/tmp/claude-0/s/504466622366/scratchpad/tts/wav/supertonic3_M3.wav`
  - `/tmp/claude-0/s/504466622366/scratchpad/tts/wav/supertonic3_F1.wav`
  - `/tmp/claude-0/s/504466622366/scratchpad/tts/wav/supertonic3_F2.wav`
  - `/tmp/claude-0/s/504466622366/scratchpad/tts/wav/supertonic3_F3.wav`
- Qwen3-TTS 0.6B:
  - `/tmp/claude-0/s/504466622366/scratchpad/tts/listen/qwen06cv_ryan.mp3`
  - `/tmp/claude-0/s/504466622366/scratchpad/tts/listen/qwen06cv_serena.mp3`

Other engines, for comparison:
- Kitten TTS 2 nano:
  - `/tmp/claude-0/s/504466622366/scratchpad/tts/wav/kitten_nano_Alessandro.wav`
  - `/tmp/claude-0/s/504466622366/scratchpad/tts/wav/kitten_nano_Davide.wav`
  - `/tmp/claude-0/s/504466622366/scratchpad/tts/wav/kitten_nano_Francesca.wav`
  - `/tmp/claude-0/s/504466622366/scratchpad/tts/wav/kitten_nano_Giorgio.wav`
- Kitten TTS 2 mini, native Italian voices:
  - `/tmp/claude-0/s/504466622366/scratchpad/tts/wav/kitten_mini_Giulia.wav`
  - `/tmp/claude-0/s/504466622366/scratchpad/tts/wav/kitten_mini_Chiara.wav`
  - `/tmp/claude-0/s/504466622366/scratchpad/tts/wav/kitten_mini_Marco.wav`
  - `/tmp/claude-0/s/504466622366/scratchpad/tts/wav/kitten_mini_Luca.wav`
- Kitten TTS 2 mini, English-accent voices (rejected): the same folder, `/tmp/claude-0/s/504466622366/scratchpad/tts/wav/`, has `kitten_mini_Eleanor.wav`, `kitten_mini_Diana.wav`, `kitten_mini_Edith.wav`, `kitten_mini_Grace.wav`, `kitten_mini_Iris.wav`, `kitten_mini_Martha.wav`, `kitten_mini_Otis.wav`, `kitten_mini_Serena.wav` and `kitten_mini_Vincent.wav`.
- Piper:
  - `/tmp/claude-0/s/504466622366/scratchpad/tts/wav/piper_it_IT-serena-high.wav`
  - `/tmp/claude-0/s/504466622366/scratchpad/tts/wav/piper_it_IT-serena-medium.wav`
  - `/tmp/claude-0/s/504466622366/scratchpad/tts/wav/piper_it_IT-paola-medium.wav`
  - `/tmp/claude-0/s/504466622366/scratchpad/tts/wav/piper_it_IT-riccardo-x_low.wav`
  - `/tmp/claude-0/s/504466622366/scratchpad/tts/listen/piper_it_IT-paola-medium.mp3`
  - `/tmp/claude-0/s/504466622366/scratchpad/tts/listen/piper_it_IT-serena-high.mp3`

Per-line Kokoro, Piper, Qwen and lexicon-variant WAVs (4 lines each) are in `/tmp/claude-0/s/504466622366/scratchpad/tts/out/`. Scripts and cloned sources are in `/tmp/claude-0/s/504466622366/scratchpad/tts/`, `/tmp/claude-0/s/504466622366/scratchpad/tts/src/` and `/tmp/claude-0/s/504466622366/scratchpad/tts/gh/`.

### 12. Decision gate for the user
Listen to `kokoro_im_nicola.mp3` and `kokoro_if_sara.mp3`, then to `supertonic3_M1.wav` and `supertonic3_F1.wav`.
- If Kokoro sounds acceptable, implement §2–§7 as written.
- If Supertonic is clearly better, keep the whole spec (timings, normaliser, fallback, UX). Swap `NeuralVoice` to onnxruntime plus the Supertonic Swift example from `/tmp/claude-0/s/504466622366/scratchpad/tts/gh/supertonic/swift` or `/tmp/claude-0/s/504466622366/scratchpad/tts/gh/supertonic/ios`, and either estimate word timings by syllable count or force-align them. In that case espeak and the GPL issue go away, but the AI-content disclosure becomes mandatory.
