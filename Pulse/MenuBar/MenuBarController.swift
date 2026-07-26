import AppKit
import SwiftUI

@MainActor
final class MenuBarController: NSObject, NSPopoverDelegate {
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var engine = SensorEngine.shared
    private var settings = AppSettings.shared
    private var lastRenderedText: String?
    private var observationTask: Task<Void, Never>?
    private var eventMonitor: Any?
    private var localEventMonitor: Any?
    private var defaultsObserver: NSObjectProtocol?

    func start() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.target = self
        item.button?.action = #selector(togglePopover(_:))
        item.button?.imagePosition = .imageLeading
        item.button?.imageScaling = .scaleProportionallyDown
        // Ensure the status button sends mouse-down actions (needed for toggle).
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        statusItem = item

        let popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        popover.contentSize = NSSize(width: 320, height: 520)
        popover.contentViewController = NSHostingController(
            rootView: DashboardView()
                .environmentObject(engine)
                .environmentObject(settings)
        )
        self.popover = popover

        updateButton(force: true)

        observationTask = Task { [weak self] in
            guard let self else { return }
            for await _ in NotificationCenter.default.notifications(named: .pulseSnapshotDidUpdate) {
                self.updateButton(force: false)
            }
        }

        defaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.updateButton(force: false)
            }
        }
    }

    @objc private func togglePopover(_ sender: Any?) {
        guard let popover else { return }
        if popover.isShown {
            closePopover()
        } else {
            showPopover()
        }
    }

    private func showPopover() {
        guard let button = statusItem?.button, let popover, !popover.isShown else { return }
        // Accessory apps often fail to auto-dismiss transient popovers unless we
        // activate briefly and install an outside-click monitor.
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        startEventMonitor()
    }

    private func closePopover() {
        popover?.performClose(nil)
        stopEventMonitor()
    }

    private func startEventMonitor() {
        stopEventMonitor()

        // Global: clicks in other apps / desktop (accessory apps need this).
        eventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                self?.closePopover()
            }
        }

        // Local: clicks in our process that land outside the popover content.
        localEventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self, let popover = self.popover, popover.isShown else { return event }
            if let contentView = popover.contentViewController?.view,
               let popoverWindow = contentView.window {
                let pointInScreen = event.window?.convertPoint(toScreen: event.locationInWindow)
                    ?? NSEvent.mouseLocation
                if !popoverWindow.frame.contains(pointInScreen) {
                    // Allow the status item button to handle toggle itself.
                    if let button = self.statusItem?.button,
                       let buttonWindow = button.window {
                        let buttonRect = button.convert(button.bounds, to: nil)
                        let buttonScreen = buttonWindow.convertToScreen(buttonRect)
                        if buttonScreen.contains(pointInScreen) {
                            return event
                        }
                    }
                    self.closePopover()
                }
            }
            return event
        }
    }

    private func stopEventMonitor() {
        if let eventMonitor {
            NSEvent.removeMonitor(eventMonitor)
            self.eventMonitor = nil
        }
        if let localEventMonitor {
            NSEvent.removeMonitor(localEventMonitor)
            self.localEventMonitor = nil
        }
    }

    // MARK: - NSPopoverDelegate

    func popoverDidClose(_ notification: Notification) {
        stopEventMonitor()
    }

    func popoverShouldClose(_ popover: NSPopover) -> Bool {
        true
    }

    private func updateButton(force: Bool) {
        guard let button = statusItem?.button else { return }
        let text = MenuBarTextBuilder.build(snapshot: engine.snapshot, settings: settings)
        guard force || text != lastRenderedText else { return }
        lastRenderedText = text

        let image = MenuBarRenderer.render(
            text: text,
            layout: settings.menuBarLayout
        )
        button.image = image
        button.title = ""
        button.toolTip = "Pulse — \(ArchitectureGate.chipName)"
    }
}

