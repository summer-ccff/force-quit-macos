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

final class ClientWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var panel: ClientWindow?
    private let model = QuitAppsModel()
    private var statusItem: NSStatusItem?
    private var statusMenu: NSMenu?
    private var hotKeyRef: EventHotKeyRef?
    private var hotKeyHandlerRef: EventHandlerRef?
    private var preZoomFrame: NSRect?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        configureMainMenu()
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

    private func configureMainMenu() {
        let mainMenu = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu(title: "Force Quit")
        let about = NSMenuItem(
            title: "About Force Quit",
            action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
            keyEquivalent: ""
        )
        about.target = NSApp
        appMenu.addItem(about)
        appMenu.addItem(.separator())
        let hide = NSMenuItem(
            title: "Hide Force Quit",
            action: #selector(NSApplication.hide(_:)),
            keyEquivalent: "h"
        )
        hide.target = NSApp
        appMenu.addItem(hide)
        let hideOthers = NSMenuItem(
            title: "Hide Others",
            action: #selector(NSApplication.hideOtherApplications(_:)),
            keyEquivalent: "h"
        )
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        hideOthers.target = NSApp
        appMenu.addItem(hideOthers)
        let showAll = NSMenuItem(
            title: "Show All",
            action: #selector(NSApplication.unhideAllApplications(_:)),
            keyEquivalent: ""
        )
        showAll.target = NSApp
        appMenu.addItem(showAll)
        appMenu.addItem(.separator())
        let quit = NSMenuItem(
            title: "Quit Force Quit",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        quit.target = NSApp
        appMenu.addItem(quit)
        appItem.submenu = appMenu
        mainMenu.addItem(appItem)

        let fileItem = NSMenuItem()
        let fileMenu = NSMenu(title: "File")
        fileMenu.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        fileItem.submenu = fileMenu
        mainMenu.addItem(fileItem)

        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu
        mainMenu.addItem(editItem)

        let windowItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        windowMenu.addItem(.separator())
        windowMenu.addItem(withTitle: "Bring All to Front", action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: "")
        windowItem.submenu = windowMenu
        mainMenu.addItem(windowItem)
        NSApp.windowsMenu = windowMenu
        NSApp.mainMenu = mainMenu
    }

    func applicationShouldHandleReopen(
        _ sender: NSApplication,
        hasVisibleWindows flag: Bool
    ) -> Bool {
        if let panel, panel.isMiniaturized { panel.deminiaturize(nil) }
        showPanel()
        return true
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        hidePanel()
        return false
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
            if panel.isMiniaturized { panel.deminiaturize(nil) }
            if preZoomFrame == nil, panel.frame.size != contentSize {
                panel.setContentSize(contentSize)
            }
            if !isReachable(origin: panel.frame.origin, size: panel.frame.size) {
                center(panel)
            }
            panel.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let panel = ClientWindow(
            contentRect: NSRect(origin: .zero, size: contentSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.title = "Force Quit"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.backgroundColor = ConceptSpec.windowBackground
        panel.isOpaque = true
        panel.isReleasedWhenClosed = false
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.delegate = self
        panel.level = .normal
        panel.collectionBehavior = [.moveToActiveSpace]
        panel.minSize = NSSize(width: ConceptSpec.minWidth, height: ConceptSpec.minHeight)
        panel.contentView = NSHostingView(
            rootView: ConceptRootView(model: model)
        )
        panel.standardWindowButton(.closeButton)?.target = self
        panel.standardWindowButton(.closeButton)?.action = #selector(closeWindow(_:))
        panel.standardWindowButton(.miniaturizeButton)?.target = self
        panel.standardWindowButton(.miniaturizeButton)?.action = #selector(minimizeWindow(_:))
        panel.standardWindowButton(.zoomButton)?.target = self
        panel.standardWindowButton(.zoomButton)?.action = #selector(toggleZoom(_:))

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

    @objc private func closeWindow(_ sender: Any?) {
        hidePanel()
    }

    @objc private func minimizeWindow(_ sender: Any?) {
        _ = panel?.miniaturize(sender)
    }

    @objc private func toggleZoom(_ sender: Any?) {
        guard let panel else { return }
        if let saved = preZoomFrame {
            panel.setFrame(saved, display: true, animate: true)
            preZoomFrame = nil
        } else {
            guard let screen = panel.screen ?? NSScreen.main else { return }
            preZoomFrame = panel.frame
            panel.setFrame(screen.visibleFrame, display: true, animate: true)
        }
    }

    func windowDidMove(_ notification: Notification) {
        guard preZoomFrame == nil,
              let movedPanel = notification.object as? ClientWindow,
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

    private func center(_ panel: NSWindow) {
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
