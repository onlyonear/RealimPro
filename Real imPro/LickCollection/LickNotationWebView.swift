import SwiftUI
import WebKit

/// L1b.2.3 isolated WKWebView bridge and pointer-gesture boundary.
///
/// Swift/reducer remains the source of truth. JS renders full snapshots, keeps
/// transient drag shadows local, and sends intent messages through the single
/// `lick` handler. This view is available only through SwiftUI Preview in L1b.2;
/// it is not attached to Pad/Phone root views.
struct LickNotationWebView: UIViewRepresentable {
    @ObservedObject var viewModel: LickEditorViewModel
    let resourceName: String
    /// 3.3 回前台重发脉冲：Workbench 在 scenePhase 回 `.active` 时递增，触发一次快照重推促图层重合成。
    var resendPulse: Int = 0
    /// 当前发声事件身份（视图入参，瞬态；不进 VM state/Reducer/undo/持久化）。nil 无播放高亮。
    var playingEventID: UUID? = nil
    /// 方案 A：是否嵌套在外层垂直 ScrollView 内（窄屏 true）；仅此时挂载外层纵滚掩码。
    /// 带默认值以兼容 Preview；宽屏/横屏传 false，零掩码行为。
    var isNestedInVerticalScroll: Bool = false

    init(viewModel: LickEditorViewModel, resourceName: String = "lick-editor",
         resendPulse: Int = 0, playingEventID: UUID? = nil,
         isNestedInVerticalScroll: Bool = false) {
        self.viewModel = viewModel
        self.resourceName = resourceName
        self.resendPulse = resendPulse
        self.playingEventID = playingEventID
        self.isNestedInVerticalScroll = isNestedInVerticalScroll
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(viewModel: viewModel)
    }

    func makeUIView(context: Context) -> WKWebView {
        #if DEBUG
        NSLog("🌐 [Lick DIAG] webview makeUIView")
        #endif
        let userContentController = WKUserContentController()
        userContentController.add(context.coordinator, name: Coordinator.messageName)
        userContentController.add(context.coordinator, name: Coordinator.loggerName)

        let configuration = WKWebViewConfiguration()
        configuration.userContentController = userContentController
        configuration.userContentController.addUserScript(Coordinator.loggerCaptureScript)
        #if DEBUG
        // H3 诊断探针开关：仅 DEBUG 注入运行时开关；Release 不注入，JS debugLog 静默。
        let debugFlagScript = WKUserScript(
            source: "window.__lickDebug = true;",
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        )
        configuration.userContentController.addUserScript(debugFlagScript)
        #endif

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        // 与主谱 SheetMusicView 对齐：透明非不透明背景，避免底色叠加干扰首帧判读。
        webView.backgroundColor = .clear
        webView.isOpaque = false
        context.coordinator.webView = webView
        // 3.2 加载后移：makeUIView 只建空壳，首次 loadFileURL 推迟到 updateUIView（视图入窗布局后），
        // 对齐主谱 SheetMusicView 的 lastVersion 守卫模式，避免未入窗阶段加载导致首帧图层未合成。
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        context.coordinator.viewModel = viewModel
        context.coordinator.playingEventID = playingEventID
        context.coordinator.syncNestedFlag(isNestedInVerticalScroll, in: uiView)
        context.coordinator.loadEditorIfNeeded(named: resourceName)
        context.coordinator.resendSnapshotIfPulseChanged(resendPulse)
        context.coordinator.sendSnapshotIfReady()
    }

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        uiView.configuration.userContentController.removeScriptMessageHandler(
            forName: Coordinator.messageName
        )
        uiView.configuration.userContentController.removeScriptMessageHandler(
            forName: Coordinator.loggerName
        )
        uiView.navigationDelegate = nil
        uiView.stopLoading()
        coordinator.tearDown()
    }
}

