import Foundation

/// [M3-b1a] PianoRollStore 的非观察持有者（对齐 LiveKeyStoreBox）。
///
/// 目的：PadRootView 不再用 `@StateObject` 直接订阅 PianoRollStore。
/// 卷帘播放期 `playheadSlot` / 事件级 `activeSoloID` 等发布只刷新真正观察 Store 的
/// `PianoRollPanel` / 卷帘叶子子树，不再让庞大的 Pad 根视图逐帧失效。
///
/// 约束：
/// - 不要把本类改成 ObservableObject，也不要转发 `store.objectWillChange`，否则隔离失效；
/// - Store 生命周期仍与 Pad 一致；切歌 `reset()`、Trading 会话装配等显式调用不丢。
@MainActor
final class PianoRollStoreBox {
    let store = PianoRollStore()
    init() {}
}
