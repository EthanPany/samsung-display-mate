import Foundation

public struct PairedMonitor: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var host: String
    public var pin: String?
    public var modelID: String?
    public var firmware: String?
    public var displayVendor: UInt32?
    public var displayModel: UInt32?
    public var macInput: String?
    /// Top of the brightness scale. Samsung uses 0–50 on recent monitors, 0–100 or 0–20 on others.
    /// Nil means 50 until the monitor reports a higher value.
    public var brightnessMax: Int?
    public init(id: String, name: String, host: String) { self.id = id; self.name = name; self.host = host }
}

public struct Preset: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID = UUID()
    public var name: String
    public var symbol: String
    /// Brightness as a percentage, so a preset means the same on monitors with different scales.
    public var brightness: Int
    public var contrast: Int
    public var colorTone: String
    public var soundMode: String
    public init(name: String, symbol: String, brightness: Int, contrast: Int, colorTone: String, soundMode: String) {
        self.name = name; self.symbol = symbol; self.brightness = brightness
        self.contrast = contrast; self.colorTone = colorTone; self.soundMode = soundMode
    }
    public static let defaults = [
        Preset(name: "Day", symbol: "sun.max", brightness: 100, contrast: 50, colorTone: "Warm1", soundMode: "Amplify"),
        Preset(name: "Night", symbol: "moon", brightness: 30, contrast: 50, colorTone: "Warm2", soundMode: "Amplify"),
        Preset(name: "Movie", symbol: "film", brightness: 60, contrast: 50, colorTone: "Standard", soundMode: "Standard"),
    ]

    private enum CodingKeys: String, CodingKey { case id, name, symbol, brightness, backlight, contrast, colorTone, soundMode }

    /// Versions before 1.0.3 saved `backlight` on the 0–50 scale.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decode(String.self, forKey: .name)
        symbol = try c.decode(String.self, forKey: .symbol)
        if let b = try c.decodeIfPresent(Int.self, forKey: .brightness) { brightness = b }
        else { brightness = min(100, (try c.decodeIfPresent(Int.self, forKey: .backlight) ?? 25) * 2) }
        contrast = try c.decode(Int.self, forKey: .contrast)
        colorTone = try c.decode(String.self, forKey: .colorTone)
        soundMode = try c.decode(String.self, forKey: .soundMode)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(name, forKey: .name); try c.encode(symbol, forKey: .symbol)
        try c.encode(brightness, forKey: .brightness); try c.encode(contrast, forKey: .contrast)
        try c.encode(colorTone, forKey: .colorTone); try c.encode(soundMode, forKey: .soundMode)
    }
}

public enum Scale {
    /// Picks the brightness scale from a reported value: anything above the assumed top means a wider scale.
    public static func brightnessMax(current: Int?, observed: Int) -> Int? {
        let top = current ?? 50
        guard observed > top else { return current }
        return observed > 50 ? 100 : 50
    }
    public static func toPercent(_ value: Int, max: Int) -> Int { max > 0 ? Int((Double(value) * 100 / Double(max)).rounded()) : 0 }
    public static func fromPercent(_ percent: Int, max: Int) -> Int { Int((Double(percent) * Double(max) / 100).rounded()) }
    /// A slider range that always includes the current value, for monitors whose scale differs from the test monitor.
    public static func widened(_ range: ClosedRange<Int>, toInclude value: Int?) -> ClosedRange<Int> {
        guard let value else { return range }
        return Swift.min(range.lowerBound, value)...Swift.max(range.upperBound, value)
    }
}

public struct Schedule: Codable, Equatable, Sendable {
    public enum Phase: String, Codable, Sendable { case day, night }
    public var enabled = false
    public var dayStartMinute = 7 * 60
    public var nightStartMinute = 20 * 60
    public var dayPreset: UUID?
    public var nightPreset: UUID?
    public var lastPhase: Phase?
    public init() {}

    public func phase(atMinute m: Int) -> Phase {
        if dayStartMinute == nightStartMinute { return .day }
        if dayStartMinute < nightStartMinute {
            return (dayStartMinute..<nightStartMinute).contains(m) ? .day : .night
        }
        return (nightStartMinute..<dayStartMinute).contains(m) ? .night : .day
    }
}

public struct AppSettings: Codable, Equatable, Sendable {
    public var monitors: [PairedMonitor] = []
    public var handleKeys = true
    public var showHUD = true
    public var showTouchBarControls = true
    public var followPower = false
    public var powerOffOnUnplug = false
    public var autoSwitchInput = false
    public var poweredOffByApp: String?
    public var presets = Preset.defaults
    public var schedule = Schedule()
    public var brightnessSync = BrightnessSync()
    public init() {}