extension LickNotationWebView {
    @MainActor
    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate,
                             UIGestureRecognizerDelegate {
        static let messageName = "lick"
        static let loggerName = "lickLogger"
        /// 掩码安全超时（s）：对齐 JS DRAG_SAFETY_MS；兜底悬挂，超时强制 disarm。
        private static let maskSafetyDelay: TimeInterval = 8.0

        /// 前置注入：拦截 console.error / onerror / unhandledrejection 回传 Xcode，
        /// 消除 Web 端运行时异常不可见的诊断盲区（对齐主谱 jsLogger 通道）。
        fileprivate static let loggerCaptureScript: WKUserScript = {
            let source = #"""
            (function () {
              function report(level, message, stack) {
                if (window.webkit && window.webkit.messageHandlers &&
                    window.webkit.messageHandlers.lickLogger) {
                  window.webkit.messageHandlers.lickLogger.postMessage({
                    level: level,
                    message: message,
                    stack: stack || ""
                  });
                }
              }
              var originalConsoleError = console.error;
              console.error = function () {
                var args = Array.prototype.map.call(arguments, function (arg) {
                  return String(arg);
                });
                report("ERROR", args.join(" "), new Error().stack || "");
                originalConsoleError.apply(console, arguments);
              };
              window.onerror = function (message, source, lineno, colno, errorObj) {
                var stack = (errorObj && errorObj.stack) || "";
                report("FATAL", "消息:" + message + " 行:" + lineno + " 列:" + colno, stack);
                return true;
              };
              window.addEventListener("unhandledrejection", function (evt) {
                var reason = evt.reason;
                report("FATAL", "异步渲染异常: " + String(reason),
                       (reason && reason.stack) || "");
              });
            })();
            """#
            return WKUserScript(
                source: source,
                injectionTime: .atDocumentStart,
                forMainFrameOnly: true
            )
        }()

        weak var viewModel: LickEditorViewModel?
        weak var webView: WKWebView?
        private var isReady = false
        /// 3.2 首次加载守卫：loadFileURL 只在 updateUIView 首次回调（视图入窗布局后）触发一次。
        private var didLoad = false
        /// 3.3 回前台重发脉冲的上次值，避免重复补发。
        private var lastResendPulse: Int?
        /// 当前发声事件身份（由 updateUIView 同步，sendSnapshot 读取）；瞬态视图值。
        var playingEventID: UUID?
        /// G1 观测：WebView scrollView contentOffset KVO 是否已挂载（仅 DEBUG）。
        private var offsetObserved = false
        private static var kvoCtx = 0

        // MARK: - 外层纵滚掩码（视图层手势归属；不产生业务 intent，不进历史栈/持久化）
        /// JS 确认抓住音符后置 true；未武装时掩码不 begin，外层行为与现状一致。
        private var armed = false
        private var maskPan: UIPanGestureRecognizer?
        private var hostScrollView: UIScrollView?
        private var nestedInScroll = false
        private var maskSafetyWork: DispatchWorkItem?

        init(viewModel: LickEditorViewModel) {
            self.viewModel = viewModel
        }

        func loadBundledEditor(named resourceName: String) {
            guard let webView,
                  let htmlURL = Bundle.main.url(forResource: resourceName, withExtension: "html") else {
                return
            }
            webView.loadFileURL(
                htmlURL,
                allowingReadAccessTo: htmlURL.deletingLastPathComponent()
            )
        }

        func tearDown() {
            detachMaskGesture()
            #if DEBUG
            if offsetObserved {
                webView?.scrollView.removeObserver(self, forKeyPath: "contentOffset", context: &Self.kvoCtx)
                webView?.removeObserver(self, forKeyPath: "frame", context: &Self.kvoCtx)
            }
            offsetObserved = false
            #endif
            isReady = false
            didLoad = false
            lastResendPulse = nil
            webView = nil
        }

        #if DEBUG
        /// G1 观测：挂载两类 KVO，分开两层滚动——
        /// scrollView.contentOffset 变 = WebView 自身滚动；webView.frame 原点变 = 外层 ScrollView 滚动带动宿主视图位移。
        /// 不占用 WebKit 已持有的 scrollView delegate。
        func observeScrollOffset() {
            guard !offsetObserved, let sv = webView?.scrollView, let wv = webView else { return }
            sv.addObserver(self, forKeyPath: "contentOffset", options: [.new], context: &Self.kvoCtx)
            wv.addObserver(self, forKeyPath: "frame", options: [.new], context: &Self.kvoCtx)
            offsetObserved = true
        }

        override func observeValue(forKeyPath keyPath: String?, of object: Any?,
                                   change: [NSKeyValueChangeKey : Any]?,
                                   context: UnsafeMutableRawPointer?) {
            guard context == &Self.kvoCtx, let webView else { return }
            if keyPath == "contentOffset" {
                let sv = webView.scrollView
                NSLog("🌐 [Lick DIAG] webview-scroll offset=(%.1f,%.1f) size=(%.1f,%.1f) bounds=(%.1f,%.1f)",
                      sv.contentOffset.x, sv.contentOffset.y,
                      sv.contentSize.width, sv.contentSize.height,
                      sv.bounds.width, sv.bounds.height)
            } else if keyPath == "frame" {
                let windowPoint = webView.convert(CGPoint(x: 0, y: 0), to: nil)
                NSLog("🌐 [Lick DIAG] host-frame frameOrigin=(%.1f,%.1f) windowY=%.1f bounds=(%.1f,%.1f)",
                      webView.frame.origin.x, webView.frame.origin.y,
                      windowPoint.y, webView.bounds.width, webView.bounds.height)
            }
        }
        #endif

        // MARK: - 外层纵滚掩码（方案 A，仅窄屏嵌套在外层垂直 ScrollView 时启用）

        /// 由 updateUIView 同步嵌套标志；flag 真→假卸载掩码并释放失败依赖，假→真重新挂载。
        func syncNestedFlag(_ nested: Bool, in webView: WKWebView?) {
            nestedInScroll = nested
            #if DEBUG
            NSLog("🌐 [Lick DIAG] mask syncNested nested=%@", nested ? "true" : "false")
            #endif
            guard let webView else { return }
            if nested {
                attachMaskGesture(to: webView)
            } else {
                detachMaskGesture()
            }
        }

        private func attachMaskGesture(to webView: WKWebView) {
            if maskPan == nil {
                let pan = UIPanGestureRecognizer(target: self, action: #selector(maskPanChanged(_:)))
                pan.cancelsTouchesInView = false
                pan.delaysTouchesBegan = false
                pan.delaysTouchesEnded = false
                pan.maximumNumberOfTouches = 1
                pan.delegate = self
                webView.addGestureRecognizer(pan)
                maskPan = pan
            }
            // 宿主定位可重试：首次回调 superview 链可能尚未就位，后续 updateUIView 回调
            // 重定位并补建失败依赖，不被 maskPan 已存在短路挡住。
            hostScrollView = hostVerticalScrollView(for: webView)
            #if DEBUG
            if let outer = hostScrollView {
                NSLog("🌐 [Lick DIAG] mask host=%@ frame=(%.1f,%.1f,%.1f,%.1f) require(toFail:)",
                      String(describing: type(of: outer)),
                      outer.frame.origin.x, outer.frame.origin.y,
                      outer.frame.width, outer.frame.height)
            } else {
                NSLog("🌐 [Lick DIAG] mask host NOT found in superview chain")
            }
            #endif
            if let outer = hostScrollView, let pan = maskPan {
                // 方向：外层 pan 需等掩码失败（掩码优先），勿写成 shouldRequireFailureOf。
                outer.panGestureRecognizer.require(toFail: pan)
            }
        }

        private func detachMaskGesture() {
            if let pan = maskPan, let view = pan.view {
                view.removeGestureRecognizer(pan)
            }
            maskPan = nil
            hostScrollView = nil
            maskSafetyWork?.cancel()
            maskSafetyWork = nil
            armed = false
        }

        private func hostVerticalScrollView(for webView: WKWebView) -> UIScrollView? {
            var current: UIView? = webView.superview
            while let v = current {
                if let sv = v as? UIScrollView, sv !== webView.scrollView { return sv }
                current = v.superview
            }
            return nil
        }

        private func armMask() {
            armed = true
            #if DEBUG
            NSLog("🌐 [Lick DIAG] mask arm -> armed=true")
            #endif
            scheduleMaskSafety()
        }

        private func disarmMask() {
            armed = false
            #if DEBUG
            NSLog("🌐 [Lick DIAG] mask disarm -> armed=false")
            #endif
            maskSafetyWork?.cancel()
            maskSafetyWork = nil
        }

        private func scheduleMaskSafety() {
            maskSafetyWork?.cancel()
            let work = DispatchWorkItem { [weak self] in
                self?.disarmMask()
            }
            maskSafetyWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.maskSafetyDelay, execute: work)
        }

        @objc private func maskPanChanged(_ gesture: UIPanGestureRecognizer) {
            #if DEBUG
            let t = gesture.translation(in: gesture.view)
            NSLog("🌐 [Lick DIAG] mask state=%d trans=(%.1f,%.1f)",
                  gesture.state.rawValue, t.x, t.y)
            #endif
            switch gesture.state {
            case .ended, .cancelled, .failed:
                disarmMask()
            default:
                break
            }
        }

        // MARK: UIGestureRecognizerDelegate

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard gestureRecognizer === maskPan else { return true }
            // 方向/命中权威在 JS；原生不另设横竖阈值，仅按 armed 门控。
            let begin = armed
            #if DEBUG
            NSLog("🌐 [Lick DIAG] mask shouldBegin armed=%@ -> %@",
                  armed ? "true" : "false", begin ? "begin" : "decline")
            #endif
            return begin
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            // 排他：不与外层 pan 并行识别。
            false
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            // 宿主外层 pan 需等掩码失败；掩码优先。
            otherGestureRecognizer === hostScrollView?.panGestureRecognizer
        }

        private nonisolated static func deliverLogger(_ body: Any) {
            guard let log = body as? [String: Any] else { return }
            let level = log["level"] as? String ?? "INFO"
            let msg = log["message"] as? String ?? ""
            let stack = log["stack"] as? String ?? ""
            #if DEBUG
            // NSLog 进入 unified log，命令行 `log show` 可见；标准库 print 只到 stdout 抓不到。
            NSLog("🌐 [Lick JS %@] %@", level, msg)
            if !stack.isEmpty {
                NSLog("🌐 [Lick JS] 堆栈: %@", stack)
            }
            #endif
        }

        nonisolated func userContentController(
            _ userContentController: WKUserContentController,
            didReceive message: WKScriptMessage
        ) {
            // Logger channel: print Web-side errors/onerror/rejection to Xcode.
            // Access MainActor-isolated message properties inside the actor island.
            let isLogger = MainActor.assumeIsolated {
                guard message.name == Self.loggerName else { return false }
                Self.deliverLogger(message.body)
                return true
            }
            if isLogger { return }

            // WebKit delivers this callback on the main thread. Extract the Sendable
            // JSON payload in the main-actor island before hopping into the handler.
            let payload: Data? = MainActor.assumeIsolated {
                guard message.name == Self.messageName,
                      JSONSerialization.isValidJSONObject(message.body),
                      let data = try? JSONSerialization.data(withJSONObject: message.body) else {
                    return nil
                }
                return data
            }

            guard let data = payload else { return }
            Task { @MainActor [weak self] in
                self?.handleIncomingData(data)
            }
        }

        nonisolated func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            #if DEBUG
            MainActor.assumeIsolated {
                let width = webView.bounds.width
                let height = webView.bounds.height
                let inWindow = webView.window != nil
                NSLog("🌐 [Lick DIAG] didFinish bounds=%@x%@ inWindow=%@",
                      NSNumber(value: width), NSNumber(value: height), NSNumber(value: inWindow))
                self.observeScrollOffset()
            }
            #endif
            Task { @MainActor [weak self] in
                self?.sendSnapshotIfReady()
            }
        }

        func sendSnapshotIfReady() {
            guard isReady else { return }
            sendSnapshot()
        }

        /// 3.2 首次加载守卫：仅在视图入窗后首次回调时 loadFileURL 一次。
        func loadEditorIfNeeded(named resourceName: String) {
            guard !didLoad else { return }
            didLoad = true
            loadBundledEditor(named: resourceName)
        }

        /// 3.3 回前台重发脉冲：脉冲变化时重推一次快照促图层重合成。
        func resendSnapshotIfPulseChanged(_ pulse: Int) {
            guard pulse != lastResendPulse else { return }
            lastResendPulse = pulse
            sendSnapshot()
        }

        private func handleIncomingData(_ data: Data) {
            guard let message = try? LickWebIncomingMessage.decode(from: data),
                  let viewModel else {
                return
            }

            switch message.type {
            case "ready":
                isReady = true
                sendSnapshot()

            case "gestureArm":
                // 仅置/清视图层武装标志；不 dispatch Reducer，不进历史栈/持久化。
                armMask()

            case "gestureDisarm":
                disarmMask()

            case "tapCaret":
                if let tick = message.tick {
                    viewModel.dispatch(.setCaret(tick))
                }

            case "locateCaret":
                if let tick = message.tick {
                    viewModel.dispatch(.locateCaret(tick))
                }

            case "deselect":
                viewModel.dispatch(.selectEvent(nil))

            case "tapEvent":
                if let eventID = message.eventID.flatMap(UUID.init(uuidString:)) {
                    viewModel.selectEvent(eventID)
                }

            case "requestInsert":
                if let midi = message.midi {
                    viewModel.dispatch(.insertNote(midi: midi))
                }

            case "dragPitch":
                if let eventID = message.eventID.flatMap(UUID.init(uuidString:)),
                   let midi = message.midi {
                    let undoBefore = viewModel.state.canUndo
                    viewModel.applyDragPitch(eventID: eventID, midi: midi)
                    #if DEBUG
                    NSLog("🌐 [Lick DIAG] dragPitch eventID=%@ midi=%d undoBefore=%d undoAfter=%d",
                          eventID.uuidString, midi, undoBefore ? 1 : 0,
                          viewModel.state.canUndo ? 1 : 0)
                    #endif
                }

            case "haptic":
                // 拖拽跨半音反馈：轻量触觉；模拟器/无触觉硬件静默降级。
                let generator = UIImpactFeedbackGenerator(style: .light)
                generator.prepare()
                generator.impactOccurred()

            case "insertAt":
                // Bridge-level ordering: place the caret first, then insert at it.
                // No new reducer action; insertNote reads document.caretTick.
                if let tick = message.tick, let midi = message.midi {
                    viewModel.dispatch(.setCaret(tick))
                    viewModel.dispatch(.insertNote(midi: midi))
                }

            default:
                // Unknown JS intent is ignored. Swift reducer remains the contract boundary.
                break
            }
        }

        private func sendSnapshot() {
            guard let viewModel, let webView else { return }

            let timing = viewModel.timing()
            let timelineEvents = LickWebTimelineEvent.makeEvents(from: viewModel.document)
            let snapshot = LickWebSnapshot(
                document: viewModel.document,
                keyName: viewModel.document.keyName,
                selectedEventID: viewModel.state.selectedEventID,
                playingEventID: playingEventID,
                caretTick: viewModel.state.caretTick,
                selectedDuration: viewModel.state.selectedDuration,
                pendingAccidental: viewModel.state.pendingAccidental,
                entryMode: viewModel.entryMode.rawValue,
                remainingTicks: timing?.remainingTicks,
                canUndo: viewModel.state.canUndo,
                canRedo: viewModel.state.canRedo,
                lastErrorCode: viewModel.state.lastError?.code,
                lastErrorMessage: viewModel.state.lastError.map {
                    LickEditorCopy.englishMessage(for: $0)
                },
                timelineEvents: timelineEvents,
                noteColors: LickNoteColoration.noteColors(for: viewModel.document)
            )

            guard let snapshotData = try? LickWebSnapshot.encoder.encode(snapshot),
                  let snapshotJSON = String(data: snapshotData, encoding: .utf8),
                  let literalData = try? JSONEncoder().encode(snapshotJSON),
                  let javascriptStringLiteral = String(data: literalData, encoding: .utf8) else {
                return
            }

            webView.evaluateJavaScript(
                "window.lickReceiveSnapshot(\(javascriptStringLiteral));",
                completionHandler: nil
            )
        }
    }
}

private struct LickWebSnapshot: Encodable {
    let type = "snapshot"
    let document: LickEditorDocument
    let keyName: String
    let selectedEventID: UUID?
    let playingEventID: UUID?
    let caretTick: Int
    let selectedDuration: LickDuration
    let pendingAccidental: LickAccidental?
    let entryMode: String
    let remainingTicks: Int?
    let canUndo: Bool
    let canRedo: Bool
    let lastErrorCode: String?
    let lastErrorMessage: String?
    let timelineEvents: [LickWebTimelineEvent]
    /// eventID → 符头分色 hex（展示态派生；无和弦上下文的音符不在表内）。
    let noteColors: [String: String]

    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(LickWebDateFormatter.string(from: date))
        }
        return encoder
    }()
}

private struct LickWebTimelineEvent: Encodable {
    let eventID: UUID
    let measureIndex: Int
    let startTick: Int
    let endTick: Int
    let kind: String

    static func makeEvents(from document: LickEditorDocument) -> [LickWebTimelineEvent] {
        document.score.measures.enumerated().flatMap { measureIndex, measure in
            measure.events.map { event in
                // Valid editor documents have integer duration ticks. Fall back to
                // the start only to keep the read-only snapshot total if an invalid
                // draft is opened; reducer validation remains the mutation gate.
                let endTick = (try? event.endTick()) ?? event.startTick
                return LickWebTimelineEvent(
                    eventID: event.id,
                    measureIndex: measureIndex,
                    startTick: event.startTick,
                    endTick: endTick,
                    kind: event.kind.rawValue
                )
            }
        }
    }
}

private enum LickWebDateFormatter {
    static let iso8601WithFractionalSeconds: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    static func string(from date: Date) -> String {
        iso8601WithFractionalSeconds.string(from: date)
    }
}

private struct LickWebIncomingMessage: Decodable {
    let type: String
    let tick: Int?
    let eventID: String?
    let midi: Int?

    enum CodingKeys: String, CodingKey {
        case type, tick, eventID, midi
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // N7: type 缺失/空串容错；空载荷 {} 可解码，未知类型走 default 吞掉，不抛错。
        type = (try? container.decodeIfPresent(String.self, forKey: .type)) ?? ""
        tick = try? container.decodeIfPresent(Int.self, forKey: .tick)
        eventID = try? container.decodeIfPresent(String.self, forKey: .eventID)
        midi = try? container.decodeIfPresent(Int.self, forKey: .midi)
    }

    static func decode(from data: Data) throws -> LickWebIncomingMessage {
        let decoder = JSONDecoder()
        return try decoder.decode(LickWebIncomingMessage.self, from: data)
    }
}

struct LickNotationWebView_Previews: PreviewProvider {
    static var previews: some View {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            "lick-web-preview-\(UUID().uuidString)",
            isDirectory: true
        )
        return LickNotationWebView(
            viewModel: LickEditorViewModel(store: LickDraftStore(directory: directory))
        )
        .previewInterfaceOrientation(.landscapeLeft)
        .previewDevice("iPad Pro (13-inch)")
    }
}
