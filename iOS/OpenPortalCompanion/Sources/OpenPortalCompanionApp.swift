import SwiftUI

@main
struct OpenPortalCompanionApp: App {
    @StateObject private var model = CompanionModel()

    var body: some Scene {
        WindowGroup {
            CompanionRootView(model: model)
        }
    }
}
