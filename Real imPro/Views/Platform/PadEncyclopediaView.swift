import SwiftUI

struct PadEncyclopediaView: View {
    private let entries = MasterEncyclopediaDirectory.entries
    // 固定 5 列，保证对称、等大；不按乐器分组。
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 16), count: 5)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(NSLocalizedString("Jazz Masters", comment: ""))
                    .font(.system(size: 22, weight: .bold))
                Text(NSLocalizedString("Tap a master to explore their life, music and place in jazz history.", comment: ""))
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)

                LazyVGrid(columns: columns, alignment: .leading, spacing: 20) {
                    ForEach(entries) { entry in
                        NavigationLink {
                            MasterEncyclopediaDetailView(entry: entry)
                        } label: {
                            EncyclopediaBadgeCell(entry: entry)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 6)
            }
            .padding(24)
        }
        .background(Color(.systemGroupedBackground))
    }
}

// MARK: - 徽章单元（圆形头像 + 名字 + 乐器，纯展示）

