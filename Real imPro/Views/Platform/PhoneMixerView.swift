import SwiftUI

struct PhoneMixerView: View {
    @Binding var saxVolume: Float
    @Binding var pianoVolume: Float
    @Binding var bassVolume: Float
    @Binding var drumVolume: Float
    @Binding var saxMuted: Bool
    @Binding var pianoMuted: Bool
    @Binding var bassMuted: Bool
    @Binding var drumMuted: Bool
    @Binding var selectedStyle: MixerDisplayMode
    @Binding var isExpanded: Bool
    // [Hunk10] Transform 加花总开关 + 所选乐手（由 PhoneRootView @AppStorage 绑定，guide/grammar 两链共用）
    @Binding var enableTransform: Bool
    @Binding var selectedTransformMusician: String
    // [Guide Color 圆点 20260914] Guide 整流色彩档开关；
    // [方案21 20260915]（旧，已封存）isColorDotEligible=当前组是否允许 Color 圆点；该布尔在 P2 被下方 group 取代。
    //   COLOR 下拉本身始终可点、作用不变。原 melody 用的 embellishLocked 已随 Melody 组下线删除。
    @Binding var guideColorEnabled: Bool
    // [Guide 双色彩 20261002] Guide 骨架（线条本身）色彩：独立于加花，默认关（对齐 Java Guide 面板 Allow Color Tones 出厂关）
    @Binding var guideLineColorEnabled: Bool
    // [Grammar Color 圆点 20260925] Basic/Master 整流色彩开关（默认 true，保持 grammar 默认听感）。
    @Binding var grammarColorEnabled: Bool
    // [LSTM P2] Learning 整流色彩开关（独立键，默认 false=spell-only）
    @Binding var lstmColorEnabled: Bool
    // [Repeat] 重复遍数（1–5）
    @Binding var repeatCount: Int
    // [WP5] 调号 / 速度绑定（顶部三卡回写同一状态，与顶栏 Key/BPM 共用）
    @Binding var selectedKey: String
    @Binding var tempo: Int
    // [Repeat] 重复卡片显隐
    @State private var showRepeatCard = false
    // [调音台帮助] 问号帮助页显隐（纯展示，不回写任何状态）
    @State private var showMixerHelp = false
    // [LSTM P2] 当前算法组（嵌套于 PhoneRootView；取代旧布尔 isColorDotEligible）：右栏据此分流色彩键、Learning 置灰 TRANSFORM
    let group: ImproAlgorithmGroup
    let isPlaying: Bool
    // [专题13] Solo 主音色 binding（第一轨下拉）+ 会话进行中标志（会话中禁用下拉，避免 load 干扰实时回听）
    @Binding var soloInstrument: SoloInstrument
    let isSessionRunning: Bool

    // [Guide 双色彩 20261002] Guide 拆两道独立色彩：骨架(线条) / 加花(✧)；grammar/learning 维持单色彩。
    private var isGuideGroup: Bool { group == .guide }   // true=Guide
    private var isLearning: Bool { group == .learning }  // [LSTM P2] Learning=LSTM
    private var isTrading: Bool { group == .trading }    // [M2-10] Trading=实时轮流
    /// Transform 引擎对 Learning（LSTM）与 Trading（实时轮流）均不作用
    private var transformBlocked: Bool { isLearning || isTrading }

