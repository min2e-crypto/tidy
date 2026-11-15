import Foundation

public struct LogEntry: Codable, Equatable, Sendable {
    public var batch: String
    public var date: Date
    public var rule: String
    public var action: RuleAction
    public var from: String
    public var to: String
}

/// 실행 기록(JSON Lines). 되돌리기는 마지막 묶음부터 하나씩 한다.
public struct MoveLog: Sendable {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    public static let defaultURL = URL(fileURLWithPath: PathTemplate.expandHome("~/.local/state/tidy/log.jsonl"))

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return e
    }()

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    public func append(_ entries: [LogEntry]) throws {
        guard !entries.isEmpty else { return }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try Self.encode(entries)
        if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: data)
        } else {
            try data.write(to: url)
        }
    }

    private static func encode(_ entries: [LogEntry]) throws -> Data {
        var data = Data()
        for entry in entries {
            data.append(try encoder.encode(entry))
            data.append(0x0A)
        }
        return data
    }

    public func entries() throws -> [LogEntry] {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return try text.split(separator: "\n").map { try Self.decoder.decode(LogEntry.self, from: Data($0.utf8)) }
    }

    /// 마지막 묶음을 원래 자리로 되돌리고 기록에서 지운다. 원래 자리에 같은 이름이 있으면 번호를 붙인다.
    /// 이미 사라진 파일은 건너뛴다. 되돌린 항목을 돌려준다.
    @discardableResult
    public func undoLastBatch(onError: (String) -> Void = { _ in }) throws -> [LogEntry] {
        let all = try entries()
        guard let batch = all.last?.batch else { return [] }
        let fm = FileManager.default
        var restored: [LogEntry] = []
        for entry in all.filter({ $0.batch == batch }).reversed() {
            guard fm.fileExists(atPath: entry.to) else {
                onError("이미 없음: \(entry.to)")
                continue
            }
            let original = URL(fileURLWithPath: entry.from)
            do {
                try fm.createDirectory(at: original.deletingLastPathComponent(), withIntermediateDirectories: true)
                let target = Organizer.uniqueDestination(for: original.lastPathComponent, in: original.deletingLastPathComponent())
                try fm.moveItem(at: URL(fileURLWithPath: entry.to), to: target)
                restored.append(entry)
            } catch {
                onError("\(entry.to): \(error.localizedDescription)")
            }
        }
        // 기록 파일을 통째로 바꿔 써서 중간에 끊겨도 기록이 사라지지 않게 한다.
        try Self.encode(all.filter { $0.batch != batch }).write(to: url, options: .atomic)
        return restored
    }
}
