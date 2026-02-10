import Foundation
import Testing
@testable import NSWTrainsCore

@Test("Route configuration loads from environment overrides")
func routeConfigurationFromEnvironment() {
    let previousOrigin = ProcessInfo.processInfo.environment["NSW_TRAINS_ORIGIN"]
    let previousDestination = ProcessInfo.processInfo.environment["NSW_TRAINS_DESTINATION"]

    setenv("NSW_TRAINS_ORIGIN", "Central Station", 1)
    setenv("NSW_TRAINS_DESTINATION", "Parramatta Station", 1)

    defer {
        if let previousOrigin {
            setenv("NSW_TRAINS_ORIGIN", previousOrigin, 1)
        } else {
            unsetenv("NSW_TRAINS_ORIGIN")
        }

        if let previousDestination {
            setenv("NSW_TRAINS_DESTINATION", previousDestination, 1)
        } else {
            unsetenv("NSW_TRAINS_DESTINATION")
        }
    }

    let route = RouteConfigurationLoader.load()
    #expect(route.origin == "Central Station")
    #expect(route.destination == "Parramatta Station")
}

@Test("UI configuration loads toggle and minutes from environment")
func uiConfigurationFromEnvironment() {
    let previousShowTime = ProcessInfo.processInfo.environment["NSW_TRAINS_STATUS_SHOW_TIME"]
    let previousMinutes = ProcessInfo.processInfo.environment["NSW_TRAINS_MINUTES_TO_STATION"]

    setenv("NSW_TRAINS_STATUS_SHOW_TIME", "false", 1)
    setenv("NSW_TRAINS_MINUTES_TO_STATION", "12", 1)

    defer {
        if let previousShowTime {
            setenv("NSW_TRAINS_STATUS_SHOW_TIME", previousShowTime, 1)
        } else {
            unsetenv("NSW_TRAINS_STATUS_SHOW_TIME")
        }

        if let previousMinutes {
            setenv("NSW_TRAINS_MINUTES_TO_STATION", previousMinutes, 1)
        } else {
            unsetenv("NSW_TRAINS_MINUTES_TO_STATION")
        }
    }

    let ui = RouteConfigurationLoader.loadUI()
    #expect(ui.showTimeInStatusBar == false)
    #expect(ui.minutesToStation == 12)
}

@Test("Configuration persists to file and can be loaded")
func configurationSaveAndLoad() throws {
    let fm = FileManager.default
    let appSupport = try #require(fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first)
    let configPath = appSupport.appendingPathComponent("NSWTrainsMenuBar/config.json")
    let backupPath = appSupport.appendingPathComponent("NSWTrainsMenuBar/config.json.bak.test")

    if fm.fileExists(atPath: backupPath.path) {
        try? fm.removeItem(at: backupPath)
    }
    if fm.fileExists(atPath: configPath.path) {
        try fm.moveItem(at: configPath, to: backupPath)
    }

    let previousOrigin = ProcessInfo.processInfo.environment["NSW_TRAINS_ORIGIN"]
    let previousDestination = ProcessInfo.processInfo.environment["NSW_TRAINS_DESTINATION"]
    let previousShowTime = ProcessInfo.processInfo.environment["NSW_TRAINS_STATUS_SHOW_TIME"]
    let previousMinutes = ProcessInfo.processInfo.environment["NSW_TRAINS_MINUTES_TO_STATION"]
    let previousPreferredKey = ProcessInfo.processInfo.environment["TFNSW_API_KEY"]
    let previousLegacyKey = ProcessInfo.processInfo.environment["TFSNW_API_KEY"]

    unsetenv("NSW_TRAINS_ORIGIN")
    unsetenv("NSW_TRAINS_DESTINATION")
    unsetenv("NSW_TRAINS_STATUS_SHOW_TIME")
    unsetenv("NSW_TRAINS_MINUTES_TO_STATION")
    unsetenv("TFNSW_API_KEY")
    unsetenv("TFSNW_API_KEY")

    defer {
        try? fm.removeItem(at: configPath)
        if fm.fileExists(atPath: backupPath.path) {
            try? fm.moveItem(at: backupPath, to: configPath)
        }

        if let previousOrigin { setenv("NSW_TRAINS_ORIGIN", previousOrigin, 1) } else { unsetenv("NSW_TRAINS_ORIGIN") }
        if let previousDestination { setenv("NSW_TRAINS_DESTINATION", previousDestination, 1) } else { unsetenv("NSW_TRAINS_DESTINATION") }
        if let previousShowTime { setenv("NSW_TRAINS_STATUS_SHOW_TIME", previousShowTime, 1) } else { unsetenv("NSW_TRAINS_STATUS_SHOW_TIME") }
        if let previousMinutes { setenv("NSW_TRAINS_MINUTES_TO_STATION", previousMinutes, 1) } else { unsetenv("NSW_TRAINS_MINUTES_TO_STATION") }
        if let previousPreferredKey { setenv("TFNSW_API_KEY", previousPreferredKey, 1) } else { unsetenv("TFNSW_API_KEY") }
        if let previousLegacyKey { setenv("TFSNW_API_KEY", previousLegacyKey, 1) } else { unsetenv("TFSNW_API_KEY") }
    }

    let saved = AppConfiguration(
        route: RouteConfiguration(origin: "Redfern Station", destination: "Chatswood Station"),
        ui: UIConfiguration(showTimeInStatusBar: false, minutesToStation: 9),
        apiKey: "file-key"
    )
    try RouteConfigurationLoader.save(configuration: saved)

    let loaded = RouteConfigurationLoader.loadAppConfiguration()
    #expect(loaded == saved)
}
