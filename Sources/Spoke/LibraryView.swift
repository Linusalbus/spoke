import SwiftUI

enum LibraryTarget: Identifiable {
    case replace(Int), add
    var id: String { switch self { case .replace(let i): return "r\(i)"; case .add: return "add" } }
}

/// All the ready-made buttons, by category. Click one to put it on the wheel.
struct LibraryView: View {
    @ObservedObject var model: EditorModel
    let target: LibraryTarget
    var onClose: () -> Void

    @State private var query = ""
    @State private var groups: [Catalog.Group] = Catalog.builtIn
    @State private var category: String? = nil

    private var title: String {
        switch target {
        case .replace(let i): return "Choose a button for slot \(i + 1)"
        case .add: return "Add a button"
        }
    }

    private var yours: Catalog.Group {
        var seen = Set<String>(); var items: [Item] = []
        for p in model.packs { for w in p.pack.wheels { for it in w.items where it.items == nil && seen.insert(it.name + (it.app?.first ?? it.open ?? it.keys ?? "")).inserted { items.append(it) } } }
        return Catalog.Group(name: "From your wheels", symbol: "circle.hexagongrid.fill", items: items)
    }

    private var all: [Catalog.Group] { [yours] + groups }

    private var shown: [Catalog.Group] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return all.compactMap { g in
            if let c = category, c != g.name { return nil }
            let items = q.isEmpty ? g.items : g.items.filter { $0.name.lowercased().contains(q) }
            return items.isEmpty ? nil : Catalog.Group(name: g.name, symbol: g.symbol, items: items)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading) { Text(title).font(.title3.bold()); Text("Click one to use it. You can change everything afterwards.").font(.caption).foregroundColor(.secondary) }
                Spacer()
                Button("Close", action: onClose).keyboardShortcut(.cancelAction)
            }.padding(16)
            HStack {
                Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                TextField("Search", text: $query).textFieldStyle(.plain)
            }.padding(8).background(Color.primary.opacity(0.07)).cornerRadius(8).padding(.horizontal, 16).padding(.bottom, 10)
            Divider()
            HStack(spacing: 0) {
                List(selection: $category) {
                    Label("All", systemImage: "square.grid.2x2").tag(String?.none)
                    ForEach(all) { g in Label(g.name.replacingOccurrences(of: "Apps · ", with: ""), systemImage: g.symbol).tag(Optional(g.name)) }
                }
                .listStyle(.sidebar).frame(width: 190)
                Divider()
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 18, pinnedViews: []) {
                        blank
                        ForEach(shown) { g in
                            VStack(alignment: .leading, spacing: 8) {
                                Label(g.name, systemImage: g.symbol).font(.headline)
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 10)], spacing: 10) {
                                    ForEach(Array(g.items.enumerated()), id: \.offset) { _, it in tile(it) }
                                }
                            }
                        }
                    }.padding(16)
                }
            }
        }
        .frame(width: 800, height: 560)
        .onAppear { DispatchQueue.global().async { let apps = Catalog.installedApps(); DispatchQueue.main.async { groups = Catalog.builtIn + apps } } }
    }

    private var blank: some View {
        Button { apply(Item.starter("New button")) } label: {
            Label("Blank button, set it up yourself", systemImage: "plus.square.dashed").frame(maxWidth: .infinity)
        }.controlSize(.large)
    }

    private func tile(_ it: Item) -> some View {
        let r = resolve(it, index: 0, pack: EditablePack(dir: URL(fileURLWithPath: "/"), pack: Pack(id: "x", name: "x", author: nil, version: nil, description: nil, homepage: nil, wheels: []), bundled: false).loaded)
        return Button { apply(it) } label: {
            VStack(spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14).fill(r.tile == "full" ? Color.clear : Color(nsColor: r.color))
                    Image(nsImage: r.image).resizable().scaledToFit().padding(r.tile == "full" ? 0 : 11)
                }.frame(width: 52, height: 52).clipShape(RoundedRectangle(cornerRadius: 14))
                Text(it.name).font(.caption).lineLimit(2).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 8)
            .background(Color.primary.opacity(0.05)).cornerRadius(10)
        }.buttonStyle(.plain)
    }

    private func apply(_ it: Item) {
        switch target {
        case .replace(let i): model.replaceItem(i, with: it)
        case .add: model.addItem(it)
        }
        onClose()
    }
}
