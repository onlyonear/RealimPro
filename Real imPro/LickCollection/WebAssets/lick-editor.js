// L2-C VexFlow staff renderer for the Lick editor.
// The JS layer renders the full Swift snapshot, translates pointer gestures
// into reducer intents, and keeps no authoritative score state. Swift/reducer
// remains the single source of truth and validation gate.
(function () {
  "use strict";

  var Geometry = window.LickEditorGeometry;
  var root = document.getElementById("lick-staff");

  // 基准/兜底小节宽；实际小节宽由预排版按内容密度伸缩（见 currentLayout）。
  var MEASURE_WIDTH = 200;
  var MIN_MEASURE_WIDTH = 120;
  var STAFF_LEFT = 10;
  var STAFF_TOP = 30;
  var STAFF_HEIGHT = 134;
  // 末尾光标贴到最后一个已渲染音符符头右缘的小偏移（px，真机目验微调）。
  var CARET_HEAD_OFFSET = 12;
  // A2 (pos -11) 到 G6 (pos 16)：底部加线余量略大于顶部。
  var PITCH_OPTIONS = { topPadding: 30, bottomPadding: 32 };

  // 长按确认时长（ms）：按住达到该时长才进入改音高拖动，防误触；真机手验可微调（150–250）。
  var LONG_PRESS_MS = 200;
  // N2 安全超时（ms）：> 长按 200ms + 正常拖拽时长；兜底悬挂，超时强制复位会话并 disarm。
  var DRAG_SAFETY_MS = 8000;

  // 预排版结果：每小节实际宽 / 起点 x / 总宽；render 阶段填充，坐标查表统一使用。
  // prefix: 首小节行首前缀实测宽（其余小节 0）；tickX: 每小节已渲染事件的真实 x 表。
  var currentLayout = { widths: [], starts: [], totalWidth: 0, prefix: 0, tickX: [] };

  // Treble staff geometry: bottom line E4 = diatonic position 0, top line F5 = 8.
  var STAFF_BOTTOM = STAFF_TOP + STAFF_HEIGHT;
  var SVG_NS = "http://www.w3.org/2000/svg";

  var latestSnapshot = null;
  var dragSession = null;
  var suppressNextClick = false;
  // H3 诊断探针帧序号：仅 window.__lickDebug 开启时递增输出。
  var diagSeq = 0;
  var overlay = null;
  // 拖拽影子独立层：不参与 drawOverlay 的清空，松手即清。
  var dragOverlay = null;

  function currentMode() {
    return (latestSnapshot && latestSnapshot.entryMode) || "noteInput";
  }

  // 调号名取值：快照顶层 keyName（Swift 显式下发）优先，兼容 document 层 /
  // score 层旧结构。keyName 是 LickEditorDocument 的 computed 转发属性，
  // 不进 Codable，因此不能只从 document.keyName 取。
  function keyNameOf(snapshot) {
    if (snapshot && snapshot.keyName) return snapshot.keyName;
    var doc = snapshot && snapshot.document;
    if (doc && doc.keyName) return doc.keyName;
    if (doc && doc.score && doc.score.keyName) return doc.score.keyName;
    return "C";
  }

  // 与 LickScore.supportedKeyFifths 同构：12 大调 + 12 小调；
  // 小调 fifths 与其关系大调一致。负五声走降号体系。
  var KEY_FIFTHS = {
    "C": 0, "G": 1, "D": 2, "A": 3, "E": 4, "B": 5,
    "F": -1, "Bb": -2, "Eb": -3, "Ab": -4, "Db": -5, "Gb": -6,
    "Am": 0, "Em": 1, "Bm": 2, "F#m": 3, "C#m": 4, "G#m": 5,
    "Dm": -1, "Gm": -2, "Cm": -3, "Fm": -4, "Bbm": -5, "Ebm": -6
  };

  // 调号 step→alter 表（序 C D E F G A B），与主谱 keyAlterations 同口径。
  var KEY_ALTERATIONS = {
    "C": [0, 0, 0, 0, 0, 0, 0],
    "G": [0, 0, 0, 1, 0, 0, 0],
    "D": [1, 0, 0, 1, 0, 0, 0],
    "A": [1, 0, 0, 1, 1, 0, 0],
    "E": [1, 1, 0, 1, 1, 0, 0],
    "B": [1, 1, 0, 1, 1, 1, 0],
    "F": [0, 0, 0, 0, 0, 0, -1],
    "Bb": [0, 0, -1, 0, 0, 0, -1],
    "Eb": [0, 0, -1, 0, 0, -1, -1],
    "Ab": [0, -1, -1, 0, 0, -1, -1],
    "Db": [0, -1, -1, 0, -1, -1, -1],
    "Gb": [-1, -1, -1, 0, -1, -1, -1]
  };

  // 小调 → 关系大调（查调号 alter 表用）。
  var MINOR_TO_MAJOR = {
    "Am": "C", "Em": "G", "Bm": "D", "F#m": "A", "C#m": "E", "G#m": "B",
    "Dm": "F", "Gm": "Bb", "Cm": "Eb", "Fm": "Ab", "Bbm": "Db", "Ebm": "Gb"
  };

  var STEP_INDEX = { c: 0, d: 1, e: 2, f: 3, g: 4, a: 5, b: 6 };

  function keyFifthsOf(snapshot) {
    var name = keyNameOf(snapshot);
    return KEY_FIFTHS[name] === undefined ? 0 : KEY_FIFTHS[name];
  }

  // 取某调号在指定自然音上的调号 alter（小调按关系大调）。
  function keyAlterationsOf(keyName) {
    var maj = MINOR_TO_MAJOR[keyName] || keyName;
    return KEY_ALTERATIONS[maj] || KEY_ALTERATIONS["C"];
  }

  // ---------------------------------------------------------------------------
  // Pure mapping helpers (also exercised by the Node probe; no DOM/VexFlow here).
  // ---------------------------------------------------------------------------

  var DUR_MAP = {
    whole: "w",
    half: "h",
    quarter: "q",
    eighth: "8",
    sixteenth: "16",
    thirtySecond: "32"
  };

  var BASE_TICKS = {
    whole: 480,
    half: 240,
    quarter: 120,
    eighth: 60,
    sixteenth: 30,
    thirtySecond: 15
  };

  // Coins mirror the B2 adapter / L0 Writer rest table (third copy logged as
  // tech debt; a shared pure function will unify Writer/adapter/render later).
  var REST_COINS = [480, 360, 240, 180, 160, 120, 96, 90, 80, 60, 48, 45, 40, 30, 24, 20, 15];

  function durationTicks(duration) {
    if (!duration) return null;
    var base = BASE_TICKS[duration.base];
    if (base === undefined) return null;
    var ticks = base;
    if (duration.dots === 1) ticks = (ticks * 3) / 2;
    if (duration.tuplet === "triplet") ticks = (ticks * 2) / 3;
    else if (duration.tuplet === "quintuplet") ticks = (ticks * 4) / 5;
    if (!Number.isInteger(ticks)) return null;
    return ticks;
  }

  // 整小节休止判定：只认归一后 ticks === 480（4/4 小节宽），不认 base，
  // 避免附点 / 三连音 / 异常时值漏判误判；非法时值（null）安全侧返回 false。
  // 纯函数，无 DOM / VexFlow 依赖，Node 探针可直接注入断言。
  function isWholeMeasureRest(duration) {
    return durationTicks(duration) === 480;
  }

  // Resolve a pitch to a VexFlow key (natural step + octave) and the optional
  // temporary accidental glyph, **compared against the current key signature**.
  // The accidental only controls whether a temporary sign is drawn; it is NOT
  // appended to the key suffix.
  //   alter == 调号 alter      → 省略（调号已含）
  //   alter == 0 且调号非 0    → ♮ 还原
  //   偏高 / 偏低（差 1）       → ♯ / ♭
  //   差 ≥2（重升/重降）兜底不画；现有录入链路不主动产出 ±2。
  function pitchToKeyParts(pitch, keyName) {
    if (!pitch) return null;
    var step = String(pitch.step || "C").toLowerCase();
    var alter = typeof pitch.alter === "number" ? pitch.alter : 0;
    var octave = pitch.octave;

    var alts = keyAlterationsOf(keyName);
    var stepIndex = STEP_INDEX[step];
    var keyAlt = stepIndex == null ? 0 : alts[stepIndex];
    var diff = alter - keyAlt;

    var accidental = null;
    if (diff === 0) {
      accidental = null;
    } else if (Math.abs(diff) >= 2) {
      accidental = null;
    } else if (alter === 0) {
      accidental = "n";
    } else if (diff > 0) {
      accidental = "#";
    } else {
      accidental = "b";
    }

    // 显式 natural 兜底：事件标 natural 且调号该音非自然，补还原记号。
    if (accidental == null && pitch.accidental === "natural" && keyAlt !== 0) {
      accidental = "n";
    }

    return { key: step + "/" + octave, accidental: accidental };
  }

  // 回到调号自然时的抵消记号：调号降画 ♭、调号升画 ♯、无升降画 ♮
  // （对齐主谱 measureAlteredPitches 抵消分支）。
  function cancelAccidental(pitch, keyName) {
    var step = String((pitch && pitch.step) || "C").toLowerCase();
    var stepIndex = STEP_INDEX[step];
    var keyAlt = stepIndex == null ? 0 : keyAlterationsOf(keyName)[stepIndex];
    if (keyAlt === -1) return "b";
    if (keyAlt === 1) return "#";
    return "n";
  }

  // Coin decomposition kept for the probe / future shared rest planner. The
  // MVP render only fills empty measures with a whole rest; internal trailing
  // gaps are left as blank staff (tech debt, see plan §5.5 / §2.6).
  function decomposeGap(gapTicks) {
    if (!Number.isInteger(gapTicks) || gapTicks < 0) return null;
    if (gapTicks === 0) return [];
    var reachable = [true];
    var parent = new Array(gapTicks + 1).fill(-1);
    for (var t = 1; t <= gapTicks; t += 1) {
      reachable[t] = false;
      for (var i = 0; i < REST_COINS.length; i += 1) {
        var coin = REST_COINS[i];
        if (coin <= t && reachable[t - coin]) {
          reachable[t] = true;
          parent[t] = coin;
          break;
        }
      }
    }
    if (!reachable[gapTicks]) return null;
    var out = [];
    var cur = gapTicks;
    while (cur > 0) {
      out.push(parent[cur]);
      cur -= parent[cur];
    }
    return out;
  }

  // 首小节行首前缀实测宽（谱号 + 调号 + 拍号）。临时 stave 不挂渲染上下文、不 draw；
  // getNoteStartX() 为纯几何计算。非法调名为惰性抛错（异常推迟到 getNoteStartX），
  // 故调号挂载、拍号、测量整体纳入同一 try/catch；catch 回退只挂谱号 + 拍号基准宽。
  // 本函数挂 IIFE 顶层并被 Mapping 导出，直接用全局 Vex.Flow，不引用 render 局部 VF。
  function initialPrefixWidth(keyName) {
    try {
      var probe = new Vex.Flow.Stave(0, STAFF_TOP, 300);
      probe.addClef("treble");
      probe.addKeySignature(keyName);
      probe.addTimeSignature("4/4");
      return probe.getNoteStartX();
    } catch (ksErr) {
      var fallback = new Vex.Flow.Stave(0, STAFF_TOP, 300);
      fallback.addClef("treble");
      fallback.addTimeSignature("4/4");
      return fallback.getNoteStartX();
    }
  }

  // 小节定宽：首小节预留实测前缀 + 右内边距；其余小节保留原 40 边距。
  function measureLayoutWidth(measureIndex, minWidth, prefixWidth) {
    var RIGHT_PAD = 18; // 对齐 Pass2 printableWidth 扣减的 18
    var sidePad = measureIndex === 0 ? (prefixWidth + RIGHT_PAD) : 40;
    return Math.max(MIN_MEASURE_WIDTH, minWidth + sidePad);
  }

  var Mapping = {
    DUR_MAP: DUR_MAP,
    durationTicks: durationTicks,
    isWholeMeasureRest: isWholeMeasureRest,
    pitchToKeyParts: pitchToKeyParts,
    decomposeGap: decomposeGap,
    KEY_FIFTHS: KEY_FIFTHS,
    KEY_ALTERATIONS: KEY_ALTERATIONS,
    MINOR_TO_MAJOR: MINOR_TO_MAJOR,
    keyAlterationsOf: keyAlterationsOf,
    cancelAccidental: cancelAccidental,
    initialPrefixWidth: initialPrefixWidth,
    measureLayoutWidth: measureLayoutWidth,
    prefixInLayout: prefixInLayout,
    noteAreaLeftInLayout: noteAreaLeftInLayout,
    noteAreaWidthInLayout: noteAreaWidthInLayout,
    caretXInLayout: caretXInLayout,
    beatState: beatState,
    eventEndTickOf: eventEndTickOf,
    shouldSnapToEvent: shouldSnapToEvent
  };
  if (typeof module === "object" && module.exports) {
    module.exports = Mapping;
  }
  if (window) {
    window.LickStaffMapping = Mapping;
  }

  // ---------------------------------------------------------------------------
  // Bridge
  // ---------------------------------------------------------------------------

  function post(type, extra) {
    var message = { type: type };
    if (extra) {
      Object.keys(extra).forEach(function (key) {
        message[key] = extra[key];
      });
    }
    // N6 additive 可注入 sink：存在则旁路拷贝一份消息，供 Node/测试断言
    // arm/disarm 时机与会话复位；不改变直连 messageHandlers.lick 行为，Release 无影响。
    if (typeof window.__lickPostSink === "function") {
      try { window.__lickPostSink(message); } catch (sinkErr) { /* sink 不得影响主链路 */ }
    }
    var handler =
      window.webkit &&
      window.webkit.messageHandlers &&
      window.webkit.messageHandlers.lick;
    if (!handler) return;
    handler.postMessage(message);
  }

  // 诊断日志：仅 window.__lickDebug 为真时经 lickLogger 独立通道转发；Release 不注入
  // 开关，代码可保留但不输出/不转发。不进界面、不进持久化、不进主业务消息 switch。
  function debugLog(fields) {
    if (!window.__lickDebug) return;
    var handler = window.webkit && window.webkit.messageHandlers &&
      window.webkit.messageHandlers.lickLogger;
    if (!handler) return;
    diagSeq += 1;
    var payload = Object.assign({ seq: diagSeq }, fields);
    handler.postMessage({ level: "DIAG", message: JSON.stringify(payload), stack: "" });
  }

  function measureList(snapshot) {
    return (snapshot.document && snapshot.document.score.measures) || [];
  }

  // Locate the event currently selected by id; null in entry mode.
  function findSelectedEvent(snapshot) {
    var id = snapshot.selectedEventID;
    if (!id) return null;
    var measures = measureList(snapshot);
    for (var mi = 0; mi < measures.length; mi++) {
      var evs = measures[mi].events || [];
      for (var ei = 0; ei < evs.length; ei++) {
        if (evs[ei].id === id) return evs[ei];
      }
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // Overlay: caret marker, selection highlight and entry-duration placeholder.
  // Overlay sits above the VexFlow SVG; it owns no authoritative state and
  // sends no messages by itself.
  // ---------------------------------------------------------------------------

  function ensureOverlay() {
    if (overlay) return overlay;
    overlay = document.createElementNS(SVG_NS, "svg");
    overlay.setAttribute("class", "lick-overlay");
    root.appendChild(overlay);
    return overlay;
  }

  function ensureDragOverlay() {
    if (dragOverlay) return dragOverlay;
    dragOverlay = document.createElementNS(SVG_NS, "svg");
    dragOverlay.setAttribute("class", "lick-drag-overlay");
    root.appendChild(dragOverlay);
    return dragOverlay;
  }

  function clearDragShadow() {
    if (dragOverlay) {
      while (dragOverlay.firstChild) dragOverlay.removeChild(dragOverlay.firstChild);
    }
  }

  function spellLabel(midi) {
    var fifths = keyFifthsOf(latestSnapshot);
    var spell = Geometry.spellMidi(midi, fifths, null);
    if (!spell) return String(midi);
    var acc = spell.alter === 1 ? "♯" : (spell.alter === -1 ? "♭" : "");
    return spell.step + acc + spell.octave;
  }

  // 拖拽中实时跟随：影子符头 + 音名标签按当前 midi 落到 staff 网格位置。
  function drawDragShadow(session) {
    var svg = ensureDragOverlay();
    while (svg.firstChild) svg.removeChild(svg.firstChild);
    var totalWidth = layoutTotalWidth(measureList(latestSnapshot).length);
    svg.setAttribute("width", totalWidth);
    svg.setAttribute("height", STAFF_TOP + STAFF_HEIGHT + 20);

    var y = midiToCenterTrackY(session.currentMidi);
    if (y === null) return;
    var x = caretX(session.event.startTick);

    var head = document.createElementNS(SVG_NS, "ellipse");
    head.setAttribute("cx", x);
    head.setAttribute("cy", y);
    head.setAttribute("rx", 7);
    head.setAttribute("ry", 5);
    head.setAttribute("class", "lick-drag-shadow");
    svg.appendChild(head);

    var label = document.createElementNS(SVG_NS, "text");
    label.setAttribute("x", x + 12);
    label.setAttribute("y", y + 4);
    label.setAttribute("class", "lick-drag-label");
    label.textContent = spellLabel(session.currentMidi);
    svg.appendChild(label);

    root.appendChild(svg);
  }

  function midiToCenterTrackY(midi) {
    var trackY = Geometry.midiToCenterY(midi, STAFF_HEIGHT, PITCH_OPTIONS);
    return trackY === null ? null : STAFF_TOP + trackY;
  }

  function measureWidthAt(mi) {
    return (currentLayout.widths && currentLayout.widths[mi]) || MEASURE_WIDTH;
  }

  function measureStartX(mi) {
    return (currentLayout.starts && currentLayout.starts[mi]) != null
      ? currentLayout.starts[mi]
      : STAFF_LEFT + mi * MEASURE_WIDTH;
  }

  // ── 音符区几何（纯函数，layout 显式注入，供 Node 探针构造断言）─────────────
  // 首小节扣除行首前缀（谱号/调号/拍号）；其余小节无前缀归属。
  function prefixInLayout(mi, layout) {
    return mi === 0 ? ((layout && layout.prefix) || 0) : 0;
  }
  function noteAreaLeftInLayout(mi, layout) {
    var starts = (layout && layout.starts) || [];
    var left = starts[mi] != null ? starts[mi] : STAFF_LEFT + mi * MEASURE_WIDTH;
    return left + prefixInLayout(mi, layout);
  }
  function noteAreaWidthInLayout(mi, layout) {
    var widths = (layout && layout.widths) || [];
    var w = widths[mi] != null ? widths[mi] : MEASURE_WIDTH;
    return Math.max(4, w - prefixInLayout(mi, layout) - 18);
  }
  function caretXInLayout(tick, layout) {
    var mi = Math.floor(tick / 480);
    var offset = ((tick % 480) + 480) % 480;
    return noteAreaLeftInLayout(mi, layout) + (offset / 480) * noteAreaWidthInLayout(mi, layout);
  }
  // 整拍（120 ticks 倍数，含小节边界 480 倍数）→ on；拍内 → off。
  function beatState(tick) {
    return (Number.isInteger(tick) && tick % 120 === 0) ? "on" : "off";
  }

  function prefixAt(mi) { return prefixInLayout(mi, currentLayout); }
  function noteAreaLeftX(mi) { return noteAreaLeftInLayout(mi, currentLayout); }
  function noteAreaWidthAt(mi) { return noteAreaWidthInLayout(mi, currentLayout); }

  // 事件尾端 tick：优先事件自带 endTick；否则 startTick + durationTicks(duration)。
  // 时值非法 / 非整数 / 非有限 → null（尾端未知，不贴位）。与 reducer endTick() 同构。
  function eventEndTickOf(ev) {
    if (!ev) return null;
    if (typeof ev.endTick === "number" && Number.isFinite(ev.endTick)) return ev.endTick;
    var ticks = durationTicks(ev.duration);
    if (ticks === null || !Number.isInteger(ticks)) return null;
    var end = ev.startTick + ticks;
    return Number.isInteger(end) && Number.isFinite(end) ? end : null;
  }

  // 仅当光标紧邻最后事件尾端（连续追加态，caretTick === end）才贴真实音符 x；
  // 步进 / 点空白 / 回看越过尾端时返回 false，走拍格比例坐标。
  function shouldSnapToEvent(before, caretTick) {
    if (!before || !Number.isInteger(caretTick)) return false;
    var end = eventEndTickOf(before);
    return end !== null && caretTick === end;
  }

  // 全曲时间序上、startTick 严格小于 caretTick 的最后一个事件（note/rest 均纳入）。
  function lastEventBefore(snapshot, caretTick) {
    var last = null;
    measureList(snapshot).forEach(function (m) {
      (m.events || []).forEach(function (ev) {
        if (ev.startTick < caretTick && (!last || ev.startTick > last.startTick)) last = ev;
      });
    });
    return last;
  }

  // 按 eventID 在已渲染 x 表中查记录；找不到返回 null。
  function tickXByEventID(eventID) {
    var rows = currentLayout.tickX || [];
    for (var mi = 0; mi < rows.length; mi += 1) {
      var arr = rows[mi] || [];
      for (var i = 0; i < arr.length; i += 1) {
        if (arr[i].eventID === eventID) return arr[i];
      }
    }
    return null;
  }

  // 录入态末尾光标 x：仅在光标紧邻最后事件尾端（追加态）时贴其真实 x；
  // 步进 / 回看空槽 / 真实 x 缺失 / rest 无 x 回退扣前缀后的比例坐标；不抛错、不出 NaN / 负 x。
  function caretPositionX(snapshot, caretTick) {
    var before = lastEventBefore(snapshot, caretTick);
    if (shouldSnapToEvent(before, caretTick)) {
      var hit = tickXByEventID(before.id);
      if (hit && typeof hit.absoluteX === "number" && isFinite(hit.absoluteX) && hit.absoluteX >= 0) {
        return hit.absoluteX + CARET_HEAD_OFFSET;
      }
    }
    return caretX(caretTick);
  }

  // 由点击相对 x 反查落点小节（不等宽小节表）；越界钳到首/末小节。
  function measureIndexAtX(clientX, rect) {
    var widths = currentLayout.widths || [];
    if (!widths.length) return 0;
    var relX = clientX - rect.left - STAFF_LEFT;
    for (var mi = 0; mi < widths.length; mi += 1) {
      var left = (currentLayout.starts[mi] || STAFF_LEFT) - STAFF_LEFT;
      if (relX < left + widths[mi]) return mi;
    }
    return widths.length - 1;
  }

  function layoutTotalWidth(measureCount) {
    if (currentLayout.totalWidth > 0) return currentLayout.totalWidth;
    return STAFF_LEFT * 2 + measureCount * MEASURE_WIDTH;
  }

  function caretX(tick) { return caretXInLayout(tick, currentLayout); }

  // 跟随目标选择（N2）：播放优先；非播放期选中兜底；都无则回退光标 tick。
  // 返回 { eventID, inner, tick, source }；无事件命中但有 caretTick 时 eventID/inner 为 null。
  // 非法/缺失 id 跳过，不抛错、不出 NaN；source 仅用于 debugLog 溯源。
  function resolveFollowTarget(snapshot) {
    var candidates = [
      { id: snapshot.playingEventID, source: "playing" },
      { id: snapshot.selectedEventID, source: "selected" }
    ];
    for (var ci = 0; ci < candidates.length; ci += 1) {
      var eventID = candidates[ci].id;
      if (!eventID) continue;
      var hit = Geometry.findEvent(snapshot.document, eventID);
      if (hit && hit.event && Number.isInteger(hit.event.startTick)) {
        return {
          eventID: eventID,
          inner: hit.event,
          tick: hit.event.startTick,
          source: candidates[ci].source
        };
      }
    }
    if (Number.isInteger(snapshot.caretTick)) {
      return { eventID: null, inner: null, tick: snapshot.caretTick, source: "caret-fallback" };
    }
    return null;
  }

  // Keep the caret / selected measure within the visible viewport: when the
  // target note falls outside the current horizontal scroll, recenter the
  // staff on it. Already-visible targets are left untouched to avoid jitter.
  function followScroll(snapshot) {
    if (!root) return;
    var target = resolveFollowTarget(snapshot);
    if (target == null) {
      debugLog({ stage: "follow-scroll", entryMode: currentMode(),
        selectedEventID: snapshot.selectedEventID,
        playingEventID: snapshot.playingEventID, caretTick: snapshot.caretTick, target: null });
      return;
    }
    var targetTick = target.tick;
    var inner = target.inner;

    // 定位 x：命中事件优先已排版真实符头 absoluteX（不叠光标头偏移）；
    // rest/未排版或 x 非法时回退拍格比例坐标。N1：取值随目标 eventID 参数化。
    var targetX = null;
    if (inner) {
      var placed = tickXByEventID(target.eventID);
      if (placed && typeof placed.absoluteX === "number" &&
          isFinite(placed.absoluteX) && placed.absoluteX >= 0) {
        targetX = placed.absoluteX;
      }
    }
    if (targetX == null) targetX = caretX(targetTick);
    var viewport = root.clientWidth;
    if (viewport <= 0) return;
    var maxScroll = root.scrollWidth - viewport;
    var left = root.scrollLeft;
    debugLog({
      stage: "follow-scroll", entryMode: currentMode(),
      selectedEventID: snapshot.selectedEventID,
      playingEventID: snapshot.playingEventID, hit: !!inner,
      hitStartTick: inner ? inner.startTick : null,
      caretTick: snapshot.caretTick, targetTick: targetTick, source: target.source,
      targetX: targetX, viewport: viewport, scrollWidth: root.scrollWidth,
      maxScroll: maxScroll, scrollLeft: left
    });
    if (maxScroll <= 0) { root.scrollLeft = 0; return; }

    var margin = 24;
    if (targetX >= left + margin && targetX <= left + viewport - margin) return;

    var desired = targetX - viewport / 2;
    root.scrollLeft = Math.max(0, Math.min(maxScroll, desired));

    // 下一帧再读一次回流后的尺寸/位置，验证测量时机根因 (c)。
    window.requestAnimationFrame(function () {
      debugLog({
        stage: "follow-scroll-rAF", targetTick: targetTick, targetX: targetX,
        viewport: root.clientWidth, scrollWidth: root.scrollWidth,
        maxScroll: root.scrollWidth - root.clientWidth, scrollLeft: root.scrollLeft
      });
    });
  }

  function clearOverlay(svg) {
    while (svg.firstChild) svg.removeChild(svg.firstChild);
  }

  function drawOverlay(snapshot) {
    var svg = ensureOverlay();
    var measures = measureList(snapshot);
    var totalWidth = layoutTotalWidth(measures.length);
    svg.setAttribute("width", totalWidth);
    svg.setAttribute("height", STAFF_TOP + STAFF_HEIGHT + 20);
    clearOverlay(svg);

    // Overlay mode split:
    //  - Edit 选中：只高亮音符本身（VexFlow `.selected` 类在 render 阶段已加），
    //    不再叠标尺线 / 蓝块；选中态由符头变色表达。
    //  - Write（noteInput）录入态：画 reducer-owned 闪烁光标标尺（整拍蓝 / 拍内琥珀）。
    //  - Edit 无选中：不画任何光标指示。
    var selEvent = findSelectedEvent(snapshot);
    var overlayMode = currentMode();
    if (selEvent) {
      // 有意不画 selLine / selBar：Edit 选中仅靠符头高亮。
    } else if (overlayMode === "noteInput" && Number.isInteger(snapshot.caretTick)) {
      var caretLine = document.createElementNS(SVG_NS, "line");
      var cx = caretPositionX(snapshot, snapshot.caretTick);
      caretLine.setAttribute("x1", cx);
      caretLine.setAttribute("x2", cx);
      caretLine.setAttribute("y1", STAFF_TOP - 6);
      caretLine.setAttribute("y2", STAFF_BOTTOM + 6);
      var onBeat = beatState(snapshot.caretTick) === "on";
      caretLine.setAttribute("class", "lick-caret lick-caret-blink " +
        (onBeat ? "lick-caret-onbeat" : "lick-caret-offbeat"));
      svg.appendChild(caretLine);
    }

    // Keep the overlay above any freshly inserted VexFlow SVG.
    root.appendChild(svg);
  }

  // ---------------------------------------------------------------------------
  // VexFlow construction
  // ---------------------------------------------------------------------------

  function buildRestNote(VF, duration) {
    var durStr = DUR_MAP[duration.base] || "q";
    var note = new VF.StaveNote({ keys: ["b/4"], duration: durStr, type: "r" });
    if (duration.dots === 1) note.addDot(0);
    // 空小节兜底占位：私有挂标，不挂 eventID、不可点、不进命中表；不进 Codable。
    note.__placeholder = true;
    return note;
  }

  function buildEventNote(VF, event, selectedID, playingID, keyName, altered, noteColors) {
    var durStr = DUR_MAP[event.duration.base] || "q";
    var isRest = event.kind === "rest";
    // 整小节休止（480 ticks）归一 whole，取库自带 restWhole 悬挂横杠（标准 bar rest）。
    if (isRest && isWholeMeasureRest(event.duration)) durStr = "w";
    var parts = isRest ? null : pitchToKeyParts(event.pitch, keyName);
    var opts = { keys: isRest ? ["b/4"] : [parts.key], duration: durStr };
    if (isRest) opts.type = "r";

    var note = new VF.StaveNote(opts);
    if (event.duration.dots === 1) note.addDot(0);
    note.__drawnAccidental = null;
    note.__pitchKey = isRest ? null : parts.key;

    if (!isRest) {
      var drawnAcc = parts.accidental;
      var pitchKey = parts.key;
      if (drawnAcc) {
        // L2: 同小节同音名同记号省略；不同记号覆盖记录。
        if (altered[pitchKey] !== drawnAcc) {
          note.addModifier(0, new VF.Accidental(drawnAcc));
          note.__drawnAccidental = drawnAcc;
          altered[pitchKey] = drawnAcc;
        }
      } else if (altered[pitchKey]) {
        // L2: 此前本小节被临时改动过，回到调号自然 → 补抵消记号并清空。
        var cancel = cancelAccidental(event.pitch, keyName);
        if (cancel) {
          note.addModifier(0, new VF.Accidental(cancel));
          note.__drawnAccidental = cancel;
        }
        altered[pitchKey] = "";
      }
      if (typeof note.autoStem === "function") note.autoStem();
      var colorHex = noteColors && noteColors[event.id];
      if (colorHex) note.setKeyStyle(0, { fillStyle: colorHex, strokeStyle: colorHex });
    }

    note.eventID = event.id;
    note.eventStartTick = event.startTick;
    note.isSelected = event.id === selectedID;
    note.isPlaying = event.id === playingID;
    note.__tieForward = !isRest && event.tieForward === true;
    return note;
  }

  function render(snapshot) {
    if (!root || !Geometry || !snapshot || !snapshot.document) return;
    if (typeof Vex === "undefined" || !Vex.Flow) {
      root.innerHTML = '<div class="lick-staff-error">VexFlow library unavailable.</div>';
      return;
    }

    var VF = Vex.Flow;
    var measures = measureList(snapshot);
    var selectedID = snapshot.selectedEventID;
    var playingID = snapshot.playingEventID;
    var keyName = keyNameOf(snapshot);
    var noteColors = snapshot.noteColors || {};
    latestSnapshot = snapshot;
    // Remove only the previous VexFlow SVG; the overlay (caret/placeholder) stays.
    root.querySelectorAll("svg.lick-vex").forEach(function (node) { node.remove(); });

    if (measures.length === 0) {
      root.innerHTML = '<div class="lick-staff-error">No measures.</div>';
      return;
    }

    // ── Pass 1: 预排版——构造每小节 notes/voice，按 preCalculateMinTotalWidth 预估
    //    最小宽；小节宽随内容密度伸缩，稀疏小节不破下限，密集小节拉宽后横滚阅读。
    var prepared = measures.map(function (measure, measureIndex) {
      var events = (measure.events || []).slice().sort(function (a, b) {
        return a.startTick - b.startTick;
      });

      // L2 小节内临时记号延续/抵消表：每小节重建，跨小节不沿用。
      var altered = {};
      var notes = [];
      if (events.length === 0) {
        // Empty measure: one whole rest so the Voice is never empty.
        notes.push(buildRestNote(VF, { base: "whole", dots: 0, tuplet: "none" }));
      } else {
        events.forEach(function (event) {
          notes.push(buildEventNote(VF, event, selectedID, playingID, keyName, altered, noteColors));
        });
      }

      var voice = new VF.Voice({ num_beats: 4, beat_value: 4 });
      voice.setStrict(false);
      try {
        voice.addTickables(notes);
      } catch (tickErr) {
        console.warn("[Lick] voice tick add failed bar " + (measureIndex + 1) + ":", tickErr.message);
      }

      var minWidth = MIN_MEASURE_WIDTH;
      try {
        var probe = new VF.Formatter().joinVoices([voice]);
        minWidth = probe.preCalculateMinTotalWidth([voice]) || MIN_MEASURE_WIDTH;
      } catch (probeErr) {
        var tupletBonus = 0;
        notes.forEach(function (n) { if (n.tupletVal) tupletBonus += 15; });
        minWidth = notes.length * 28 + tupletBonus + 60;
      }
      // 首小节前缀（谱号/调号/拍号）实测计入；其余小节无前缀，沿用 40 边距。
      var prefixWidth = measureIndex === 0 ? initialPrefixWidth(keyName) : 0;
      var width = measureLayoutWidth(measureIndex, minWidth, prefixWidth);

      return { measure: measure, events: events, notes: notes, voice: voice, width: width, prefix: prefixWidth };
    });

    var widths = prepared.map(function (p) { return p.width; });
    var starts = [];
    var acc = STAFF_LEFT;
    widths.forEach(function (w, i) { starts[i] = acc; acc += w; });
    currentLayout.widths = widths;
    currentLayout.starts = starts;
    currentLayout.prefix = (prepared[0] && prepared[0].prefix) || 0;
    currentLayout.tickX = [];
    // acc 结束即末小节右边界（STAFF_LEFT + Σ小节宽）；右侧再留一个 STAFF_LEFT 边距。
    // 旧公式误减末小节宽，导致末小节被裁到画布外。
    currentLayout.totalWidth = acc + STAFF_LEFT;

    var renderer = new VF.Renderer(root, VF.Renderer.Backends.SVG);
    renderer.resize(currentLayout.totalWidth, STAFF_TOP + STAFF_HEIGHT + 20);
    var vexSvg = root.lastElementChild;
    if (vexSvg && vexSvg.tagName === "svg") vexSvg.classList.add("lick-vex");
    var ctx = renderer.getContext();

    prepared.forEach(function (p, measureIndex) {
      var measure = p.measure;
      var events = p.events;
      var notes = p.notes;
      var voice = p.voice;
      var x = starts[measureIndex];
      var measureWidth = widths[measureIndex];
      var stave = new VF.Stave(x, STAFF_TOP, measureWidth);
      if (measureIndex === 0) {
        stave.addClef("treble");
        stave.addKeySignature(keyName);
        stave.addTimeSignature("4/4");
      }
      if (measure.endBarType === "double") {
        stave.setEndBarType(VF.Barline.type.DOUBLE);
      }
      stave.setContext(ctx).draw();

      // Pre-build beams BEFORE addTickables. VexFlow only suppresses a note's
      // standalone flag once note.beam is bound; binding after voice.draw leaves
      // the already-rendered flag in the SVG. This mirrors the solo sheet's
      // makeBeams ordering (build/bind first, draw bars after voice.draw).
      var builtBeams = [];
      try {
        Geometry.beamGroups(events).forEach(function (group) {
          var beamNotes = group.map(function (i) { return notes[i]; }).filter(Boolean);
          if (beamNotes.length >= 2) {
            // Unified stem direction for the group (average line >= 3 -> down),
            // matching the solo sheet's prediction; avoids mixed stems in a beam.
            var sumLine = 0;
            beamNotes.forEach(function (n) {
              var props = n.getKeyProps()[0];
              sumLine += props ? props.line : 3;
            });
            var dir = (sumLine / beamNotes.length >= 3) ? -1 : 1;
            beamNotes.forEach(function (n) { n.setStemDirection(dir); });
            builtBeams.push(new VF.Beam(beamNotes));
          }
        });
      } catch (beamErr) {
        console.warn("[Lick] beam build failed bar " + (measureIndex + 1) + ":", beamErr.message);
      }

      // Pre-build tuplets BEFORE addTickables (mirrors the solo makeTuplets
      // ordering): attach to notes early, render brackets/numbers after
      // voice.draw. The number "3" is kept; brackets follow the library
      // default (only drawn when the group holds an un-beamed note).
      var builtTuplets = [];
      try {
        Geometry.tupletGroups(events).forEach(function (group) {
          var tupNotes = group.indices.map(function (i) { return notes[i]; }).filter(Boolean);
          if (tupNotes.length >= 2) {
            var sumLine = 0;
            tupNotes.forEach(function (n) {
              var props = n.getKeyProps()[0];
              sumLine += props ? props.line : 3;
            });
            var dir = (sumLine / tupNotes.length >= 3) ? -1 : 1;
            var actual = group.actual === 5 ? 5 : 3;
            builtTuplets.push(new VF.Tuplet(tupNotes, {
              num_notes: actual,
              notes_occupied: actual === 5 ? 4 : 2,
              location: dir
            }));
          }
        });
      } catch (tupErr) {
        console.warn("[Lick] tuplet build failed bar " + (measureIndex + 1) + ":", tupErr.message);
      }

      try {
        var formatter = new VF.Formatter().joinVoices([voice]);
        var printableWidth = measureWidth - (stave.getNoteStartX() - x) - 18;
        formatter.format([voice], Math.max(40, printableWidth));
      } catch (fmtErr) {
        console.warn("[Lick] formatter failed bar " + (measureIndex + 1) + ":", fmtErr.message);
      }

      try {
        voice.draw(ctx, stave);
      } catch (drawErr) {
        console.warn("[Lick] voice draw failed bar " + (measureIndex + 1) + ":", drawErr.message);
      }

      // Render the pre-built beams. Binding was done at build time so no
      // standalone flags survive; this only draws the beam bars.
      try {
        builtBeams.forEach(function (beam) { beam.setContext(ctx).draw(); });
      } catch (beamErr) {
        console.warn("[Lick] beam draw failed bar " + (measureIndex + 1) + ":", beamErr.message);
      }

      // Render the pre-built tuplets (binding done at build time).
      try {
        builtTuplets.forEach(function (tuplet) { tuplet.setContext(ctx).draw(); });
      } catch (tupErr) {
        console.warn("[Lick] tuplet draw failed bar " + (measureIndex + 1) + ":", tupErr.message);
      }

      // Chord labels above their anchored note; empty-beat chords fall back to
      // the beat-grid x of the chord tick (not the first note of the bar).
      var chordTargets = voice.getTickables();
      (measure.chords || []).forEach(function (chord) {
        var target = null;
        for (var ci = 0; ci < chordTargets.length; ci += 1) {
          if (chordTargets[ci].eventStartTick === chord.startTick) {
            target = chordTargets[ci];
            break;
          }
        }
        var chordX;
        if (target && typeof target.getAbsoluteX === "function") {
          chordX = target.getAbsoluteX();
        } else {
          chordX = caretX(chord.startTick);
        }
        ctx.setFont("-apple-system", 12, "normal");
        ctx.fillText(chord.symbol, chordX + 4, STAFF_TOP - 8);
      });

      // Attach event identity + selection to the drawn SVG groups.
      var drawn = voice.getTickables();
      drawn.forEach(function (tickable) {
        if (tickable.eventID) {
          // 记录已渲染事件的真实屏幕 x，供录入态末尾光标贴位；无效 x 记 null 走比例兜底。
          var ax = (typeof tickable.getAbsoluteX === "function") ? tickable.getAbsoluteX() : null;
          if (typeof ax !== "number" || !isFinite(ax) || ax < 0) ax = null;
          if (!currentLayout.tickX[measureIndex]) currentLayout.tickX[measureIndex] = [];
          currentLayout.tickX[measureIndex].push({
            eventID: tickable.eventID,
            startTick: tickable.eventStartTick,
            absoluteX: ax
          });
        }
        if (!tickable.eventID) {
          // 空小节兜底占位 rest：挂弱化类 + 默认光标；不挂 data-event-id、不进
          // tickX，天然不被选中类染色。el 取不到直接 return，不加类。
          if (tickable.__placeholder) {
            var pel = tickable.getAttribute("el") ||
              (typeof tickable.getSVGElement === "function" ? tickable.getSVGElement() : null);
            if (pel) {
              pel.classList.add("lick-rest-placeholder");
              pel.style.cursor = "default";
            }
          }
          return;
        }
        var el = tickable.getAttribute("el") ||
          (typeof tickable.getSVGElement === "function" ? tickable.getSVGElement() : null);
        if (!el) return;
        el.dataset.eventId = tickable.eventID;
        el.style.cursor = "pointer";
        if (tickable.isSelected) el.classList.add("selected");
        if (tickable.isPlaying) el.classList.add("playing");
      });
    });

    // ── Tie 连线：同小节 VF.StaveTie；相邻小节一条连续贝塞尔（参照主谱范式）。
    // 配对以 document 事件的 tieForward 指向的后继事件为准，按 eventID 对齐 note（R1）。
    try {
      var noteByID = {};
      var flatTie = [];
      prepared.forEach(function (p, mi) {
        p.notes.forEach(function (n) {
          if (n.eventID) noteByID[n.eventID] = n;
        });
        p.events.forEach(function (ev) {
          flatTie.push({ event: ev, note: noteByID[ev.id], measureIndex: mi });
        });
      });
      flatTie.forEach(function (entry, idx) {
        if (entry.event.tieForward !== true) return;
        if (idx + 1 >= flatTie.length) return;
        var start = entry.note;
        var end = flatTie[idx + 1].note;
        if (!start || !end || start.isRest() || end.isRest()) return;
        var sameBar = entry.measureIndex === flatTie[idx + 1].measureIndex;
        try {
          if (sameBar) {
            var staveTie = new VF.StaveTie({
              first_note: start,
              last_note: end,
              first_x: start.getTieRightX(),
              last_x: end.getTieLeftX(),
              yys: [start.getYs()[0], end.getYs()[0]]
            });
            staveTie.setContext(ctx).draw();
          } else {
            var yA = start.getYs()[0] - 7;
            var yB = end.getYs()[0] - 7;
            var xA = start.getTieRightX();
            var xB = end.getTieLeftX();
            var midX = (xA + xB) / 2;
            var cY1 = (yA + yB) / 2 - 8;
            var cY2 = (yA + yB) / 2 - 12;
            ctx.save();
            ctx.setFillStyle('#111111');
            ctx.beginPath();
            ctx.moveTo(xA, yA);
            ctx.quadraticCurveTo(midX, cY1, xB, yB);
            ctx.quadraticCurveTo(midX, cY2, xA, yA);
            ctx.closePath();
            ctx.fill();
            ctx.restore();
          }
        } catch (tieErr) {
          console.warn("[Lick] tie draw failed:", tieErr.message);
        }
      });
    } catch (tieOuterErr) {
      console.warn("[Lick] tie pass failed:", tieOuterErr.message);
    }

    drawOverlay(snapshot);
    followScroll(snapshot);
  }

  // ---------------------------------------------------------------------------
  // Drag session (pitch only; horizontal position is not moved in this batch)
  // ---------------------------------------------------------------------------

  function detachDragListeners(session) {
    if (session.timer) { clearTimeout(session.timer); session.timer = null; }
    if (session.safetyTimer) { clearTimeout(session.safetyTimer); session.safetyTimer = null; }
    // N4: 监听统一挂 window / 稳定捕获元素 root，detach 覆盖每一个挂载点，
    // 会话结束/复位不留 window 残留监听。
    window.removeEventListener("pointermove", handleDragPointerMove);
    window.removeEventListener("pointerup", handleDragPointerUp);
    window.removeEventListener("pointercancel", handleDragPointerCancel);
    window.removeEventListener("visibilitychange", handleDragVisibilityChange);
    window.removeEventListener("blur", handleDragBlur);
    if (root) root.removeEventListener("lostpointercapture", handleDragLostPointerCapture);
    try {
      if (root && root.hasPointerCapture(session.pointerId)) {
        root.releasePointerCapture(session.pointerId);
      }
    } catch (error) {
      // Capture may already be released by the system.
    }
  }

  function handleDragPointerMove(pointerEvent) {
    var session = dragSession;
    if (!session || pointerEvent.pointerId !== session.pointerId) return;

    var dx = pointerEvent.clientX - session.startX;
    var dy = pointerEvent.clientY - session.startY;

    // N2: pre-ready 阶段移动超小阈值：清定时器并按 canceled 复位；
    // 取消发生在 ready 之前，不吞 click（shouldSuppressClick(ready, armed) 口径不变）。
    if (!session.ready) {
      var preExceeded = Geometry.exceedsDragThreshold(
        { x: session.startX, y: session.startY },
        { x: pointerEvent.clientX, y: pointerEvent.clientY }
      );
      if (preExceeded) { finishDrag(pointerEvent, true); }
      return;
    }

    if (!session.active) {
      var exceeded = Geometry.exceedsDragThreshold(
        { x: session.startX, y: session.startY },
        { x: pointerEvent.clientX, y: pointerEvent.clientY }
      );
      // 横向为主归滑谱，不转纵向拖音（R1 防横滑误转拖音）。
      var horizontalDominant = Math.abs(dx) > Math.abs(dy);
      if (!Geometry.shouldBeginDrag(session.ready, exceeded, horizontalDominant)) {
        // 未进拖：武装保持到会话终结；横/纵让位由 JS 不转 active 体现，
        // 不在未 active 阶段逐帧解除原生武装（避免方向抖动误清 armed）。
        return;
      }
      session.active = true;
    }

    session.armed = true;
    debugLog({ stage: "drag-active", pointerId: session.pointerId,
      startX: session.startX, startY: session.startY,
      clientX: pointerEvent.clientX, clientY: pointerEvent.clientY,
      scrollLeft: root.scrollLeft, currentMidi: session.currentMidi,
      lastHapticPosition: session.lastHapticPosition });
    root.classList.add("lick-dragging");
    pointerEvent.preventDefault();
    pointerEvent.stopPropagation();

    var rect = root.getBoundingClientRect();
    var midi = Geometry.clientYToMidi(pointerEvent.clientY, rect, PITCH_OPTIONS);
    if (midi === null) return;

    if (midi !== session.currentMidi) {
      session.currentMidi = midi;
      // 触觉按线/间 diatonic 档位跨格反馈；同档内半音差不重复震动。
      var position = Geometry.midiToStaffPosition(midi);
      if (position !== session.lastHapticPosition) {
        session.lastHapticPosition = position;
        post("haptic", {});
      }
      drawDragShadow(session);
    }
  }

  function finishDrag(pointerEvent, canceled) {
    var session = dragSession;
    if (!session) return;
    if (pointerEvent && pointerEvent.pointerId !== session.pointerId) return;

    debugLog({ stage: canceled ? "drag-cancel" : "drag-finish",
      pointerId: session.pointerId, armed: session.armed, active: session.active,
      currentMidi: session.currentMidi,
      changed: session.active && session.currentMidi !== session.originalMidi });
    dragSession = null;
    if (session.timer) { clearTimeout(session.timer); session.timer = null; }
    detachDragListeners(session);
    clearDragShadow();
    root.classList.remove("lick-dragging");

    // 会话结束/取消：解除原生掩码武装（视图层标志，不进历史栈/持久化）。
    post("gestureDisarm", {});

    if (canceled) return;

    // 音高确有变化才一次性上送；中间音高不流式进 Swift。
    if (session.active && session.currentMidi !== session.originalMidi) {
      // One final intent lets the reducer validate selection, range, spelling
      // and history; intermediate pitches are not streamed into Swift.
      post("dragPitch", { eventID: session.eventID, midi: session.currentMidi });
    }
    // 只要抓住过（ready）或拖过（armed）就吞掉本次 click，避免穿透重复选中/取消；
    // 与最终是否改了音高解耦。未 ready 的短按不吞，正常走点选。
    if (Geometry.shouldSuppressClick(session.ready, session.armed)) {
      suppressNextClick = true;
      window.setTimeout(function () { suppressNextClick = false; }, 300);
    }
  }

  function handleDragPointerUp(pointerEvent) { finishDrag(pointerEvent, false); }
  function handleDragPointerCancel(pointerEvent) { finishDrag(pointerEvent, true); }

  // N4 兜底：捕获丢失 / 页面隐藏 / 失焦，按 canceled 复位会话，避免悬挂挡死后续点按。
  function handleDragLostPointerCapture(pointerEvent) {
    var session = dragSession;
    if (!session || pointerEvent.pointerId !== session.pointerId) return;
    finishDrag(pointerEvent, true);
  }
  function handleDragVisibilityChange() {
    if (!dragSession) return;
    finishDrag(null, true);
  }
  function handleDragBlur() {
    if (!dragSession) return;
    finishDrag(null, true);
  }

  function measureRectAt(clientX, rect, measureIndex) {
    return {
      left: rect.left + noteAreaLeftX(measureIndex),
      width: noteAreaWidthAt(measureIndex)
    };
  }

  if (root) {
    root.addEventListener("pointerdown", function (pointerEvent) {
      if (!Geometry || !latestSnapshot || dragSession) return;
      if (pointerEvent.button !== undefined && pointerEvent.button !== 0) return;
      // Write 态不建立改音高拖拽链路；仅 Edit 态可拖改既有音符。
      if (currentMode() !== "edit") return;

      var target = pointerEvent.target;
      if (!target || typeof target.closest !== "function") return;
      var eventNode = target.closest("[data-event-id]");
      if (!eventNode || !root.contains(eventNode)) return;

      var eventID = eventNode.dataset.eventId;
      var located = Geometry.findEvent(latestSnapshot.document, eventID);
      if (!located || !Geometry.canDragPitch(located.event)) return;

      var locatedMidi = located.event.pitch.midi;
      dragSession = {
        eventID: eventID,
        event: located.event,
        node: eventNode,
        pointerId: pointerEvent.pointerId,
        startX: pointerEvent.clientX,
        startY: pointerEvent.clientY,
        originalMidi: locatedMidi,
        currentMidi: locatedMidi,
        lastHapticPosition: Geometry.midiToStaffPosition(locatedMidi),
        active: false,
        ready: false,   // 长按定时器触发后置 true（已抓住）
        armed: false,   // 是否发生过拖拽手势（click 抑制解耦用）
        timer: null,
        safetyTimer: null
      };
      var session = dragSession;
      debugLog({ stage: "drag-session-start", pointerId: session.pointerId,
        startX: session.startX, startY: session.startY,
        clientX: pointerEvent.clientX, clientY: pointerEvent.clientY,
        scrollLeft: root.scrollLeft, currentMidi: session.currentMidi,
        ready: false, armed: false, active: false });

      // N2 安全超时：兜底悬挂，超时强制复位会话并 disarm；active 进行中不误触发。
      session.safetyTimer = window.setTimeout(function () {
        if (dragSession === session) finishDrag(null, true);
      }, DRAG_SAFETY_MS);

      session.timer = window.setTimeout(function () {
        if (dragSession === session) {
          session.ready = true;
          // arm 早于首个 pan begin：通知原生掩码进入可仲裁武装态（视图层标志）。
          post("gestureArm", {});
          debugLog({ stage: "drag-ready", pointerId: session.pointerId,
            clientX: pointerEvent.clientX, clientY: pointerEvent.clientY,
            scrollLeft: root.scrollLeft, currentMidi: session.currentMidi });
        }
      }, LONG_PRESS_MS);

      // N4: move/up/cancel/visibilitychange/blur 挂 window；lostpointercapture
      // 挂稳定捕获元素 root；捕获稳定到 root，不再挂会被 render() 替换的音符节点。
      window.addEventListener("pointermove", handleDragPointerMove);
      window.addEventListener("pointerup", handleDragPointerUp);
      window.addEventListener("pointercancel", handleDragPointerCancel);
      window.addEventListener("visibilitychange", handleDragVisibilityChange);
      window.addEventListener("blur", handleDragBlur);
      root.addEventListener("lostpointercapture", handleDragLostPointerCapture);
      try {
        root.setPointerCapture(pointerEvent.pointerId);
      } catch (error) {
        // Continue with document/bubble pointer events if capture is unavailable.
      }
    });

    root.addEventListener("click", function (clickEvent) {
      if (suppressNextClick) {
        suppressNextClick = false;
        clickEvent.stopPropagation();
        return;
      }
      if (!Geometry || !latestSnapshot) return;

      var target = clickEvent.target;
      if (!target || typeof target.closest !== "function") return;

      var eventNode = target.closest("[data-event-id]");
      if (eventNode && root.contains(eventNode)) {
        // 仅 Edit 态点选既有事件；Write 态不选中、不回传 tapEvent。
        if (currentMode() === "edit") {
          post("tapEvent", { eventID: eventNode.dataset.eventId });
        }
        return;
      }

      // Empty-staff tap (S2.2 纯定位口径 A):
      //  - noteInput: locate the caret to the nearest beat grid slot in the
      //    tapped measure; does NOT insert a note. Insertion goes through the
      //    pitch bar / Rest button at the caret. A point lying strictly inside
      //    an existing event is ruled in the reducer; JS snaps to a beat grid,
      //    not the occupy-one-note avoidance used by insertion.
      //  - edit: tapping empty staff deselects (Sibelius-style cancel); no
      //    note written, caret left untouched.
      var mode = currentMode();
      var measures = measureList(latestSnapshot);
      if (measures.length === 0) return;
      var rect = root.getBoundingClientRect();
      var measureIndex = measureIndexAtX(clickEvent.clientX, rect);
      var localX = clickEvent.clientX - rect.left - noteAreaLeftX(measureIndex);
      var localRatio = Math.max(0, Math.min(1, localX / noteAreaWidthAt(measureIndex)));
      var rawTick = measureIndex * 480 + Math.round(localRatio * 480);

      if (mode === "edit") {
        post("deselect", {});
        drawOverlay(latestSnapshot);
        return;
      }

      // Nearest quarter-note beat grid within the tapped measure; the reducer
      // snaps an inside point to the nearest legal boundary (P2 caret self-heal).
      var measureStart = measureIndex * 480;
      var beatGrid = Math.round((rawTick - measureStart) / 120) * 120;
      beatGrid = Math.max(0, Math.min(480, beatGrid));
      var locateTick = measureStart + beatGrid;
      post("locateCaret", { tick: locateTick });
      drawOverlay(latestSnapshot);
    });
  }

  window.lickReceiveSnapshot = function (payload) {
    if (typeof payload === "string") {
      try {
        render(JSON.parse(payload));
      } catch (error) {
        console.warn("[Lick] snapshot render failed:", error && error.message);
      }
    } else {
      render(payload);
    }
  };

  post("ready");
})();
