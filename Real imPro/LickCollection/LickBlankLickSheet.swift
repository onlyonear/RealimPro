import SwiftUI

/// iPad 第一版 New Blank Lick 向导。
///
/// 只收集 `LickBlankLickSpec` 已支持的字段；不包含图片、MusicXML、弱起、
/// 移调乐器、伴奏风格或拍号选择。
struct LickBlankLickSheet: View {
    let onCreate: (LickBlankLickSpec) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var spec = LickBlankLickSpec()
    @State private var errorMessage: String?
    /// 调号 Major / Minor 两张呼出卡片互斥开闭。
    @State private var showMajorCard = false
    @State private var showMinorCard = false
    @State private var showInstrumentCard = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Details") {
                    TextField("Title", text: $spec.title)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled(false)
                    TextField("Composer", text: $spec.composer)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled(false)
                }

                Section("Score") {
                    Stepper(value: $spec.bars, in: LickBlankLickSpec.barRange) {
                        Text("Bars")
                        Spacer()
                        Text("\(spec.bars)")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }

                    keyPickerButtons

                    Stepper(value: $spec.tempo, in: LickBlankLickSpec.tempoRange) {
                        Text("Tempo")
                        Spacer()
                        Text("\(spec.tempo) BPM")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }

                    instrumentPickerButtons
                }

                Section("Fixed in This Version") {
                    fixedRow(title: "Time Signature", value: LickScore.supportedTimeSignature)
                    fixedRow(title: "Staff", value: "Treble Melody")
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("New Blank Lick")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") { create() }
                        .fontWeight(.semibold)
                        .disabled(!spec.isValid)
                }
            }
        }
    }

    private var isMinorKey: Bool {
        LickBlankLickSpec.minorChoices.contains(spec.keyName)
    }

    /// Major / Minor 双按钮，互斥呼出 4×3 调号卡片；当前组高亮并带当前键名。
    private var keyPickerButtons: some View {
        HStack(spacing: 8) {
            Button {
                showMinorCard = false
                showMajorCard.toggle()
            } label: {
                HStack(spacing: 4) {
                    Text(isMinorKey ? "Major" : "Major · \(spec.keyName)")
                    Image(systemName: "chevron.down").font(.caption)
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .tint(!isMinorKey ? .accentColor : .secondary)
            .popover(isPresented: $showMajorCard) { majorKeyCard }

            Button {
                showMajorCard = false
                showMinorCard.toggle()
            } label: {
                HStack(spacing: 4) {
                    Text(isMinorKey ? "Minor · \(spec.keyName)" : "Minor")
                    Image(systemName: "chevron.down").font(.caption)
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .tint(isMinorKey ? .accentColor : .secondary)
            .popover(isPresented: $showMinorCard) { minorKeyCard }
        }
    }

    private var majorKeyCard: some View {
        keyCard(keys: LickBlankLickSpec.majorChoices) { key in
            spec.keyName = key
            showMajorCard = false
        }
    }

    private var minorKeyCard: some View {
        keyCard(keys: LickBlankLickSpec.minorChoices) { key in
            spec.keyName = key
            showMinorCard = false
        }
    }

    private var currentInstrument: SoloInstrument {
        SoloInstrument(rawValue: spec.instrument) ?? .piano
    }

    private var instrumentPickerButtons: some View {
        HStack(spacing: 8) {
            Button {
                showInstrumentCard.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: currentInstrument.icon)
                    Text(currentInstrument.displayName)
                    Image(systemName: "chevron.down").font(.caption)
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .tint(.accentColor)
            .popover(isPresented: $showInstrumentCard) { instrumentCard }
        }
    }

    private var instrumentCard: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 2), spacing: 6) {
            ForEach(SoloInstrument.allCases) { inst in
                Button {
                    spec.instrument = inst.rawValue
                    showInstrumentCard = false
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: inst.icon)
                        Text(inst.displayName)
                        Spacer()
                        if currentInstrument == inst {
                            Image(systemName: "checkmark")
                        }
                    }
                    .frame(minHeight: 34)
                    .padding(.horizontal, 8)
                    .background(currentInstrument == inst ? Color.blue : Color.clear)
                    .foregroundStyle(currentInstrument == inst ? .white : .primary)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Instrument \(inst.displayName)")
            }
        }
        .padding(12)
        .frame(width: 280)
    }

    private func keyCard(keys: [String], select: @escaping (String) -> Void) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 6) {
            ForEach(keys, id: \.self) { key in
                Button {
                    select(key)
                } label: {
                    Text(key)
                        .frame(minWidth: 56, minHeight: 34)
                        .background(spec.keyName == key ? Color.blue : Color.clear)
                        .foregroundStyle(spec.keyName == key ? .white : .primary)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Key \(key)")
            }
        }
        .padding(12)
        .frame(width: 260)
    }

    private func fixedRow(title: String, value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
        }
    }

    private func create() {
        do {
            let validated = try spec.validated()
            onCreate(validated)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct LickBlankLickSheet_Previews: PreviewProvider {
    static var previews: some View {
        LickBlankLickSheet { _ in }
            .previewDevice("iPad Pro (13-inch)")
    }
}
