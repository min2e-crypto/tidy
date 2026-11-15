import Foundation

public enum RuleAction: String, Codable, Sendable {
    case move
    case trash
}

/// 규칙 하나. 지정한 조건은 모두 맞아야 하고(AND), 이름 포함 목록은 하나만 맞으면 된다.
public struct Rule: Codable, Equatable, Sendable {
    public var name: String
    public var ext: [String]?
    public var nameContains: [String]?
    public var nameRegex: String?
    public var olderThanDays: Int?
    public var moveTo: String?
    public var action: RuleAction

    public init(name: String, ext: [String]? = nil, nameContains: [String]? = nil, nameRegex: String? = nil,
                olderThanDays: Int? = nil, moveTo: String? = nil, action: RuleAction = .move) {
        self.name = name
        self.ext = ext
        self.nameContains = nameContains
        self.nameRegex = nameRegex
        self.olderThanDays = olderThanDays
        self.moveTo = moveTo
        self.action = action
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        ext = try c.decodeIfPresent([String].self, forKey: .ext)
        nameContains = try c.decodeIfPresent([String].self, forKey: .nameContains)
        nameRegex = try c.decodeIfPresent(String.self, forKey: .nameRegex)
        olderThanDays = try c.decodeIfPresent(Int.self, forKey: .olderThanDays)
        moveTo = try c.decodeIfPresent(String.self, forKey: .moveTo)
        action = try c.decodeIfPresent(RuleAction.self, forKey: .action) ?? .move
    }

    /// 설정 화면의 "png, jpg" 같은 입력을 목록으로 바꾼다. 비어 있으면 nil(조건 없음).
    public static func list(from text: String) -> [String]? {
        let items = text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return items.isEmpty ? nil : items
    }

    var hasCondition: Bool {
        ext != nil || nameContains != nil || nameRegex != nil || olderThanDays != nil
    }

    public func matches(_ file: FileInfo, now: Date) -> Bool {
        // macOS 파일명은 한글이 자모 분리형(NFD)으로 올 수 있어 조합형(NFC)으로 맞춰 비교한다.
        let name = file.name.precomposedStringWithCanonicalMapping
        if let ext {
            let fileExt = (name as NSString).pathExtension.lowercased()
            let wanted = ext.map { $0.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".")) }
            guard !fileExt.isEmpty, wanted.contains(fileExt) else { return false }
        }
        if let nameContains {
            let lower = name.lowercased()
            guard nameContains.contains(where: { lower.contains($0.precomposedStringWithCanonicalMapping.lowercased()) }) else { return false }
        }
        if let nameRegex {
            guard name.range(of: nameRegex.precomposedStringWithCanonicalMapping, options: .regularExpression) != nil else { return false }
        }
        if let olderThanDays {
            guard now.timeIntervalSince(file.date) >= Double(olderThanDays) * 86_400 else { return false }
        }
        return true
    }
}

public struct FileInfo: Sendable {
    public var name: String
    /// 폴더에 들어온 날짜(없으면 생성일).
    public var date: Date

    public init(name: String, date: Date) {
        self.name = name
        self.date = date
    }
}

public struct Config: Codable, Equatable, Sendable {
    public var folders: [String]
    public var rules: [Rule]
    /// 파일 크기·수정시각이 이 시간 동안 그대로여야 처리한다.
    public var settleSeconds: Double?

    public init(folders: [String], rules: [Rule], settleSeconds: Double? = nil) {
        self.folders = folders
        self.rules = rules
        self.settleSeconds = settleSeconds
    }

    public static let defaultURL = URL(fileURLWithPath: PathTemplate.expandHome("~/.config/tidy/rules.json"))

    public static func decode(_ data: Data) throws -> Config {
        try JSONDecoder().decode(Config.self, from: data)
    }

    public static func load(from url: URL) throws -> Config {
        try decode(Data(contentsOf: url))
    }

    public func save(to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encoder.encode(self).write(to: url, options: .atomic)
    }

    /// 사람이 읽을 수 있는 오류 목록. 비어 있으면 정상.
    public func validate() -> [String] {
        var errors: [String] = []
        if folders.isEmpty { errors.append("folders가 비어 있습니다.") }
        for rule in rules {
            if !rule.hasCondition {
                errors.append("규칙 '\(rule.name)': 조건(ext, nameContains, nameRegex, olderThanDays)이 하나도 없습니다.")
            }
            if rule.action == .move, (rule.moveTo ?? "").isEmpty {
                errors.append("규칙 '\(rule.name)': action이 move인데 moveTo가 없습니다.")
            }
            if let regex = rule.nameRegex, (try? NSRegularExpression(pattern: regex)) == nil {
                errors.append("규칙 '\(rule.name)': nameRegex가 올바른 정규식이 아닙니다.")
            }
        }
        return errors
    }
}
