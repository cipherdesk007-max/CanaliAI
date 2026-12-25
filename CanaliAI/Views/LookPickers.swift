import SwiftUI

/// Aspetto dei video di un canale: automatico (cambia a ogni video) oppure scelto da te.
struct ChannelLookRows: View {
    @Binding var c: Channel

    private var locked: Binding<Bool> { Binding(get: { c.lookLocked ?? true }, set: { c.lookLocked = $0 }) }
    private var brand: Binding<Bool> { Binding(get: { c.brandPalette ?? false }, set: { c.brandPalette = $0 ? true : nil }) }

    var body: some View {
        Picker("Aspetto", selection: $c.look) {
            Text("Automatico (cambia a ogni video)").tag(VideoLook?.none)
            ForEach(VideoLook.allCases) { look in Text(look.label).tag(VideoLook?.some(look)) }
        }
        if c.look != nil { Toggle("Usa sempre questo aspetto", isOn: locked) }
        Toggle("Colori del canale su tutti i video", isOn: brand)
        if c.brandPalette == true {
            Picker("Colori", selection: $c.palette) {
                ForEach(Palette.all, id: \.0) { item in Text(item.0).tag(item.1) }
            }
        }
    }
}

/// Aspetto di un singolo video: vince sempre su quello scelto da solo.
struct ProjectLookRows: View {
    @Binding var p: VideoProject

    private var current: VideoLook { p.look ?? .documentary }
    private var brand: Palette? { p.brandPalette == true ? p.palette : nil }
    private var look: Binding<VideoLook> { Binding(get: { current }, set: { p.setLook($0, variant: 0, brand: brand) }) }
    private var variant: Binding<Int> { Binding(get: { p.lookVariant ?? 0 }, set: { p.setLook(current, variant: $0) }) }
    private var mood: Binding<VideoMood> { Binding(get: { p.mood ?? .calm }, set: { p.mood = $0 }) }

    var body: some View {
        Picker("Aspetto", selection: look) {
            ForEach(VideoLook.allCases) { l in Text(l.label).tag(l) }
        }
        if brand == nil {
            Picker("Colori", selection: variant) {
                ForEach(0..<current.variants, id: \.self) { n in Text("Combinazione \(n + 1)").tag(n) }
            }
        }
        Picker("Atmosfera (musica e voce)", selection: mood) {
            ForEach(VideoMood.allCases) { m in Text(m.label).tag(m) }
        }
        if let why = p.lookReasons, !why.isEmpty {
            Text("Scelto da solo: \(why.joined(separator: "; "))").font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// Oggetti 3D che la scena sa disegnare: stesse chiavi di OBJECTS in Resources/Scene/lib/objects.js.
struct SceneObject: Identifiable, Hashable {
    let id: String
    let label: String
    static let all: [SceneObject] = [
        SceneObject(id: "drop", label: "Acqua"),
        SceneObject(id: "plane", label: "Aereo"),
        SceneObject(id: "tree", label: "Albero"),
        SceneObject(id: "bee", label: "Ape"),
        SceneObject(id: "asteroid", label: "Asteroide"),
        SceneObject(id: "atom", label: "Atomo"),
        SceneObject(id: "car", label: "Auto"),
        SceneObject(id: "battery", label: "Batteria"),
        SceneObject(id: "cup", label: "Caffe'"),
        SceneObject(id: "pill", label: "Capsula"),
        SceneObject(id: "house", label: "Casa"),
        SceneObject(id: "brain", label: "Cervello"),
        SceneObject(id: "key", label: "Chiave"),
        SceneObject(id: "hourglass", label: "Clessidra"),
        SceneObject(id: "laptop", label: "Computer"),
        SceneObject(id: "crown", label: "Corona"),
        SceneObject(id: "chartup", label: "Crescita"),
        SceneObject(id: "heart", label: "Cuore"),
        SceneObject(id: "dna", label: "DNA"),
        SceneObject(id: "gem", label: "Diamante"),
        SceneObject(id: "shield", label: "Difesa"),
        SceneObject(id: "question", label: "Domanda"),
        SceneObject(id: "flower", label: "Fiore"),
        SceneObject(id: "flame", label: "Fuoco"),
        SceneObject(id: "cat", label: "Gatto"),
        SceneObject(id: "snowflake", label: "Ghiaccio"),
        SceneObject(id: "gamepad", label: "Gioco"),
        SceneObject(id: "bulb", label: "Idea"),
        SceneObject(id: "flask", label: "Laboratorio"),
        SceneObject(id: "magnifier", label: "Lente"),
        SceneObject(id: "book", label: "Libro"),
        SceneObject(id: "dumbbell", label: "Manubrio"),
        SceneObject(id: "gear", label: "Meccanismo"),
        SceneObject(id: "apple", label: "Mela"),
        SceneObject(id: "mail", label: "Messaggio"),
        SceneObject(id: "coins", label: "Monete"),
        SceneObject(id: "mountain", label: "Montagna"),
        SceneObject(id: "note", label: "Musica"),
        SceneObject(id: "ship", label: "Nave"),
        SceneObject(id: "target", label: "Obiettivo"),
        SceneObject(id: "clock", label: "Orologio"),
        SceneObject(id: "person", label: "Persona"),
        SceneObject(id: "fish", label: "Pesce"),
        SceneObject(id: "pyramid", label: "Piramide"),
        SceneObject(id: "pizza", label: "Pizza"),
        SceneObject(id: "chip", label: "Processore"),
        SceneObject(id: "rocket", label: "Razzo"),
        SceneObject(id: "robot", label: "Robot"),
        SceneObject(id: "server", label: "Server"),
        SceneObject(id: "lock", label: "Sicurezza"),
        SceneObject(id: "sun", label: "Sole"),
        SceneObject(id: "phone", label: "Telefono"),
        SceneObject(id: "thermometer", label: "Temperatura"),
        SceneObject(id: "temple", label: "Tempio"),
        SceneObject(id: "planet", label: "Terra"),
        SceneObject(id: "skull", label: "Teschio"),
        SceneObject(id: "trophy", label: "Trofeo"),
        SceneObject(id: "camera", label: "Video"),
        SceneObject(id: "mic", label: "Voce"),
        SceneObject(id: "volcano", label: "Vulcano"),
    ]
}
