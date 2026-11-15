import AppKit
import SwiftUI
import TidyCore

@main
struct TidySettingsApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var model = SettingsModel()

    var body: some Scene {
        Window("Tidy 설정", id: "settings") {
            ContentView(model: model)
                .frame(minWidth: 760, minHeight: 520)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // .app 번들 밖에서(swift run) 실행해도 창이 앞에 뜨도록 한다.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

struct ContentView: View {
    @Bindable var model: SettingsModel

    var body: some View {
        VStack(spacing: 0) {
            TabView {
                RulesTab(model: model).tabItem { Text("규칙") }
                FoldersTab(model: model).tabItem { Text("감시 폴더") }
                PreviewTab(model: model).tabItem { Text("미리보기") }
            }
            .padding()
            Divider()
            footer.padding(12)
        }
    }

    private var footer: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(model.errors, id: \.self) { Text($0).foregroundStyle(.red) }
                if model.errors.isEmpty, !model.status.isEmpty { Text(model.status).foregroundStyle(.secondary) }
            }
            .font(.callout)
            Spacer()
            Button("되돌리기") { model.load() }
                .disabled(!model.hasChanges)
            Button("저장") { model.save() }
                .keyboardShortcut("s")
                .buttonStyle(.borderedProminent)
                .disabled(!model.hasChanges || !model.errors.isEmpty)
        }
    }
}

// MARK: - 규칙

struct RulesTab: View {
    @Bindable var model: SettingsModel

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading) {
                Text("위에서부터 처음 맞는 규칙 하나만 적용됩니다.").font(.caption).foregroundStyle(.secondary)
                List(selection: $model.selectedRule) {
                    ForEach(model.rules) { rule in
                        Text(rule.name.isEmpty ? "(이름 없음)" : rule.name).tag(rule.id)
                    }
                    .onMove { model.rules.move(fromOffsets: $0, toOffset: $1) }
                }
                HStack {
                    Button { model.addRule() } label: { Image(systemName: "plus") }
                    Button { model.removeSelectedRule() } label: { Image(systemName: "minus") }
                        .disabled(model.selectedRule == nil)
                    Spacer()
                    Button { model.moveSelectedRule(by: -1) } label: { Image(systemName: "chevron.up") }
                    Button { model.moveSelectedRule(by: 1) } label: { Image(systemName: "chevron.down") }
                }
            }
            .frame(width: 220)

            if let index = model.rules.firstIndex(where: { $0.id == model.selectedRule }) {
                RuleEditor(rule: $model.rules[index], chooseFolder: model.chooseFolder)
            } else {
                Text("왼쪽에서 규칙을 고르거나 + 로 추가하세요.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

struct RuleEditor: View {
    @Binding var rule: RuleDraft
    let chooseFolder: () -> String?

    var body: some View {
        Form {
            TextField("이름", text: $rule.name)

            Section("조건 (입력한 것은 모두 맞아야 함)") {
                TextField("확장자", text: $rule.ext, prompt: Text("pdf, docx, hwp"))
                TextField("파일명에 포함", text: $rule.nameContains, prompt: Text("영수증, receipt (하나만 맞아도 됨)"))
                TextField("파일명 정규식", text: $rule.nameRegex, prompt: Text("^스크린샷"))
                TextField("며칠 지난 파일만", text: $rule.olderThanDays, prompt: Text("비우면 바로 정리"))
            }

            Section("동작") {
                Picker("동작", selection: $rule.action) {
                    Text("폴더로 이동").tag(RuleAction.move)
                    Text("휴지통으로").tag(RuleAction.trash)
                }
                .pickerStyle(.segmented)
                if rule.action == .move {
                    HStack {
                        TextField("옮길 폴더", text: $rule.moveTo, prompt: Text("~/Documents/정리/{year}"))
                        Button("선택…") { if let path = chooseFolder() { rule.moveTo = path } }
                    }
                    Text("{year}, {month}, {day}를 쓰면 파일이 들어온 날짜로 바뀝니다.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - 감시 폴더

struct FoldersTab: View {
    @Bindable var model: SettingsModel
    @State private var selection: String?

    var body: some View {
        Form {
            Section("감시할 폴더 (맨 위에 있는 파일만 정리)") {
                List(selection: $selection) {
                    ForEach(model.folders, id: \.self) { Text($0).tag($0) }
                }
                .frame(minHeight: 160)
                HStack {
                    Button("폴더 추가…") {
                        if let path = model.chooseFolder(), !model.folders.contains(path) { model.folders.append(path) }
                    }
                    Button("제거") {
                        model.folders.removeAll { $0 == selection }
                        selection = nil
                    }
                    .disabled(selection == nil)
                }
            }
            Section("안정화 대기") {
                Stepper(value: $model.settleSeconds, in: 1...30, step: 1) {
                    Text("파일이 \(Int(model.settleSeconds))초 동안 변하지 않으면 정리")
                }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - 미리보기

struct PreviewTab: View {
    @Bindable var model: SettingsModel

    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Text("저장하지 않은 설정도 반영됩니다. 파일은 옮기지 않습니다.")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("미리보기 새로고침") { model.refreshPreview() }
                    .disabled(!model.errors.isEmpty)
            }
            Table(model.preview) {
                TableColumn("규칙", value: \.rule).width(min: 80, ideal: 110)
                TableColumn("파일") { Text($0.source.lastPathComponent) }
                TableColumn("결과") { action in
                    Text(action.action == .trash ? "휴지통"
                         : (action.destinationDir.map { ($0.path as NSString).abbreviatingWithTildeInPath } ?? ""))
                }
            }
        }
        .onAppear { if model.errors.isEmpty { model.refreshPreview() } }
    }
}

extension PlannedAction: Identifiable {
    public var id: String { source.path }
}
