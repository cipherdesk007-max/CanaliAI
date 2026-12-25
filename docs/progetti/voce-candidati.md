## Italian on-device TTS for CanaliAI: evaluation (read-only, nothing in the project was changed)

**What I measured.** All samples read the same paragraph, saved in `/tmp/claude-0/s/504466622366/scratchpad/tts/text.txt`: "Questo trucco ti fa risparmiare cento euro al mese, e quasi nessuno lo conosce! Bastano cinque minuti per attivarlo dal telefono. Guarda fino alla fine, perché il terzo passaggio è quello che cambia davvero tutto."

I could not listen to the audio, so quality is scored with three objective proxies:
- **WER**: I transcribed each WAV back with Whisper-small and compared it to the text. Every "0.029" is one word: Whisper wrote "5" for "cinque", so 0.029 means a clean read.
- **DNSMOS OVRL / P808**: an automatic audio-quality score.
- **Pitch spread**: how much the pitch moves, in semitones. Higher means less monotone.

Speed is **CPU seconds on 1 thread ÷ seconds of audio** (cpuRTF; below 1 is faster than real time). The machine was shared with other agents (load average 8–15 on 4 cores), so wall-clock times are unreliable.

App context: the voice code is at `CanaliAI/Render/VoiceEngine.swift`, not `Agents/` as the task said. The pipeline is 44.1 kHz mono with one synthesis per line. The app already uses mlx-swift 0.33 and swift-huggingface, the same dependencies as `Blaizzy/mlx-audio-swift` (MIT, iOS 17+).

### Ranking

**1. Supertonic 3** (Supertone, HF `Supertone/supertonic-3`, now `supertone-oss-archive/supertonic-3`)
- **Italian**: `it` is one of its 31 languages. Ships 5 female and 5 male preset voices (F1–F5, M1–M5).
- **Results**: WER 0.000–0.057 (M2 perfect). DNSMOS OVRL 3.37–3.58; M1 at 3.58 is the best of all engines tested. Pitch spread 2.6–5 st on most voices.
- **Speed**: about 0.26 cpuRTF on one thread (≈4 s CPU for 15 s of audio).
- **Size and format**: 415 MB ONNX. Outputs 44.1 kHz natively, the same rate as the app's pipeline.
- **Licences**: code MIT; weights BigScience OpenRAIL-M, which allows commercial use. Its Attachment A(e) bans spreading generated content without clearly saying it is machine-generated. For YouTube that means turning on the AI/synthetic-content label and adding a line in the description.
- **No GPL**: there is no espeak/G2P step (it reads raw text through a unicode indexer).
- **iOS**: an official Swift package and an iOS example app (onnxruntime-swift-package-manager) are in the repo.
- **Caveats**:
  - The repo is archived: no updates or support.
  - It gives no word-level timings.
  - Default pace is slow (131–162 wpm at speed 1.05). It should run at about 1.2.
  - Samples have 0.3–1.2 s of leading/trailing silence that needs trimming.

**2. Kokoro-82M through mlx-audio-swift** (`StyleTTS2/Kokoro`)
- **Licences**: code and weights Apache-2.0. Voices `if_sara` (F) and `im_nicola` (M); VOICES.md grades them Overall C, trained on "MM minutes" of data.
- **Results**: im_nicola WER 0.000, OVRL 3.46, P808 4.30 (the highest P808). if_sara WER 0.086 (heard as "di far" instead of "ti fa"), OVRL 3.61.
- **Speed**: 0.59 cpuRTF in PyTorch fp32. The MLX path on the iPhone GPU should be faster.
- **Timings**: the big plus. `generateWithDurations` returns per-phoneme durations, which can be turned into word timings for captions and cuts.
- **Fit**: it uses the app's existing MLX stack. mlx-community/Kokoro-82M-bf16 is 389 MB.
- **Pronunciation risk**:
  - On iOS the Italian G2P (text-to-phoneme step) is the `beshkenadze/kokoro-ipa-lexicons` table. Its own README says the entries were generated with espeak-ng (GPL-3) and their legal status is "debated".
  - Words not in the table are "passed through as-is", so brand names and English words may be mispronounced.
  - espeak's Italian output also has errors here: "ˈɛʊro" for "euro", and a broken symbol in "nessuno".

**3. Kitten TTS 2 nano** (`KittenML/kitten-tts-2-nano`, Apache-2.0 on the HF card; the 1.7B Kitten-TTS-2 uses a different Stellon Community License)
- **Size**: 17 MB int8 per language.
- **Italian voices**: Alessandro, Davide, Francesca, Giorgio. I take Francesca to be the only female one from her name; I did not check the voice descriptions for the nano voices.
- **Results**: clean WER (0.029) on all four voices, OVRL 3.40–3.45, and the widest pitch spread of all engines (3.4–4.5 st), so the least monotone.
- **Speed**: 0.37 cpuRTF. The model returns durations.
- **iOS gaps**:
  - mlx-audio-swift only ports the English Kitten 0.8 models, not v2. It would need onnxruntime plus a port of the espeak-ng G2P (GPL).
  - The voice training data is undocumented.
- **Kitten 2 mini**:
  - Only its native Italian voices work: Giulia, Chiara, Marco, Luca, all WER 0.029. Giulia's output clips (peak 1.04).
  - The other 9 voices it lists for Italian (Eleanor, Diana, …) have an English accent: WER 0.66–0.77. Reject those.
  - 0.99 cpuRTF.

**4. Piper Italian voices** (rhasspy/piper-voices, card says MIT)
- **Licences**: the runtime is now `OHF-Voice/piper1-gpl` under GPL-3 and embeds espeak-ng. Voice licences:

