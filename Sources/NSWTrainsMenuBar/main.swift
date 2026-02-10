import AppKit
import Carbon
import Foundation
import NSWTrainsCore

private func appLog(_ message: String) {
    AppLog.write("NSWTrainsMenuBar", message)
}

@MainActor
final class MenuBarController: NSObject {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu = NSMenu()
    private let titleItem = NSMenuItem(title: "Town Hall → Hurstville", action: nil, keyEquivalent: "")
    private let setOriginItem = NSMenuItem(title: "Set Origin…", action: #selector(setOrigin), keyEquivalent: "")
    private let setDestinationItem = NSMenuItem(title: "Set Destination…", action: #selector(setDestination), keyEquivalent: "")
    private let setAPIKeyItem = NSMenuItem(title: "Set API Key…", action: #selector(setAPIKey), keyEquivalent: "")
    private let setMinutesItem = NSMenuItem(title: "Set Minutes To Station…", action: #selector(setMinutesToStation), keyEquivalent: "")
    private let toggleShowTimeItem = NSMenuItem(title: "Show Time In Menubar", action: #selector(toggleShowTimeInMenubar), keyEquivalent: "")
    private let quitItem = NSMenuItem(title: "Quit", action: #selector(quit), keyEquivalent: "q")

    private var departureItems: [NSMenuItem] = []
    private var latestDepartures: [TrainDeparture] = []
    private var timer: Timer?
    private var client: TfNSWClient?
    private var route: RouteConfiguration
    private var ui: UIConfiguration
    private var apiKey: String?
    private let timeFormatter: DateFormatter

    init(configuration: AppConfiguration) {
        self.route = configuration.route
        self.ui = configuration.ui
        self.apiKey = configuration.apiKey
        self.client = nil

        let tf = DateFormatter()
        tf.locale = Locale(identifier: "en_AU")
        tf.timeStyle = .short
        tf.dateStyle = .none
        self.timeFormatter = tf

        super.init()

        rebuildClient()
        setupMenu()
        setupStatusItem()
        startPolling()
    }

    private func setupStatusItem() {
        applyStatusAppearance(nextDeparture: nil)
        statusItem.menu = menu
    }

    private func setupMenu() {
        titleItem.isEnabled = false
        titleItem.title = "\(route.origin) → \(route.destination)"

        menu.addItem(titleItem)
        menu.addItem(NSMenuItem.separator())

        setOriginItem.target = self
        setDestinationItem.target = self
        setAPIKeyItem.target = self
        setMinutesItem.target = self
        toggleShowTimeItem.target = self
        quitItem.target = self

        menu.addItem(setOriginItem)
        menu.addItem(setDestinationItem)
        menu.addItem(setAPIKeyItem)
        menu.addItem(setMinutesItem)
        menu.addItem(toggleShowTimeItem)
        menu.addItem(NSMenuItem.separator())
        menu.addItem(quitItem)

        let initial = NSMenuItem(title: "Loading departures...", action: nil, keyEquivalent: "")
        initial.isEnabled = false
        insertDepartureItems([initial])
        refreshSettingsMenuState()
    }

    private func startPolling() {
        appLog("Starting 60-second polling timer")
        Task { await fetchAndRender() }
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            guard let self else { return }
            appLog("Timer fired; refreshing departures")
            Task { await self.fetchAndRender() }
        }
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    @objc private func setOrigin() {
        if let value = promptForString(title: "Set Origin", message: "Example: Town Hall Station", initial: route.origin), !value.isEmpty {
            route = RouteConfiguration(origin: value, destination: route.destination)
            titleItem.title = "\(route.origin) → \(route.destination)"
            persistConfiguration()
            Task { await fetchAndRender() }
        }
    }

    @objc private func setDestination() {
        if let value = promptForString(title: "Set Destination", message: "Example: Hurstville Station", initial: route.destination), !value.isEmpty {
            route = RouteConfiguration(origin: route.origin, destination: value)
            titleItem.title = "\(route.origin) → \(route.destination)"
            persistConfiguration()
            Task { await fetchAndRender() }
        }
    }

    @objc private func setAPIKey() {
        let existing = apiKey ?? ""
        if let value = promptForString(title: "Set API Key", message: "TfNSW API key", initial: existing), !value.isEmpty {
            apiKey = value
            rebuildClient()
            refreshSettingsMenuState()
            persistConfiguration()
            Task { await fetchAndRender() }
        }
    }

    @objc private func setMinutesToStation() {
        let initial = String(ui.minutesToStation)
        guard let value = promptForString(title: "Set Minutes To Station", message: "Used for emoji urgency threshold", initial: initial),
              let parsed = Int(value.trimmingCharacters(in: .whitespacesAndNewlines)), parsed > 0 else {
            return
        }
        ui = UIConfiguration(showTimeInStatusBar: ui.showTimeInStatusBar, minutesToStation: parsed)
        refreshSettingsMenuState()
        persistConfiguration()
        renderStatusTitle(with: latestDepartures)
    }

    @objc private func toggleShowTimeInMenubar() {
        ui = UIConfiguration(showTimeInStatusBar: !ui.showTimeInStatusBar, minutesToStation: ui.minutesToStation)
        refreshSettingsMenuState()
        persistConfiguration()
        Task { await fetchAndRender() }
    }

    private func clearDepartureItems() {
        for item in departureItems {
            menu.removeItem(item)
        }
        departureItems.removeAll()
    }

    private func insertDepartureItems(_ items: [NSMenuItem]) {
        let insertionIndex = max(2, menu.items.count - 2)
        for (offset, item) in items.enumerated() {
            menu.insertItem(item, at: insertionIndex + offset)
        }
        departureItems = items
    }

    private func renderStatusTitle(with departures: [TrainDeparture]) {
        applyStatusAppearance(nextDeparture: departures.first?.departureDate)
    }

    private func applyStatusAppearance(nextDeparture: Date?) {
        guard let button = statusItem.button else { return }

        let emoji: String
        if let nextDeparture {
            let minutesAway = Int(nextDeparture.timeIntervalSinceNow / 60.0)
            if minutesAway <= ui.minutesToStation {
                emoji = "🔴"
            } else if minutesAway <= (ui.minutesToStation * 2) {
                emoji = "🟠"
            } else {
                emoji = "🟢"
            }
        } else {
            emoji = "⚪️"
        }
        button.image = nil

        if ui.showTimeInStatusBar {
            if let nextDeparture {
                button.title = "\(emoji) \(timeFormatter.string(from: nextDeparture))"
            } else {
                button.title = "\(emoji) --"
            }
        } else {
            button.title = emoji
        }
    }

    private func buildDepartureMenuItems(_ departures: [TrainDeparture]) -> [NSMenuItem] {
        if departures.isEmpty {
            let none = NSMenuItem(title: "No upcoming trains", action: nil, keyEquivalent: "")
            none.isEnabled = false
            return [none]
        }

        return departures.map { departure in
            let timeText = timeFormatter.string(from: departure.departureDate)
            let item = NSMenuItem(title: timeText, action: nil, keyEquivalent: "")
            item.isEnabled = false
            return item
        }
    }

    private func renderError(_ error: Error) {
        appLog("Render error: \(error.localizedDescription)")
        latestDepartures = []
        clearDepartureItems()
        let failure = NSMenuItem(title: "Failed to load departures", action: nil, keyEquivalent: "")
        failure.isEnabled = false
        insertDepartureItems([failure])
        renderStatusTitle(with: [])
    }

    private func renderSnapshot(_ snapshot: DepartureSnapshot) {
        latestDepartures = snapshot.departures
        clearDepartureItems()
        let items = buildDepartureMenuItems(snapshot.departures)
        insertDepartureItems(items)
        renderStatusTitle(with: snapshot.departures)
        let visible = items.map(\.title).joined(separator: ", ")
        appLog("Rendered \(items.count) departures: [\(visible)]")
    }

    private func fetchAndRender() async {
        appLog("Fetching latest departures for \(route.origin) -> \(route.destination)")
        guard let client else {
            renderError(TfNSWError.missingApiKey)
            return
        }
        do {
            let snapshot = try await client.fetchDepartures(route: route, limit: 8)
            renderSnapshot(snapshot)
        } catch {
            renderError(error)
        }
    }

    private func persistConfiguration() {
        do {
            try RouteConfigurationLoader.save(configuration: AppConfiguration(route: route, ui: ui, apiKey: apiKey))
            appLog("Saved configuration to Application Support")
        } catch {
            appLog("Failed saving configuration: \(error.localizedDescription)")
        }
    }

    private func refreshSettingsMenuState() {
        toggleShowTimeItem.state = ui.showTimeInStatusBar ? .on : .off
        setAPIKeyItem.state = (apiKey?.isEmpty == false) ? .on : .off
    }

    private func rebuildClient() {
        if let apiKey, !apiKey.isEmpty {
            client = TfNSWClient(apiKey: apiKey)
        } else {
            client = nil
        }
    }

    private func promptForString(title: String, message: String, initial: String) -> String? {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")

        let input = NSTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24))
        input.stringValue = initial
        alert.accessoryView = input

        return alert.runModal() == .alertFirstButtonReturn
            ? input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            : nil
    }

    func popMenuIfNeeded() {
        guard let button = statusItem.button else { return }
        statusItem.button?.performClick(nil)
        button.highlight(true)
    }
}

@MainActor
final class HotKeyManager {
    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private weak var controller: MenuBarController?

    init(controller: MenuBarController) {
        self.controller = controller
        register()
    }

    func teardown() {
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
            hotKeyRef = nil
        }
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
            eventHandlerRef = nil
        }
    }

    private func register() {
        let hotKeyID = EventHotKeyID(signature: OSType(0x54524E53), id: 1) // 'TRNS'
        let modifiers = UInt32(optionKey) | UInt32(cmdKey)
        let keyCode: UInt32 = 17 // T

        RegisterEventHotKey(keyCode, modifiers, hotKeyID, GetApplicationEventTarget(), 0, &hotKeyRef)

        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))

        let selfPointer = UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, userData in
                guard let userData else { return noErr }
                let manager = Unmanaged<HotKeyManager>.fromOpaque(userData).takeUnretainedValue()
                manager.controller?.popMenuIfNeeded()
                return noErr
            },
            1,
            &eventType,
            selfPointer,
            &eventHandlerRef
        )
    }
}

@main
struct NSWTrainsMenuBarApp {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)

        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: MenuBarController?
    private var hotKeyManager: HotKeyManager?

    func applicationDidFinishLaunching(_ notification: Notification) {
        appLog("Application launched")
        let configuration = RouteConfigurationLoader.loadAppConfiguration()
        let route = configuration.route
        let ui = configuration.ui
        appLog("Route configured: \(route.origin) -> \(route.destination)")
        appLog("UI configured: showTimeInStatusBar=\(ui.showTimeInStatusBar), minutesToStation=\(ui.minutesToStation)")
        let controller = MenuBarController(configuration: configuration)
        self.controller = controller
        self.hotKeyManager = HotKeyManager(controller: controller)
        appLog("Menu bar controller initialized")
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotKeyManager?.teardown()
    }
}
