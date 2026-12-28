import Foundation
@testable import App
UserDefaults.standard.removePersistentDomain(forName: ProcessInfo.processInfo.processName)   // su Mac restano le preferenze della prova di prima
// SWC="swiftc ..." bash tools/prove/link/prova.sh
setvbuf(stdout, nil, _IOLBF, 0)
YouTubeExtra.base = "http://127.0.0.1:" + CommandLine.arguments[1]
VideoPubblico.baseOEmbed = YouTubeExtra.base + "/oembed"
proveFrasi()
await proveSchede()
proveCanale()
await proveLavori()
await proveRifai()
print(male == 0 ? "TUTTO BENE (\(fatte) prove)" : "\(male) prove NON riuscite su \(fatte)")
exit(male == 0 ? 0 : 1)