    /* [旧码封存 P1 20261009] 主 COLOR 圆点与宽度下拉的色彩绑定辅助；
       色彩开关已迁入各模式设置卡片，宽度全绑全局 colorModeRaw：
    // ① 主 COLOR 圆点＝线条/骨架色彩：Guide→guideLineColorEnabled；Learning→lstmColorEnabled；Basic/Master→grammarColorEnabled。
    private var lineColorBinding: Binding<Bool> {
        if isGuideGroup { return $guideLineColorEnabled }
        if isLearning { return $lstmColorEnabled }
        return $grammarColorEnabled
    }
    // 主 COLOR 圆点恒可点（Guide 不再依赖 TRANSFORM；grammar/learning 本就恒可点）。
    private var lineColorIsOn: Bool { lineColorBinding.wrappedValue }

    // ② Conserv/Ext 宽度下拉服务的色彩：Guide→加花✧(guideColorEnabled)；Learning→lstmColorEnabled；Basic/Master→grammarColorEnabled。
    private var widthColorBinding: Binding<Bool> {
        if isGuideGroup { return $guideColorEnabled }
        if isLearning { return $lstmColorEnabled }
        return $grammarColorEnabled
    }
    private var widthColorIsOn: Bool { widthColorBinding.wrappedValue }
    */

    // ③ [P1.5] 加花色彩 ✝：Guide 与 Grammar(Basic/Master) 均可用（Learning 除外）；TRANSFORM 点亮才可点；绑 guideColorEnabled。
    // [旧码封存 P1.5] // ③ 加花色彩 ✧（仅 Guide）：TRANSFORM 点亮才可点；绑 guideColorEnabled。
    // [旧码封存 P1.5] private var embellishInteractive: Bool { isGuideGroup && enableTransform }
    private var embellishInteractive: Bool { !transformBlocked && enableTransform }
    private var embellishIsOn: Bool { guideColorEnabled }

    // [旧码封存 P1 20261009] 宽度下拉可点条件（宽度 Menu 已迁入设置卡片）：
    // private var widthMenuInteractive: Bool {
    //     isGuideGroup ? (embellishInteractive && embellishIsOn) : widthColorIsOn
    // }
    // [P1] Guide 卡宽度可点 = guideLineColorEnabled || (TRANSFORM && ✝)，其余=各自色彩键（见 ModeSettingsCard）
    /// [LSTM P2] TRANSFORM（加花）对 Learning 不作用：LSTM 独立于 Transform 引擎。
    private var transformInteractive: Bool { !transformBlocked }
    // [旧码封存 P1 20261009] 调音台不再持有宽度键（宽度 Menu 迁入设置卡片）：
    // @AppStorage("colorModeRaw") private var colorModeRaw: String = ColorPaletteMode.conservative.rawValue
    // [P1.5] Transform 最终整流色彩宽度（调音台胶囊；仅 TRANSFORM+✝ 生效）
    @AppStorage("transformWidthRaw") private var transformWidthRaw: String = ColorPaletteMode.conservative.rawValue
    // Q4 八度放置盲听档【2026-09-06 定稿封存】：曾提供 Smooth(就近上一音) / Leaps(锚定根音=对齐原版) 两档 A/B，
    // 真机盲听后 Smooth 听感更佳、放弃 Leaps；生成链已在 PhoneRootView 固定 .smooth。下方状态与 OCTAVE Menu 一并注释保留，
    // 日后想再对比：取消本处与 Menu 的注释，并恢复 PhoneRootView 的 octaveModeRaw/@AppStorage、octaveRaw 传参与注入即可。
    // @AppStorage("octaveModeRaw") private var octaveModeRaw: String = OctavePlacementMode.smooth.rawValue
    // 整曲化已定稿：原临时盲听档 @AppStorage("grammarSegmentModeRaw") 已随 PHRASE Menu 一并移除，
    // 生成链固定 wholeSong；GrammarStrategy.GrammarSegmentMode 枚举保留作内部回退，UI 不再暴露。
    // 钢琴和声档位菜单已下线、系统默认 Full；下面这行封存，恢复 VOICING Menu 时启用。
    // @AppStorage("pianoVoicingModeRaw") private var pianoVoicingModeRaw: String = PianoVoicingMode.full.rawValue

    // [P3-b] 二级菜单内的可选项（友好名 + 选中勾 + 轻触觉）。
    @ViewBuilder
    private func styleMenuButton(_ style: MixerDisplayMode) -> some View {
        Button {
            let generator = UIImpactFeedbackGenerator(style: .light)
            generator.impactOccurred()
            selectedStyle = style
        } label: {
            Text(style.displayName)
            if selectedStyle == style {
                Image(systemName: "checkmark")
            }
        }
    }

