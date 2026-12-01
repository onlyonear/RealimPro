import SwiftUI

struct SettingsView: View {
    @Binding var lowNoteMidi: Int
    @Binding var highNoteMidi: Int
    
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationStack {
            Form {
                Text(NSLocalizedString("算法选择已移动至顶部工具栏", comment: ""))
                    .foregroundColor(.secondary)
                
                Section(NSLocalizedString("音域范围", comment: "")) {
                    VStack(spacing:8) {
                        HStack {
                            Text(NSLocalizedString("最低音 MIDI:", comment: "") + " \(lowNoteMidi)")
                            Spacer()
                            Text(NSLocalizedString("最高音 MIDI:", comment: "") + " \(highNoteMidi)")
                        }
                        PianoRangeView(lowMidi: lowNoteMidi, highMidi: highNoteMidi)
                    }
                }
            }
            .navigationTitle(NSLocalizedString("⚙️ 即兴参数设置", comment: ""))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(NSLocalizedString("完成", comment: "")) {
                        dismiss()
                    }
                    .bold()
                }
            }
        }
    }
}

// MARK: - MIDI 转音名辅助函数
private func midiToNoteName(_ midi: Int) -> String {
    let noteNames = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
    let octave = (midi / 12) - 1
    let noteIndex = midi % 12
    return "\(noteNames[noteIndex])\(octave)"
}

// MARK: - 🎹 钢琴音域可视化组件
struct PianoRangeView: View {
    let lowMidi: Int
    let highMidi: Int
    
    // 显示的键盘范围（C2 到 C7，共 5 个八度）
    private let displayStart = 36  // C2
    private let displayEnd = 84    // C6
    
    var body: some View {
        GeometryReader { geometry in
            let whiteKeyCount = numberOfWhiteKeys(from: displayStart, to: displayEnd)
            let whiteKeyWidth = geometry.size.width / CGFloat(whiteKeyCount)
            let whiteKeyHeight = geometry.size.height
            
            ZStack(alignment: .topLeading) {
                // 白键
                HStack(spacing: 1) {
                    ForEach(displayStart...displayEnd, id: \.self) { midi in
                        if isWhiteKey(midi) {
                            let isInRange = midi >= lowMidi && midi <= highMidi
                            Rectangle()
                                .fill(isInRange ? Color.blue.opacity(0.3) : Color.white)
                                .border(Color.gray.opacity(0.3), width: 0.5)
                        }
                    }
                }
                
                // 黑键（覆盖在白键上面）
                HStack(spacing: 0) {
                    ForEach(displayStart...displayEnd, id: \.self) { midi in
                        if !isWhiteKey(midi) {
                            let isInRange = midi >= lowMidi && midi <= highMidi
                            let blackKeyWidth = whiteKeyWidth * 0.6
                            let blackKeyHeight = whiteKeyHeight * 0.6
                            
                            Rectangle()
                                .fill(isInRange ? Color.blue.opacity(0.7) : Color.black)
                                .frame(width: blackKeyWidth, height: blackKeyHeight)
                                .offset(x: -blackKeyWidth / 2)
                        } else {
                            Spacer()
                                .frame(width: whiteKeyWidth - 1)
                        }
                    }
                }
            }
        }
        .background(Color.gray.opacity(0.1))
        .cornerRadius(4)
    }
    
    // 判断是否是白键
    private func isWhiteKey(_ midi: Int) -> Bool {
        let note = midi % 12
        return [0, 2, 4, 5, 7, 9, 11].contains(note)
    }
    
    // 计算白键数量
    private func numberOfWhiteKeys(from: Int, to: Int) -> Int {
        var count = 0
        for midi in from...to {
            if isWhiteKey(midi) {
                count += 1
            }
        }
        return count
    }
}
// MARK: - 📥 导入弹窗视图（侦探版）
struct ImportPlaylistView: View {
    @Environment(\.dismiss) var dismiss
    @State private var clipboardInfo: String = NSLocalizedString("点下方按钮检测剪贴板", comment: "")
    @State private var isDetecting = false
    @State private var parsedSongs: [JazzSong] = []
    @State private var playlistName = NSLocalizedString("导入的歌单", comment: "")
    @State private var errorMessage = ""
    
