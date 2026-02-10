import Foundation

public enum RouteConfigurationLoader {
    public static func loadAppConfiguration() -> AppConfiguration {
        let env = ProcessInfo.processInfo.environment
        let envAPIKey = env["TFNSW_API_KEY"] ?? env["TFSNW_API_KEY"]
        let fileConfig = loadRawConfigFile()
        return AppConfiguration(
            route: load(),
            ui: loadUI(),
            apiKey: envAPIKey ?? fileConfig?.apiKey
        )
    }

    public static func load() -> RouteConfiguration {
        let env = ProcessInfo.processInfo.environment
        let fileConfig = loadFromConfigFile()

        let origin = env["NSW_TRAINS_ORIGIN"] ?? fileConfig?.origin ?? RouteConfiguration.default.origin
        let destination = env["NSW_TRAINS_DESTINATION"] ?? fileConfig?.destination ?? RouteConfiguration.default.destination

        return RouteConfiguration(
            origin: origin.trimmingCharacters(in: .whitespacesAndNewlines),
            destination: destination.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    public static func loadUI() -> UIConfiguration {
        let env = ProcessInfo.processInfo.environment
        let fileConfig = loadRawConfigFile()

        let showTime = env["NSW_TRAINS_STATUS_SHOW_TIME"]
            .flatMap(parseBool)
            ?? fileConfig?.showTimeInStatusBar
            ?? UIConfiguration.default.showTimeInStatusBar

        let minutesToStation = env["NSW_TRAINS_MINUTES_TO_STATION"]
            .flatMap(Int.init)
            ?? fileConfig?.minutesToStation
            ?? UIConfiguration.default.minutesToStation

        return UIConfiguration(
            showTimeInStatusBar: showTime,
            minutesToStation: max(1, minutesToStation)
        )
    }

    public static func save(configuration: AppConfiguration) throws {
        guard let configPath = configFilePath() else { return }
        let fm = FileManager.default
        try fm.createDirectory(at: configPath.deletingLastPathComponent(), withIntermediateDirectories: true)

        let file = ConfigFile(
            origin: configuration.route.origin,
            destination: configuration.route.destination,
            showTimeInStatusBar: configuration.ui.showTimeInStatusBar,
            minutesToStation: configuration.ui.minutesToStation,
            apiKey: configuration.apiKey
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(file)
        try data.write(to: configPath, options: [.atomic])
    }

    private static func loadFromConfigFile() -> RouteConfiguration? {
        guard let parsed = loadRawConfigFile() else { return nil }
        guard let origin = parsed.origin, let destination = parsed.destination else { return nil }
        return RouteConfiguration(origin: origin, destination: destination)
    }

    private static func loadRawConfigFile() -> ConfigFile? {
        guard let configPath = configFilePath() else { return nil }
        guard let data = try? Data(contentsOf: configPath) else { return nil }
        return try? JSONDecoder().decode(ConfigFile.self, from: data)
    }

    private static func configFilePath() -> URL? {
        let fm = FileManager.default
        guard let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        return appSupport.appendingPathComponent("NSWTrainsMenuBar/config.json")
    }
}

private struct ConfigFile: Codable {
    let origin: String?
    let destination: String?
    let showTimeInStatusBar: Bool?
    let minutesToStation: Int?
    let apiKey: String?
}

private func parseBool(_ value: String) -> Bool? {
    switch value.lowercased() {
    case "1", "true", "yes", "on":
        return true
    case "0", "false", "no", "off":
        return false
    default:
        return nil
    }
}
