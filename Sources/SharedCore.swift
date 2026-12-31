import AppKit
import Carbon.HIToolbox
import ServiceManagement
import SwiftUI

private let hotKeySignature: OSType = 0x46515549 // "FQUI"
private let reviewMode = ProcessInfo.processInfo.environment["FQ_REVIEW"] == "1"
private let demoMode = ProcessInfo.processInfo.environment["FQ_DEMO"] == "1"
private let conceptPreview = Bundle.main.object(forInfoDictionaryKey: "FQConceptPreview") as? Bool ?? false
private let panelOriginDefaultsKey = "ForceQuit.lastPanelOrigin.v1"

struct RunningApplicationItem: Identifiable {
    let id: pid_t
    let name: String
    let icon: NSImage?
    let application: NSRunningApplication
}

@MainActor
final class QuitAppsModel: ObservableObject {
    @Published private(set) var applications: [RunningApplicationItem] = []
    @Published var selection: Set<pid_t> = []
    @Published var query = ""
    var onClose: (() -> Void)?
    private var lastDirectQuitAt = Date.distantPast

    init() {
        if demoMode {
            loadDemoApplications()
        } else {
            loadApplications()
        }
    }

    var filteredApplications: [RunningApplicationItem] {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuery.isEmpty else { return applications }
        return applications.filter {
            $0.name.localizedCaseInsensitiveContains(trimmedQuery)
        }
    }

    var allFilteredSelected: Bool {
        let filteredIDs = Set(filteredApplications.map(\.id))
        return !filteredIDs.isEmpty && filteredIDs.isSubset(of: selection)
    }

    func loadApplications() {
        guard !demoMode else { return }

        let ownPID = ProcessInfo.processInfo.processIdentifier
        let excludedBundleIdentifiers: Set<String> = [
            "com.apple.finder",
            "com.apple.shortcuts"
        ]

        applications = NSWorkspace.shared.runningApplications
            .filter { application in
                application.activationPolicy == .regular
                    && !application.isTerminated
                    && application.processIdentifier != ownPID
                    && application.bundleIdentifier.map {
                        !excludedBundleIdentifiers.contains($0)
                    } ?? true
            }
            .compactMap { application in
                guard let name = application.localizedName, !name.isEmpty else {
                    return nil
                }
                return RunningApplicationItem(
                    id: application.processIdentifier,
                    name: name,
                    icon: application.icon,
                    application: application
                )
            }
            .sorted {
                $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }

        selection = selection.filter { selectedPID in
            applications.contains { $0.id == selectedPID }
        }
    }

    func toggle(_ application: RunningApplicationItem) {
        if selection.contains(application.id) {
            selection.remove(application.id)
        } else {
            selection.insert(application.id)
        }
    }

    /// Sends a separate normal-quit request to one application without changing
    /// the selection used by the older batch workflow.
    func quit(_ application: RunningApplicationItem) {
        let now = Date()
        guard now.timeIntervalSince(lastDirectQuitAt) >= 0.25 else { return }
        lastDirectQuitAt = now
        if demoMode {
            selection.remove(application.id)
            applications.removeAll { $0.id == application.id }
            return
        }
        _ = application.application.terminate()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
            self?.loadApplications()
        }
    }

    func toggleSelectAllFiltered() {
        let filteredIDs = Set(filteredApplications.map(\.id))
        guard !filteredIDs.isEmpty else { return }
        if filteredIDs.isSubset(of: selection) {
            selection.subtract(filteredIDs)
        } else {
            selection.formUnion(filteredIDs)
        }
    }

    func clearSearch() {
        query = ""
    }

    func quitSelected() {
        guard !selection.isEmpty else { return }
        if demoMode {
            selection.removeAll()
            onClose?()
            return
        }
        for application in applications where selection.contains(application.id) {
            _ = application.application.terminate()
        }
        onClose?()
    }

    func cancel() {
        onClose?()
    }

    private func loadDemoApplications() {
        let seeds: [(pid_t, String, String)] = [
            (4812, "ChatGPT", "/Applications/ChatGPT.app"),
            (7341, "GitHub Desktop", "/Applications/GitHub Desktop.app"),
            (9056, "Visual Studio Code", "/Applications/Visual Studio Code.app"),
            (1288, "Safari", "/Applications/Safari.app"),
            (6120, "Calendar", "/System/Applications/Calendar.app"),
            (3427, "Music", "/System/Applications/Music.app"),
            (2194, "Notes", "/System/Applications/Notes.app"),
            (8235, "Calculator", "/System/Applications/Calculator.app")
        ]

        let current = NSRunningApplication.current
        applications = seeds.map { pid, name, path in
            let icon = FileManager.default.fileExists(atPath: path)
                ? NSWorkspace.shared.icon(forFile: path)
                : nil
            return RunningApplicationItem(
                id: pid,
                name: name,
                icon: icon,
                application: current
            )
        }
        if ProcessInfo.processInfo.environment["FQ_DEMO_EMPTY"] != "1" {
            selection = [4812, 9056]
        }
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xff) / 255,
            green: Double((hex >> 8) & 0xff) / 255,
            blue: Double(hex & 0xff) / 255,
            opacity: opacity
        )
    }
}

