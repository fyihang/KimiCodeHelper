import AppKit
import Foundation

enum TerminalMode: String {
    case appleTerminal
    case iTerm
    case warp
    case ghostty
    case wezterm
    case generic

    var isNative: Bool { self != .generic }
}

struct TerminalSelection: Equatable {
    let mode: TerminalMode
    let bundleIdentifier: String
    let applicationPath: String
    let displayName: String

    static let appleTerminal = TerminalSelection(
        mode: .appleTerminal,
        bundleIdentifier: "com.apple.Terminal",
        applicationPath: "/System/Applications/Utilities/Terminal.app",
        displayName: "Terminal"
    )

    static let known = [
        appleTerminal,
        TerminalSelection(mode: .iTerm, bundleIdentifier: "com.googlecode.iterm2", applicationPath: "/Applications/iTerm.app", displayName: "iTerm"),
        TerminalSelection(mode: .warp, bundleIdentifier: "dev.warp.Warp-Stable", applicationPath: "/Applications/Warp.app", displayName: "Warp"),
        TerminalSelection(mode: .ghostty, bundleIdentifier: "com.mitchellh.ghostty", applicationPath: "/Applications/Ghostty.app", displayName: "Ghostty"),
        TerminalSelection(mode: .wezterm, bundleIdentifier: "com.github.wez.wezterm", applicationPath: "/Applications/WezTerm.app", displayName: "WezTerm")
    ]

    static func installed(resolver: (String) -> URL?) -> [TerminalSelection] {
        known.compactMap { selection in
            guard let url = resolver(selection.bundleIdentifier), url.path == selection.applicationPath else { return nil }
            return TerminalSelection(
                mode: selection.mode,
                bundleIdentifier: selection.bundleIdentifier,
                applicationPath: url.path,
                displayName: selection.displayName
            )
        }
    }

    static func forApplication(at url: URL) throws -> TerminalSelection {
        guard url.pathExtension == "app",
              let bundle = Bundle(url: url),
              let identifier = bundle.bundleIdentifier, !identifier.isEmpty else {
            throw TerminalSelectionError.invalidApplication
        }
        let name = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? bundle.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? url.deletingPathExtension().lastPathComponent
        if let known = known.first(where: { $0.bundleIdentifier == identifier }), url.path == known.applicationPath {
            return TerminalSelection(mode: known.mode, bundleIdentifier: identifier, applicationPath: url.path, displayName: known.displayName)
        }
        return TerminalSelection(mode: .generic, bundleIdentifier: identifier, applicationPath: url.path, displayName: name)
    }
}

enum TerminalSelectionError: LocalizedError {
    case invalidApplication
    case invalidConfiguration
    case unsupportedMode

    var errorDescription: String? {
        switch self {
        case .invalidApplication: return "请选择包含有效 bundle identifier 的 macOS App。"
        case .invalidConfiguration: return "终端选择配置无效，请重新选择终端。"
        case .unsupportedMode: return "终端选择配置包含不支持的模式。"
        }
    }
}

struct TerminalSelectionStore {
    let fileURL: URL

    func load() throws -> TerminalSelection {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return .appleTerminal }
        let data = try Data(contentsOf: fileURL)
        guard let dictionary = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let modeText = dictionary["Mode"] as? String,
              let mode = TerminalMode(rawValue: modeText),
              let identifier = dictionary["BundleIdentifier"] as? String, !identifier.isEmpty,
              let path = dictionary["ApplicationPath"] as? String, !path.isEmpty,
              let name = dictionary["DisplayName"] as? String, !name.isEmpty else {
            throw TerminalSelectionError.invalidConfiguration
        }
        return TerminalSelection(mode: mode, bundleIdentifier: identifier, applicationPath: path, displayName: name)
    }

    func save(_ selection: TerminalSelection) throws {
        let dictionary: [String: String] = [
            "Mode": selection.mode.rawValue,
            "BundleIdentifier": selection.bundleIdentifier,
            "ApplicationPath": selection.applicationPath,
            "DisplayName": selection.displayName
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: dictionary, format: .xml, options: 0)
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let temporary = directory.appendingPathComponent(".terminal-\(UUID().uuidString).plist")
        do {
            try data.write(to: temporary, options: .atomic)
            if FileManager.default.fileExists(atPath: fileURL.path) {
                _ = try FileManager.default.replaceItemAt(fileURL, withItemAt: temporary)
            } else {
                try FileManager.default.moveItem(at: temporary, to: fileURL)
            }
        } catch {
            try? FileManager.default.removeItem(at: temporary)
            throw error
        }
    }
}
