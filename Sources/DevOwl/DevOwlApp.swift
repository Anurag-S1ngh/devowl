import AppKit
import DevOwlCore
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Menu bar only: no Dock icon, even when run unbundled via `swift run DevOwl`.
        NSApp.setActivationPolicy(.accessory)
    }
}

@main
struct DevOwlApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = DevOwlModel()

    var body: some Scene {
        MenuBarExtra {
            DevOwlPanel(model: model)
        } label: {
            MenuBarLabel(model: model)
                .task { model.start() }
        }
        .menuBarExtraStyle(.window)
    }
}

struct MenuBarLabel: View {
    let model: DevOwlModel

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: model.isLowOnSpace ? "exclamationmark.triangle.fill" : "bird.fill")
            if let free = model.freeSpace {
                Text(DiskUsage.format(free))
            }
        }
    }
}
