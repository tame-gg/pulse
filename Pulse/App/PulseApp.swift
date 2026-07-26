import SwiftUI
import AppKit

@main
struct PulseApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            SettingsView()
                .environmentObject(AppSettings.shared)
                .environmentObject(SensorEngine.shared)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var menuBarController: MenuBarController?
    private var unsupportedWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        guard ArchitectureGate.isAppleSilicon else {
            showUnsupportedArchitectureAlert()
            return
        }

        SensorEngine.shared.start()
        menuBarController = MenuBarController()
        menuBarController?.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        SensorEngine.shared.stop()
    }

    private func showUnsupportedArchitectureAlert() {
        let alert = NSAlert()
        alert.messageText = "Apple Silicon Required"
        alert.informativeText = ArchitectureGate.unsupportedMessage
        alert.alertStyle = .critical
        alert.addButton(withTitle: "Quit")
        alert.runModal()
        NSApp.terminate(nil)
    }
}