    var onImport: (String, [JazzSong]) -> Void
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // 加载中
                    if isDetecting {
                        ProgressView(NSLocalizedString("正在检测剪贴板...", comment: ""))
                            .padding(.top, 40)
                    }
                    
                    // 错误提示
                    if !errorMessage.isEmpty {
                        Text(errorMessage)
                            .font(.subheadline)
                            .foregroundColor(.red)
                            .padding(.horizontal)
                            .padding(.top, 20)
                    }
                    
                    // 未检测到歌曲
                    if !isDetecting && parsedSongs.isEmpty && errorMessage.isEmpty {
                        VStack(spacing: 12) {
                            Image(systemName: "doc.on.clipboard")
                                .font(.system(size: 40))
                                .foregroundColor(.gray)
                            Text(NSLocalizedString("剪贴板中没有找到 iReal Pro 乐谱", comment: ""))
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                            Text(NSLocalizedString("请先在 iReal Pro 中复制乐谱，再回到这里", comment: ""))
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        .padding(.top, 40)
                    }
                    
                    // 解析结果
                    if !parsedSongs.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text(NSLocalizedString("✅ 解析成功", comment: ""))
                                    .font(.headline)
                                    .fontWeight(.semibold)
                                    .foregroundColor(.green)
                                Spacer()
                                Text("\(parsedSongs.count) \(NSLocalizedString("首歌", comment: ""))")
                                    .font(.subheadline)
                                    .foregroundColor(.green)
                            }
                            
                            // 仅多首才需要歌单名；单曲统一进 My Songs，不显示名称框
                            if parsedSongs.count > 1 {
                                TextField(NSLocalizedString("歌单名称", comment: ""), text: $playlistName)
                                    .textFieldStyle(.roundedBorder)
                            }
                            
