import SwiftUI

/// Trợ giúp tiếng Việt của bản di động. Cùng nguồn `platform/mobile/mobile-help.json` với tab Trợ giúp trong tài liệu.
struct HelpEntry: Decodable, Identifiable {
    let id: String
    let title: String
    let summary: String
    let steps: [String]

    static func loadBundled() -> [HelpEntry] {
        guard let url = Bundle.main.webAppFile("platform/mobile/mobile-help.json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([HelpEntry].self, from: data)) ?? []
    }
}

struct HelpView: View {
    @Environment(\.dismiss) private var dismiss
    private let entries = HelpEntry.loadBundled()

    var body: some View {
        NavigationStack {
            List {
                if entries.isEmpty {
                    Text("Không đọc được nội dung Trợ giúp trong gói ứng dụng.")
                }
                ForEach(entries) { entry in
                    Section {
                        Text(entry.summary).font(.callout)
                        ForEach(Array(entry.steps.enumerated()), id: \.offset) { index, step in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text("\(index + 1).").font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                                Text(step).font(.callout)
                            }
                        }
                    } header: {
                        Text(entry.title).font(.headline).textCase(nil)
                    }
                }
            }
            .navigationTitle("Trợ giúp")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Xong") { dismiss() } }
            }
        }
    }
}
