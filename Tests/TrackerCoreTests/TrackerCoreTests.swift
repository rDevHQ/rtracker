import XCTest
@testable import TrackerCore

final class TrackerCoreTests: XCTestCase {
    func testPeriodTableRoundTrip() {
        // C-1 = 856, C-2 = 428, C-3 = 214, B-3 = 113
        XCTAssertEqual(PeriodTable.period(forNoteIndex: 0), 856)
        XCTAssertEqual(PeriodTable.period(forNoteIndex: 12), 428)
        XCTAssertEqual(PeriodTable.period(forNoteIndex: 24), 214)
        XCTAssertEqual(PeriodTable.period(forNoteIndex: 35), 113)

        XCTAssertEqual(PeriodTable.noteString(forPeriod: 856), "C-1")
        XCTAssertEqual(PeriodTable.noteString(forPeriod: 428), "C-2")
        XCTAssertEqual(PeriodTable.noteString(forPeriod: 214), "C-3")
        XCTAssertEqual(PeriodTable.noteString(forPeriod: 113), "B-3")
        XCTAssertEqual(PeriodTable.noteString(forPeriod: 0), "---")
    }

    func testModCodecRoundTrip4Channel() throws {
        let original = DemoModuleFactory.makeDemoModule()
        let encoded = ModCodec.encode(original)
        let decoded = try ModCodec.decode(encoded)

        XCTAssertEqual(decoded.title, original.title)
        XCTAssertEqual(decoded.channelCount, 4)
        XCTAssertEqual(decoded.formatTag, .mk)
        XCTAssertEqual(decoded.orders, original.orders)
        XCTAssertEqual(decoded.patterns.count, original.patterns.count)
        XCTAssertEqual(decoded.patterns[0][0, 0], original.patterns[0][0, 0])
        XCTAssertEqual(decoded.patterns[1][0, 3], original.patterns[1][0, 3])
        XCTAssertEqual(decoded.samples[0].name, original.samples[0].name)
        XCTAssertEqual(decoded.samples[0].data.count, original.samples[0].data.count)
        XCTAssertEqual(decoded.samples[4].isLooped, true)
    }

    func testModCodecRoundTrip8Channel() throws {
        var mod = DemoModuleFactory.makeDemoModule()
        mod.title = "Eight Chan Test"
        mod.setChannelCount(8)
        mod.patterns[0][4, 7] = PatternCell(period: 428, sample: 4, effect: 0xC, effectParam: 0x30)

        let encoded = ModCodec.encode(mod)
        let decoded = try ModCodec.decode(encoded)

        XCTAssertEqual(decoded.channelCount, 8)
        XCTAssertEqual(decoded.formatTag, .chn8)
        XCTAssertEqual(decoded.patterns[0][4, 7], PatternCell(period: 428, sample: 4, effect: 0xC, effectParam: 0x30))
    }

    func testEngineOfflineRenderProducesAudio() {
        let mod = DemoModuleFactory.makeDemoModule()
        let engine = TrackerEngine(module: mod)
        engine.play(fromOrder: 0, patternOnly: false)

        let (left, right) = engine.renderOffline(frameCount: 4410, sampleRate: 44_100)
        let maxL = left.map { abs($0) }.max() ?? 0
        let maxR = right.map { abs($0) }.max() ?? 0

        XCTAssertGreaterThan(maxL, 0.05, "Expected audible audio on left channel")
        XCTAssertGreaterThan(maxR, 0.05, "Expected audible audio on right channel")
    }

    func testSampleDSPAndLibraryPresets() {
        var smp = Sample(id: 1, name: "Quiet", data: [0, 0, 0, 0, 10, 20, -15, 0, 0, 0])
        SampleDSP.trimSilence(&smp, threshold: 3)
        XCTAssertEqual(smp.data.count, 4)

        SampleDSP.normalize(&smp)
        let peak = smp.data.map { abs(Int($0)) }.max() ?? 0
        XCTAssertGreaterThanOrEqual(peak, 120)

        let beforeRev = smp.data
        SampleDSP.reverse(&smp)
        XCTAssertEqual(smp.data, beforeRev.reversed())

        for preset in AmigaLibraryPreset.allCases {
            let generated = preset.makeSample(slotId: 1)
            XCTAssertFalse(generated.data.isEmpty, "Preset \(preset.rawValue) should generate PCM data")
        }
    }

    func testWAVEncoderProducesValidRIFFHeader() {
        let wav = AudioExporter.encodeWAV16Stereo(left: [0.0, 0.5, -0.5, 0.0], right: [0.0, -0.5, 0.5, 0.0], sampleRate: 44_100)
        XCTAssertEqual(wav.count, 44 + 4 * 4)
        XCTAssertEqual(String(bytes: wav[0..<4], encoding: .ascii), "RIFF")
        XCTAssertEqual(String(bytes: wav[8..<12], encoding: .ascii), "WAVE")
    }

