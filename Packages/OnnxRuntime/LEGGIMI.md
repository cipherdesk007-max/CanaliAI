# ONNX Runtime 1.24.2 (Microsoft, licenza MIT)

Il pacchetto Swift ufficiale (`microsoft/onnxruntime-swift-package-manager`) non e' piu' su GitHub da novembre 2026.
Su GitHub ne restano solo copie di terzi: qui non si usano. I file vengono da Microsoft:

- **Libreria**: pacchetto NuGet `Microsoft.ML.OnnxRuntime` 1.24.2 (pubblicato il 19/02/2026),
  `runtimes/ios/native/onnxruntime.xcframework.zip`. SHA-256 del .nupkg:
  `782564d3d68e87269ea1812cc94710ad06fe014faf093f01a6f89d0bd58719d3`.
  Verificati: firma dell'autore "Microsoft Corporation" (catena DigiCert) e corrispondenza tra contenuto e hash firmato.
  Tenuta solo la parte per iPhone (`ios-arm64`), senza simulatore ne' Mac Catalyst; da `Info.plist` sono state tolte quelle due voci.
  SHA-256 di `ios-arm64/onnxruntime.framework/onnxruntime`: `53260b33e2de639a1f77c31cccdbbc5f15c254190ced74b7acf4a386a0330e72`.
- **Ponte Objective-C** (`Sources/OnnxRuntimeBindings`): cartella `objectivec` di `microsoft/onnxruntime`, tag `v1.24.2`, senza modifiche
  (mancano le parti di addestramento e le prove, che non servono).

Licenze: `LICENSE`, `ThirdPartyNotices.txt`. Se Microsoft ripubblica il pacchetto Swift, si puo' tornare a quello: l'app usa solo `import OnnxRuntimeBindings`.