    /// Missing keys fall back to defaults, so adding a setting never loses a saved pairing.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppSettings()
        monitors = try c.decodeIfPresent([PairedMonitor].self, forKey: .monitors) ?? d.monitors
        handleKeys = try c.decodeIfPresent(Bool.self, forKey: .handleKeys) ?? d.handleKeys
        showHUD = try c.decodeIfPresent(Bool.self, forKey: .showHUD) ?? d.showHUD
        showTouchBarControls = try c.decodeIfPresent(Bool.self, forKey: .showTouchBarControls) ?? d.showTouchBarControls
        followPower = try c.decodeIfPresent(Bool.self, forKey: .followPower) ?? d.followPower
        powerOffOnUnplug = try c.decodeIfPresent(Bool.self, forKey: .powerOffOnUnplug) ?? d.powerOffOnUnplug
        autoSwitchInput = try c.decodeIfPresent(Bool.self, forKey: .autoSwitchInput) ?? d.autoSwitchInput
        poweredOffByApp = try c.decodeIfPresent(String.self, forKey: .poweredOffByApp)
        presets = try c.decodeIfPresent([Preset].self, forKey: .presets) ?? d.presets
        schedule = try c.decodeIfPresent(Schedule.self, forKey: .schedule) ?? d.schedule
        brightnessSync = try c.decodeIfPresent(BrightnessSync.self, forKey: .brightnessSync) ?? d.brightnessSync
    }

    public static func load(_ d: UserDefaults = .standard) -> AppSettings {
        guard let data = d.data(forKey: "settings"),
              let s = try? JSONDecoder().decode(AppSettings.self, from: data) else { return AppSettings() }
        return s
    }
    public func save(_ d: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { d.set(data, forKey: "settings") }
    }
}

/// Makes the monitor follow the brightness of the Mac's built-in display.
public struct BrightnessSync: Codable, Equatable, Sendable {
    public static let offsetRange = -50...50
    public var enabled = false
    /// Makes the monitor brighter (+) or darker (−) than the Mac, in percent, because panels differ at the same percentage.
    /// It bends the curve instead of shifting it, so both displays still move together over the whole range.
    public var offset = 0
    /// Moves the monitor in small steps instead of jumping.
    public var smooth = true
    /// Switches the monitor's color tone while Night Shift is on.
    public var followNightShift = false
    public var nightShiftTone = "Warm2"
    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = BrightnessSync()
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? d.enabled
        offset = try c.decodeIfPresent(Int.self, forKey: .offset) ?? d.offset
        smooth = try c.decodeIfPresent(Bool.self, forKey: .smooth) ?? d.smooth
        followNightShift = try c.decodeIfPresent(Bool.self, forKey: .followNightShift) ?? d.followNightShift
        nightShiftTone = try c.decodeIfPresent(String.self, forKey: .nightShiftTone) ?? d.nightShiftTone
    }

    /// The monitor value for a Mac brightness of 0...1.
    /// A positive offset raises the dark end (0 % → offset) and a negative one lowers the bright end (100 % → 100 % + offset),
    /// so every change on the Mac still changes the monitor.
    public func target(forMac level: Double, in range: ClosedRange<Int>) -> Int {
        let mac = min(max(level, 0), 1)
        let o = Double(min(max(offset, Self.offsetRange.lowerBound), Self.offsetRange.upperBound)) / 100
        let fraction = o >= 0 ? o + mac * (1 - o) : mac * (1 + o)
        let span = Double(range.upperBound - range.lowerBound)
        let v = Int((Double(range.lowerBound) + fraction * span).rounded())
        return min(max(v, range.lowerBound), range.upperBound)
    }

    /// One brightness key press on the Mac's display, in 1/16 steps like macOS, or 1/64 for fine steps.
    public static func macStep(_ level: Double, up: Bool, fine: Bool) -> Double {
        let steps = fine ? 64.0 : 16.0
        let next = ((min(max(level, 0), 1) * steps).rounded() + (up ? 1 : -1)) / steps
        return min(max(next, 0), 1)
    }

    /// One step of a smooth transition: bigger steps when far away, single steps near the end.
    public static func rampStep(from current: Int, to target: Int) -> Int {
        let distance = target - current
        guard distance != 0 else { return current }
        let step = max(1, abs(distance) / 4)
        return current + (distance > 0 ? step : -step)
    }
}

public enum KeyStep {
    /// One key press of brightness: 1/16 of the range like macOS, landing on even multiples.
    public static func brightness(_ value: Int, up: Bool, fine: Bool, in range: ClosedRange<Int>) -> Int {
        let step = fine ? 1 : max(1, (range.count - 1) / 16)
        let next: Int
        if step == 1 { next = value + (up ? 1 : -1) }
        else { next = up ? (value / step + 1) * step : ((value + step - 1) / step - 1) * step }
        return min(max(next, range.lowerBound), range.upperBound)
    }

    public static func volume(_ value: Int, up: Bool, step: Int, in range: ClosedRange<Int>) -> Int {
        min(max(value + (up ? step : -step), range.lowerBound), range.upperBound)
    }
}

/// Turns the speed of knob clicks into a step size: 1 when turning slowly, up to 8 when spinning.
/// Pausing or reversing direction starts again from 1.
public struct KnobAccelerator: Sendable {
    public static let resetAfter: TimeInterval = 0.35
    private var lastTime: TimeInterval?
    private var lastUp: Bool?
    private var smoothed: TimeInterval = 0

    public init() {}

    public mutating func step(up: Bool, at time: TimeInterval) -> Int {
        defer { lastTime = time; lastUp = up }
        guard let lastTime, lastUp == up, time - lastTime < Self.resetAfter else {
            smoothed = Self.resetAfter
            return 1
        }
        // Weighted towards the past, so it takes a sustained spin to speed up.
        smoothed = smoothed * 0.7 + (time - lastTime) * 0.3
        switch smoothed {
        case 0.09...: return 1
        case 0.06...: return 2
        case 0.04...: return 3
        case 0.025...: return 5
        default: return 8
        }
    }
}
