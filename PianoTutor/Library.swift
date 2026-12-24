import SwiftUI
import UniformTypeIdentifiers

/// Brani inclusi nell'app, raggruppati dal prefisso del nome file ("Bambini - 1 Titolo.mid").
struct LibraryItem: Identifiable {
    let url: URL
    var id: URL { url }
    var section: String { Self.parts(url).section }
    var title: String { Self.parts(url).title }

    static func parts(_ url: URL) -> (section: String, title: String) {
        let name = url.deletingPathExtension().lastPathComponent
        let comps = name.components(separatedBy: " - ")
        guard comps.count >= 2 else { return ("Altri", name) }
        var title = comps.dropFirst().joined(separator: " - ")
        if let first = title.split(separator: " ").first, Int(first) != nil {
            title = String(title.dropFirst(first.count + 1))     // toglie "1 " usato per l'ordine
        }
        return (comps[0], title)
    }

    static var all: [LibraryItem] {
        (Bundle.main.urls(forResourcesWithExtension: "mid", subdirectory: nil) ?? [])
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .map(LibraryItem.init)
    }
}

struct LibraryView: View {
    let current: String
    let done: [String: Int]              // lezioni completate: nome file → minimo di errori
    let titleText: (String) -> String    // nomi delle note nella notazione scelta
    let onPick: (URL) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var importing = false

    var body: some View {
        let items = LibraryItem.all
        let sections = items.map(\.section).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        let lessons = items.filter { $0.section.first?.isNumber == true }
        let isDone = { (i: LibraryItem) in done[i.url.lastPathComponent] != nil }
        // dove sei: la prima non fatta dopo la più avanzata completata
        let furthest = lessons.lastIndex(where: isDone) ?? -1
        let resume = lessons.dropFirst(furthest + 1).first ?? lessons.first { !isDone($0) }
        NavigationStack {
            List {
                Section("Lezioni completate: \(lessons.filter(isDone).count) di \(lessons.count)") {
                    if let resume {
                        Button { onPick(resume.url); dismiss() } label: {
                            Label((furthest < 0 ? "Inizia: " : "Continua: ") + titleText(resume.title), systemImage: "play.fill")
                        }
                    }
                }
                ForEach(sections, id: \.self) { sec in
                    Section(sec.first?.isNumber == true ? "Lezione " + sec : sec) {
                        ForEach(items.filter { $0.section == sec }) { item in
                            Button {
                                onPick(item.url); dismiss()
                            } label: {
                                HStack {
                                    let lesson = sec.first?.isNumber == true
                                    Image(systemName: lesson ? "graduationcap.fill" : sec == "Bambini" ? "star.fill" : "music.note")
                                        .foregroundStyle(lesson ? .orange : sec == "Bambini" ? .yellow : .blue)
                                    Text(sec.first?.isNumber == true ? titleText(item.title) : item.title).foregroundStyle(.primary)
                                    Spacer()
                                    if let errors = done[item.url.lastPathComponent] {
                                        Text(errors == 0 ? "senza errori" : "✗ \(errors)").font(.caption).foregroundStyle(.secondary)
                                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                                    }
                                    if item.title == current { Image(systemName: "speaker.wave.2.fill").foregroundStyle(.blue) }
                                }
                            }
                        }
                    }
                }
                Section {
                    Button { importing = true } label: { Label("Importa un file MIDI da File…", systemImage: "folder") }
                }
            }
            .navigationTitle("Brani")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Chiudi") { dismiss() } } }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.midi]) { result in
                if case .success(let url) = result { onPick(url); dismiss() }
            }
        }
    }
}