    func testBreakbeatSlicerAndSampleWAVExport() throws {
        let smp = SampleLoader.generate(waveform: .chordMinor, slotId: 1)
        let even = SampleDSP.detectSliceOffsets(data: smp.data, sliceCount: 8, transientBased: false)
        XCTAssertEqual(even.count, 8)
        XCTAssertEqual(even.first, 0)

        let trans = SampleDSP.detectSliceOffsets(data: smp.data, sliceCount: 4, transientBased: true)
        XCTAssertEqual(trans.count, 4)
        XCTAssertEqual(trans, trans.sorted())

        let tmpURL = FileManager.default.temporaryDirectory.appendingPathComponent("rtracker_test_smp.wav")
        defer { try? FileManager.default.removeItem(at: tmpURL) }
        try AudioExporter.exportSampleWAV(sample: smp, to: tmpURL)
        let exported = try Data(contentsOf: tmpURL)
        XCTAssertEqual(String(bytes: exported[0..<4], encoding: .ascii), "RIFF")
        XCTAssertEqual(exported.count, 44 + smp.data.count * 2)
    }

    func testModuleHeaderScannerIndexesModFile() throws {
        let mod = DemoModuleFactory.makeDemoModule()
        let data = ModCodec.encode(mod)
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("rtracker_lib_test_\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let fileURL = tmpDir.appendingPathComponent("mod.paula_dreams")
        try data.write(to: fileURL)

        let scanned = ModuleHeaderScanner.scanDirectory(tmpDir)
        XCTAssertEqual(scanned.count, 1)
        XCTAssertEqual(scanned[0].title, "Midnight Paula")
        XCTAssertEqual(scanned[0].format, "MOD")
        XCTAssertEqual(scanned[0].formatTag, "M.K.")
        XCTAssertEqual(scanned[0].channelCount, 4)
        XCTAssertFalse(scanned[0].sampleCredits.isEmpty)
    }

    func testPatternDelayEExAdvancesWithoutHanging() {
        var mod = DemoModuleFactory.makeDemoModule()
        var pat = Pattern(channelCount: 4, rowCount: 64)
        pat[0, 0] = PatternCell(period: 428, sample: 1, effect: 0xE, effectParam: 0xE4) // EE4 = 4 extra rows
        pat[1, 0] = PatternCell(period: 428, sample: 2, effect: 0, effectParam: 0)
        mod.patterns = [pat]
        mod.orders = [0]
        mod.initialSpeed = 4
        mod.initialBPM = 125

        let engine = TrackerEngine(module: mod)
        engine.play(fromOrder: 0, patternOnly: true, patternIndex: 0)

        // Render ~1.5 seconds (plenty for 5 row-lengths at speed 4 / 125 BPM = ~0.4s)
        _ = engine.renderOffline(frameCount: 66_150, sampleRate: 44_100)
        let t = engine.snapshotTelemetry()
        XCTAssertGreaterThan(t.row, 1, "Playback must advance past EE4 row without getting stuck")
    }

    func testModCodecDecodesEOFTruncatedModWithoutShiftingSamples() throws {
        let original = DemoModuleFactory.makeDemoModule()
        let fullData = ModCodec.encode(original)
        // Simulate a classic Amiga disk rip truncated by 4 bytes at EOF
        let truncated = fullData.dropLast(4)
        let decoded = try ModCodec.decode(Data(truncated))

        XCTAssertEqual(decoded.patterns.count, original.patterns.count)
        XCTAssertEqual(decoded.orders, original.orders)
        // First sample must remain byte-for-byte aligned (not shifted into the last pattern)
        XCTAssertEqual(decoded.samples[0].data, original.samples[0].data)
    }

    func testProTrackerLEDFilterPolarityE00OnE01Off() {
        var mod = DemoModuleFactory.makeDemoModule()
        var pat = Pattern(channelCount: 4, rowCount: 64)
        pat[0, 0] = PatternCell(period: 428, sample: 1, effect: 0xE, effectParam: 0x00) // E00 = Filter ON
        pat[1, 0] = PatternCell(period: 428, sample: 1, effect: 0xE, effectParam: 0x01) // E01 = Filter OFF
        mod.patterns = [pat]
        mod.orders = [0]
        mod.initialSpeed = 1
        mod.initialBPM = 125

        let engine = TrackerEngine(module: mod)
        engine.setLEDFilter(false)
        engine.play(fromOrder: 0, patternOnly: true, patternIndex: 0)

        // Render 1 sample to process row 0 (E00 -> ON)
        _ = engine.renderOffline(frameCount: 1, sampleRate: 44_100)
        XCTAssertTrue(engine.snapshotTelemetry().ledFilterEnabled, "E00 must enable Amiga LED filter")

        // Advance past tick 0 (882 samples at 125 BPM / 44.1kHz) to process row 1 (E01 -> OFF)
        _ = engine.renderOffline(frameCount: 1000, sampleRate: 44_100)
        XCTAssertFalse(engine.snapshotTelemetry().ledFilterEnabled, "E01 must disable Amiga LED filter")
    }
}
