import UIKit

/// Foto profilo del canale: 800x800 con i colori del canale e una o due lettere grandi. YouTube la mostra tonda e piccolissima
/// (98x98): niente nome intero, niente dettagli vicino agli angoli.
enum FotoProfilo {
    static func iniziali(_ nome: String) -> String {
        let w = nome.split { !$0.isLetter && !$0.isNumber }.filter { $0.count > 2 || $0.contains(where: \.isNumber) }
        let s = w.prefix(2).compactMap(\.first).map(String.init).joined().uppercased()
        return s.isEmpty ? String(nome.prefix(1)).uppercased() : s
    }
    static func fai(_ nome: String, palette: Palette) -> Data? {
        let lato: CGFloat = 800, fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        fmt.opaque = true
        let bg = BannerMaker.color(palette.bg), a = BannerMaker.color(palette.a), b = BannerMaker.color(palette.b), centro = CGPoint(x: lato / 2, y: lato / 2)
        let im = UIGraphicsImageRenderer(size: CGSize(width: lato, height: lato), format: fmt).image { r in
            let ctx = r.cgContext
            bg.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: lato, height: lato))
            for (c, p, raggio) in [(a, CGPoint(x: 230, y: 200), 620.0), (b, CGPoint(x: 600, y: 640), 560.0)] {
                if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [c.withAlphaComponent(0.75).cgColor, c.withAlphaComponent(0).cgColor] as CFArray, locations: [0, 1]) {
                    ctx.drawRadialGradient(g, startCenter: p, startRadius: 0, endCenter: p, endRadius: CGFloat(raggio), options: [])
                }
            }
            ctx.setStrokeColor(UIColor.white.withAlphaComponent(0.9).cgColor)
            ctx.setLineWidth(18)
            ctx.strokeEllipse(in: CGRect(x: centro.x - 320, y: centro.y - 320, width: 640, height: 640))
            let s = iniziali(nome) as NSString
            let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: s.length > 1 ? 300 : 400, weight: .black), .foregroundColor: UIColor.white]
            let m = s.size(withAttributes: attrs)
            ctx.setShadow(offset: CGSize(width: 0, height: 10), blur: 40, color: bg.withAlphaComponent(0.9).cgColor)
            s.draw(at: CGPoint(x: centro.x - m.width / 2, y: centro.y - m.height / 2), withAttributes: attrs)
        }
        return im.jpegData(compressionQuality: 0.92)
    }
}
