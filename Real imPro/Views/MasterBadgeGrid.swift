//
//  MasterBadgeGrid.swift
//  Real imPro · 大师徽章网格选择器（纯 UI 交互，不含任何生成逻辑）
//
//  本文件分两部分：
//  1) MasterSelection：把现有下拉菜单里的两条选择判据逐字提取为共享方法，下拉与网格同源调用。
//  2) MasterBadgeGrid / 徽章单元：点击底部大师徽章后弹出的"全员花名册"网格。
//
//  红线：不改变 solo 生成链路与付费墙逻辑；本文件只做选择接线与展示，判据与原下拉完全一致。
//

import SwiftUI

// MARK: - 共享选择判据（提取自原下拉，判断条件一字不改）

enum MasterSelection {

    /// Grammar 选择（源自 GrammarAlgorithmMenu.grammarButton）：
    /// 付费大师且未购 → 记录 pending + 弹付费墙（选中不变）；否则直接切换。
    static func chooseGrammar(_ algo: ImproAlgorithmType,
                              isPurchased: Bool,
                              selectedAlgorithm: Binding<ImproAlgorithmType>,
                              pendingMasterAlgorithm: Binding<ImproAlgorithmType?>,
                              showPaywall: Binding<Bool>) {
        if algo.isPaidGrammar && !isPurchased {
            pendingMasterAlgorithm.wrappedValue = algo
            showPaywall.wrappedValue = true
        } else {
            selectedAlgorithm.wrappedValue = algo
        }
    }

    /// Soloist 选择（源自 SoloistResourceMenu 按钮）：
    /// 付费资源且未购 → 只弹付费墙并 return（无 pending，选中与持久化都不变）；
    /// 否则持久化 + 更新当前绑定。
    static func chooseSoloist(_ descriptor: SoloistResourceDescriptor,
                              isPurchased: Bool,
                              showPaywall: Binding<Bool>,
                              selectedResource: Binding<String>) {
        let free = SoloistResourceDirectory.isFree(descriptor.resource)
        if !free && !isPurchased {
            showPaywall.wrappedValue = true
            return
        }
        SoloistResourceDirectory.setSelectedResource(descriptor.resource)
        selectedResource.wrappedValue = descriptor.resource
    }
}

// MARK: - Soloist 可用判定（对齐 FaithfulGate guard 序列，纯静态零 IO）

enum SoloistEligibility {
    /// 歌曲层面共同前置条件：无混合拍、4/4 且净长度>0、节拍守恒。
    static func songPasses(_ ctx: FaithfulContext?) -> Bool {
        guard let ctx = ctx else { return false }
        guard !ctx.hasMixedMeter else { return false }
        guard ctx.timeSignature == FaithfulGate.supportedTimeSignature,
              ctx.targetMeasures > 0 else { return false }
        let expectedBeats = Double(ctx.targetMeasures) * 4.0
        guard abs(ctx.roadmapBeats - expectedBeats) < 1e-6 else { return false }
        return true
    }

    /// 某资源是否可用：共同前置 + 该资源静态支持此净长度。
    static func isEligible(_ d: SoloistResourceDescriptor, context: FaithfulContext?) -> Bool {
        guard let ctx = context, songPasses(ctx) else { return false }
        return d.supports(measures: ctx.targetMeasures)
    }
}

// MARK: - 呼吸光配色（复古暖翡翠绿，带黄调，与 Free 系统冷绿拉开）

enum BadgeGlow {
    static let green = Color(red: 0.42, green: 0.60, blue: 0.27)
    static let greenBright = Color(red: 0.58, green: 0.76, blue: 0.42)
}

// MARK: - 视觉辅助（图标映射）

enum BadgeVisual {
    /// 乐器分组 → SF Symbol。管乐无专属符号，统一用 wind；Basic 用 music.note。
    static func iconName(for group: String?) -> String {
        switch group {
        case "Piano":  return "pianokeys"
        case "Guitar": return "guitars"
        case .some:    return "wind"
        case .none:    return "music.note"
        }
    }
}

