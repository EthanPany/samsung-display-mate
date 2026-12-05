import AppKit
import CoreGraphics
import DisplayMateCore
import OSLog

private let log = Logger(subsystem: "com.ethanpan.SamsungDisplayMate", category: "sync")

/// Reads the brightness of the Mac's built-in display. Covers keys, the Touch Bar, Control Center
/// and automatic brightness alike, because they all end up changing the same value.
/// Uses private macOS functions, looked up at run time so a missing one only turns the feature off.
enum MacBrightness {
    private typealias GetFloat = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias GetDouble = @convention(c) (CGDirectDisplayID) -> Double
    private typealias SetFloat = @convention(c) (CGDirectDisplayID, Float) -> Int32

    nonisolated(unsafe) private static let displayServices = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)
    nonisolated(unsafe) private static let coreDisplay = dlopen("/System/Library/Frameworks/CoreDisplay.framework/CoreDisplay", RTLD_LAZY)

    private static let getBrightness: GetFloat? = displayServices
        .flatMap { dlsym($0, "DisplayServicesGetBrightness") }
        .map { unsafeBitCast($0, to: GetFloat.self) }
    private static let setBrightness: SetFloat? = displayServices
        .flatMap { dlsym($0, "DisplayServicesSetBrightness") }
        .map { unsafeBitCast($0, to: SetFloat.self) }
    /// Tells macOS the level changed, so Control Center's slider moves along.
    private static let brightnessChanged: SetFloat? = displayServices
        .flatMap { dlsym($0, "DisplayServicesBrightnessChanged") }
        .map { unsafeBitCast($0, to: SetFloat.self) }
    private static let getUserBrightness: GetDouble? = coreDisplay
        .flatMap { dlsym($0, "CoreDisplay_Display_GetUserBrightness") }
        .map { unsafeBitCast($0, to: GetDouble.self) }

    static var builtInDisplay: CGDirectDisplayID? {
        Displays.online().first { CGDisplayIsBuiltin($0.id) != 0 }?.id
    }

    /// Sets the built-in display to 0...1. Returns false when that isn't possible.
    @discardableResult static func set(_ level: Double) -> Bool {
        guard let id = builtInDisplay, let setBrightness else { return false }
        let value = Float(min(max(level, 0), 1))
        guard setBrightness(id, value) == 0 else { return false }
        _ = brightnessChanged?(id, value)
        return true
    }

    /// 0...1, or nil when there's no built-in display or macOS won't say.
    static func level() -> Double? {
        guard let id = builtInDisplay else { return nil }
        if let getBrightness {
            var value: Float = 0
            if getBrightness(id, &value) == 0, value.isFinite { return Double(min(max(value, 0), 1)) }
        }
        if let getUserBrightness {
            let value = getUserBrightness(id)
            if value.isFinite, (0...1).contains(value) { return value }
        }
        return nil
    }
}

/// Reports whether Night Shift is currently on, using CoreBrightness's private client.
@MainActor enum NightShift {
    private static let client: NSObject? = {
        guard dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_LAZY) != nil,
              let cls = NSClassFromString("CBBlueLightClient") as? NSObject.Type else { return nil }
        return cls.init()
    }()

    static var isActive: Bool? {
        let selector = NSSelectorFromString("getBlueLightStatus:")
        guard let client, client.responds(to: selector) else { return nil }
        typealias GetStatus = @convention(c) (AnyObject, Selector, UnsafeMutableRawPointer) -> Bool
        let call = unsafeBitCast(client.method(for: selector), to: GetStatus.self)
        // The status struct starts with `BOOL active`. The buffer is larger than the struct to be safe.
        let buffer = UnsafeMutableRawPointer.allocate(byteCount: 128, alignment: 8)
        defer { buffer.deallocate() }
        buffer.initializeMemory(as: UInt8.self, repeating: 0, count: 128)
        guard call(client, selector, buffer) else { return nil }
        return buffer.load(as: UInt8.self) != 0
    }
}

/// Moves the monitor's backlight after the Mac's built-in display, and its color tone after Night Shift.
/// Only reacts when the Mac changes, so moving the monitor's own slider still works until the next Mac change.
@MainActor final class BrightnessFollower {
    var settings: () -> BrightnessSync = { BrightnessSync() }
    var canWrite: () -> Bool = { false }
    var current: () -> Int = { 0 }
    var range: () -> ClosedRange<Int> = { 0...50 }
    var currentTone: () -> String = { "" }
    var write: (Int) -> Void = { _ in }
    var writeTone: (String) -> Void = { _ in }

    private var timer: Timer?
    private var tick = 0
    private var lastMacLevel: Double?
    private var lastOffset: Int?
    private var target: Int?
    private var nightShiftWasOn: Bool?
    private var toneBeforeNightShift: String?

    /// True when sync is on and the Mac has a built-in display to follow.
    var isFollowing: Bool { settings().enabled && MacBrightness.builtInDisplay != nil }

    /// Checks the Mac's brightness right away instead of at the next poll.
    func pollNow() { if timer != nil { step(force: true) } }

    /// Call when settings or the connection change.
    func update() {
        let s = settings()
        let wanted = (s.enabled || s.followNightShift) && canWrite()
        if wanted, timer == nil {
            timer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [unowned self] _ in
                MainActor.assumeIsolated { step() }
            }
            log.notice("brightness sync started")
        } else if !wanted, let t = timer {
            t.invalidate()
            timer = nil
            target = nil
            lastMacLevel = nil
            nightShiftWasOn = nil
            log.notice("brightness sync stopped")
        }
        if !s.followNightShift { restoreToneIfNeeded() }
        if wanted { step(force: true) }
    }

    private func step(force: Bool = false) {
        guard canWrite() else { return }
        let s = settings()
        tick += 1

        // Poll the Mac every 150 ms; the call is cheap and catches every source of change.
        if s.enabled, force || tick % 3 == 0, let level = MacBrightness.level() {
            let changed = lastMacLevel.map { abs($0 - level) > 0.002 } ?? true
            if changed || lastOffset != s.offset {
                lastMacLevel = level
                lastOffset = s.offset
                target = s.target(forMac: level, in: range())
            }
        }

        if let target {
            let now = current()
            if now == target {
                self.target = nil
            } else if tick % 2 == 0 || !s.smooth {
                // 100 ms between steps: about as fast as the monitor accepts writes.
                write(s.smooth ? BrightnessSync.rampStep(from: now, to: target) : target)
            }
        }

        if s.followNightShift, force || tick % 40 == 0 { followNightShift(s) }
    }

    private func followNightShift(_ s: BrightnessSync) {
        guard let on = NightShift.isActive, on != nightShiftWasOn else { return }
        nightShiftWasOn = on
        if on {
            if currentTone() != s.nightShiftTone { toneBeforeNightShift = currentTone() }
            writeTone(s.nightShiftTone)
        } else {
            restoreToneIfNeeded()
        }
    }

    private func restoreToneIfNeeded() {
        guard let tone = toneBeforeNightShift else { return }
        toneBeforeNightShift = nil
        if canWrite(), !tone.isEmpty { writeTone(tone) }
    }
}
