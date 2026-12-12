import SwiftUI

/// 错误弹窗只显示英文 copy 映射；禁止显示 debugMessage（可能包含 L0 中文诊断关联值）。
struct LickEditorAlertModifier: ViewModifier {
    @Binding var failure: LickEditorFailure?

    func body(content: Content) -> some View {
        content.alert(
            "Cannot Update Score",
            isPresented: Binding(
                get: { failure != nil },
                set: { presented in
                    if !presented { failure = nil }
                }
            ),
            presenting: failure
        ) { _ in
            Button("OK", role: .cancel) {
                failure = nil
            }
        } message: { failure in
            Text(LickEditorCopy.englishMessage(for: failure))
        }
    }
}

extension View {
    func lickEditorAlert(failure: Binding<LickEditorFailure?>) -> some View {
        modifier(LickEditorAlertModifier(failure: failure))
    }
}
