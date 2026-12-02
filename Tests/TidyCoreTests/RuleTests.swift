import Foundation
import Testing
@testable import TidyCore

private func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
    Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
}

@Suite struct RuleMatchingTests {
    let now = date(2026, 11, 16)

    @Test func 확장자는_대소문자와_점을_무시한다() {
        let rule = Rule(name: "이미지", ext: ["png", ".JPG"], moveTo: "~/x")
        #expect(rule.matches(FileInfo(name: "a.PNG", date: now), now: now))
        #expect(rule.matches(FileInfo(name: "b.jpg", date: now), now: now))
        #expect(!rule.matches(FileInfo(name: "c.pdf", date: now), now: now))
        #expect(!rule.matches(FileInfo(name: "png", date: now), now: now))
    }

    @Test func 이름포함은_하나만_맞아도_된다() {
        let rule = Rule(name: "청구서", nameContains: ["invoice", "청구서"], moveTo: "~/x")
        #expect(rule.matches(FileInfo(name: "Invoice_March.pdf", date: now), now: now))
        #expect(rule.matches(FileInfo(name: "11월 청구서.pdf", date: now), now: now))
        #expect(!rule.matches(FileInfo(name: "report.pdf", date: now), now: now))
    }

    @Test func 정규식으로_이름을_검사한다() {
        let rule = Rule(name: "스크린샷", nameRegex: "^(Screenshot|스크린샷)", moveTo: "~/x")
        #expect(rule.matches(FileInfo(name: "스크린샷 2026-11-16 오전 10.00.00.png", date: now), now: now))
        #expect(!rule.matches(FileInfo(name: "내 스크린샷.png", date: now), now: now))
    }

    @Test func 한글_자모_분리형_파일명도_맞춘다() {
        let nfd = "스크린샷 1.png".decomposedStringWithCanonicalMapping
        let regexRule = Rule(name: "스크린샷", nameRegex: "^스크린샷", moveTo: "~/x")
        let containsRule = Rule(name: "청구서", nameContains: ["청구서"], moveTo: "~/x")
        #expect(regexRule.matches(FileInfo(name: nfd, date: now), now: now))
        #expect(containsRule.matches(FileInfo(name: "11월 청구서.pdf".decomposedStringWithCanonicalMapping, date: now), now: now))
    }

    @Test func 경과일_조건은_파일날짜_기준이다() {
        let rule = Rule(name: "오래된 설치파일", ext: ["dmg"], olderThanDays: 7, action: .trash)
        #expect(rule.matches(FileInfo(name: "a.dmg", date: date(2026, 11, 1)), now: now))
        #expect(!rule.matches(FileInfo(name: "a.dmg", date: date(2026, 11, 14)), now: now))
    }

    @Test func 여러_조건은_모두_맞아야_한다() {
        let rule = Rule(name: "PDF 청구서", ext: ["pdf"], nameContains: ["invoice"], moveTo: "~/x")
        #expect(rule.matches(FileInfo(name: "invoice.pdf", date: now), now: now))
        #expect(!rule.matches(FileInfo(name: "invoice.png", date: now), now: now))
        #expect(!rule.matches(FileInfo(name: "memo.pdf", date: now), now: now))
    }
}

@Suite struct ConfigTests {
    @Test func JSON을_읽고_기본값을_채운다() throws {
        let json = """
        {"folders": ["~/Downloads"], "rules": [{"name": "문서", "ext": ["pdf"], "moveTo": "~/Documents/{year}"}]}
        """
        let config = try Config.decode(Data(json.utf8))
        #expect(config.folders == ["~/Downloads"])
        #expect(config.rules[0].action == .move)
        #expect(config.validate().isEmpty)
    }

    @Test func 저장한_설정을_다시_읽으면_같다() throws {
        let box = try Sandbox()
        let url = box.root.appendingPathComponent("sub/rules.json")
        let config = Config(folders: ["~/Downloads"], rules: [
            Rule(name: "문서", ext: ["pdf"], moveTo: "~/Documents/{year}"),
            Rule(name: "설치파일", ext: ["dmg"], olderThanDays: 7, action: .trash),
        ], settleSeconds: 2)
        try config.save(to: url)
        #expect(try Config.load(from: url) == config)
        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(text.contains("\"~/Documents/{year}\"")) // 슬래시를 이스케이프하지 않는다
        #expect(!text.contains("nameRegex")) // 비어 있는 조건은 쓰지 않는다
    }

    @Test func 기본_설정은_올바르고_다운로드_안으로_모은다() {
        let example = Config.example
        #expect(example.validate().isEmpty)
        #expect(example.rules.compactMap(\.moveTo).allSatisfy { $0.hasPrefix("~/Downloads/") })
        let trash = example.rules.firstIndex { $0.action == .trash }
        let move = example.rules.firstIndex { $0.moveTo == "~/Downloads/설치파일" }
        #expect(trash != nil && move != nil && trash! < move!) // 휴지통 규칙이 먼저 걸려야 한다
        #expect(example.folders.contains("~/Downloads/설치파일"))
    }

    @Test func 기본_설정은_스크린샷만_바로_옮기고_나머지는_하루_뒤에_옮긴다() {
        for rule in Config.example.rules where rule.action != .trash {
            #expect(rule.olderThanDays == (rule.name == "스크린샷" ? nil : 1), "\(rule.name)")
        }
    }

    @Test func 쉼표로_구분한_입력을_목록으로_바꾼다() {
        #expect(Rule.list(from: " png, .JPG ,,pdf ") == ["png", ".JPG", "pdf"])
        #expect(Rule.list(from: "  ") == nil)
    }

    @Test func 잘못된_규칙을_찾아낸다() {
        let config = Config(folders: [], rules: [
            Rule(name: "조건없음", moveTo: "~/x"),
            Rule(name: "목적지없음", ext: ["pdf"]),
            Rule(name: "정규식오류", nameRegex: "(", moveTo: "~/x"),
        ])
        let errors = config.validate()
        #expect(errors.count == 4) // 폴더 없음 + 규칙 3개
    }
}

@Suite struct FileFilterTests {
    @Test(arguments: ["a.crdownload", "a.download", "a.part", "a.opdownload", "a.aria2",
                      ".com.google.Chrome.abc", ".DS_Store", ".localized", "Icon\r", ".hidden", "~$발표.pptx"])
    func 다운로드중이거나_시스템파일은_무시한다(name: String) {
        #expect(FileFilter.isIgnored(name: name))
    }

    @Test func 일반_파일은_무시하지_않는다() {
        #expect(!FileFilter.isIgnored(name: "report.pdf"))
    }
}

@Suite struct PathTemplateTests {
    @Test func 날짜_토큰과_홈을_펼친다() {
        let result = PathTemplate.expand("~/Archive/{year}-{month}/{day}", date: date(2026, 3, 5), home: "/Users/me")
        #expect(result == "/Users/me/Archive/2026-03/05")
    }
}
