import Darwin
import Foundation

/// 건드리면 안 되는 파일 판별. Forel의 SystemFileFilter/FileReadiness 아이디어를 참고했다.
public enum FileFilter {
    private static let incompleteSuffixes = [".crdownload", ".download", ".part", ".opdownload", ".aria2"]

    /// 다운로드 중인 파일, 숨김 파일(.DS_Store, Chrome 임시 파일 포함), 폴더 아이콘 파일,
    /// Office가 문서를 열어 둘 때 만드는 잠금 파일(`~$문서.pptx`).
    public static func isIgnored(name: String) -> Bool {
        if name.hasPrefix(".") || name.hasPrefix("~$") || name == "Icon\r" { return true }
        let lower = name.lowercased()
        return incompleteSuffixes.contains { lower.hasSuffix($0) }
    }

    /// 다른 프로그램이 아직 쓰고 있다고 표시한 파일.
    /// - Finder/AirDrop은 복사 중인 파일의 생성일을 1946-02-14로 찍어 둔다.
    /// - Firefox는 빈 파일을 먼저 만들고 옆의 `<이름>.part`에 내려받는다.
    public static func isBusy(_ url: URL) -> Bool {
        var st = stat()
        guard stat(url.path, &st) == 0 else { return false }
        let busyDate: TimeInterval = -753_549_904 // 1946-02-14 08:34:56 UTC
        if abs(TimeInterval(st.st_birthtimespec.tv_sec) - busyDate) <= 86_400 { return true }
        return st.st_size == 0 && FileManager.default.fileExists(atPath: url.path + ".part")
    }
}