// MARK: - 徽章网格弹出层

struct MasterBadgeGrid: View {
    let useSoloist: Bool
    let grammarGroups: [OptionGroup]
    let soloistOrdered: [SoloistResourceDescriptor]
    // 当前歌曲上下文（含扣弱起净长度）；无歌曲时为 nil，所有徽章不发光
    let faithfulContext: FaithfulContext?

    @Binding var selectedAlgorithm: ImproAlgorithmType
    @Binding var selectedResource: String
    @Binding var pendingMasterAlgorithm: ImproAlgorithmType?
    @Binding var showPaywall: Bool
    @ObservedObject var iapManager: IAPManager
    let onClose: () -> Void

    // 共享单一呼吸相位：所有徽章读同一状态、同一动画，相位不漂移（外审 R2）
    @State private var breathe = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // 固定 4 列，保证对称、等大
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 4)

    private var gridTitle: String {
        useSoloist
            ? NSLocalizedString("Choose a Soloist", comment: "")
            : NSLocalizedString("Choose a Grammar", comment: "")
    }

    var body: some View {
        ZStack {
            // 半透明遮罩（点击关闭）
            Color.black.opacity(0.4)
                .ignoresSafeArea()
                .onTapGesture { onClose() }

            // 居中卡片，宽度自适应、上限 600
            VStack(spacing: 0) {
                header
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if useSoloist {
                            soloistSection
                        } else {
                            grammarSection
                        }
                    }
                    .padding(16)
                }
            }
            .frame(maxWidth: 600, maxHeight: 620)
            .background(Color(.systemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: .black.opacity(0.25), radius: 20, x: 0, y: 8)
            .padding(24)
            .onAppear { startSharedBreathing() }
        }
    }

    /// 启动单一共享呼吸动画：0.9s 往复 → 完整周期 1.8s；Reduce Motion 下保持常亮。
    private func startSharedBreathing() {
        guard !reduceMotion else { breathe = false; return }
        withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
            breathe = true
        }
    }

    private var header: some View {
        HStack {
            Text(gridTitle)
                .font(.system(size: 16, weight: .bold))
            Spacer()
            Button {
                onClose()
            } label: {
                Text(NSLocalizedString("Done", comment: ""))
                    .font(.system(size: 14, weight: .semibold))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    // MARK: Grammar（分组 + 对称网格）
    private var grammarSection: some View {
        ForEach(grammarGroups) { group in
            VStack(alignment: .leading, spacing: 8) {
                if let name = group.displayName {
                    Text(name)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.secondary)
                }
                LazyVGrid(columns: columns, alignment: .leading, spacing: 14) {
                    ForEach(group.items, id: \.self) { algo in
                        grammarCell(algo)
                    }
                }
            }
        }
    }

    private func grammarCell(_ algo: ImproAlgorithmType) -> some View {
        let profile = MasterProfileDirectory.profile(for: algo)
        let locked = algo.isPaidGrammar && !iapManager.isPurchased
        let selected = algo == selectedAlgorithm
        return Button {
            MasterSelection.chooseGrammar(algo,
                                          isPurchased: iapManager.isPurchased,
                                          selectedAlgorithm: $selectedAlgorithm,
                                          pendingMasterAlgorithm: $pendingMasterAlgorithm,
                                          showPaywall: $showPaywall)
        } label: {
            BadgeVStack(imageName: profile.avatarImageName,
                        name: algo.rawValue,
                        group: algo.instrumentGroup,
                        locked: locked,
                        selected: selected,
                        eligible: false,
                        breathe: false,
                        reduceMotion: true,
                        freeText: nil)
        }
        .buttonStyle(.plain)
    }

    // MARK: Soloist（单组，免费置顶）
    private var soloistSection: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 14) {
            ForEach(soloistOrdered) { d in
                soloistCell(d)
            }
        }
    }

    private func soloistCell(_ d: SoloistResourceDescriptor) -> some View {
        let profile = MasterProfileDirectory.profile(for: d.fallbackAlgorithm)
        let free = SoloistResourceDirectory.isFree(d.resource)
        let locked = !free && !iapManager.isPurchased
        let selected = d.resource == selectedResource
        let eligible = SoloistEligibility.isEligible(d, context: faithfulContext)
        return Button {
            MasterSelection.chooseSoloist(d,
                                          isPurchased: iapManager.isPurchased,
                                          showPaywall: $showPaywall,
                                          selectedResource: $selectedResource)
        } label: {
            BadgeVStack(imageName: profile.avatarImageName,
                        name: d.displayName,
                        group: d.fallbackAlgorithm.instrumentGroup,
                        locked: locked,
                        selected: selected,
                        eligible: eligible,
                        breathe: breathe,
                        reduceMotion: reduceMotion,
                        freeText: free ? NSLocalizedString("Free", comment: "") : nil)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 徽章单元（头像 + 名字 + 乐器，Grammar/Soloist 共用）

private struct BadgeVStack: View {
    let imageName: String
    let name: String
    let group: String?
    let locked: Bool
    let selected: Bool
    let eligible: Bool
    let breathe: Bool
    let reduceMotion: Bool
    let freeText: String?

    private let avatarSize: CGFloat = 64

    // 呼吸强度：Reduce Motion 取固定常亮值；否则在 0.65→1.0 间往复
    private var pulse: CGFloat {
        reduceMotion ? 0.85 : (breathe ? 1.0 : 0.65)
    }

    private var lineWidth: CGFloat { selected ? 3 : 2 }

    private var strokeColor: Color {
        if eligible { return BadgeGlow.greenBright }
        return selected ? Color.accentColor : Color.black
    }

    var body: some View {
        VStack(spacing: 5) {
            ZStack {
                // 底色绿光（独立层，带锁也不被削弱）
                if eligible {
                    Circle()
                        .fill(BadgeGlow.green)
                        .frame(width: avatarSize, height: avatarSize)
                        .opacity(0.28 * pulse)
                }

                // 头像（仅头像本身在带锁时半透明）
                Image(imageName)
                    .resizable()
                    .scaledToFill()
                    .frame(width: avatarSize, height: avatarSize)
                    .clipShape(Circle())
                    .opacity(locked ? 0.55 : 1.0)

                // 圆形描边 + 外发光（eligible 时暖绿呼吸，不加宽、不加元素）
                Circle()
                    .stroke(strokeColor, lineWidth: lineWidth)
                    .frame(width: avatarSize, height: avatarSize)
                    .shadow(color: eligible
                            ? BadgeGlow.greenBright.opacity(0.55 + 0.35 * pulse)
                            : Color.clear,
                            radius: eligible ? 6 + 6 * pulse : 0)

                // 未解锁小锁（右下角）
                if locked {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(Color.black.opacity(0.75)))
                        .offset(x: avatarSize / 2 - 6, y: avatarSize / 2 - 6)
                }

                // 选中对勾（左上角）
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundColor(.accentColor)
                        .background(Circle().fill(Color.white))
                        .offset(x: -(avatarSize / 2 - 8), y: -(avatarSize / 2 - 8))
                }
            }
            .frame(width: avatarSize, height: avatarSize)

            Text(name)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            // 乐器图标 + 乐器名（Basic 组显示 Basic）
            HStack(spacing: 2) {
                Image(systemName: BadgeVisual.iconName(for: group))
                    .font(.system(size: 8))
                Text(group ?? NSLocalizedString("Basic", comment: ""))
                    .font(.system(size: 8))
            }
            .foregroundColor(.secondary)
            .lineLimit(1)

            // 免费标识
            if let freeText {
                Text(freeText)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.green)
            }
        }
        .frame(maxWidth: .infinity)
    }
}
