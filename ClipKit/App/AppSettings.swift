import Carbon.HIToolbox
import Foundation
import Observation

/// Shortcuts offered for opening the menu. A fixed list keeps the UI to a single picker.
enum HotKeyChoice: String, CaseIterable, Identifiable {
    case shiftCommandV, optionCommandV, controlCommandV, controlOptionCommandV

    var id: String { rawValue }

    var label: String {
        switch self {
        case .shiftCommandV: "⇧⌘V"
        case .optionCommandV: "⌥⌘V"
        case .controlCommandV: "⌃⌘V"
        case .controlOptionCommandV: "⌃⌥⌘V"
        }
    }

    var keyCode: UInt32 { UInt32(kVK_ANSI_V) }

    var carbonModifiers: UInt32 {
        switch self {
        case .shiftCommandV: UInt32(cmdKey | shiftKey)
        case .optionCommandV: UInt32(cmdKey | optionKey)
        case .controlCommandV: UInt32(cmdKey | controlKey)
        case .controlOptionCommandV: UInt32(cmdKey | controlKey | optionKey)
        }
    }
}

/// User preferences, persisted in UserDefaults.
@MainActor
@Observable
final class AppSettings {
    static let rememberRange = 1...10_000
    static let displayRange = 1...200
    static let storageRange = 1...1_000

    @ObservationIgnored private let defaults: UserDefaults
    /// Called when history limits change so the store can purge.
    @ObservationIgnored var onLimitsChanged: () -> Void = {}
    /// Called when the global shortcut is toggled or changed.
    @ObservationIgnored var onHotKeyChanged: () -> Void = {}

    var rememberCount: Int {
        didSet { defaults.set(rememberCount, forKey: Key.rememberCount); onLimitsChanged() }
    }
    var displayCount: Int {
        didSet { defaults.set(displayCount, forKey: Key.displayCount) }
    }
    var storageLimitGB: Int {
        didSet { defaults.set(storageLimitGB, forKey: Key.storageLimitGB); onLimitsChanged() }
    }
    var recordHistory: Bool {
        didSet { defaults.set(recordHistory, forKey: Key.recordHistory) }
    }
    var saveText: Bool {
        didSet { defaults.set(saveText, forKey: Key.saveText) }
    }
    var saveImages: Bool {
        didSet { defaults.set(saveImages, forKey: Key.saveImages) }
    }
    var saveFiles: Bool {
        didSet { defaults.set(saveFiles, forKey: Key.saveFiles) }
    }
    var confirmBeforeDeleting: Bool {
        didSet { defaults.set(confirmBeforeDeleting, forKey: Key.confirmBeforeDeleting) }
    }
    var ignoredBundleIDs: Set<String> {
        didSet { defaults.set(ignoredBundleIDs.sorted(), forKey: Key.ignoredBundleIDs) }
    }
    /// Apps added by hand in Ignored Apps because they live outside the scanned folders.
    var customAppPaths: [String] {
        didSet { defaults.set(customAppPaths, forKey: Key.customAppPaths) }
    }
    var hotKeyEnabled: Bool {
        didSet { defaults.set(hotKeyEnabled, forKey: Key.hotKeyEnabled); onHotKeyChanged() }
    }
    var hotKey: HotKeyChoice {
        didSet { defaults.set(hotKey.rawValue, forKey: Key.hotKey); onHotKeyChanged() }
    }

    var limits: StorageLimits {
        StorageLimits(maxClips: rememberCount, maxBytes: Int64(storageLimitGB) * 1_000_000_000)
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            Key.rememberCount: 100,
            Key.displayCount: 50,
            Key.storageLimitGB: 5,
            Key.recordHistory: true,
            Key.saveText: true,
            Key.saveImages: true,
            Key.saveFiles: true,
            Key.confirmBeforeDeleting: true,
            Key.hotKeyEnabled: false,
            Key.hotKey: HotKeyChoice.shiftCommandV.rawValue,
        ])
        rememberCount = defaults.integer(forKey: Key.rememberCount).clamped(to: Self.rememberRange)
        displayCount = defaults.integer(forKey: Key.displayCount).clamped(to: Self.displayRange)
        storageLimitGB = defaults.integer(forKey: Key.storageLimitGB).clamped(to: Self.storageRange)
        recordHistory = defaults.bool(forKey: Key.recordHistory)
        saveText = defaults.bool(forKey: Key.saveText)
        saveImages = defaults.bool(forKey: Key.saveImages)
        saveFiles = defaults.bool(forKey: Key.saveFiles)
        confirmBeforeDeleting = defaults.bool(forKey: Key.confirmBeforeDeleting)
        ignoredBundleIDs = Set(defaults.stringArray(forKey: Key.ignoredBundleIDs) ?? [])
        customAppPaths = defaults.stringArray(forKey: Key.customAppPaths) ?? []
        hotKeyEnabled = defaults.bool(forKey: Key.hotKeyEnabled)
        hotKey = HotKeyChoice(rawValue: defaults.string(forKey: Key.hotKey) ?? "") ?? .shiftCommandV
    }

    /// True once the login item has been registered on first launch, so a later opt-out sticks.
    var loginItemConfigured: Bool {
        get { defaults.bool(forKey: Key.loginItemConfigured) }
        set { defaults.set(newValue, forKey: Key.loginItemConfigured) }
    }

    private enum Key {
        static let rememberCount = "rememberCount"
        static let displayCount = "displayCount"
        static let storageLimitGB = "storageLimitGB"
        static let recordHistory = "recordHistory"
        static let saveText = "saveText"
        static let saveImages = "saveImages"
        static let saveFiles = "saveFiles"
        static let confirmBeforeDeleting = "confirmBeforeDeleting"
        static let ignoredBundleIDs = "ignoredBundleIDs"
        static let customAppPaths = "customAppPaths"
        static let hotKeyEnabled = "hotKeyEnabled"
        static let hotKey = "hotKey"
        static let loginItemConfigured = "loginItemConfigured"
    }
}

extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
