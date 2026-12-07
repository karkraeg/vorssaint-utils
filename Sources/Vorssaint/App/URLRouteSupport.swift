// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Parsed deep-link targets for `vorssaint://` and `vorssaint-dev://` URLs.
enum AppURLRoute: Equatable {
    case notchOpen
    case notchToggle
    case notchCollapse
    case notchSections
    case notchAppPanel
    case notchModule(rawValue: String, pinned: Bool)
    case scratchpad
    case timer(minutes: Int?, mode: String?, start: Bool, pinned: Bool)
    case metric(rawValue: String)
    case commandBar
    case action(id: String, value: Int?)
    case settings(moduleRawValue: String?)

    static let supportedSchemes: Set<String> = ["vorssaint", "vorssaint-dev"]

    static func parse(_ url: URL) -> AppURLRoute? {
        guard let scheme = url.scheme?.lowercased(), supportedSchemes.contains(scheme) else {
            return nil
        }
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return nil
        }

        var segments: [String] = []
        if let host = components.host, !host.isEmpty {
            segments.append(host.lowercased())
        }
        let pathParts = components.path
            .split(separator: "/")
            .map { $0.lowercased() }
        segments.append(contentsOf: pathParts)

        let query = Dictionary(
            (components.queryItems ?? []).map { ($0.name.lowercased(), $0.value ?? "") },
            uniquingKeysWith: { _, last in last }
        )
        let pinned = parseBool(query["pinned"]) ?? false

        if segments.isEmpty {
            return .notchOpen
        }

        // Allow both `vorssaint://notch/<target>` and `vorssaint://<target>`.
        if segments[0] == "notch" {
            if segments.count == 1 {
                return .notchOpen
            }
            return parseTarget(Array(segments.dropFirst()), query: query, pinned: pinned)
        }

        return parseTarget(segments, query: query, pinned: pinned)
    }

    private static func parseTarget(
        _ segments: [String],
        query: [String: String],
        pinned: Bool
    ) -> AppURLRoute? {
        guard let primary = segments.first else { return .notchOpen }
        let normalized = normalizeToken(primary)

        switch normalized {
        case "open":
            return .notchOpen
        case "toggle":
            return .notchToggle
        case "collapse", "close", "hide":
            return .notchCollapse
        case "sections", "explore", "grid":
            return .notchSections
        case "panel", "apppanel":
            return .notchAppPanel
        case "commandbar", "cmdbar":
            return .commandBar
        case "speedtest":
            return .metric(rawValue: "network")
        case "metric", "metrics":
            guard let kind = segments.dropFirst().first ?? query["kind"],
                  let canonical = canonicalMetric(normalizeToken(kind)) else { return nil }
            return .metric(rawValue: canonical)
        case "action", "actions", "run":
            let actionParts = Array(segments.dropFirst())
            guard !actionParts.isEmpty else { return nil }
            let actionID = actionParts.joined(separator: ".")
            let value = (query["value"] ?? query["v"]).flatMap(Int.init)
            return .action(id: actionID, value: value)
        case "settings", "preferences", "prefs":
            let moduleArg = segments.dropFirst().first ?? query["module"]
            let mapped = moduleArg.flatMap { canonicalModule(normalizeToken($0)) }
            return .settings(moduleRawValue: mapped)
        case "scratchpad", "notes", "pad":
            return .scratchpad
        case "timer", "pomodoro", "stopwatch":
            let explicitMode = query["mode"].map(normalizeToken)
            let inferredMode: String?
            if let explicitMode, ["timer", "pomodoro", "stopwatch"].contains(explicitMode) {
                inferredMode = explicitMode
            } else if normalized == "pomodoro" || normalized == "stopwatch" {
                inferredMode = normalized
            } else {
                inferredMode = nil
            }
            let minutes = parseMinutes(segments.dropFirst().first ?? query["minutes"] ?? query["m"])
            let startFlag = parseBool(query["start"]) ?? (minutes != nil || inferredMode == "stopwatch")
            return .timer(minutes: minutes, mode: inferredMode, start: startFlag, pinned: pinned)
        default:
            if let module = canonicalModule(normalized) {
                return .notchModule(rawValue: module, pinned: pinned)
            }
            if let metric = canonicalMetric(normalized) {
                return .metric(rawValue: metric)
            }
            let value = (query["value"] ?? query["v"]).flatMap(Int.init)
            return .action(id: segments.joined(separator: "."), value: value)
        }
    }

    static func canonicalMetric(_ token: String) -> String? {
        switch token {
        case "cpu": return "cpu"
        case "gpu": return "gpu"
        case "memory", "ram": return "memory"
        case "network", "speedtest", "net": return "network"
        case "disk", "storage": return "disk"
        case "battery": return "battery"
        case "power": return "power"
        case "fan", "fans": return "fan"
        case "connecteddevices", "devices", "bluetooth": return "connectedDevices"
        default: return nil
        }
    }

    static func canonicalModule(_ token: String) -> String? {
        switch token {
        case "controls", "control":
            return "controls"
        case "mixer", "volume", "volumemixer":
            return "mixer"
        case "music", "nowplaying", "media", "player":
            return "music"
        case "clipboard", "clipboardhistory", "clip":
            return "clipboard"
        case "captures", "capture", "screenshots":
            return "captures"
        case "files", "shelf":
            return "files"
        case "system", "monitor", "metrics":
            return "system"
        case "tools", "quickpanel", "quicklauncher":
            return "tools"
        case "calendar", "cal":
            return "calendar"
        case "notifications", "notification", "notif", "inbox":
            return "notifications"
        case "timer":
            return "timer"
        case "camera", "cameramirror", "mirror", "camerapreview":
            return "camera"
        case "downloads", "download":
            return "downloads"
        case "scratchpad", "notes", "pad":
            return "scratchpad"
        case "agents", "agent":
            return "agents"
        case "watch":
            return "watch"
        default:
            return nil
        }
    }

    private static func normalizeToken(_ raw: String) -> String {
        raw.lowercased()
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: " ", with: "")
    }

    private static func parseMinutes(_ raw: String?) -> Int? {
        guard let raw, let value = Int(raw), value > 0 else { return nil }
        return min(180, max(1, value))
    }

    private static func parseBool(_ raw: String?) -> Bool? {
        guard let raw = raw?.lowercased() else { return nil }
        switch raw {
        case "1", "true", "yes", "on": return true
        case "0", "false", "no", "off": return false
        default: return nil
        }
    }
}
