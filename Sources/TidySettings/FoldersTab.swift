import SwiftUI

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