| Voice | Data licence | Notes |
|---|---|---|
| serena (medium/high) | CC-BY-4.0 | 27 h of synthetic data generated with Qwen3-TTS-1.7B; attribution needed |
| paola (medium) | CC0 | fine-tuned from the English hifi_tts_92 base (a LibriVox reader) |
| riccardo (x_low) | M-AILABS, "see URL" | licence not clear from the card |

- **Results**:

| Voice | WER | OVRL | Pitch spread | Speed (cpuRTF) |
|---|---|---|---|---|
| serena-high | 0.000 | 3.54 | 3.4 st | 0.80 |
| serena-medium | 0.057 | 3.51 | 3.2 st | 0.175 |
| paola-medium | 0.114 | 3.42 | 1.66 st (flat, monotone) | 0.167 |
| riccardo-x_low | 0.114 | 3.21 | — | — (16 kHz, low quality) |

- **Timings**: experimental phoneme alignments after patching the ONNX file.
- **Fit**: there is no good Piper male Italian voice. Fast, but GPL.

**5. Qwen3-TTS 0.6B** (Apache-2.0, lists Italian, supported in mlx-audio-swift as `mlx-community/Qwen3-TTS-12Hz-0.6B-CustomVoice/Base` in 4/5/6/8-bit)
- **Not synthesized**: the disk fell to about 2 GB free and the 8-bit model is 2.0 GB.
- **Potential**: the most expressive option, with instruction and emotion control.
- **Problems**:
  - The 9 CustomVoice speakers are Chinese, English, Japanese or Korean natives, none Italian.
  - The Base model needs a properly licensed reference voice to clone (for example the user's own voice).
  - It is heavy. It would have to be loaded instead of the LLM, never alongside it.
  - Autoregressive: real-time speed on the A17 Pro is unproven.

### Rejected or not tested
- **XTTS-v2**: HF licence is `coqui-public-model-license` (CPML), which is non-commercial. Reject. (I was rate-limited before I could re-read the full CPML text.)
- **F5-TTS**: SWivid/F5-TTS is cc-by-nc-4.0, trained on Emilia. The community Italian fine-tunes (alien79, gian2007, BlackmailTeam) inherit NC. Reject.
- **Orpheus**: `canopylabs/3b-es_it-ft-research_release` is a gated research release built on a 3B Llama. Too heavy for the phone and its licence is unclear. Reject.
- **Chatterbox Multilingual V3**:
  - **For it**: MIT, includes Italian, about 0.5B parameters, has an mlx-audio-swift port.
  - **Against it**: every output carries a Perth watermark, it is heavy and autoregressive, and the HF repo is 13.9 GB.
  - **Status**: viable but not tested here because of disk space.
- **sherpa-onnx** (Apache-2.0): only a runtime. It runs Kokoro, Kitten, Piper and Supertonic models. CHANGELOG #4055 removed espeak-ng and piper-phonemize from it, so you have to supply the phonemes yourself for Piper, Kokoro and Kitten.

### Recommendation
1. Make **Supertonic 3** the default narrator, offering a male (M1/M2) and a female (F1/F2) voice:
   - Run it at speed of about 1.2.
   - Trim leading/trailing silence.
   - Always set YouTube's AI-content disclosure.
2. Keep **Kokoro via mlx-audio-swift** as a second engine. It is the only option with real per-phoneme timing for word-by-word captions.
3. For Supertonic, get word timings from per-line synthesis (already how the app works) plus one of:
   - splitting each line's time across its words by syllable count, or
   - forced alignment with Qwen3-ForcedAligner-0.6B (Apache, includes Italian, in mlx-audio-swift).

   Apple's on-device Italian speech recognizer, which returns word timestamps, is another option; I did not check it against sources.
4. Whichever engine wins, the app should spell out numbers before synthesis ("100" → "cento").
5. Listen to the samples before deciding. My scores are proxies, not a listening test.

### Files are in /tmp/claude-0/s/504466622366/scratchpad/tts/wav
Supertonic 3:
- `supertonic3_F1.wav`, `supertonic3_F2.wav`, `supertonic3_F3.wav`
- `supertonic3_M1.wav`, `supertonic3_M2.wav`, `supertonic3_M3.wav`

Kokoro:
- `kokoro_if_sara.wav`, `kokoro_im_nicola.wav`

Kitten TTS 2 nano:
- `kitten_nano_Alessandro.wav`, `kitten_nano_Davide.wav`, `kitten_nano_Francesca.wav`, `kitten_nano_Giorgio.wav`

Kitten TTS 2 mini (native Italian voices):
- `kitten_mini_Giulia.wav`, `kitten_mini_Chiara.wav`, `kitten_mini_Marco.wav`, `kitten_mini_Luca.wav`

Kitten TTS 2 mini (English-accent voices, rejected):
- `kitten_mini_Eleanor.wav`, `kitten_mini_Diana.wav`, `kitten_mini_Edith.wav`, `kitten_mini_Grace.wav`, `kitten_mini_Iris.wav`, `kitten_mini_Martha.wav`, `kitten_mini_Otis.wav`, `kitten_mini_Serena.wav`, `kitten_mini_Vincent.wav`

Piper:
- `piper_it_IT-serena-high.wav`, `piper_it_IT-serena-medium.wav`, `piper_it_IT-paola-medium.wav`, `piper_it_IT-riccardo-x_low.wav`

Scripts are in /tmp/claude-0/s/504466622366/scratchpad/tts:
- `run_super.py`, `run_kokoro.py`, `run_kitten.py`, `run_piper.py` (synthesis)
- `bench.py` (speed)
- `asr.py`, `mos.py`, `f0.py` (scoring)

The cloned repos I read licences and code from are in /tmp/claude-0/s/504466622366/scratchpad/tts/gh.