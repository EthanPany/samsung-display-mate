import XCTest
@testable import DisplayMateCore

final class CoreTests: XCTestCase {
    func testPairingOmitsParams() throws {
        let json = try JSONSerialization.jsonObject(with: RPC.body(method: "createAccessToken", token: nil)) as! [String: Any]
        XCTAssertNil(json["params"])
    }
    func testTokenGoesInParams() throws {
        let json = try JSONSerialization.jsonObject(with: RPC.body(method: "backlightControl", token: "t", params: ["backlight": .int(5)])) as! [String: Any]
        let p = json["params"] as! [String: Any]
        XCTAssertEqual(p["AccessToken"] as? String, "t")
        XCTAssertEqual(p["backlight"] as? Int, 5)
    }
    func testParseRealResponses() throws {
        let ok = #"{"jsonrpc":"2.0","id":"1","result":{"backlight":25}}"#
        XCTAssertEqual(try RPC.parse(Data(ok.utf8))["backlight"], .int(25))
        let flat = #"{"code":-32700,"message":"Parse error"}"#
        XCTAssertThrowsError(try RPC.parse(Data(flat.utf8))) { XCTAssertEqual($0 as? IPControlError, .unauthorized) }
        let missing = #"{"jsonrpc":"2.0","error":{"code":-32601,"message":"Method not found"}}"#
        XCTAssertThrowsError(try RPC.parse(Data(missing.utf8))) { XCTAssertEqual($0 as? IPControlError, .unsupported) }
        let refused = #"{"error":{"code":-32002,"message":"Server error","data":"Failed"}}"#
        XCTAssertThrowsError(try RPC.parse(Data(refused.utf8))) { XCTAssertEqual($0 as? IPControlError, .rejected("Server error")) }
    }
    func testBonjourParsing() {
        XCTAssertEqual(Bonjour.host(fromServiceEndpoint: "http://192.0.2.10:8001/api/v2/"), "192.0.2.10")
        XCTAssertEqual(Bonjour.friendlyName("32&quot; Odyssey OLED G8"), "32\" Odyssey OLED G8")
    }
    func testSchedulePhases() {
        var s = Schedule()
        XCTAssertEqual(s.phase(atMinute: 12 * 60), .day)
        XCTAssertEqual(s.phase(atMinute: 21 * 60), .night)
        XCTAssertEqual(s.phase(atMinute: 3 * 60), .night)
        s.dayStartMinute = 22 * 60; s.nightStartMinute = 6 * 60
        XCTAssertEqual(s.phase(atMinute: 23 * 60), .day)
        XCTAssertEqual(s.phase(atMinute: 12 * 60), .night)
    }
    func testBrightnessStepsLikeMacOS() {
        XCTAssertEqual(KeyStep.brightness(50, up: false, fine: false, in: 0...50), 48)
        XCTAssertEqual(KeyStep.brightness(48, up: true, fine: false, in: 0...50), 50)
        XCTAssertEqual(KeyStep.brightness(25, up: true, fine: false, in: 0...50), 27)
        XCTAssertEqual(KeyStep.brightness(1, up: false, fine: false, in: 0...50), 0)
        XCTAssertEqual(KeyStep.brightness(5, up: true, fine: true, in: 0...50), 6)
    }
    func testVolumeStepClamps() {
        XCTAssertEqual(KeyStep.volume(98, up: true, step: 8, in: 0...100), 100)
        XCTAssertEqual(KeyStep.volume(3, up: false, step: 8, in: 0...100), 0)
        XCTAssertEqual(KeyStep.volume(9, up: true, step: 1, in: 0...100), 10)
    }
    func testSlowTurnsStayAtOne() {
        var k = KnobAccelerator()
        for i in 0..<10 { XCTAssertEqual(k.step(up: true, at: Double(i) * 0.4), 1) }
    }
    func testNormalTurningStaysPrecise() {
        var k = KnobAccelerator()
        for i in 0..<40 { XCTAssertEqual(k.step(up: true, at: Double(i) * 0.1), 1) }
    }
    func testShortQuickBurstDoesNotJump() {
        var k = KnobAccelerator()
        let steps = (0..<4).map { k.step(up: true, at: Double($0) * 0.05) }
        XCTAssertEqual(steps, [1, 1, 1, 1])
    }
    func testSpinningBuildsUpToEight() {
        var k = KnobAccelerator()
        let steps = (0..<24).map { k.step(up: true, at: Double($0) * 0.02) }
        XCTAssertEqual(steps.first, 1)
        XCTAssertEqual(steps.last, 8)
        XCTAssertEqual(steps, steps.sorted())
    }
    func testReversingOrPausingStartsOver() {
        var k = KnobAccelerator()
        var t = 0.0
        for _ in 0..<10 { _ = k.step(up: true, at: t); t += 0.03 }
        XCTAssertEqual(k.step(up: false, at: t), 1)
        for _ in 0..<10 { t += 0.03; _ = k.step(up: false, at: t) }
        XCTAssertEqual(k.step(up: false, at: t + 1), 1)
    }
    func testOlderSavedSettingsKeepTheirPairing() throws {
        let old = #"{"monitors":[{"id":"a","name":"M","host":"192.0.2.10"}],"volumeStep":2,"handleKeys":false}"#
        let s = try JSONDecoder().decode(AppSettings.self, from: Data(old.utf8))
        XCTAssertEqual(s.monitors.first?.id, "a")
        XCTAssertFalse(s.handleKeys)
        XCTAssertTrue(s.showHUD)
    }
    func testQueueKeepsOnlyNewestValue() async throws {
        final class Box: @unchecked Sendable { let l = NSLock(); var v: [Int] = []; func add(_ i: Int) { l.withLock { v.append(i) } } }
        let box = Box()
        let q = LatestValueQueue<String, Int> { _, v in
            try? await Task.sleep(for: .milliseconds(40)); box.add(v)
        }
        for i in 0..<20 { await q.submit("a", i) }
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(box.v.last, 19)
        XCTAssertLessThan(box.v.count, 4)
    }
    func testSettingsSurviveEncoding() throws {
        var s = AppSettings(); s.showHUD = false
        let d = UserDefaults(suiteName: "test-\(UUID())")!
        s.save(d)
        XCTAssertEqual(AppSettings.load(d), s)
    }

