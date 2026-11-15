import SwiftUI
import TidyCore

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
