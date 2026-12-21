import SafariServices
import SwiftUI

/// Browser interno (Safari): YouTube e YouTube Studio con i tuoi account.
/// Si usa Safari e non una WebView perche' Google blocca l'accesso dalle WebView
/// incorporate; cosi' restano anche gli accessi gia' fatti in Safari.
struct WebBrowser: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController {
        let cfg = SFSafariViewController.Configuration()
        cfg.barCollapsingEnabled = true
        let vc = SFSafariViewController(url: url, configuration: cfg)
        vc.dismissButtonStyle = .close
        return vc
    }
    func updateUIViewController(_ vc: SFSafariViewController, context: Context) {}
}

struct BrowserLink: Identifiable { let id = UUID(); let url: URL }

enum YouTubeLinks {
    static func studio(_ channelId: String) -> URL {
        URL(string: channelId.isEmpty ? "https://studio.youtube.com" : "https://studio.youtube.com/channel/\(channelId)")!
    }
    static func analytics(_ channelId: String) -> URL {
        URL(string: channelId.isEmpty ? "https://studio.youtube.com" : "https://studio.youtube.com/channel/\(channelId)/analytics/tab-overview/period-default")!
    }
    static func channel(_ channelId: String) -> URL {
        URL(string: channelId.isEmpty ? "https://m.youtube.com" : "https://m.youtube.com/channel/\(channelId)")!
    }
    static func video(_ id: String) -> URL { URL(string: "https://m.youtube.com/watch?v=\(id)")! }
}
