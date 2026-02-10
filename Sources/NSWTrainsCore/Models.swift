import Foundation

public struct RouteConfiguration: Equatable, Sendable, Codable {
    public let origin: String
    public let destination: String

    public init(origin: String, destination: String) {
        self.origin = origin
        self.destination = destination
    }

    public static let `default` = RouteConfiguration(
        origin: "Town Hall Station",
        destination: "Hurstville Station"
    )
}

public struct UIConfiguration: Equatable, Sendable, Codable {
    public let showTimeInStatusBar: Bool
    public let minutesToStation: Int

    public init(showTimeInStatusBar: Bool, minutesToStation: Int) {
        self.showTimeInStatusBar = showTimeInStatusBar
        self.minutesToStation = max(1, minutesToStation)
    }

    public static let `default` = UIConfiguration(
        showTimeInStatusBar: true,
        minutesToStation: 15
    )
}

public struct AppConfiguration: Equatable, Sendable, Codable {
    public let route: RouteConfiguration
    public let ui: UIConfiguration
    public let apiKey: String?

    public init(route: RouteConfiguration, ui: UIConfiguration, apiKey: String? = nil) {
        self.route = route
        self.ui = ui
        let trimmed = apiKey?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.apiKey = (trimmed?.isEmpty == true) ? nil : trimmed
    }

    public static let `default` = AppConfiguration(
        route: .default,
        ui: .default,
        apiKey: nil
    )
}

public struct TrainDeparture: Equatable, Sendable {
    public let departureDate: Date

    public init(departureDate: Date) {
        self.departureDate = departureDate
    }
}

public struct DepartureSnapshot: Equatable, Sendable {
    public let departures: [TrainDeparture]
    public let fetchedAt: Date

    public init(departures: [TrainDeparture], fetchedAt: Date) {
        self.departures = departures
        self.fetchedAt = fetchedAt
    }
}

public enum TfNSWError: Error, LocalizedError, Equatable {
    case missingApiKey
    case stopNotFound(String)
    case invalidResponse
    case apiError(String)

    public var errorDescription: String? {
        switch self {
        case .missingApiKey:
            return "Missing TfNSW API key. Use Set API Key… in the menu, or set TFNSW_API_KEY."
        case let .stopNotFound(name):
            return "Could not resolve stop: \(name)."
        case .invalidResponse:
            return "Invalid response from TfNSW API."
        case let .apiError(message):
            return "TfNSW API error: \(message)"
        }
    }
}
