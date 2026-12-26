import Foundation

/// Controllo della forma con gli stessi schemi della pagina: solo le parole di JSON Schema 2020-12 usate nel contratto.
/// Una parola che non conosce e' un errore: meglio fermarsi che credere controllato un limite che nessuno guarda.
enum SchemaJSON {
    enum J: Decodable, Hashable {
        case nulla, siNo(Bool), numero(Double), testo(String), lista([J]), oggetto([String: J])
        init(from d: Decoder) throws {
            let c = try d.singleValueContainer()
            if c.decodeNil() { self = .nulla } else if let b = try? c.decode(Bool.self) { self = .siNo(b) } else if let n = try? c.decode(Double.self) { self = .numero(n) }
            else if let s = try? c.decode(String.self) { self = .testo(s) } else if let l = try? c.decode([J].self) { self = .lista(l) } else { self = .oggetto(try c.decode([String: J].self)) }
        }
        subscript(k: String) -> J? { if case .oggetto(let o) = self { return o[k] }; return nil }
        var num: Double? { if case .numero(let n) = self { return n }; return nil }
        var str: String? { if case .testo(let s) = self { return s }; return nil }
        var arr: [J]? { if case .lista(let l) = self { return l }; return nil }
        var obj: [String: J]? { if case .oggetto(let o) = self { return o }; return nil }
    }
    static func leggi(_ d: Data) throws -> J { try JSONDecoder().decode(J.self, from: d) }

    /// Percorso e motivo di ogni punto sbagliato; [] = forma giusta.
    static func errori(_ v: J, _ schema: J, _ dove: String = "") -> [(dove: String, che: String)] {
        guard let s = schema.obj else { return [] }
        var out: [(String, String)] = []
        func no(_ m: String) { out.append((dove, m)) }
        func sotto(_ k: String) -> String { dove.isEmpty ? k : dove + "/" + k }
        for (k, r) in s.sorted(by: { $0.key < $1.key }) {
            switch k {
            case "$schema", "title", "description": break
            case "type":
                let ok: Bool = switch (r.str ?? "", v) {
                case ("object", .oggetto), ("array", .lista), ("string", .testo), ("number", .numero), ("boolean", .siNo), ("null", .nulla): true
                case ("integer", .numero(let n)): n == n.rounded()
                default: false
                }
                if !ok { no("serve \(r.str ?? "?")") }
            case "const": if v != r { no("valore non ammesso") }
            case "enum": if r.arr?.contains(v) != true { no("valore non ammesso") }
            case "required": if let o = v.obj { for x in r.arr?.compactMap(\.str) ?? [] where o[x] == nil { no("manca \(x)") } }
            case "properties": if let o = v.obj { for (n, p) in r.obj ?? [:] { if let x = o[n] { out += errori(x, p, sotto(n)) } } }
            case "additionalProperties":
                guard let o = v.obj else { break }
                let noti = s["properties"]?.obj ?? [:]
                for (n, x) in o where noti[n] == nil { if r == .siNo(false) { out.append((dove, "campo sconosciuto: \(n)")) } else { out += errori(x, r, sotto(n)) } }
            case "propertyNames": if let o = v.obj { for n in o.keys { out += errori(.testo(n), r, sotto(n)) } }
            case "minProperties": if let o = v.obj, Double(o.count) < r.num ?? 0 { no("troppo pochi campi") }
            case "maxProperties": if let o = v.obj, Double(o.count) > r.num ?? 0 { no("troppi campi") }
            case "minLength": if let t = v.str, Double(t.unicodeScalars.count) < r.num ?? 0 { no("troppo corto") }
            case "maxLength": if let t = v.str, Double(t.unicodeScalars.count) > r.num ?? 0 { no("troppo lungo") }
            case "pattern": if let t = v.str, let p = r.str, t.range(of: p, options: .regularExpression) == nil { no("scrittura non ammessa: \(t.prefix(40))") }
            case "minimum": if let n = v.num, n < r.num ?? 0 { no("troppo piccolo") }
            case "maximum": if let n = v.num, n > r.num ?? 0 { no("troppo grande") }
            case "minItems": if let l = v.arr, Double(l.count) < r.num ?? 0 { no("troppo pochi") }
            case "maxItems": if let l = v.arr, Double(l.count) > r.num ?? 0 { no("troppi") }
            case "uniqueItems": if let l = v.arr, Set(l).count != l.count { no("doppioni") }
            case "prefixItems": if let l = v.arr { for (i, (x, p)) in zip(l, r.arr ?? []).enumerated() { out += errori(x, p, sotto("\(i)")) } }
            case "items":
                guard let l = v.arr else { break }
                let gia = s["prefixItems"]?.arr?.count ?? 0
                if r == .siNo(false) { if l.count > gia { no("troppi") } } else { for (i, x) in l.enumerated() where i >= gia { out += errori(x, r, sotto("\(i)")) } }
            case "oneOf": if (r.arr ?? []).filter({ errori(v, $0, dove).isEmpty }).count != 1 { no("forma non ammessa") }
            default: no("regola sconosciuta nello schema: \(k)")
            }
        }
        return out
    }
}
