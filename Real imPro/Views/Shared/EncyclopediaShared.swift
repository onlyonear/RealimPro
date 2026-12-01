import SwiftUI

struct EncyclopediaBadgeCell: View {
    let entry: MasterEncyclopediaEntry
    private let avatarSize: CGFloat = 72

    var body: some View {
        VStack(spacing: 6) {
            Image(entry.avatarImageName)
                .resizable()
                .scaledToFill()
                .frame(width: avatarSize, height: avatarSize)
                .clipShape(Circle())
                .overlay(Circle().stroke(Color.primary, lineWidth: 2))

            Text(entry.displayName)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            HStack(spacing: 2) {
                Image(systemName: BadgeVisual.iconName(for: entry.instrumentGroup))
                    .font(.system(size: 8))
                Text(entry.instrumentGroup ?? "")
                    .font(.system(size: 8))
            }
            .foregroundColor(.secondary)
            .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - 大师详细生平页

struct MasterEncyclopediaDetailView: View {
    let entry: MasterEncyclopediaEntry

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                section(title: "Overview", bodyText: entry.summary)
                timelineSection
                section(title: "Style & Approach", bodyText: entry.styleText)
                worksSection
                section(title: "Place in Jazz History", bodyText: entry.historyText)
            }
            .padding(24)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(entry.displayName)
        .navigationBarTitleDisplayMode(.inline)
    }

    // 顶部：真人照片（无合规照片时回退圆形头像）+ 署名 + 基本信息
    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let photoName = entry.photoImageName {
                Image(photoName)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            } else {
                HStack {
                    Spacer()
                    Image(entry.avatarImageName)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 200, height: 200)
                        .clipShape(Circle())
                    Spacer()
                }
                .padding(.vertical, 8)
            }

            Text(entry.photoCredit)
                .font(.system(size: 9))
                .foregroundColor(.secondary)

            VStack(alignment: .leading, spacing: 6) {
                Text(entry.displayName)
                    .font(.system(size: 24, weight: .bold))
                infoRow(icon: "calendar", text: entry.lifespan)
                infoRow(icon: "mappin.and.ellipse", text: entry.birthPlace)
                if let inst = entry.instrumentGroup {
                    infoRow(icon: BadgeVisual.iconName(for: inst), text: inst)
                }
            }
        }
    }

    private func infoRow(icon: String, text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 13))
                .foregroundColor(.accentColor)
                .frame(width: 18)
            Text(text)
                .font(.system(size: 14))
                .foregroundColor(.secondary)
        }
    }

    // 普通文字段落
    private func section(title: String, bodyText: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(NSLocalizedString(title, comment: ""))
                .font(.system(size: 17, weight: .bold))
            Text(NSLocalizedString(bodyText, comment: ""))
                .font(.system(size: 14))
                .lineSpacing(3)
        }
    }

    // 生平年表
    private var timelineSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(NSLocalizedString("Biography", comment: ""))
                .font(.system(size: 17, weight: .bold))
            ForEach(entry.timeline) { event in
                HStack(alignment: .top, spacing: 12) {
                    Text(event.year)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.accentColor)
                        .frame(width: 52, alignment: .leading)
                    Text(NSLocalizedString(event.text, comment: ""))
                        .font(.system(size: 13))
                        .lineSpacing(2)
                }
            }
        }
    }

    // 代表作品
    private var worksSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(NSLocalizedString("Key Recordings & Works", comment: ""))
                .font(.system(size: 17, weight: .bold))
            VStack(alignment: .leading, spacing: 6) {
                ForEach(entry.works, id: \.self) { work in
                    HStack(spacing: 8) {
                        Image(systemName: "music.note")
                            .font(.system(size: 11))
                            .foregroundColor(.accentColor)
                        Text(work)
                            .font(.system(size: 13))
                    }
                }
            }
        }
    }
}
