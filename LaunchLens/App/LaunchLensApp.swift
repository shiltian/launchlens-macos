import SwiftUI

@main
struct LaunchLensApp: App {
  var body: some Scene {
    WindowGroup {
      ItemListView()
        .frame(minWidth: 1080, minHeight: 680)
    }
    .windowStyle(.titleBar)

    Settings {
      SettingsView()
    }
  }
}
