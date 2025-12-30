import SwiftUI

@main
struct Lc0ChessApp: App {
    @StateObject private var viewModel = GameViewModel()
    @StateObject private var settings = AppSettings()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(viewModel)
                .environmentObject(settings)
                .frame(minWidth: 760, minHeight: 760)
                .preferredColorScheme(settings.colorScheme)
        }

        Settings {
            SettingsView()
                .environmentObject(viewModel)
                .environmentObject(settings)
                .preferredColorScheme(settings.colorScheme)
        }
    }
}
