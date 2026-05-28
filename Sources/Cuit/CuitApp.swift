import SwiftUI
import AppKit
import CuitCore

@main
struct CuitApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        // AppDelegate owns a manual NSWindow for Settings so the popover
        // (hosted outside the SwiftUI scene graph) can still open it.
        // An empty Settings scene keeps the Cmd+, shortcut wired natively.
        Settings { EmptyView() }
    }
}