    // MARK: - 密度感知（基于自身容器宽度，不做设备型号/方向特判）
    @State private var panelWidth: CGFloat = 0
    private var density: ContentDensity { ContentDensity(containerWidth: panelWidth) }
    /// compact/medium/large（<1024）走 2×2 垂直布局；extraLarge（≥1024）保持横排
    private var useGridChannels: Bool { density != .extraLarge }

    // MARK: 顶部三卡（KEY / BPM / REPEAT），等宽、复用现有 popover 卡片，回写同一状态
    @State private var showKeyCard = false
    @State private var showTempoCard = false
    private var topMixerParamRow: some View {
        HStack(spacing: 10) {
            // 帮助问号：独立按钮与三卡同高，避免覆盖在 REPEAT 卡右上角造成重叠
            Button { showMixerHelp = true } label: {
                Image(systemName: "questionmark.circle")
                    .font(.system(size: 18))
                    .foregroundColor(.secondary)
                    .frame(width: 34, height: 56)
                    .frame(width: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // KEY：复用 15 调网格卡片
            Button { showKeyCard = true } label: {
                VStack(spacing: 2) {
                    Text(NSLocalizedString("调号", comment: ""))
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundColor(.secondary)
                    Text(selectedKey)
                        .font(.system(size: 15, weight: .bold))
                }
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(Color.gray.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .contentShape(RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)

            // BPM：复用速度卡片；会话进行中禁用（与原顶栏 BPM 一致）
            Button { showTempoCard = true } label: {
                VStack(spacing: 2) {
                    Text("BPM")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundColor(.secondary)
                    Text("\(tempo)")
                        .font(.system(size: 15, weight: .bold))
                }
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(Color.gray.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .contentShape(RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)
            .disabled(isSessionRunning)

            // REPEAT：复用重复次数卡片（整合原左上角 NX 浮动按钮逻辑，不新增状态）
            Button { showRepeatCard = true } label: {
                VStack(spacing: 2) {
                    Text(NSLocalizedString("重复", comment: ""))
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundColor(.secondary)
                    Text("\(repeatCount)X")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(repeatCount > 1 ? .accentColor : .primary)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(Color.gray.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .contentShape(RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)
        }
        // 窄屏（iPhone / iPad 竖屏）统一以 sheet 呈现，不用 popover 锚点；系统自动适配安全区
        .sheet(isPresented: $showKeyCard) {
            KeyPopoverCard(selectedKey: $selectedKey)
                .frame(width: 280, height: 180)
                .presentationDetents([.height(220)])
        }
        .sheet(isPresented: $showTempoCard) {
            TempoPopoverCard(tempo: $tempo)
                .frame(width: 280, height: 200)
                .presentationDetents([.height(240)])
        }
        .sheet(isPresented: $showRepeatCard) {
            RepeatPopoverCard(repeatCount: $repeatCount)
                .frame(width: 200, height: 180)
                .presentationDetents([.height(220)])
        }
        .sheet(isPresented: $showMixerHelp) {
            MixerHelpSheet()
        }
    }

    // MARK: 4 通道 2×2 网格（紧凑形态，无需横滑见全部通道）
    private var channelGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12),
                            GridItem(.flexible(), spacing: 12)],
                  spacing: 14) {
            PhoneSoloInstrumentTrackView(soloInstrument: $soloInstrument,
                                          isSessionRunning: isSessionRunning,
                                          volume: $saxVolume, isMuted: $saxMuted)
            PhoneMixerTrackView(title: "PIANO", icon: "pianokeys", volume: $pianoVolume, isMuted: $pianoMuted)
            PhoneMixerTrackView(title: "BASS", icon: "guitars", volume: $bassVolume, isMuted: $bassMuted)
            PhoneMixerTrackView(title: "DRUM", icon: "circle.grid.cross", volume: $drumVolume, isMuted: $drumMuted)
        }
    }

    // MARK: 调音台控制区（STYLE / TRANSFORM / 乐手 / 色彩宽度），extraLarge 与紧凑布局共用
    private var mixerControls: some View {
        VStack(spacing: 10) {
            // [布局调整 2026-09-14] 删除顶部 dial.low 旋钮图标，改为与 COLOR/TRANSFORM 同风格的 STYLE 小标签（9pt bold rounded secondary）
            Text("STYLE")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundColor(.secondary)

            // [旧码封存 P3-b 20261011] 原菜单扁平 ForEach(MixerDisplayMode.allCases)、胶囊显示 rawValue：
            // Menu {
            //     ForEach(MixerDisplayMode.allCases, id: \.self) { style in
            //         Button { selectedStyle = style } label: {
            //             Text(style.rawValue.capitalized)
            //             if selectedStyle == style { Image(systemName: "checkmark") }
            //         }
            //     }
            // } label: { Text(selectedStyle.rawValue.uppercased()) ... }
            //
            // [P3-b] 二级菜单：Swing/Shuffle/Rock/Latin/Funk/Blues 子菜单 + Two Beat/Tango 单项 + 保留手写。
            Menu {
                ForEach(MixerDisplayMode.groupedSections) { section in
                    Menu {
                        ForEach(section.items, id: \.self) { style in
                            styleMenuButton(style)
                        }
                    } label: {
                        Text(section.title)
                    }
                }
                Divider()
                ForEach(MixerDisplayMode.standaloneStyles, id: \.self) { style in
                    styleMenuButton(style)
                }
                Divider()
                // [旧码封存 P3-d 20261011] 原 4 个手写风格在此平铺为顶层单项：
                // ForEach(MixerDisplayMode.preservedStyles, id: \.self) { style in
                //     styleMenuButton(style)
                // }
                // [P3-d] Ballad/Bossa/Waltz/Afro 改为二级嵌套子菜单（点 Style → 分组 → 具体风格）：
                // [旧码封存 P3-e] 原 preservedSections 一律套二级 Menu（Ballad 下架手写后仅剩一项，再套两层属冗余）：
                // ForEach(MixerDisplayMode.preservedSections) { section in
                //     Menu {
                //         ForEach(section.items, id: \.self) { style in
                //             styleMenuButton(style)
                //         }
                //     } label: {
                //         Text(section.title)
                //     }
                // }
                // [P3-e] 单项组（Ballad）直接拍平为顶层按钮；多项组（Bossa/Waltz/Afro）仍为二级子菜单：
                ForEach(MixerDisplayMode.preservedSections) { section in
                    if section.items.count == 1, let only = section.items.first {
                        styleMenuButton(only)
                    } else {
                        Menu {
                            ForEach(section.items, id: \.self) { style in
                                styleMenuButton(style)
                            }
                        } label: {
                            Text(section.title)
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(selectedStyle.displayName.uppercased())   // [P3-b] 用友好名，不再用 rawValue
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)   // [P3-b] 长名（如 LATIN WITH GUIRO）在 110 胶囊内缩字兜底

                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 8, weight: .bold))
                }
                .foregroundColor(.primary)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity)   // 撑满外层 110 列，与 COLOR、乐手菜单等宽等高
                .frame(height: 30)   // [布局调整 2026-09-14] 44→30，与 COLOR、乐手菜单等高
                .background(Color.gray.opacity(0.12))
                .clipShape(Capsule())
                .contentShape(Capsule())
            }

            // 整流(Rectify)已固定为"全拍对齐原版"，调音台不再显示切换入口。
            // 三档逻辑(Off/Strong Beats/All Beats)完整保留在 GrammarLickGlue.swift，
            // 日后调试：改 PhoneRootView 里 grammarStrategy.rectifyMode 的赋值即可。

            /* [旧码封存 P1 20261009] 主 COLOR 圆点行；骨架/线条色彩开关已迁入各模式设置卡片：
            // [Guide 双色彩 20261002] 主 COLOR 圆点＝骨架/线条色彩（全界面唯一「COLOR」单词）：
            //   Guide 恒可点、独立于 TRANSFORM；关=spell-only（Java 出厂），开=骨架加全量色彩。
            //   Conserv/Ext 宽度下拉移至 TRANSFORM 组（乐手下方），骨架无宽度档。
            HStack(spacing: 4) {
                Button {
                    let generator = UIImpactFeedbackGenerator(style: .light)
                    generator.impactOccurred()
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        lineColorBinding.wrappedValue.toggle()
                    }
                } label: {
                    Image(systemName: lineColorIsOn ? "largecircle.fill.circle" : "circle")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(lineColorIsOn ? .accentColor : .secondary)
                        .frame(width: 18, height: 18)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                // 主 COLOR 恒可点（Guide 骨架色彩独立于 TRANSFORM）
                Text("COLOR")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundColor(.secondary)
                Spacer(minLength: 0)
            }
            .frame(height: 14)
            */

            // [Hunk10] Transform 加花：圆点总开关（circle / largecircle.fill.circle）。
            // [布局调整 2026-09-14] 乐手 Menu 改为常驻：圆点关时置灰(.disabled+opacity0.4)不可选，点亮后才可点。默认关（PhoneRootView @AppStorage=false）。
            HStack(spacing: 4) {
                Button {
                    let generator = UIImpactFeedbackGenerator(style: .light)
                    generator.impactOccurred()
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        enableTransform.toggle()
                    }
                } label: {
                    Image(systemName: enableTransform ? "largecircle.fill.circle" : "circle")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(enableTransform ? .accentColor : .secondary)
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                // [LSTM P2] Learning 下 TRANSFORM 不作用、置灰；其余组恒可点（方案21）
                .disabled(!transformInteractive)
                .opacity(transformInteractive ? 1 : 0.4)
                Text(NSLocalizedString("变换加花", comment: "").uppercased())
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .foregroundColor(.secondary)
                Spacer(minLength: 0)
                // [P1.5] 加花色彩 ✝：Guide 与 Grammar 均显示（Learning 除外），TRANSFORM 点亮才可点，绑 guideColorEnabled
                // [旧码封存 P1.5] // [Guide 双色彩] 加花色彩 ✧：仅 Guide 显示，TRANSFORM 点亮才可点，绑 guideColorEnabled
                // [旧码封存 P1.5] if isGuideGroup {
                if !transformBlocked {
                    Button {
                        let gen = UIImpactFeedbackGenerator(style: .light)
                        gen.impactOccurred()
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            guideColorEnabled.toggle()
                        }
                    } label: {
                        Image(systemName: embellishIsOn ? "sparkles" : "sparkle")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(embellishIsOn ? .accentColor : .secondary)
                            .frame(width: 18, height: 18)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!embellishInteractive)
                    .opacity(embellishInteractive ? 1 : 0.4)
                }
            }
            .frame(height: 18)

            // [布局调整 2026-09-14] 乐手 Menu 常驻（不再 if enableTransform）：
            // 圆点关时 .disabled(true).opacity(0.4) 置灰不可选，点亮后才可点；右栏加宽到 110 后保持 10pt 清晰（minScale 0.85，不再压到 0.5）。
            Menu {
                ForEach(TransformMusicianCatalog.allMusicians, id: \.self) { m in
                    Button {
                        selectedTransformMusician = m
                    } label: {
                        HStack {
                            Text(TransformMusicianCatalog.displayName(m))
                            if selectedTransformMusician == m { Image(systemName: "checkmark") }
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(TransformMusicianCatalog.shortLabel(selectedTransformMusician).uppercased())
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 8, weight: .bold))
                }
                .foregroundColor(.primary)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity)   // 撑满 110 列，与 STYLE/COLOR 胶囊等宽等高
                .frame(height: 30)
                .background(Color.gray.opacity(0.12))
                .clipShape(Capsule())
                .contentShape(Capsule())
            }
            .disabled(!enableTransform || transformBlocked)   // [M2-10] Learning/Trading 恒置灰；其余组圆点关置灰
            .opacity((enableTransform && !transformBlocked) ? 1 : 0.4)

            // [P1.5a] Transform 最终色彩宽度胶囊：所有链路【常驻显示】；
            //   Learning / TRANSFORM 关 / ✝ 关 三种情况均置灰不可点，
            //   仅「非 Learning 且 TRANSFORM 开且 ✝ 开」可点。
            // [旧码封存 P1.5a 20261009] 胶囊原仅非 Learning 且 TRANSFORM 点亮时出现：
            // if !isLearning && enableTransform {
            Menu {
                    ForEach(ColorPaletteMode.allCases, id: \.self) { mode in
                        Button {
                            transformWidthRaw = mode.rawValue
                        } label: {
                            HStack {
                                Text(mode.label)
                                if transformWidthRaw == mode.rawValue { Image(systemName: "checkmark") }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text((ColorPaletteMode(rawValue: transformWidthRaw) ?? .conservative).shortLabel.uppercased())
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .lineLimit(1).minimumScaleFactor(0.85)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 8, weight: .bold))
                    }
                    .foregroundColor(.primary)
                    .padding(.horizontal, 8)
                    .frame(maxWidth: .infinity)
                    .frame(height: 30)
                    .background(Color.gray.opacity(0.12))
                    .clipShape(Capsule())
                    .contentShape(Capsule())
                }
                // [P1.5a] 旧条件 .disabled(!guideColorEnabled) / .opacity(guideColorEnabled ? 1 : 0.4) 已封存：
                .disabled(transformBlocked || !enableTransform || !guideColorEnabled)
                .opacity((!transformBlocked && enableTransform && guideColorEnabled) ? 1 : 0.4)

            /* [旧码封存 P1 20261009] Conserv/Ext 宽度下拉；已迁入各模式设置卡片（全绑 colorModeRaw）：
            // [Guide 双色彩 20261002] Conserv/Ext 宽度下拉（迁到乐手下方）：
            //  Guide 服务加花✧，需 TRANSFORM 开且 ✧ 开才亮（关 TRANSFORM resident 置灰）；
            //  Learning→lstmColor；Basic/Master→grammarColor（等价现状）。
            Menu {
                ForEach(ColorPaletteMode.allCases, id: \.self) { mode in
                    Button {
                        colorModeRaw = mode.rawValue
                    } label: {
                        Text(mode.label)
                        if colorModeRaw == mode.rawValue {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text((ColorPaletteMode(rawValue: colorModeRaw) ?? .conservative).shortLabel.uppercased())
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 8, weight: .bold))
                }
                .foregroundColor(.primary)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity)
                .frame(height: 30)
                .background(Color.gray.opacity(0.12))
                .clipShape(Capsule())
                .contentShape(Capsule())
            }
            .disabled(!widthMenuInteractive)
            .opacity(widthMenuInteractive ? 1 : 0.4)
            */

            // Q4 八度放置盲听档【2026-09-06 定稿封存，UI 不再显示】：
            // 曾提供 SMOOTH(贴着上一音就近选八度,平滑/小跳) 与 LEAPS(锚定和弦根音=对齐原版,大跳/有棱角)；
            // 真机盲听后 Smooth 听感更佳、放弃 Leaps，生成链固定 .smooth（见 PhoneRootView/GrammarNoteConverter 的 Q4 注释）。
            // 以下 Menu 完整保留，恢复 A/B 时连同上方 @AppStorage(octaveModeRaw) 与 PhoneRootView 注入一起取消注释即可。
            // Text("OCTAVE")
            //     .font(.system(size: 8, weight: .bold, design: .rounded))
            //     .foregroundColor(.secondary)
            // Menu {
            //     ForEach(OctavePlacementMode.allCases, id: \.self) { mode in
            //         Button {
            //             octaveModeRaw = mode.rawValue
            //         } label: {
            //             Text(mode.label)
            //             if octaveModeRaw == mode.rawValue {
            //                 Image(systemName: "checkmark")
            //             }
            //         }
            //     }
            // } label: {
            //     HStack(spacing: 4) {
            //         Text((OctavePlacementMode(rawValue: octaveModeRaw) ?? .smooth).shortLabel.uppercased())
            //             .font(.system(size: 10, weight: .bold, design: .rounded))
            //             .lineLimit(1)
            //             .minimumScaleFactor(0.7)
            //         Image(systemName: "chevron.up.chevron.down")
            //             .font(.system(size: 8, weight: .bold))
            //     }
            //     .foregroundColor(.primary)
            //     .padding(.horizontal, 8)
            //     .frame(maxWidth: .infinity)
            //     .frame(height: 30)
            //     .background(Color.gray.opacity(0.12))
            //     .clipShape(Capsule())
            //     .contentShape(Capsule())
            // }

            // 整曲化已定稿（2026-09-05）：临时 PHRASE 盲听档（Whole/Segmented）已移除，
            // 生成链固定 wholeSong（整曲一次 run）。如需临时 A/B，可在 GrammarStrategy 改 GrammarSegmentMode。

            // 钢琴和声档位 VOICING 菜单已下线（2026-09-05 听感确认后默认 Full）。
            // Simple(固定 shell) 路径在 ChordPatternExtractor 内封存保留，PianoVoicingMode 枚举保留；
            // 日后调试若要 A/B，可恢复此 Menu，或直接在 UserDefaults 写 "pianoVoicingModeRaw"="simple"。
        }
    }
    var body: some View {
        VStack(spacing: 0) {
            Button(action: {
                let generator = UIImpactFeedbackGenerator(style: .light)
                generator.impactOccurred()
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                    isExpanded.toggle()
                }
            }) {
                VStack {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.gray.opacity(0.4))
                        .frame(width: 36, height: 5)
                        .padding(.top, 8)
                        .padding(.bottom, isExpanded ? 12 : 8)
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded {
                if useGridChannels {
                    // 紧凑（iPhone 全形态 / iPad 竖屏，<1024）：三卡 -> 2×2 -> 控制，垂直堆叠、无需横滑
                    VStack(spacing: 14) {
                        topMixerParamRow
                        channelGrid
                        mixerControls
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                } else {
                    // extraLarge（iPad 大屏横屏，≥1024）：保持现有横排，零回归
                    HStack(spacing: 16) {
                        HStack(spacing: 16) {
                            SoloInstrumentTrackView(soloInstrument: $soloInstrument,
                                                    isSessionRunning: isSessionRunning,
                                                    volume: $saxVolume, isMuted: $saxMuted)
                            MixerTrackView(title: "PIANO", icon: "pianokeys", volume: $pianoVolume, isMuted: $pianoMuted)
                            MixerTrackView(title: "BASS", icon: "guitars", volume: $bassVolume, isMuted: $bassMuted)
                            MixerTrackView(title: "DRUM", icon: "circle.grid.cross", volume: $drumVolume, isMuted: $drumMuted)
                        }
                        .padding(.trailing, 4)

                        Divider()
                            .frame(height: 60)
                            .background(Color.gray.opacity(0.3))

                        mixerControls
                            .frame(width: 110)
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 16)
                    .clipped()
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }

        }
        // 宽度上报：后台读取自身容器宽度驱动密度，零布局副作用、不做设备特判
        .background(
            GeometryReader { proxy in
                Color.clear
                    .onAppear { panelWidth = proxy.size.width }
                    .onChange(of: proxy.size.width) { newWidth in
                        panelWidth = newWidth
                    }
            }
        )
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(UIColor.secondarySystemGroupedBackground))
                .shadow(color: Color.black.opacity(0.06), radius: 15, x: 0, y: 8)
        )
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: isExpanded)
        .overlay(alignment: .topLeading) {
            // NX 浮动按钮仅 extraLarge 保留；紧凑形态由顶部 REPEAT 卡承担，避免重复入口
            if isExpanded && !useGridChannels {
                Button {
                    showRepeatCard = true
                } label: {
                    Text("\(repeatCount)X")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundColor(repeatCount > 1 ? .accentColor : .gray)
                        .frame(width: 30, height: 30)
                        .background(.ultraThinMaterial)
                        .clipShape(Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressableButtonStyle())
                .popover(isPresented: $showRepeatCard) {
                    RepeatPopoverCard(repeatCount: $repeatCount)
                        .frame(width: 200, height: 180)
                }
                .padding(.top, 8)
                .padding(.leading, 12)
            }
        }
    }
}

// MARK: - 🎚️ iPhone 紧凑轨道组件（静音喇叭内联到标题行，省垂直高度；iPad 仍用 Shared/MixerComponents）

/// 内联静音小按钮：视觉 28 圆形，热区横向扩到 44，供两个紧凑轨道复用
struct PhoneMuteButton: View {
    @Binding var isMuted: Bool

