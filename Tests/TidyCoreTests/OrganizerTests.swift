import Foundation
import Testing
@testable import TidyCore

/// 테스트마다 새 임시 폴더를 만든다.
final class Sandbox {
    let root: URL
    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("tidy-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }
    deinit { try? FileManager.default.removeItem(at: root) }

    func dir(_ name: String) throws -> URL {
        let url = root.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @discardableResult
    func file(_ path: String, _ contents: String = "x") throws -> URL {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(contents.utf8).write(to: url)
        return url
    }

    func exists(_ path: String) -> Bool {
        FileManager.default.fileExists(atPath: root.appendingPathComponent(path).path)
    }
}

@Suite struct OrganizerTests {
    @Test func 최상위_파일만_첫_규칙에_따라_계획한다() throws {
        let box = try Sandbox()
        let downloads = try box.dir("Downloads")
        try box.file("Downloads/a.pdf")
        try box.file("Downloads/b.png")
        try box.file("Downloads/c.zip")
        try box.file("Downloads/sub/d.pdf") // 하위 폴더는 건드리지 않는다
        try box.file("Downloads/e.pdf.crdownload")
        let config = Config(folders: [downloads.path], rules: [
            Rule(name: "문서", ext: ["pdf"], moveTo: box.root.path + "/Docs"),
            Rule(name: "모든 PDF/PNG", ext: ["pdf", "png"], moveTo: box.root.path + "/Other"),
        ])
        let plan = Organizer(config: config).plan()
        let summary = Set(plan.map { "\($0.source.lastPathComponent)->\($0.rule)" })
        #expect(summary == ["a.pdf->문서", "b.png->모든 PDF/PNG"])
    }

    @Test func 설치파일은_먼저_모으고_7일_뒤_휴지통으로_보낸다() throws {
        let box = try Sandbox()
        let downloads = try box.dir("Downloads")
        let installers = try box.dir("Downloads/설치파일")
        try box.file("Downloads/new.dmg")
        try box.file("Downloads/설치파일/kept.dmg")
        let config = Config(folders: [downloads.path, installers.path], rules: [
            Rule(name: "오래된 설치파일", ext: ["dmg"], olderThanDays: 7, action: .trash),
            Rule(name: "설치파일", ext: ["dmg"], moveTo: installers.path),
        ])
        let organizer = Organizer(config: config)
        let today = Set(organizer.plan().map { "\($0.source.lastPathComponent)->\($0.rule)" })
        #expect(today == ["new.dmg->설치파일"]) // 설치파일 폴더 안의 파일은 제자리라 건너뜀
        let later = organizer.plan(now: Date().addingTimeInterval(8 * 86400))
        #expect(Set(later.map { "\($0.source.lastPathComponent)->\($0.action)" }) == ["new.dmg->trash", "kept.dmg->trash"])
    }

    @Test func 자모_분리형_한글_파일명도_정규식에_맞는다() throws {
        let box = try Sandbox()
        let desktop = try box.dir("Desktop")
        try box.file("Desktop/" + "스크린샷 1.png".decomposedStringWithCanonicalMapping)
        let config = Config(folders: [desktop.path], rules: [
            Rule(name: "스크린샷", nameRegex: "^스크린샷", moveTo: box.root.path + "/Pics"),
        ])
        #expect(Organizer(config: config).plan().count == 1)
    }

    @Test func 이동하고_이름이_겹치면_번호를_붙인다() throws {
        let box = try Sandbox()
        let downloads = try box.dir("Downloads")
        try box.file("Downloads/a.pdf", "new")
        try box.file("Docs/a.pdf", "old")
        try box.file("Docs/a (1).pdf", "old1")
        let config = Config(folders: [downloads.path], rules: [
            Rule(name: "문서", ext: ["pdf"], moveTo: box.root.path + "/Docs"),
        ])
        let log = MoveLog(url: box.root.appendingPathComponent("log.jsonl"))
        let organizer = Organizer(config: config)
        let entries = try organizer.apply(organizer.plan(), log: log)
        #expect(entries.count == 1)
        #expect(!box.exists("Downloads/a.pdf"))
        let moved = try String(contentsOf: box.root.appendingPathComponent("Docs/a (2).pdf"), encoding: .utf8)
        #expect(moved == "new")
    }

    @Test func 목적지_폴더가_없으면_만든다() throws {
        let box = try Sandbox()
        let desktop = try box.dir("Desktop")
        try box.file("Desktop/shot.png")
        let config = Config(folders: [desktop.path], rules: [
            Rule(name: "이미지", ext: ["png"], moveTo: box.root.path + "/Pics/{year}"),
        ])
        let organizer = Organizer(config: config)
        _ = try organizer.apply(organizer.plan(), log: MoveLog(url: box.root.appendingPathComponent("log.jsonl")))
        let year = Calendar.current.component(.year, from: Date())
        #expect(box.exists("Pics/\(year)/shot.png"))
    }

    @Test func 되돌리기는_마지막_묶음만_원위치로_옮긴다() throws {
        let box = try Sandbox()
        let downloads = try box.dir("Downloads")
        let config = Config(folders: [downloads.path], rules: [
            Rule(name: "문서", ext: ["pdf"], moveTo: box.root.path + "/Docs"),
        ])
        let log = MoveLog(url: box.root.appendingPathComponent("log.jsonl"))
        let organizer = Organizer(config: config)

        try box.file("Downloads/first.pdf")
        _ = try organizer.apply(organizer.plan(), log: log)
        try box.file("Downloads/second.pdf")
        _ = try organizer.apply(organizer.plan(), log: log)

        let restored = try log.undoLastBatch()
        #expect(restored.count == 1)
        #expect(box.exists("Downloads/second.pdf"))
        #expect(box.exists("Docs/first.pdf"))
        #expect(!box.exists("Docs/second.pdf"))

        // 한 번 더 되돌리면 이전 묶음이 돌아온다.
        _ = try log.undoLastBatch()
        #expect(box.exists("Downloads/first.pdf"))
        #expect(try log.undoLastBatch().isEmpty)
    }

    @Test func 기다리는_동안_바뀐_파일은_다음으로_미룬다() throws {
        let box = try Sandbox()
        let downloads = try box.dir("Downloads")
        let growing = try box.file("Downloads/growing.pdf", "a")
        try box.file("Downloads/done.pdf", "b")
        let config = Config(folders: [downloads.path], rules: [
            Rule(name: "문서", ext: ["pdf"], moveTo: box.root.path + "/Docs"),
        ])
        let result = Organizer(config: config).settledPlan {
            try? Data("aaaa".utf8).write(to: growing)
        }
        #expect(result.ready.map(\.source.lastPathComponent) == ["done.pdf"])
        #expect(result.pending)
    }

    @Test func 휴지통으로_보낸_파일도_되돌릴_수_있다() throws {
        let box = try Sandbox()
        let downloads = try box.dir("Downloads")
        try box.file("Downloads/setup-\(UUID().uuidString).dmg")
        let config = Config(folders: [downloads.path], rules: [
            Rule(name: "설치파일", ext: ["dmg"], action: .trash),
        ])
        let log = MoveLog(url: box.root.appendingPathComponent("log.jsonl"))
        let organizer = Organizer(config: config)
        let entries = try organizer.apply(organizer.plan(), log: log)
        #expect(entries.count == 1)
        #expect(try FileManager.default.contentsOfDirectory(atPath: downloads.path).isEmpty)

        _ = try log.undoLastBatch()
        #expect(try FileManager.default.contentsOfDirectory(atPath: downloads.path).count == 1)
    }
}
