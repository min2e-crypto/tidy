import Foundation

public struct PlannedAction: Sendable {
    public var source: URL
    public var rule: String
    public var action: RuleAction
    /// move일 때 옮길 폴더(이름 충돌 처리 전).
    public var destinationDir: URL?
}

/// 감시 폴더 최상위의 파일만 본다. 하위 폴더와 폴더 자체는 건드리지 않는다.
public struct Organizer: Sendable {
    public var config: Config

    public init(config: Config) {
        self.config = config
    }

    private static let resourceKeys: Set<URLResourceKey> = [.isRegularFileKey, .addedToDirectoryDateKey, .creationDateKey]

    public func plan(now: Date = Date()) -> [PlannedAction] {
        config.folders.flatMap { folder -> [PlannedAction] in
            let dir = URL(fileURLWithPath: PathTemplate.expandHome(folder)).standardizedFileURL
            let items = (try? FileManager.default.contentsOfDirectory(
                at: dir, includingPropertiesForKeys: Array(Self.resourceKeys))) ?? []
            return items
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
                .compactMap { plannedAction(for: $0, in: dir, now: now) }
        }
    }

    /// 파일 하나에 대한 계획. 건너뛸 파일이거나 맞는 규칙이 없거나 제자리 이동이면 nil.
    private func plannedAction(for url: URL, in dir: URL, now: Date) -> PlannedAction? {
        let name = url.lastPathComponent
        guard !FileFilter.isIgnored(name: name),
              let values = try? url.resourceValues(forKeys: Self.resourceKeys),
              values.isRegularFile == true,
              !FileFilter.isBusy(url) else { return nil }
        let info = FileInfo(name: name, date: values.addedToDirectoryDate ?? values.creationDate ?? now)
        guard let rule = config.rules.first(where: { $0.matches(info, now: now) }) else { return nil }
        var destination: URL?
        if rule.action == .move, let moveTo = rule.moveTo {
            let destDir = URL(fileURLWithPath: PathTemplate.expand(moveTo, date: info.date)).standardizedFileURL
            guard destDir.path != dir.path else { return nil } // 제자리 이동은 하지 않는다
            destination = destDir
        }
        return PlannedAction(source: url, rule: rule.name, action: rule.action, destinationDir: destination)
    }

    /// 계획을 세우고 `wait` 동안 기다린 뒤, 그동안 크기·수정시각이 바뀌지 않은 파일만 돌려준다.
    /// 두 번째 값은 아직 변하는 중이라 다음에 다시 봐야 하는 파일이 있는지 여부.
    public func settledPlan(wait: () -> Void) -> (ready: [PlannedAction], pending: Bool) {
        let before = Dictionary(plan().map { ($0.source.path, Self.fingerprint($0.source)) }, uniquingKeysWith: { a, _ in a })
        wait()
        var pending = false
        let ready = plan().filter { action in
            let same = before[action.source.path].flatMap { $0 } == Self.fingerprint(action.source)
            if !same { pending = true }
            return same
        }
        return (ready, pending)
    }

    static func fingerprint(_ url: URL) -> String? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? Int64,
              let modified = attrs[.modificationDate] as? Date else { return nil }
        return "\(size)-\(modified.timeIntervalSince1970)"
    }

    /// 계획을 실행하고 한 묶음으로 기록한다. 개별 실패는 건너뛰고 오류 메시지로 돌려준다.
    @discardableResult
    public func apply(_ actions: [PlannedAction], log: MoveLog, onError: (String) -> Void = { _ in }) throws -> [LogEntry] {
        let batch = UUID().uuidString
        let fm = FileManager.default
        var entries: [LogEntry] = []
        for action in actions {
            do {
                let target: URL
                switch action.action {
                case .move:
                    guard let dir = action.destinationDir else { continue }
                    try fm.createDirectory(at: dir, withIntermediateDirectories: true)
                    target = Self.uniqueDestination(for: action.source.lastPathComponent, in: dir)
                    try fm.moveItem(at: action.source, to: target)
                case .trash:
                    var trashed: NSURL?
                    try fm.trashItem(at: action.source, resultingItemURL: &trashed)
                    guard let trashed = trashed as URL? else { continue }
                    target = trashed
                }
                entries.append(LogEntry(batch: batch, date: Date(), rule: action.rule, action: action.action,
                                        from: action.source.path, to: target.path))
            } catch {
                onError("\(action.source.lastPathComponent): \(error.localizedDescription)")
            }
        }
        try log.append(entries)
        return entries
    }

    /// 같은 이름이 있으면 `이름 (1).확장자`, `이름 (2).확장자` … 로 비어 있는 경로를 찾는다.
    public static func uniqueDestination(for fileName: String, in dir: URL) -> URL {
        let fm = FileManager.default
        var candidate = dir.appendingPathComponent(fileName)
        let base = (fileName as NSString).deletingPathExtension
        let ext = (fileName as NSString).pathExtension
        var n = 1
        while fm.fileExists(atPath: candidate.path) {
            let numbered = ext.isEmpty ? "\(base) (\(n))" : "\(base) (\(n)).\(ext)"
            candidate = dir.appendingPathComponent(numbered)
            n += 1
        }
        return candidate
    }
}