    var body: some View {
        Button {
            let generator = UIImpactFeedbackGenerator(style: .light)
            generator.impactOccurred()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                isMuted.toggle()
            }
        } label: {
            Image(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(isMuted ? .red : .secondary)
                .frame(width: 28, height: 28)
                .background(
                    Circle().fill(isMuted ? Color.red.opacity(0.12) : Color.gray.opacity(0.08))
                )
                // 视觉 28，热区扩到 44 宽 / 36 高，兼顾紧凑与点按
                .frame(width: 44, height: 36)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// 普通三轨（PIANO / BASS / DRUM）：图标+名称在左，静音喇叭内联在右
struct PhoneMixerTrackView: View {
    let title: String
    let icon: String
    @Binding var volume: Float
    @Binding var isMuted: Bool

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .medium))
                Text(title)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .kerning(0.8)
                Spacer(minLength: 2)
                PhoneMuteButton(isMuted: $isMuted)
            }
            .foregroundColor(isMuted ? .gray.opacity(0.6) : .secondary)

            Slider(value: $volume, in: 0...1)
                .tint(isMuted ? .gray.opacity(0.2) : .primary)
                .disabled(isMuted)
                .animation(.easeInOut(duration: 0.2), value: isMuted)
        }
    }
}

/// 第一轨：标题为可下拉换乐器的 Menu，静音喇叭内联在右
struct PhoneSoloInstrumentTrackView: View {
    @Binding var soloInstrument: SoloInstrument
    let isSessionRunning: Bool
    @Binding var volume: Float
    @Binding var isMuted: Bool

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 4) {
                Menu {
                    ForEach(SoloInstrument.allCases) { inst in
                        Button {
                            let generator = UIImpactFeedbackGenerator(style: .light)
                            generator.impactOccurred()
                            soloInstrument = inst
                        } label: {
                            HStack {
                                Text(inst.displayName)
                                if soloInstrument == inst { Image(systemName: "checkmark") }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: soloInstrument.icon)
                            .font(.system(size: 10, weight: .medium))
                        Text(soloInstrument.shortLabel)
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .kerning(0.8)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 7, weight: .bold))
                    }
                    .foregroundColor((isSessionRunning || isMuted) ? .gray.opacity(0.6) : .secondary)
                }
                .disabled(isSessionRunning)
                .opacity(isSessionRunning ? 0.4 : 1)

                Spacer(minLength: 2)
                PhoneMuteButton(isMuted: $isMuted)
            }

            Slider(value: $volume, in: 0...1)
                .tint(isMuted ? .gray.opacity(0.2) : .primary)
                .disabled(isMuted)
                .animation(.easeInOut(duration: 0.2), value: isMuted)
        }
    }
}