final class QuitAppsPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var panel: QuitAppsPanel?
    private let model = QuitAppsModel()
    private var statusItem: NSStatusItem?
    private var statusMenu: NSMenu?
    private var hotKeyRef: EventHotKeyRef?
    private var hotKeyHandlerRef: EventHandlerRef?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        model.onClose = { [weak self] in
            self?.hidePanel()
        }
        if !reviewMode {
            configureStatusItem()
            registerGlobalHotKey()
            if !conceptPreview {
                registerLoginItem()
            }
        }
        showPanel()
    }

    func applicationShouldHandleReopen(
        _ sender: NSApplication,
        hasVisibleWindows flag: Bool
    ) -> Bool {
        showPanel()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
        }
        if let hotKeyHandlerRef {
            RemoveEventHandler(hotKeyHandlerRef)
        }
    }

    @objc
    private func statusItemClicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        let requestsMenu =
            event?.type == .rightMouseUp
            || event?.modifierFlags.contains(.control) == true

        if requestsMenu, let statusMenu, let statusItem {
            statusItem.menu = statusMenu
            sender.performClick(nil)
            statusItem.menu = nil
        } else {
            showPanel()
        }
    }

    @objc
    private func openFromMenu() {
        showPanel()
    }

    @objc
    private func quitHelper() {
        NSApp.terminate(nil)
    }

    fileprivate func handleGlobalHotKey() {
        showPanel()
    }

    private func showPanel() {
        model.loadApplications()
        let contentSize = NSSize(width: ConceptSpec.width, height: ConceptSpec.height)

        if let panel {
            panel.setContentSize(contentSize)
            if !isReachable(origin: panel.frame.origin, size: contentSize) {
                center(panel)
            }
            panel.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let panel = QuitAppsPanel(
            contentRect: NSRect(origin: .zero, size: contentSize),
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.title = "Force Quit"
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.isReleasedWhenClosed = false
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.delegate = self
        panel.level = .floating
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(
            rootView: ConceptRootView(model: model)
        )

        self.panel = panel
        if let savedOrigin = savedPanelOrigin(),
           isReachable(origin: savedOrigin, size: contentSize) {
            panel.setFrameOrigin(savedOrigin)
        } else {
            center(panel)
        }
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowDidMove(_ notification: Notification) {
        guard let movedPanel = notification.object as? QuitAppsPanel,
              movedPanel === panel else { return }
        savePanelOrigin(movedPanel.frame.origin)
    }

    private func savePanelOrigin(_ origin: NSPoint) {
        UserDefaults.standard.set(
            [Double(origin.x), Double(origin.y)],
            forKey: panelOriginDefaultsKey
        )
    }

    private func savedPanelOrigin() -> NSPoint? {
        guard let values = UserDefaults.standard.array(forKey: panelOriginDefaultsKey) as? [NSNumber],
              values.count == 2 else { return nil }
        return NSPoint(x: values[0].doubleValue, y: values[1].doubleValue)
    }

    private func isReachable(origin: NSPoint, size: NSSize) -> Bool {
        let candidate = NSRect(origin: origin, size: size)
        return NSScreen.screens.contains { screen in
            let overlap = screen.frame.intersection(candidate)
            return overlap.width >= 1 && overlap.height >= 1
        }
    }

    private func hidePanel() {
        panel?.orderOut(nil)
    }

    private func configureStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = NSImage(
                systemSymbolName: ConceptSpec.statusSymbol,
                accessibilityDescription: "Force Quit"
            ) ?? NSImage(
                systemSymbolName: "power",
                accessibilityDescription: "Force Quit"
            )
            button.toolTip = "Force Quit · ⌃⌥Q"
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        let menu = NSMenu()
        let openItem = NSMenuItem(
            title: "Open Force Quit",
            action: #selector(openFromMenu),
            keyEquivalent: ""
        )
        openItem.target = self
        menu.addItem(openItem)
        menu.addItem(.separator())

        let shortcutItem = NSMenuItem(
            title: "Shortcut: ⌃⌥Q",
            action: nil,
            keyEquivalent: ""
        )
        shortcutItem.isEnabled = false
        menu.addItem(shortcutItem)
        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "Quit Background Helper",
            action: #selector(quitHelper),
            keyEquivalent: ""
        )
        quitItem.target = self
        menu.addItem(quitItem)

        statusMenu = menu
        statusItem = item
    }

    private func registerGlobalHotKey() {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, userData in
                guard let userData else { return OSStatus(eventNotHandledErr) }
                let delegate = Unmanaged<AppDelegate>
                    .fromOpaque(userData)
                    .takeUnretainedValue()
                DispatchQueue.main.async {
                    delegate.handleGlobalHotKey()
                }
                return noErr
            },
            1,
            &eventType,
            Unmanaged.passUnretained(self).toOpaque(),
            &hotKeyHandlerRef
        )

        let hotKeyID = EventHotKeyID(signature: hotKeySignature, id: 1)
        let status = RegisterEventHotKey(
            UInt32(kVK_ANSI_Q),
            UInt32(controlKey | optionKey),
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )

        if status != noErr {
            NSLog("Unable to register global hotkey: %d", status)
        }
    }

    private func registerLoginItem() {
        do {
            let service = SMAppService.mainApp
            if service.status != .enabled {
                try service.register()
            }
        } catch {
            NSLog("Unable to register login item: %@", error.localizedDescription)
        }
    }

    private func center(_ panel: NSPanel) {
        guard let screen = NSScreen.main else { return }
        let screenFrame = screen.visibleFrame
        let panelFrame = panel.frame
        panel.setFrameOrigin(
            NSPoint(
                x: screenFrame.midX - panelFrame.width / 2,
                y: screenFrame.midY - panelFrame.height / 2 + 24
            )
        )
    }
}

@main
enum Main {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}
