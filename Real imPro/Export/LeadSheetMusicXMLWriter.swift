import Foundation

/// [M-E1b] 把切片后的 lead sheet 模型写为单声部 MusicXML 4.0 partwise。
///
/// 口径：
/// - divisions=120；只在首小节写全局 key/time/clef（混合拍号仅警告，不逐小节还原）；
/// - 和弦挂在原子前；未知和弦用 `<kind text="原文">other</kind>`（属性已转义）；
/// - 切片/分解产生的同音原子用 `<tie>` + `<tied>` 连接；grace 不占时长、仅挂首原子；
/// - 连音以 `<time-modification>` 为正确性来源；一期不保守重建 `<tuplet>` 括号，
///   交由记谱软件按比例自动成组（见 v3 裁定 §3.3）。
enum LeadSheetMusicXMLWriter {
    static func write(models: [LeadSheetMeasureModel],
                      title: String,
                      composer: String,
                      fifths: Int,
                      meter: LeadSheetSupport.Meter) -> String {
        let safeTitle = LeadSheetSupport.escape(title.isEmpty ? "Untitled" : title)
        let safeComposer = LeadSheetSupport.escape(composer.isEmpty ? "Unknown" : composer)

        var xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE score-partwise PUBLIC "-//Recordare//DTD MusicXML 4.0 Partwise//EN" "http://www.musicxml.org/dtds/partwise.dtd">
        <score-partwise version="4.0">
          <work>
            <work-title>\(safeTitle)</work-title>
          </work>
          <identification>
            <creator type="composer">\(safeComposer)</creator>
          </identification>
          <part-list>
            <score-part id="P1">
              <part-name>Lead</part-name>
            </score-part>
          </part-list>
          <part id="P1">

        """

        for model in models {
            xml += writeMeasure(model, fifths: fifths, meter: meter)
        }

        xml += """
          </part>
        </score-partwise>
        """
        return xml
    }

    // MARK: - Measure

    private static func writeMeasure(_ measure: LeadSheetMeasureModel,
                                     fifths: Int,
                                     meter: LeadSheetSupport.Meter) -> String {
        var xml = "    <measure number=\"\(measure.number)\">\n"

        if measure.index == 0 {
            xml += """
                  <attributes>
                    <divisions>\(LeadSheetSupport.divisions)</divisions>
                    <key>
                      <fifths>\(fifths)</fifths>
                    </key>
                    <time>
                      <beats>\(meter.beats)</beats>
                      <beat-type>\(meter.beatType)</beat-type>
                    </time>
                    <clef>
                      <sign>G</sign>
                      <line>2</line>
                    </clef>
                  </attributes>

            """
        }

        if let section = measure.sectionName?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !section.isEmpty {
            xml += """
                  <direction placement="above">
                    <direction-type>
                      <rehearsal>\(LeadSheetSupport.escape(section))</rehearsal>
                    </direction-type>
                  </direction>

            """
        }

        for atom in measure.atoms {
            // 倚音不占逻辑时长，位于主音之前。
            for grace in atom.grace {
                xml += graceNoteXML(grace)
            }
            if let harmony = atom.harmony {
                xml += harmonyXML(harmony)
            }
            xml += noteXML(atom)
        }

        xml += "    </measure>\n"
        return xml
    }

    // MARK: - Harmony

    private static func harmonyXML(_ chord: LeadSheetChordSymbol.Model) -> String {
        var xml = """
              <harmony>
                <root>
                  <root-step>\(chord.rootStep)</root-step>
                  <root-alter>\(chord.rootAlter)</root-alter>
                </root>

        """

        if let knownKind = chord.kind {
            xml += "        <kind>\(knownKind)</kind>\n"
        } else {
            let original = LeadSheetSupport.escape(chord.unknownText ?? chord.original)
            xml += "        <kind text=\"\(original)\">other</kind>\n"
        }

        if let bass = chord.bass {
            xml += """
                    <bass>
                      <bass-step>\(bass.step)</bass-step>
                      <bass-alter>\(bass.alter)</bass-alter>
                    </bass>

            """
        }

        xml += "      </harmony>\n"
        return xml
    }

    // MARK: - Note

    private static func pitchXML(_ pitch: LeadSheetSupport.Pitch, indent: String) -> String {
        """
        \(indent)<pitch>
        \(indent)  <step>\(pitch.step)</step>
        \(indent)  <alter>\(pitch.alter)</alter>
        \(indent)  <octave>\(pitch.octave)</octave>
        \(indent)</pitch>

        """
    }

    private static func graceNoteXML(_ grace: LeadSheetGrace) -> String {
        var xml = "      <note>\n"
        xml += "        <grace/>\n"
        xml += pitchXML(grace.pitch, indent: "        ")
        if let type = grace.musicType {
            xml += "        <type>\(type)</type>\n"
        }
        xml += "      </note>\n"
        return xml
    }

    private static func noteXML(_ atom: LeadSheetAtom) -> String {
        var xml = "      <note>\n"

        switch atom.kind {
        case .rest:
            xml += "        <rest/>\n"
        case .pitched(let pitch):
            xml += pitchXML(pitch, indent: "        ")
        }

        xml += "        <duration>\(atom.slots)</duration>\n"

        // <tie> 是 <note> 直接子元素，位于 duration 后、type 前。
        // 中间原子可能同时是前一 tie 的 stop 与后一 tie 的 start。
        if atom.tieIn {
            xml += "        <tie type=\"stop\" number=\"1\"/>\n"
        }
        if atom.tieOut {
            xml += "        <tie type=\"start\" number=\"1\"/>\n"
        }

        if let type = atom.musicType {
            xml += "        <type>\(type)</type>\n"
        }
        for _ in 0..<atom.dots {
            xml += "        <dot/>\n"
        }

        if let actual = atom.actualNotes, let normal = atom.normalNotes {
            xml += """
                    <time-modification>
                      <actual-notes>\(actual)</actual-notes>
                      <normal-notes>\(normal)</normal-notes>
                    </time-modification>

            """
        }

        if atom.tieIn || atom.tieOut {
            var lines: [String] = []
            if atom.tieIn {
                lines.append("          <tied type=\"stop\" number=\"1\"/>")
            }
            if atom.tieOut {
                lines.append("          <tied type=\"start\" number=\"1\"/>")
            }
            xml += "        <notations>\n"
            xml += lines.joined(separator: "\n") + "\n"
            xml += "        </notations>\n"
        }

        xml += "      </note>\n"
        return xml
    }
}
