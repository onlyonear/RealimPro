import Foundation

/// [M-E1b] 导出编排门面：调号 → 拍号 → 切片 → 写 XML → 回环自检。
/// 从 Writer 拆出，使 Writer 只负责记谱序列化，也便于离线 harness 直接驱动。
enum LeadSheetMusicXMLExporter {
    struct Result {
        let data: Data
        let report: LeadSheetExportReport
    }

    static func export(
        measures: [GeneratedMeasure],
        title: String,
        composer: String,
        selectedKey: String,
        songTimeSignature: String?,
        songMixedMeter: Bool,
        passes: Int,
        usedWorkerCache: Bool
    ) throws -> Result {
        let fifths = try LeadSheetSupport.fifths(for: selectedKey)
        let meter = LeadSheetSupport.meter(
            songTimeSignature: songTimeSignature,
            songMixedMeter: songMixedMeter,
            measures: measures
        )

        let (models, slicedReport) = try LeadSheetSlicer.slice(measures)
        var report = slicedReport
        report.passes = passes
        report.usedWorkerCache = usedWorkerCache
        if let meterWarning = meter.warning {
            report.warnings.append(meterWarning)
        }

        let xml = LeadSheetMusicXMLWriter.write(
            models: models,
            title: title,
            composer: composer,
            fifths: fifths,
            meter: meter
        )
        let data = Data(xml.utf8)

        // 粗回环：解析器无错误、小节数一致、确实写了和弦时能读回 harmony。
        try LeadSheetValidator.validate(
            data: data,
            expectedMeasures: models.count,
            wroteHarmony: report.harmonyCount > 0
        )

        return Result(data: data, report: report)
    }
}
