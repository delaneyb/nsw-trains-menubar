import Foundation

public actor TfNSWClient {
    private let apiKey: String
    private let session: URLSession
    private let baseURL = URL(string: "https://api.transport.nsw.gov.au/v1/tp")!
    private var stopIDCache: [String: String] = [:]

    public init(apiKey: String, session: URLSession = .shared) {
        self.apiKey = apiKey
        self.session = session

    }

    public func fetchDepartures(route: RouteConfiguration, limit: Int = 8) async throws -> DepartureSnapshot {
        Self.log("Fetching departures (limit=\(limit), origin=\(route.origin), destination=\(route.destination))")
        let originID = try await stopID(for: route.origin)
        let destinationID = try await stopID(for: route.destination)

        let queryItems = [
            URLQueryItem(name: "outputFormat", value: "rapidJSON"),
            URLQueryItem(name: "coordOutputFormat", value: "EPSG:4326"),
            URLQueryItem(name: "depArrMacro", value: "dep"),
            URLQueryItem(name: "type_origin", value: "stop"),
            URLQueryItem(name: "name_origin", value: originID),
            URLQueryItem(name: "type_destination", value: "stop"),
            URLQueryItem(name: "name_destination", value: destinationID),
            URLQueryItem(name: "calcNumberOfTrips", value: String(max(limit * 2, 12))),
            URLQueryItem(name: "TfNSWTR", value: "true"),
            URLQueryItem(name: "version", value: "10.2.1.42")
        ]

        let request = try makeRequest(path: "trip", queryItems: queryItems)
        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse, (200 ..< 300).contains(httpResponse.statusCode) else {
            throw TfNSWError.invalidResponse
        }

        let tripResponse = try JSONDecoder().decode(TripResponse.self, from: data)
        if let message = tripResponse.error?.message {
            throw TfNSWError.apiError(message)
        }

        let departures = Self.extractTrainDepartures(from: tripResponse)
        Self.log("Fetched \(departures.count) candidate departures")
        return DepartureSnapshot(
            departures: Array(departures.prefix(limit)),
            fetchedAt: Date()
        )
    }

    private func stopID(for stopName: String) async throws -> String {
        if let cached = stopIDCache[stopName] {
            return cached
        }
        let resolved = try await resolveStopId(name: stopName)
        stopIDCache[stopName] = resolved
        Self.log("Resolved stop id: \(stopName) -> \(resolved)")
        return resolved
    }

    private func resolveStopId(name: String) async throws -> String {
        let queryItems = [
            URLQueryItem(name: "outputFormat", value: "rapidJSON"),
            URLQueryItem(name: "coordOutputFormat", value: "EPSG:4326"),
            URLQueryItem(name: "type_sf", value: "any"),
            URLQueryItem(name: "name_sf", value: name),
            URLQueryItem(name: "TfNSWSF", value: "true"),
            URLQueryItem(name: "version", value: "10.2.1.42")
        ]

        let request = try makeRequest(path: "stop_finder", queryItems: queryItems)
        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse, (200 ..< 300).contains(httpResponse.statusCode) else {
            throw TfNSWError.invalidResponse
        }

        let stopResponse = try JSONDecoder().decode(StopFinderResponse.self, from: data)
        if let message = stopResponse.error?.message {
            throw TfNSWError.apiError(message)
        }

        let preferred = stopResponse.locations?.first { location in
            location.type == "stop" && (location.modes?.contains(1) ?? false)
        }

        if let id = preferred?.id {
            Self.log("Stop lookup '\(name)' -> \(id)")
            return id
        }

        throw TfNSWError.stopNotFound(name)
    }

    private func makeRequest(path: String, queryItems: [URLQueryItem]) throws -> URLRequest {
        var components = URLComponents(url: baseURL.appending(path: path), resolvingAgainstBaseURL: false)
        components?.queryItems = queryItems

        guard let url = components?.url else {
            throw TfNSWError.invalidResponse
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("apikey \(apiKey)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 15
        Self.log("Requesting \(path) with \(queryItems.count) query params")
        return request
    }

    private static func parseDate(_ raw: String) -> Date? {
        let withFractional = ISO8601DateFormatter()
        withFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let parsed = withFractional.date(from: raw) {
            return parsed
        }
        let nonFractional = ISO8601DateFormatter()
        nonFractional.formatOptions = [.withInternetDateTime]
        return nonFractional.date(from: raw)
    }

    static func extractTrainDepartures(from response: TripResponse) -> [TrainDeparture] {
        let departures = response.journeys?.compactMap { journey -> Date? in
            guard let firstLeg = journey.legs?.first else { return nil }
            let productClass = firstLeg.transportation?.product?.classValue
            guard productClass == 1 else { return nil }

            if let estimated = firstLeg.origin?.departureTimeEstimated, let date = parseDate(estimated) {
                return date
            }
            if let planned = firstLeg.origin?.departureTimePlanned, let date = parseDate(planned) {
                return date
            }
            return nil
        } ?? []

        let uniqueSorted = Array(Set(departures)).sorted()
        return uniqueSorted.map(TrainDeparture.init)
    }

    private static func log(_ message: String) {
        AppLog.write("TfNSWClient", message)
    }
}

public extension TfNSWClient {
    static func from(configuration: AppConfiguration, session: URLSession = .shared) throws -> TfNSWClient {
        let environment = ProcessInfo.processInfo.environment
        let apiKey = environment["TFNSW_API_KEY"] ?? environment["TFSNW_API_KEY"] ?? configuration.apiKey ?? ""
        guard !apiKey.isEmpty else {
            throw TfNSWError.missingApiKey
        }
        return TfNSWClient(apiKey: apiKey, session: session)
    }
}

// MARK: - Response models

struct APIError: Decodable {
    let message: String?
}

struct StopFinderResponse: Decodable {
    let error: APIError?
    let locations: [StopLocation]?
}

struct StopLocation: Decodable {
    let id: String?
    let type: String?
    let modes: [Int]?
}

struct TripResponse: Decodable {
    let error: APIError?
    let journeys: [Journey]?
}

struct Journey: Decodable {
    let legs: [Leg]?
}

struct Leg: Decodable {
    let origin: LegStop?
    let transportation: Transportation?
}

struct LegStop: Decodable {
    let departureTimeEstimated: String?
    let departureTimePlanned: String?
}

struct Transportation: Decodable {
    let product: Product?
}

struct Product: Decodable {
    let classValue: Int?

    enum CodingKeys: String, CodingKey {
        case classValue = "class"
    }
}
