import SwiftUI
import AppKit
import CuitCore

@main
struct CuitApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        Settings {
            SettingsView()
                .environmentObject(delegate.store)
                .frame(minWidth: 720, minHeight: 480)
        }
    }
}
