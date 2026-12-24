import MusicCore
import SwiftUI

/// Settings → Home & Library: which sections or rows show (all by default).
struct ShownSectionsSection<Item: HideableSection>: View {
    let header: String
    let footer: String
    /// Where the chosen order is kept, for sections that can be reordered.
    let orderKey: String?
    @AppStorage private var hidden: String

    init(key: String, orderKey: String? = nil, header: String, footer: String) {
        _hidden = AppStorage(wrappedValue: "", key)
        self.orderKey = orderKey
        self.header = header
        self.footer = footer
    }

    var body: some View {
        Section {
            ForEach(Array(Item.allCases)) { item in
                Toggle(item.title, isOn: Binding(
                    get: { !Item.hidden(in: hidden).contains(item) },
                    set: { hidden = Item.storing(item, shown: $0, in: hidden) }))
            }
            if !Item.hidden(in: hidden).isEmpty {
                Button("Show all") { hidden = "" }
            }
            if let orderKey {
                NavigationLink("Order of sections") { SectionOrderView<Item>(key: orderKey, title: header).appPage().aboveDock() }
            }
        } header: {
            Text(header)
        } footer: {
            Text(footer)
        }
    }
}

/// Drag sections into the order they show in (hidden ones keep their place for when shown).
private struct SectionOrderView<Item: HideableSection>: View {
    let title: String
    @AppStorage private var order: String

    init(key: String, title: String) {
        _order = AppStorage(wrappedValue: "", key)
        self.title = title
    }

    var body: some View {
        List {
            Section {
                ForEach(Item.ordered(in: order)) { Text($0.title) }
                    .onMove { from, to in
                        var items = Item.ordered(in: order)
                        items.move(fromOffsets: from, toOffset: to)
                        order = Item.storing(order: items)
                    }
            } footer: {
                Text("Drag a section to move it.")
            }
        }
        .environment(\.editMode, .constant(.active))
        .navigationTitle("\(title) order")
        .toolbar {
            if !order.isEmpty { Button("Reset") { order = "" } }
        }
    }
}
