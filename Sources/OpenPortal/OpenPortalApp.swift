import AppKit
import SwiftUI

@main
struct OpenPortalApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("OpenPortal", systemImage: "rectangle.portrait.and.arrow.right") {
            MenuBarContent(model: appDelegate.model)
        }
        Settings {
            SettingsRootView(model: appDelegate.model)
        }
    }
}

struct MenuBarContent: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Button("Settings…") { model.openSettings() }
        Button("Test Portal Transfer") { model.runDemoTransfer() }
            .disabled(!model.settings.portalEnabled)
        Button("Clear Stack") { model.clearStack() }
            .disabled(model.stackItems.isEmpty)
        Divider()
        Text(model.statusLine)
        Divider()
        Button("Quit OpenPortal") {
            NSApp.terminate(nil)
        }
    }
}
