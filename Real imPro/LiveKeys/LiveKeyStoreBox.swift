import Foundation

/// [C2c-3b-S1.5a] LiveKeyStore 的稳定持有者。
///
/// 目的：PadRootView 不再用 `@StateObject` 直接持有 `LiveKeyStore`。
/// `LiveKeyStore.counts` 是高频 `@Published`（每个音符 on/off 都会发布），
/// 而 PadRootView body 只把 store 引用下传给键盘叶子、并不读取 counts；
/// 用一个**非 ObservableObject** 的 box 持有后，键灯发布只唤醒真正观察它的
/// `LiveKeysPanel` / `LiveKeyboardView` 子树，不再让庞大的 Pad 根视图逐音失效。
///
/// - 不要把本类改成 ObservableObject，也不要转发 `store.objectWillChange`，
///   否则隔离失效。
/// - store 仍由 PadRoot 生命周期唯一持有；切歌/暂停等继续显式调用 `reset()`。
@MainActor
final class LiveKeyStoreBox {
    let store = LiveKeyStore()
    init() {}
}
