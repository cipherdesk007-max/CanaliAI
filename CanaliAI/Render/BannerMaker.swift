import UIKit

/// Copertina del canale (2560x1440, quella che YouTube vuole), disegnata con i colori del canale:
/// stesso stile dei video (fondo scuro, luci neon, griglia in prospettiva). Il testo sta nella zona sicura
/// centrale 1546x423, l'unica visibile anche da telefono.
enum BannerMaker {
    static func color(_ hex: String) -> UIColor {
        var v: UInt64 = 0
        Scanner(string: hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))).scanHexInt64(&v)
        return UIColor(red: CGFloat((v >> 16) & 255) / 255, green: CGFloat((v >> 8) & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
    }

    static func make(title: String, tagline: String, palette: Palette) -> Data? {
        let size = CGSize(width: 2560, height: 1440)
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        fmt.opaque = true
        let bg = color(palette.bg), a = color(palette.a), b = color(palette.b)
        let image = UIGraphicsImageRenderer(size: size, format: fmt).image { r in
            let ctx = r.cgContext
            bg.setFill(); ctx.fill(CGRect(origin: .zero, size: size))
            let space = CGColorSpaceCreateDeviceRGB()
            // due luci colorate morbide
            for (c, p, rad) in [(a, CGPoint(x: 820, y: 640), 900.0), (b, CGPoint(x: 1760, y: 820), 850.0)] {
                if let g = CGGradient(colorsSpace: space, colors: [c.withAlphaComponent(0.42).cgColor, c.withAlphaComponent(0).cgColor] as CFArray, locations: [0, 1]) {
                    ctx.drawRadialGradient(g, startCenter: p, startRadius: 0, endCenter: p, endRadius: rad, options: [])
                }
            }
            // griglia in prospettiva sotto l'orizzonte
            let horizon: CGFloat = 900, vanish = CGPoint(x: 1280, y: horizon)
            ctx.setLineWidth(3)
            ctx.setStrokeColor(a.withAlphaComponent(0.35).cgColor)
            for i in -14...14 {
                ctx.move(to: vanish)
                ctx.addLine(to: CGPoint(x: 1280 + CGFloat(i) * 260, y: size.height))
            }
            var y = horizon + 8, step: CGFloat = 10
            while y < size.height { ctx.move(to: CGPoint(x: 0, y: y)); ctx.addLine(to: CGPoint(x: size.width, y: y)); y += step; step *= 1.35 }
            ctx.strokePath()
            // velo scuro dietro al testo per leggibilita'
            if let g = CGGradient(colorsSpace: space, colors: [bg.withAlphaComponent(0.75).cgColor, bg.withAlphaComponent(0).cgColor] as CFArray, locations: [0, 1]) {
                ctx.drawRadialGradient(g, startCenter: CGPoint(x: 1280, y: 720), startRadius: 0, endCenter: CGPoint(x: 1280, y: 720), endRadius: 820, options: [])
            }
            // testo nella zona sicura
            let safe = CGRect(x: (size.width - 1546) / 2, y: (size.height - 423) / 2, width: 1546, height: 423)
            let para = NSMutableParagraphStyle(); para.alignment = .center; para.lineBreakMode = .byTruncatingTail
            var fontSize: CGFloat = 190
            var attrs: [NSAttributedString.Key: Any] = [:]
            repeat {
                attrs = [.font: UIFont.systemFont(ofSize: fontSize, weight: .black), .foregroundColor: UIColor.white, .paragraphStyle: para,
                         .kern: -fontSize * 0.02]
                fontSize -= 8
            } while (title as NSString).size(withAttributes: attrs).width > safe.width && fontSize > 70
            let titleH = (title as NSString).size(withAttributes: attrs).height
            ctx.setShadow(offset: .zero, blur: 60, color: a.withAlphaComponent(0.9).cgColor)
            (title as NSString).draw(in: CGRect(x: safe.minX, y: safe.minY + 40, width: safe.width, height: titleH), withAttributes: attrs)
            ctx.setShadow(offset: .zero, blur: 0, color: nil)
            // linea colorata e sottotitolo
            ctx.setFillColor(b.cgColor)
            ctx.fill(CGRect(x: 1280 - 160, y: safe.minY + 40 + titleH + 18, width: 320, height: 10))
            let sub: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 64, weight: .semibold),
                                                      .foregroundColor: UIColor.white.withAlphaComponent(0.85), .paragraphStyle: para]
            (tagline as NSString).draw(in: CGRect(x: safe.minX, y: safe.minY + 40 + titleH + 52, width: safe.width, height: 90), withAttributes: sub)
        }
        return image.jpegData(compressionQuality: 0.9)
    }
}
