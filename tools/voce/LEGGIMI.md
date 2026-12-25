# Voce neurale: prove su Linux

`normalizzatore.py` e `voce.py` sono la copia in Python di `CanaliAI/Voice/ItalianTextNormalizer.swift` e `VoicePerformance.swift`: stesse regole, stessi numeri. Se cambi una parte, cambia anche l'altra.

- `python3 tools/voce/test_voce.py` prova lettura dei numeri, frasi, tempi e finitura (servono `numpy` e `scipy`, non il modello).
- Per sentire il risultato: `voce.speak(voce.Model("cartella-del-modello"), "Testo")` restituisce audio a 44,1 kHz, tempi delle parole e prese scelte (serve anche `onnxruntime`). La cartella contiene `onnx/` e `voice_styles/` di `supertone-oss-archive/supertonic-3`.
