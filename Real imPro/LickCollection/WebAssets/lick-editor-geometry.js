// L1b.2.2 deterministic timeline coordinate helpers.
// This module is intentionally DOM-free so it can be tested under Node.
// It only maps pointer coordinates to editor ticks/ids; Swift remains the
// authority for score validation and state transitions.
(function (root, factory) {
  "use strict";

  var api = factory();
  if (typeof module === "object" && module.exports) {
    module.exports = api;
  }
  if (root) {
    root.LickEditorGeometry = api;
  }
})(typeof globalThis !== "undefined" ? globalThis : this, function () {
  "use strict";

  var TICKS_PER_MEASURE = 480;

  // Must match LickPitch.supportedMIDIRange (practical A2–G6, MIDI 45–91).
  var MIN_MIDI = 45;
  var MAX_MIDI = 91;

  // 32nd notes use 15 ticks and 16th-note triplets use 20 ticks. Their common
  // refinement is 5 ticks (24 subdivisions per quarter note). This grid is only
  // a pointer snapping aid; the reducer/Writer still validates rhythm support.
  var COMMON_GRID_TICKS = 5;

  var DEFAULT_DRAG_THRESHOLD_PX = 4;

  function isFiniteNumber(value) {
    return typeof value === "number" && isFinite(value);
  }

  function clamp(value, lower, upper) {
    return Math.min(upper, Math.max(lower, value));
  }

  function snapTick(tick, gridTicks) {
    if (!isFiniteNumber(tick)) {
      return null;
    }
    var grid = isFiniteNumber(gridTicks) && gridTicks > 0
      ? gridTicks
      : COMMON_GRID_TICKS;
    return Math.round(tick / grid) * grid;
  }

  function measureStartTick(measureIndex) {
    if (!Number.isInteger(measureIndex) || measureIndex < 0) {
      return null;
    }
    return measureIndex * TICKS_PER_MEASURE;
  }

  function measureEndTick(measureIndex) {
    var start = measureStartTick(measureIndex);
    return start === null ? null : start + TICKS_PER_MEASURE;
  }

  function tickToMeasureRatio(tick, measureIndex) {
    var start = measureStartTick(measureIndex);
    if (start === null || !isFiniteNumber(tick)) {
      return null;
    }
    return clamp((tick - start) / TICKS_PER_MEASURE, 0, 1);
  }

  function tickToPercent(tick, measureIndex) {
    var ratio = tickToMeasureRatio(tick, measureIndex);
    return ratio === null ? null : ratio * 100;
  }

  function clientXToMeasureTick(clientX, rect, measureIndex, options) {
    var start = measureStartTick(measureIndex);
    if (start === null || !rect || !isFiniteNumber(clientX) ||
        !isFiniteNumber(rect.left) || !isFiniteNumber(rect.width) ||
        rect.width <= 0) {
      return null;
    }

    var ratio = clamp((clientX - rect.left) / rect.width, 0, 1);
    var rawTick = start + ratio * TICKS_PER_MEASURE;
    var end = start + TICKS_PER_MEASURE;
    var shouldSnap = !options || options.snap !== false;
    var grid = options && options.gridTicks;
    var tick = shouldSnap ? snapTick(rawTick, grid) : Math.round(rawTick);
    return clamp(tick, start, end);
  }

  // Boundary ownership matches LickEditorReducer.measureIndex(for:):
  // a boundary with a following measure is that next measure's start. The
  // final endpoint is displayed at the final measure's right edge.
  function caretMeasureIndex(caretTick, measureCount) {
    if (!Number.isInteger(measureCount) || measureCount <= 0 ||
        !isFiniteNumber(caretTick) || caretTick < 0) {
      return null;
    }

    var totalTicks = measureCount * TICKS_PER_MEASURE;
    if (caretTick >= totalTicks) {
      return measureCount - 1;
    }

    var index = Math.floor(caretTick / TICKS_PER_MEASURE);
    return clamp(index, 0, measureCount - 1);
  }

  function caretPercent(caretTick, measureIndex, measureCount) {
    var owner = caretMeasureIndex(caretTick, measureCount);
    if (owner === null || owner !== measureIndex) {
      return null;
    }

    if (caretTick >= measureCount * TICKS_PER_MEASURE) {
      return 100;
    }
    return tickToPercent(caretTick, measureIndex);
  }

  function resolvePitchOptions(options) {
    var minMidi = options && Number.isInteger(options.minMidi)
      ? options.minMidi
      : MIN_MIDI;
    var maxMidi = options && Number.isInteger(options.maxMidi)
      ? options.maxMidi
      : MAX_MIDI;
    if (minMidi > maxMidi) {
      return null;
    }

    var topPadding = options && isFiniteNumber(options.topPadding) && options.topPadding >= 0
      ? options.topPadding
      : 0;
    var bottomPadding = options && isFiniteNumber(options.bottomPadding) && options.bottomPadding >= 0
      ? options.bottomPadding
      : 0;

    return {
      minMidi: minMidi,
      maxMidi: maxMidi,
      topPadding: topPadding,
      bottomPadding: bottomPadding
    };
  }

  // Higher pitch is closer to the top. The returned Y is the pitch center in
  // track-local coordinates, before any event-height CSS centering transform.
  function midiToCenterY(midi, trackHeight, options) {
    var resolved = resolvePitchOptions(options);
    if (!resolved || !Number.isInteger(midi) || !isFiniteNumber(trackHeight) ||
        trackHeight <= 0) {
      return null;
    }

    var usableHeight = trackHeight - resolved.topPadding - resolved.bottomPadding;
    var span = resolved.maxMidi - resolved.minMidi;
    if (usableHeight <= 0 || span <= 0) {
      return null;
    }

    var normalized = clamp(
      (resolved.maxMidi - midi) / span,
      0,
      1
    );
    return resolved.topPadding + normalized * usableHeight;
  }

  function clientYToMidi(clientY, rect, options) {
    var resolved = resolvePitchOptions(options);
    if (!resolved || !isFiniteNumber(clientY) || !rect ||
        !isFiniteNumber(rect.top) || !isFiniteNumber(rect.height) ||
        rect.height <= 0) {
      return null;
    }

    var usableHeight = rect.height - resolved.topPadding - resolved.bottomPadding;
    var span = resolved.maxMidi - resolved.minMidi;
    if (usableHeight <= 0 || span <= 0) {
      return null;
    }

    var localY = clientY - rect.top;
    var ratio = clamp(
      (localY - resolved.topPadding) / usableHeight,
      0,
      1
    );
    var rawMidi = resolved.maxMidi - ratio * span;
    return clamp(Math.round(rawMidi), resolved.minMidi, resolved.maxMidi);
  }

  function canDragPitch(event) {
    return !!(
      event &&
      event.kind === "note" &&
      event.pitch &&
      Number.isInteger(event.pitch.midi) &&
      event.pitch.midi >= MIN_MIDI &&
      event.pitch.midi <= MAX_MIDI
    );
  }

  function exceedsDragThreshold(startPoint, currentPoint, thresholdPx) {
    if (!startPoint || !currentPoint ||
        !isFiniteNumber(startPoint.x) || !isFiniteNumber(startPoint.y) ||
        !isFiniteNumber(currentPoint.x) || !isFiniteNumber(currentPoint.y)) {
      return false;
    }

    var threshold = isFiniteNumber(thresholdPx) && thresholdPx >= 0
      ? thresholdPx
      : DEFAULT_DRAG_THRESHOLD_PX;
    var dx = currentPoint.x - startPoint.x;
    var dy = currentPoint.y - startPoint.y;
    return Math.sqrt(dx * dx + dy * dy) > threshold;
  }

  // 长按确认后是否进入拖音：必须已 ready、位移超阈值，且位移以纵向为主
  // （横向为主归滑谱，不转拖音）。未 ready 即使超阈值也不进入拖动。
  function shouldBeginDrag(ready, exceededThreshold, horizontalDominant) {
    return !!ready && !!exceededThreshold && !horizontalDominant;
  }

  // 是否吞掉本次点击：抓住过（ready）或拖过（armed）即吞，与最终是否改音高解耦；
  // 未 ready 的短按不吞。
  function shouldSuppressClick(ready, armed) {
    return !!ready || !!armed;
  }

  function findEvent(document, eventID) {
    if (!document || !document.score || !Array.isArray(document.score.measures) ||
        typeof eventID !== "string" || eventID.length === 0) {
      return null;
    }

    var measures = document.score.measures;
    for (var measureIndex = 0; measureIndex < measures.length; measureIndex += 1) {
      var measure = measures[measureIndex];
      var events = measure && Array.isArray(measure.events) ? measure.events : [];
      for (var eventIndex = 0; eventIndex < events.length; eventIndex += 1) {
        var event = events[eventIndex];
        if (event && event.id === eventID) {
          return {
            measureIndex: measureIndex,
            eventIndex: eventIndex,
            event: event
          };
        }
      }
    }
    return null;
  }

  function timelineEventByID(timelineEvents, eventID) {
    if (!Array.isArray(timelineEvents) || typeof eventID !== "string") {
      return null;
    }
    for (var index = 0; index < timelineEvents.length; index += 1) {
      var item = timelineEvents[index];
      if (item && item.eventID === eventID) {
        return item;
      }
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // L2-D staff-position <-> pitch pure functions (DOM-free, Node-testable).
  // Spelling mirrors LickPitch.swift sharp/flat/natural tables and key-fifths
  // system. JS spelling is preview-only; the reducer / LickPitch remains the
  // authoritative validation and spelling gate.
  // ---------------------------------------------------------------------------

  var NATURAL_SEMITONE = { C: 0, D: 2, E: 4, F: 5, G: 7, A: 9, B: 11 };
  var NATURAL_STEPS = ["C", "D", "E", "F", "G", "A", "B"];

  // Mirrors LickPitch.sharpSpelling / flatSpelling / naturalSpelling.
  var SHARP_SPELLING = {
    0: ["C", 0], 1: ["C", 1], 2: ["D", 0], 3: ["D", 1],
    4: ["E", 0], 5: ["F", 0], 6: ["F", 1], 7: ["G", 0],
    8: ["G", 1], 9: ["A", 0], 10: ["A", 1], 11: ["B", 0]
  };
  var FLAT_SPELLING = {
    0: ["C", 0], 1: ["D", -1], 2: ["D", 0], 3: ["E", -1],
    4: ["E", 0], 5: ["F", 0], 6: ["G", -1], 7: ["G", 0],
    8: ["A", -1], 9: ["A", 0], 10: ["B", -1], 11: ["B", 0]
  };
  var NATURAL_SPELLING = { 0: "C", 2: "D", 4: "E", 5: "F", 7: "G", 9: "A", 11: "B" };

  // E4 (MIDI 64) sits on the bottom treble line = position 0. Each diatonic
  // step moves up one line or space; position 8 is the top line F5.
  var BASE_POSITION_STEP_INDEX = 2; // E index in NATURAL_STEPS
  var BASE_OCTAVE = 4;

  // Diatonic position -> natural (step, octave, midi), no accidental applied.
  function naturalAtPosition(position) {
    if (!Number.isInteger(position)) return null;
    var sum = BASE_POSITION_STEP_INDEX + position;
    var idx = ((sum % 7) + 7) % 7;
    var octave = BASE_OCTAVE + Math.floor(sum / 7);
    var step = NATURAL_STEPS[idx];
    var midi = (octave + 1) * 12 + NATURAL_SEMITONE[step];
    return { step: step, octave: octave, midi: midi };
  }

  // MIDI -> diatonic staff position, inverse of naturalAtPosition.
  // Black keys resolve to the lower adjacent natural (C#->C, D#->D, F#->F,
  // G#->G, A#->A) per D1; this only drives haptic/feedback grid placement,
  // never the sent midi, shadow y, or label spelling. Out of MIN/MAX range
  // returns null (no NaN / negative position).
  function midiToStaffPosition(midi) {
    if (!Number.isInteger(midi) || midi < MIN_MIDI || midi > MAX_MIDI) return null;
    var position = null;
    for (var p = -32; p <= 40; p += 1) {
      var nat = naturalAtPosition(p);
      if (!nat) continue;
      if (nat.midi <= midi) position = p;
    }
    return position;
  }

  // Spell a midi against key fifths + optional explicit accidental.
  // Returns null on invalid input or black-key natural; outOfRange flags the
  // P1 envelope without clipping the midi value.
  function spellMidi(midi, fifths, accidental) {
    if (!Number.isInteger(midi) || midi < 0 || midi > 127) return null;
    var outOfRange = midi < MIN_MIDI || midi > MAX_MIDI;
    var pc = ((midi % 12) + 12) % 12;
    var acc = accidental || null;
    var spelling;

    if (acc === "sharp") {
      spelling = SHARP_SPELLING[pc];
    } else if (acc === "flat") {
      spelling = FLAT_SPELLING[pc];
    } else if (acc === "natural") {
      var nat = NATURAL_SPELLING[pc];
      if (!nat) return null; // black-key natural rejected, mirrors Swift
      spelling = [nat, 0];
    } else {
      spelling = (typeof fifths === "number" && fifths < 0)
        ? FLAT_SPELLING[pc]
        : SHARP_SPELLING[pc];
    }
    if (!spelling) return null;

    var step = spelling[0];
    var alter = spelling[1];
    var naturalBase = NATURAL_SEMITONE[step];
    var octave = Math.floor((midi - naturalBase - alter) / 12) - 1;
    var recomputed = (octave + 1) * 12 + naturalBase + alter;
    if (recomputed !== midi) return null;

    return {
      midi: midi,
      step: step,
      alter: alter,
      octave: octave,
      accidental: acc,
      outOfRange: outOfRange
    };
  }

  // Pixel Y -> integer diatonic staff position. staffTop/staffBottom are
  // track-local Y coordinates of the top/bottom treble lines.
  function pixelYToStaffPosition(clientY, rect, options) {
    if (!isFiniteNumber(clientY) || !rect ||
        !isFiniteNumber(rect.top) || !isFiniteNumber(rect.height) ||
        rect.height <= 0) {
      return null;
    }
    var staffTop = options && isFiniteNumber(options.staffTop)
      ? options.staffTop
      : 0;
    var staffBottom = options && isFiniteNumber(options.staffBottom)
      ? options.staffBottom
      : rect.height;
    if (staffBottom <= staffTop) return null;
    var stepGap = (staffBottom - staffTop) / 8;
    var localY = clientY - rect.top;
    return Math.round((staffBottom - localY) / stepGap);
  }

  // Snap a tapped position to the nearest legal beat slot for the selected
  // duration. Legal = inside the measure, the whole duration fits, and it does
  // not overlap an existing note. A candidate landing exactly on an existing
  // note's start is allowed: the reducer's P2 step-write covers that same-start
  // event (one undo frame), rather than rejecting it.
  // Pure / DOM-free: noteIntervals are plain {start, end} note intervals.
  function snapToLegalSlot(clickTick, measureIndex, durationTicks, noteIntervals, options) {
    if (!Number.isInteger(measureIndex) || measureIndex < 0 ||
        !Number.isInteger(durationTicks) || durationTicks <= 0 ||
        !isFiniteNumber(clickTick)) {
      return null;
    }
    var start = measureIndex * TICKS_PER_MEASURE;
    var end = start + TICKS_PER_MEASURE;
    var maxStart = end - durationTicks;
    if (maxStart < start) return null;

    var grid = options && Number.isInteger(options.gridTicks) && options.gridTicks > 0
      ? options.gridTicks
      : Math.min(120, durationTicks);

    var intervals = Array.isArray(noteIntervals) ? noteIntervals : [];

    // Candidate starts: the equal-distance grid plus the duration-divisible
    // grid (0, d, 2d, …). The latter keeps dotted / tuplet starts on their
    // own beat points instead of snapping to a coarser quarter grid.
    var maxOffset = TICKS_PER_MEASURE - durationTicks;
    var candidateSet = {};
    for (var g = 0; g <= maxOffset; g += grid) candidateSet[g] = true;
    for (var d = 0; d <= maxOffset; d += durationTicks) candidateSet[d] = true;
    var candidates = Object.keys(candidateSet).map(Number);

    var clickOffset = clickTick - start;
    candidates.sort(function (a, b) {
      return Math.abs(a - clickOffset) - Math.abs(b - clickOffset);
    });

    for (var i = 0; i < candidates.length; i += 1) {
      var cand = start + candidates[i];
      var conflict = intervals.some(function (note) {
        if (cand === note.start) return false; // same-start: reducer P2 covers
        return cand < note.end && cand + durationTicks > note.start;
      });
      if (!conflict) return cand;
    }
    return null;
  }

  // Beat-aligned beam grouping for beamed note display.
  //
  // Beamable: a pitched note whose base duration is shorter than a quarter
  // (eighth / sixteenth / thirty-second). Rests, whole/half/quarter notes, and
  // a beat boundary break the group. A group needs at least two notes to beam;
  // a lone short note keeps its flag. Pure / DOM-free: events carry plain
  // startTick/kind/pitch/duration fields.
  function beamGroups(events) {
    if (!Array.isArray(events)) return [];
    var BEAMABLE = { eighth: true, sixteenth: true, thirtySecond: true };
    var BEAT_TICKS = TICKS_PER_MEASURE / 4;
    var groups = [];
    var current = [];
    var currentBeat = null;

    function flush() {
      if (current.length >= 2) groups.push(current.slice());
      current = [];
      currentBeat = null;
    }

    events.forEach(function (ev, idx) {
      if (!ev) { flush(); return; }
      var beat = Math.floor((ev.startTick || 0) / BEAT_TICKS);
      var duration = ev.duration || {};
      var beamable = ev.kind === "note" && ev.pitch &&
        BEAMABLE[duration.base] === true;
      if (!beamable) { flush(); return; }
      if (current.length > 0 && beat !== currentBeat) flush();
      current.push(idx);
      currentBeat = beat;
    });
    flush();
    return groups;
  }

  // Consecutive events of the same tuplet type form one group. A rest may stay
  // inside the group as a member (it carries no tuplet marking itself); only a
  // non-tuplet event or a different tuplet type breaks the group. A group needs
  // at least two members. Each group carries its actual count (triplet 3 /
  // quintuplet 5). Pure / DOM-free: events carry plain fields.
  function tupletGroups(events) {
    if (!Array.isArray(events)) return [];
    var groups = [];
    var current = [];
    var currentType = null;

    function flush() {
      if (current.length >= 2) {
        var actual = currentType === "quintuplet" ? 5 : 3;
        groups.push({ indices: current.slice(), actual: actual });
      }
      current = [];
      currentType = null;
    }

    events.forEach(function (ev, idx) {
      if (!ev) { flush(); return; }
      var duration = ev.duration || {};
      var tup = duration.tuplet;
      var type = (tup === "triplet" || tup === "quintuplet") ? tup : null;
      if (type === null) { flush(); return; }
      if (current.length > 0 && type !== currentType) { flush(); return; }
      current.push(idx);
      currentType = type;
    });
    flush();
    return groups;
  }

  return {
    TICKS_PER_MEASURE: TICKS_PER_MEASURE,
    COMMON_GRID_TICKS: COMMON_GRID_TICKS,
    MIN_MIDI: MIN_MIDI,
    MAX_MIDI: MAX_MIDI,
    DEFAULT_DRAG_THRESHOLD_PX: DEFAULT_DRAG_THRESHOLD_PX,
    clamp: clamp,
    snapTick: snapTick,
    measureStartTick: measureStartTick,
    measureEndTick: measureEndTick,
    tickToMeasureRatio: tickToMeasureRatio,
    tickToPercent: tickToPercent,
    clientXToMeasureTick: clientXToMeasureTick,
    caretMeasureIndex: caretMeasureIndex,
    caretPercent: caretPercent,
    midiToCenterY: midiToCenterY,
    clientYToMidi: clientYToMidi,
    canDragPitch: canDragPitch,
    exceedsDragThreshold: exceedsDragThreshold,
    shouldBeginDrag: shouldBeginDrag,
    shouldSuppressClick: shouldSuppressClick,
    findEvent: findEvent,
    timelineEventByID: timelineEventByID,
    naturalAtPosition: naturalAtPosition,
    midiToStaffPosition: midiToStaffPosition,
    spellMidi: spellMidi,
    pixelYToStaffPosition: pixelYToStaffPosition,
    snapToLegalSlot: snapToLegalSlot,
    beamGroups: beamGroups,
    tupletGroups: tupletGroups
  };
});