enum MenuBarRenderer {
    static func render(text: String, layout: MenuBarLayout) -> NSImage {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let primary = lines.first ?? text
        let secondary = lines.count > 1 ? lines[1] : nil

        let icon = PulseMenuBarIcon.image(size: NSSize(width: 14, height: 14))
        let primaryFont = NSFont.monospacedDigitSystemFont(ofSize: secondary == nil ? 11 : 10, weight: .semibold)
        let secondaryFont = NSFont.monospacedDigitSystemFont(ofSize: 9, weight: .medium)

        let primarySize = (primary as NSString).size(withAttributes: [.font: primaryFont])
        let secondarySize = secondary.map { ($0 as NSString).size(withAttributes: [.font: secondaryFont]) } ?? .zero
        let textWidth = max(primarySize.width, secondarySize.width)
        let height: CGFloat = 18
        let width = 4 + 14 + 4 + ceil(textWidth) + 4

        let image = NSImage(size: NSSize(width: width, height: height), flipped: false) { _ in
            let iconRect = NSRect(x: 4, y: (height - 14) / 2, width: 14, height: 14)
            icon.draw(in: iconRect)

            let textX = iconRect.maxX + 4
            if let secondary {
                let primaryY = height - primarySize.height - 1
                (primary as NSString).draw(
                    at: NSPoint(x: textX, y: primaryY),
                    withAttributes: [
                        .font: primaryFont,
                        .foregroundColor: NSColor.labelColor
                    ]
                )
                (secondary as NSString).draw(
                    at: NSPoint(x: textX, y: 1),
                    withAttributes: [
                        .font: secondaryFont,
                        .foregroundColor: NSColor.secondaryLabelColor
                    ]
                )
            } else {
                let y = (height - primarySize.height) / 2
                (primary as NSString).draw(
                    at: NSPoint(x: textX, y: y),
                    withAttributes: [
                        .font: primaryFont,
                        .foregroundColor: NSColor.labelColor
                    ]
                )
            }
            return true
        }
        image.isTemplate = false
        return image
    }
}

@MainActor
enum MenuBarTextBuilder {
    static func build(snapshot: SystemSnapshot, settings: AppSettings) -> String {
        let modules = settings.enabledModules
        let parts = modules.map { moduleLine($0, snapshot: snapshot, settings: settings) }
            .filter { !$0.isEmpty }

        switch settings.menuBarLayout {
        case .compact:
            if modules == [.cpu], let cpu = parts.first {
                return cpu
            }
            return parts.joined(separator: "  ")
        case .expanded:
            return parts.joined(separator: " · ")
        }
    }

    private static func moduleLine(
        _ module: MenuBarModule,
        snapshot: SystemSnapshot,
        settings: AppSettings
    ) -> String {
        let unit = settings.temperatureUnit
        switch module {
        case .cpu:
            let temp = unit.format(snapshot.cpu.temperatureCelsius)
            let rpm = snapshot.fans.first.flatMap(\.currentRPM)
            switch settings.menuBarLayout {
            case .compact:
                if let rpm {
                    return "\(temp)\n\(Formatters.rpm(rpm))"
                }
                return temp
            case .expanded:
                if let rpm {
                    return "CPU \(temp)  Fan \(Formatters.rpm(rpm))"
                }
                return "CPU \(temp)"
            }
        case .gpu:
            let usage = Formatters.percent(snapshot.gpu.utilizationPercent)
            let temp = unit.format(snapshot.gpu.temperatureCelsius)
            return settings.menuBarLayout == .compact ? "\(usage) \(temp)" : "GPU \(usage) \(temp)"
        case .memory:
            let used = Formatters.bytesPair(used: snapshot.memory.usedBytes, total: snapshot.memory.totalBytes)
            return settings.menuBarLayout == .compact ? used : "Mem \(used)"
        case .battery:
            guard snapshot.battery.isPresent, let pct = snapshot.battery.percentage else { return "" }
            return settings.menuBarLayout == .compact ? "\(pct)%" : "Bat \(pct)%"
        case .network:
            let down = Formatters.rate(snapshot.network.downloadBytesPerSecond)
            return settings.menuBarLayout == .compact ? "↓\(down)" : "Net ↓\(down)"
        case .storage:
            let used = Formatters.bytesPair(used: snapshot.storage.usedBytes, total: snapshot.storage.totalBytes)
            return settings.menuBarLayout == .compact ? used : "Disk \(used)"
        }
    }
}
