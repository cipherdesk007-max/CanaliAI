import Foundation

/// Licenze accettate per foto e filmati di altri: pubblico dominio, CC0 e CC BY. Tutto il resto no:
/// NC (il canale puo' guadagnare), ND (ritagliamo e coloriamo), SA (obbligherebbe la stessa licenza sul video), GFDL e "sconosciuta".
enum LicenzaImmagine: Codable, Hashable {
    case dominio            // pubblico dominio (anche opere del governo USA e NASA)
    case cc0
    case ccBy(String)       // versione: "2.0", "3.0", "4.0"...

    /// Dal nome corto o dal codice degli archivi ("CC BY 4.0", "by", "Public domain", "cc0", "pdm"). nil = non si usa.
    init?(_ testo: String, versione: String? = nil, url: String? = nil) {
        let t = testo.lowercased().replacingOccurrences(of: "[-_ ]+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        if let u = url?.lowercased(), !u.isEmpty {   // l'indirizzo della licenza comanda: se dice altro, il nome non basta
            if u.range(of: #"licenses/by-(?:nc|nd|sa)|/gfdl|fdl"#, options: .regularExpression) != nil { return nil }
        }
        if ["cc0", "cc0 1.0", "cc zero", "zero"].contains(t) { self = .cc0; return }
        if ["public domain", "pdm", "pdm 1.0", "pd", "cc pdm", "cc pdm 1.0", "public domain mark", "no restrictions"].contains(t) { self = .dominio; return }
        guard let m = t.range(of: #"^(?:cc )?by(?: ([1-4]\.[0-9]))?$"#, options: .regularExpression) else { return nil }
        let v = String(t[m]).range(of: #"[1-4]\.[0-9]$"#, options: .regularExpression).map { String(t[$0]) } ?? versione ?? ""
        guard v.range(of: #"^[1-4]\.[0-9]$"#, options: .regularExpression) != nil else { return nil }
        self = .ccBy(v)
    }

    var obbligo: Bool { if case .ccBy = self { return true } else { return false } }
    var nome: String {
        switch self {
        case .dominio: return "pubblico dominio"
        case .cc0: return "CC0"
        case .ccBy(let v): return "CC BY \(v)"
        }
    }
    var indirizzo: String? { if case .ccBy(let v) = self { return "https://creativecommons.org/licenses/by/\(v)/" } else { return nil } }
}

/// Da dove viene un file: si salva insieme al file e resta scritto nel progetto.
struct CreditoImmagine: Codable, Hashable {
    var id: String              // "commons:14878106", "nasa:iss072e159172"
    var titolo: String
    var autore: String
    var licenza: LicenzaImmagine
    var archivio: String        // "Wikimedia Commons", "NASA"...
    var pagina: String          // pagina della foto, leggibile da una persona
}

/// Un'immagine scelta nel browser per un video (Store/ImmagineBrowser.swift): il credito letto dall'archivio, oppure quello che ha dichiarato l'utente.
struct ImmagineScelta: Codable, Hashable {
    var file: String                        // come in Shot.media: "Esempi/....jpg"
    var pagina: String                      // dove l'aveva davanti
    var credito: CreditoImmagine? = nil
    /// Le parole dell'utente ("e' mia", "ho il permesso") e quando le ha scritte: la licenza non l'ha trovata l'app, l'ha detta lui.
    var dichiarato: String? = nil
    var quando = Date()
}

/// Un'immagine vera montata in una scena: nomi dei file nel cassetto, riquadro del soggetto e provenienza.
struct ClipReale: Codable, Hashable {
    var file: String
    var maschera: String? = nil
    var box: [Double]? = nil
    var punto: [Double]? = nil
    var fotogrammi: [String]? = nil
    var fps: Double? = nil
    var credito: String
    var tutti: [String] { (fotogrammi ?? [file]) + (maschera.map { [$0] } ?? []) }
}
/// La stessa cosa come la legge lib/reale.js.
struct SpecReale: Codable, Hashable {
    var src: String? = nil
    var maschera: String? = nil
    var box: [Double]? = nil
    var punto: [Double]? = nil
    var foto: [String]? = nil
    var fps: Double? = nil
}
