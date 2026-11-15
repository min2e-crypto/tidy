import AppKit
import Foundation
import Observation
import TidyCore

/// 화면에서 편집하는 규칙. 목록 조건은 "png, jpg"처럼 글자로 다룬다.
struct RuleDraft: Identifiable, Equatable {
    let id = UUID()
    var name = "새 규칙"
    var ext = ""
    var nameContains = ""
    var nameRegex = ""
    var olderThanDays = ""
    var moveTo = ""
    var action = RuleAction.move

    init() {}

    init(_ rule: Rule) {
        name = rule.name
        ext = rule.ext?.joined(separator: ", ") ?? ""
        nameContains = rule.nameContains?.joined(separator: ", ") ?? ""
        nameRegex = rule.nameRegex ?? ""
        olderThanDays = rule.olderThanDays.map(String.init) ?? ""
        moveTo = rule.moveTo ?? ""
        action = rule.action
    }

    var rule: Rule {
        let regex = nameRegex.trimmingCharacters(in: .whitespaces)
        let destination = moveTo.trimmingCharacters(in: .whitespaces)
        return Rule(
            name: name.trimmingCharacters(in: .whitespaces),
            ext: Rule.list(from: ext),
            nameContains: Rule.list(from: nameContains),
            nameRegex: regex.isEmpty ? nil : regex,
            olderThanDays: Int(olderThanDays.trimmingCharacters(in: .whitespaces)),
            moveTo: action == .move && !destination.isEmpty ? destination : nil,
            action: action
        )
    }
}

@MainActor @Observable
final class SettingsModel {
    let configURL = Config.defaultURL
    var folders: [String] = []
    var rules: [RuleDraft] = []
    var settleSeconds: Double = 2
    var selectedRule: RuleDraft.ID?
    var preview: [PlannedAction] = []
    var status = ""
    private var saved: Config?

    init() {
        load()
    }

    var config: Config {
        Config(folders: folders, rules: rules.map(\.rule), settleSeconds: settleSeconds)
    }

    var errors: [String] { config.validate() }
    var hasChanges: Bool { config != saved }

    func load() {
        let loaded = (try? Config.load(from: configURL)) ?? Config(folders: ["~/Downloads", "~/Desktop"], rules: [])
        folders = loaded.folders
        rules = loaded.rules.map(RuleDraft.init)
        settleSeconds = loaded.settleSeconds ?? 2
        saved = loaded
        selectedRule = rules.first?.id
        status = FileManager.default.fileExists(atPath: configURL.path) ? "" : "설정 파일이 없어 새로 만듭니다."
    }

    func save() {
        do {
            let config = config
            try config.save(to: configURL)
            saved = config
            status = restartWatcher() ? "저장했고 감시를 다시 시작했습니다." : "저장했습니다. (감시가 설치돼 있지 않아 재시작은 건너뜀)"
        } catch {
            status = "저장 실패: \(error.localizedDescription)"
        }
    }

    func refreshPreview() {
        preview = Organizer(config: config).plan()
        status = "미리보기: \(preview.count)개 (아직 아무것도 옮기지 않았습니다)"
    }

    func addRule() {
        let draft = RuleDraft()
        rules.append(draft)
        selectedRule = draft.id
    }

    func removeSelectedRule() {
        guard let index = rules.firstIndex(where: { $0.id == selectedRule }) else { return }
        rules.remove(at: index)
        selectedRule = rules.isEmpty ? nil : rules[min(index, rules.count - 1)].id
    }

    func moveSelectedRule(by offset: Int) {
        guard let index = rules.firstIndex(where: { $0.id == selectedRule }),
              rules.indices.contains(index + offset) else { return }
        rules.swapAt(index, index + offset)
    }

    func chooseFolder() -> String? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        return (url.path as NSString).abbreviatingWithTildeInPath
    }

    /// LaunchAgent(local.tidy)를 다시 시작해 새 설정을 읽게 한다. 설치돼 있지 않으면 false.
    private func restartWatcher() -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = ["kickstart", "-k", "gui/\(getuid())/local.tidy"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            return false
        }
    }
}
