import Foundation

/// `~/Archive/{year}-{month}` 같은 목적지 경로를 실제 경로로 바꾼다.
public enum PathTemplate {
    public static func expand(_ template: String, date: Date, home: String = NSHomeDirectory()) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return expandHome(template, home: home)
            .replacingOccurrences(of: "{year}", with: String(format: "%04d", parts.year ?? 0))
            .replacingOccurrences(of: "{month}", with: String(format: "%02d", parts.month ?? 0))
            .replacingOccurrences(of: "{day}", with: String(format: "%02d", parts.day ?? 0))
    }

    public static func expandHome(_ path: String, home: String = NSHomeDirectory()) -> String {
        if path == "~" { return home }
        if path.hasPrefix("~/") { return home + path.dropFirst(1) }
        return path
    }
}
