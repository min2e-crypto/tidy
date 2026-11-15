import SwiftUI
import TidyCore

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