                            VStack(spacing: 0) {
                                ForEach(parsedSongs.prefix(5), id: \.id) { song in
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(song.title)
                                            .font(.subheadline)
                                        Text("\(song.composer) · \(song.measures.count) \(NSLocalizedString("小节", comment: ""))")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                    .padding(.vertical, 8)
                                    .padding(.horizontal)
                                    
                                    Divider().padding(.leading)
                                }
                            }
                            .background(Color(.systemGray6))
                            .cornerRadius(8)
                        }
                        .padding(.horizontal)
                        
                        Button(action: {
                            onImport(playlistName, parsedSongs)
                            dismiss()
                        }) {
                            HStack {
                                Spacer()
                                Text(NSLocalizedString("确认导入", comment: ""))
                                    .fontWeight(.bold)
                                Spacer()
                            }
                            .padding(.vertical, 14)
                            .background(Color.green)
                            .foregroundColor(.white)
                            .cornerRadius(12)
                        }
                        .padding(.horizontal)
                    }
                    
                    Spacer()
                }
                .padding(.top, 20)
            }
            .background(Color(.systemBackground))
            .navigationTitle(NSLocalizedString("导入乐谱", comment: ""))
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                detectClipboard()
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(NSLocalizedString("取消", comment: "")) {
                        dismiss()
                    }
                }
            }
        }
    }
    
    private func detectClipboard() {
        isDetecting = true
        errorMessage = ""
        parsedSongs = []
        
        let pasteboard = UIPasteboard.general
        var infoLines: [String] = []
        // 只对第一个识别到的 iRealPro 链接解析一次，避免 string/url/data 三条路径重复解析
        var handledLink: String? = nil
        
        // 1. 基本信息
        infoLines.append("📋 剪贴板项目数：\(pasteboard.items.count)")
        infoLines.append("")
        
        // 2. 遍历所有项目
        for (index, item) in pasteboard.items.enumerated() {
            infoLines.append("--- 项目 \(index + 1) ---")
            
            let typeNames = item.keys.map { String($0) }
            infoLines.append("类型列表：\(typeNames.joined(separator: ", "))")
            infoLines.append("")
            
            // 3. 尝试读取各种常见格式
            // 尝试纯文本
            if let text = pasteboard.string {
                infoLines.append("📝 纯文本：\(text.prefix(100))")
                infoLines.append("   总长度：\(text.count)")
                infoLines.append("")
                
                // 如果看起来像 iReal Pro 链接，直接尝试解析
                if text.hasPrefix("irealb://") || text.hasPrefix("irealbook://") {
                    infoLines.append("✅ 检测到 iReal Pro 链接，尝试解析...")
                    if handledLink == nil { handledLink = text }
                }
            }
            
            // 尝试 URL
            if let url = pasteboard.url {
                infoLines.append("🔗 URL：\(url.absoluteString)")
                infoLines.append("")
                
                if url.absoluteString.hasPrefix("irealb://") || url.absoluteString.hasPrefix("irealbook://") {
                    infoLines.append("✅ 检测到 iReal Pro URL，尝试解析...")
                    if handledLink == nil { handledLink = url.absoluteString }
                }
            }
            
            // 4. 遍历所有类型，看看能不能读出字符串
            for typeName in typeNames {
                if let value = pasteboard.value(forPasteboardType: typeName) {
                    infoLines.append("📦 类型 [\(typeName)]：\(Swift.type(of: value))")
                    
                    // 如果是 Data，试试转成字符串
                    if let data = value as? Data {
                        if let str = String(data: data, encoding: .utf8) {
                            infoLines.append("   转 UTF8 字符串：\(str.prefix(80))")
                            
                            if str.hasPrefix("irealb://") || str.hasPrefix("irealbook://") {
                                infoLines.append("   ✅ 这是 iReal Pro 链接！")
                                if handledLink == nil { handledLink = str }
                            }
                        } else {
                            infoLines.append("   数据长度：\(data.count) 字节")
                        }
                    }
                    // 如果是字符串，直接显示
                    else if let str = value as? String {
                        infoLines.append("   内容：\(str.prefix(80))")
                    }
                }
            }
            
            infoLines.append("")
        }
        
        clipboardInfo = infoLines.joined(separator: "\n")
        // 找到链接：保持转圈，交给后台 tryParse，解析完成后再关闭；没找到：立即关闭并显示空状态
        if let link = handledLink {
            tryParse(link)
        } else {
            isDetecting = false
        }
    }
    
    private func tryParse(_ urlString: String) {
        DispatchQueue.global(qos: .userInitiated).async {
            let parsed = IRealProParser.parsePlaylist(url: urlString)
            
            DispatchQueue.main.async {
                if !parsed.isEmpty {
                    parsedSongs = parsed.map { IRealProParser.toJazzSong($0) }
                    // 单曲统一进 My Songs（不使用歌单名）；多首保持默认歌单名，由用户在下方编辑
                    clipboardInfo += "\n🎉 解析成功！找到 \(parsed.count) 首歌"
                } else {
                    clipboardInfo += "\n❌ 解析失败，没有找到歌曲"
                }
                // 后台解析到此结束（无论成败），关闭「正在检测剪贴板...」转圈
                isDetecting = false
            }
        }
    }
}
// MARK: - 🎹 钢琴键盘视图（支持音域范围拖动调整）
// [未使用 20261127] 全库无任何引用，暂保留待后续确认，不删除。
struct PianoKeyboardView: View {
    let activeNotes: Set<Int>          // 当前高亮的 MIDI 音符编号
    @Binding var lowNoteMidi: Int      // 音域下限（可拖动调整）
    @Binding var highNoteMidi: Int     // 音域上限（可拖动调整）
    
    // 88键钢琴范围：A0 (MIDI 21) 到 C8 (MIDI 108)
    private let startMidi = 21
    private let endMidi = 108
    
