import SwiftUI

struct PhoneEncyclopediaView: View {
    private let entries = MasterEncyclopediaDirectory.entries

    // 按容器宽度计算列数：compact=3、medium/large=4、extraLarge=5（不做设备型号/方向特判）
    private func gridColumns(for width: CGFloat) -> [GridItem] {
        let count: Int
        switch ContentDensity(containerWidth: width) {
        case .compact: count = 3
        case .medium, .large: count = 4
        case .extraLarge: count = 5
        }
        return Array(repeating: GridItem(.flexible(), spacing: 16), count: count)
    }

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(NSLocalizedString("Jazz Masters", comment: ""))
                        .font(.system(size: 22, weight: .bold))
                    Text(NSLocalizedString("Tap a master to explore their life, music and place in jazz history.", comment: ""))
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)

                    LazyVGrid(columns: gridColumns(for: proxy.size.width),
                              alignment: .leading, spacing: 20) {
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
        }
        .background(Color(.systemGroupedBackground))
    }
}

// MARK: - 徽章单元（圆形头像 + 名字 + 乐器，纯展示）