    func testBrightnessScaleWidensOnlyWhenNeeded() {
        XCTAssertNil(Scale.brightnessMax(current: nil, observed: 42))
        XCTAssertEqual(Scale.brightnessMax(current: nil, observed: 80), 100)
        XCTAssertEqual(Scale.brightnessMax(current: 20, observed: 35), 50)
        XCTAssertEqual(Scale.brightnessMax(current: 100, observed: 10), 100)
    }

    func testPercentConversion() {
        XCTAssertEqual(Scale.fromPercent(30, max: 50), 15)
        XCTAssertEqual(Scale.fromPercent(30, max: 100), 30)
        XCTAssertEqual(Scale.toPercent(25, max: 50), 50)
        XCTAssertEqual(Scale.widened(0...50, toInclude: 80), 0...80)
        XCTAssertEqual(Scale.widened(-5...5, toInclude: nil), -5...5)
    }

    func testOldPresetsMigrateToPercent() throws {
        let old = #"{"name":"Night","symbol":"moon","backlight":15,"contrast":50,"colorTone":"Warm2","soundMode":"Amplify"}"#
        let p = try JSONDecoder().decode(Preset.self, from: Data(old.utf8))
        XCTAssertEqual(p.brightness, 30)
        let again = try JSONDecoder().decode(Preset.self, from: JSONEncoder().encode(p))
        XCTAssertEqual(again, p)
    }
    func testBrightnessSyncMapping() {
        var s = BrightnessSync()
        XCTAssertEqual(s.target(forMac: 0, in: 0...50), 0)
        XCTAssertEqual(s.target(forMac: 0.5, in: 0...50), 25)
        XCTAssertEqual(s.target(forMac: 1, in: 0...50), 50)
        s.offset = 10
        XCTAssertEqual(s.target(forMac: 0, in: 0...50), 5)
        XCTAssertEqual(s.target(forMac: 0.5, in: 0...50), 28)
        XCTAssertEqual(s.target(forMac: 1, in: 0...50), 50)
        s.offset = -20
        XCTAssertEqual(s.target(forMac: 0.1, in: 0...50), 4)
        XCTAssertEqual(s.target(forMac: 1, in: 0...50), 40)
        // Even at the largest offset, every key step on a bright Mac still moves the monitor.
        s.offset = 50
        XCTAssertLessThan(s.target(forMac: 15.0 / 16, in: 0...50), s.target(forMac: 1, in: 0...50))
    }
    func testBrightnessRampReachesTarget() {
        var v = 0, steps = 0
        while v != 50 { let n = BrightnessSync.rampStep(from: v, to: 50); XCTAssertGreaterThan(n, v); XCTAssertLessThanOrEqual(n, 50); v = n; steps += 1 }
        XCTAssertLessThan(steps, 30)
        XCTAssertEqual(BrightnessSync.rampStep(from: 20, to: 19), 19)
        XCTAssertEqual(BrightnessSync.rampStep(from: 7, to: 7), 7)
    }
    func testMacBrightnessKeySteps() {
        XCTAssertEqual(BrightnessSync.macStep(0.37, up: true, fine: false), 7.0 / 16)
        XCTAssertEqual(BrightnessSync.macStep(0.37, up: false, fine: false), 5.0 / 16)
        XCTAssertEqual(BrightnessSync.macStep(1, up: true, fine: false), 1)
        XCTAssertEqual(BrightnessSync.macStep(0, up: false, fine: true), 0)
        XCTAssertEqual(BrightnessSync.macStep(0.5, up: true, fine: true), 33.0 / 64)
    }
    func testOldSettingsDecodeWithoutSync() throws {
        let s = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"handleKeys":false}"#.utf8))
        XCTAssertFalse(s.handleKeys)
        XCTAssertEqual(s.brightnessSync, BrightnessSync())
    }
}