    // 最小音域间距（1个八度 = 12个半音）
    private let minRange = 12
    
    // 拖动状态
    @State private var isDragging = false
    @State private var draggingEdge: DraggingEdge? = nil
    
    private enum DraggingEdge {
        case low
        case high
    }
    
    var body: some View {
        GeometryReader { geometry in
            let totalWhiteKeys = whiteKeyMidis.count
            let whiteKeyWidth = geometry.size.width / CGFloat(totalWhiteKeys)
            let blackKeyWidth = whiteKeyWidth * 0.62
            let blackKeyHeight = geometry.size.height * 0.62
            
            ZStack(alignment: .topLeading) {
                // 白键层
                HStack(spacing: 0) {
                    ForEach(whiteKeyMidis, id: \.self) { midi in
                        // 修改ZStack内布局，把C音标记从顶部改到底部、红条上方
                        ZStack(alignment: .bottom) {
                            Rectangle()
                                .fill(whiteKeyColor(for: midi))
                            Rectangle()
                                .stroke(Color.gray.opacity(0.4), lineWidth: 0.5)
                            
                            // C音音高标记：放在底部红条上方，避开黑键遮挡
                            if midi % 12 == 0 {
                                VStack(spacing: 2) {
                                    Spacer()
                                    Text(midiToNoteName(midi))
                                        .font(.system(size: 9, weight: midi == 60 ? .bold : .regular))
                                        .foregroundColor(midi == 60 ? .orange : .gray)
                                }
                                .padding(.bottom, 14) // 给下方红条留出空间
                            }
                            
                            // 端点红色标记条（最底部）
                            if midi == lowNoteMidi || midi == highNoteMidi {
                                Rectangle()
                                    .fill(Color.red)
                                    .frame(height: 10)
                                    .padding(.bottom, 2)
                            }
                        }
                        .frame(width: whiteKeyWidth, height: geometry.size.height)
                    }
                }
                
                // 音域范围半透明填充层
                rangeFillView(whiteKeyWidth: whiteKeyWidth, height: geometry.size.height)
                
                // 黑键层
                ForEach(blackKeyMidis, id: \.self) { midi in
                    let whiteKeysBefore = numberOfWhiteKeys(from: startMidi, to: midi - 1)
                    let xPosition = CGFloat(whiteKeysBefore) * whiteKeyWidth - blackKeyWidth / 2
                    
                    ZStack(alignment: .bottom) {
                        Rectangle()
                            .fill(blackKeyColor(for: midi))
                        
                        RoundedRectangle(cornerRadius: 2)
                            .stroke(Color.gray.opacity(0.3), lineWidth: 0.5)
                        
                        // 黑键上的端点标记
                        if midi == lowNoteMidi || midi == highNoteMidi {
                            Rectangle()
                                .fill(Color.red)
                                .frame(height: 8)
                                .padding(.bottom, 2)
                        }
                    }
                    .frame(width: blackKeyWidth, height: blackKeyHeight)
                    .offset(x: xPosition)
                }
                
                // 拖动时的浮动音高标签
                if isDragging, let edge = draggingEdge {
                    let labelMidi = edge == .low ? lowNoteMidi : highNoteMidi
                    let centerX = xCenterFor(midi: labelMidi, whiteKeyWidth: whiteKeyWidth)
                    
                    VStack(spacing: 2) {
                        Text(midiToNoteName(labelMidi))
                            .font(.caption2)
                            .fontWeight(.bold)
                            .foregroundColor(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.red)
                            .cornerRadius(8)
                        
                        Image(systemName: "arrowtriangle.down.fill")
                            .font(.system(size: 10))
                            .foregroundColor(.red)
                    }
                    .offset(x: centerX - 25, y: -38)
                    .animation(.interactiveSpring(response: 0.15), value: centerX)
                }
                
                // 手势识别层（长按 + 拖动）
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(
                        LongPressGesture(minimumDuration: 0.25)
                            .sequenced(before: DragGesture(minimumDistance: 0))
                            .onChanged { value in
                                switch value {
                                case .first(true):
                                    break  // 长按触发中
                                case .second(true, let drag):
                                    if let drag = drag {
                                        handleDragChange(
                                            value: drag,
                                            whiteKeyWidth: whiteKeyWidth
                                        )
                                    }
                                default:
                                    break
                                }
                            }
                            .onEnded { _ in
                                handleDragEnd()
                            }
                    )
            }
        }
        .frame(height: 100)
        .background(Color(.systemGray4))
        .cornerRadius(4)
    }
    
