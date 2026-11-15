import AppKit
import SwiftUI
import TidyCore

@main
struct TidySettingsApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var model = SettingsModel()

    var body: some Scene {
        Window("Tidy", id: "settings") {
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
