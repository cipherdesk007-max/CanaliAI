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