    // MARK: - 音域范围填充视图
    private func rangeFillView(whiteKeyWidth: CGFloat, height: CGFloat) -> some View {
        let startX = xStartFor(midi: lowNoteMidi, whiteKeyWidth: whiteKeyWidth)
        let endX = xEndFor(midi: highNoteMidi, whiteKeyWidth: whiteKeyWidth)
        
        return Rectangle()
            .fill(Color.red.opacity(0.12))
            .frame(width: endX - startX, height: height)
            .offset(x: startX)
    }
    
    // MARK: - 颜色计算
    private func whiteKeyColor(for midi: Int) -> Color {
        if activeNotes.contains(midi) {
            return Color(red: 0.2, green: 0.6, blue: 1.0)
        }
        if midi == 60 { // 中央C 特殊标记色（淡橙）
            return Color.orange.opacity(0.15)
        }
        return .white
    }
    
    private func blackKeyColor(for midi: Int) -> Color {
        if activeNotes.contains(midi) {
            return Color(red: 0.2, green: 0.6, blue: 1.0)
        }
        return .black
    }
    
    // MARK: - 手势处理
    private func handleDragChange(value: DragGesture.Value, whiteKeyWidth: CGFloat) {
        let location = value.location
        
        // 首次进入拖动：确定拖动的是哪一端
        if !isDragging {
            let lowCenter = xCenterFor(midi: lowNoteMidi, whiteKeyWidth: whiteKeyWidth)
            let highCenter = xCenterFor(midi: highNoteMidi, whiteKeyWidth: whiteKeyWidth)
            
            let distanceToLow = abs(location.x - lowCenter)
            let distanceToHigh = abs(location.x - highCenter)
            
            // 判定阈值：2个白键宽度内才算点中端点
            let threshold = whiteKeyWidth * 2.0
            
            if distanceToLow < threshold && distanceToLow <= distanceToHigh {
                draggingEdge = .low
                isDragging = true
                triggerImpactHaptic(.medium)
            } else if distanceToHigh < threshold {
                draggingEdge = .high
                isDragging = true
                triggerImpactHaptic(.medium)
            } else {
                // 长按位置不在端点附近，不进入拖动
                return
            }
        }
        
        // 拖动中：更新音高
        guard isDragging, let edge = draggingEdge else { return }
        
        let touchedMidi = midiAt(x: location.x, whiteKeyWidth: whiteKeyWidth)
        let clampedMidi = max(startMidi, min(endMidi, touchedMidi))
        
        if edge == .low {
            // 最低音不能超过最高音减最小间距
            let newLow = min(clampedMidi, highNoteMidi - minRange)
            if newLow != lowNoteMidi {
                lowNoteMidi = newLow
                triggerSelectionHaptic()
            }
        } else {
            // 最高音不能低于最低音加最小间距
            let newHigh = max(clampedMidi, lowNoteMidi + minRange)
            if newHigh != highNoteMidi {
                highNoteMidi = newHigh
                triggerSelectionHaptic()
            }
        }
    }
    
    private func handleDragEnd() {
        if isDragging {
            triggerImpactHaptic(.light)
        }
        isDragging = false
        draggingEdge = nil
    }
    
    // MARK: - 触觉反馈
    private func triggerImpactHaptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        let generator = UIImpactFeedbackGenerator(style: style)
        generator.impactOccurred()
    }
    
    private func triggerSelectionHaptic() {
        let generator = UISelectionFeedbackGenerator()
        generator.selectionChanged()
    }
    
    // MARK: - 位置计算
    private func xStartFor(midi: Int, whiteKeyWidth: CGFloat) -> CGFloat {
        if isWhiteKey(midi) {
            let whiteKeysBefore = numberOfWhiteKeys(from: startMidi, to: midi - 1)
            return CGFloat(whiteKeysBefore) * whiteKeyWidth
        } else {
            // 黑键：起始位置为前一个白键的起始加上偏移
            let whiteKeysBefore = numberOfWhiteKeys(from: startMidi, to: midi - 1)
            let blackKeyWidth = whiteKeyWidth * 0.62
            return CGFloat(whiteKeysBefore) * whiteKeyWidth - blackKeyWidth / 2
        }
    }
    
    private func xEndFor(midi: Int, whiteKeyWidth: CGFloat) -> CGFloat {
        if isWhiteKey(midi) {
            let whiteKeysBefore = numberOfWhiteKeys(from: startMidi, to: midi)
            return CGFloat(whiteKeysBefore) * whiteKeyWidth
        } else {
            let whiteKeysBefore = numberOfWhiteKeys(from: startMidi, to: midi - 1)
            let blackKeyWidth = whiteKeyWidth * 0.62
            return CGFloat(whiteKeysBefore) * whiteKeyWidth + blackKeyWidth / 2
        }
    }
    
    private func xCenterFor(midi: Int, whiteKeyWidth: CGFloat) -> CGFloat {
        (xStartFor(midi: midi, whiteKeyWidth: whiteKeyWidth) +
         xEndFor(midi: midi, whiteKeyWidth: whiteKeyWidth)) / 2
    }
    
    /// 根据 x 坐标计算对应的 MIDI 音高（支持黑白键）
    private func midiAt(x: CGFloat, whiteKeyWidth: CGFloat) -> Int {
        let whiteKeys = whiteKeyMidis
        let whiteKeyIndex = Int(x / whiteKeyWidth)
        
        guard whiteKeyIndex >= 0 else { return startMidi }
        guard whiteKeyIndex < whiteKeys.count else { return endMidi }
        
        let whiteMidi = whiteKeys[whiteKeyIndex]
        let offsetInWhiteKey = x - CGFloat(whiteKeyIndex) * whiteKeyWidth
        let blackKeyWidth = whiteKeyWidth * 0.62
        
        // 检查左侧黑键区域
        if offsetInWhiteKey < blackKeyWidth / 2 && whiteKeyIndex > 0 {
            let prevWhiteMidi = whiteKeys[whiteKeyIndex - 1]
            // 如果两个白键相差2个半音（全音），中间有黑键
            if whiteMidi - prevWhiteMidi == 2 {
                return prevWhiteMidi + 1
            }
        }
        
        // 检查右侧黑键区域
        if offsetInWhiteKey > whiteKeyWidth - blackKeyWidth / 2 && whiteKeyIndex < whiteKeys.count - 1 {
            let nextWhiteMidi = whiteKeys[whiteKeyIndex + 1]
            if nextWhiteMidi - whiteMidi == 2 {
                return whiteMidi + 1
            }
        }
        
        return whiteMidi
    }
    
    // MARK: - 辅助函数
    private var whiteKeyMidis: [Int] {
        (startMidi...endMidi).filter { isWhiteKey($0) }
    }
    
    private var blackKeyMidis: [Int] {
        (startMidi...endMidi).filter { !isWhiteKey($0) }
    }
    
    private func isWhiteKey(_ midi: Int) -> Bool {
        let note = midi % 12
        return [0, 2, 4, 5, 7, 9, 11].contains(note)
    }
    
    private func numberOfWhiteKeys(from start: Int, to end: Int) -> Int {
        var count = 0
        for midi in start...end {
            if isWhiteKey(midi) {
                count += 1
            }
        }
        return count
    }
}
// MARK: - 转调辅助函数
