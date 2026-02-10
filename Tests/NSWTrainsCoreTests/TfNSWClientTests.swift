import Foundation
import Testing
@testable import NSWTrainsCore

@Test("Extracts and sorts unique train departures")
func extractsSortedUniqueTrainDepartures() throws {
    let json = """
    {
      "journeys": [
        {
          "legs": [
            {
              "origin": {
                "departureTimeEstimated": "2026-02-10T17:35:00Z",
                "departureTimePlanned": "2026-02-10T17:36:00Z"
              },
              "transportation": { "product": { "class": 1 } }
            }
          ]
        },
        {
          "legs": [
            {
              "origin": {
                "departureTimeEstimated": "2026-02-10T17:35:00Z"
              },
              "transportation": { "product": { "class": 1 } }
            }
          ]
        },
        {
          "legs": [
            {
              "origin": {
                "departureTimePlanned": "2026-02-10T17:50:00Z"
              },
              "transportation": { "product": { "class": 1 } }
            }
          ]
        },
        {
          "legs": [
            {
              "origin": {
                "departureTimeEstimated": "2026-02-10T17:40:00Z"
              },
              "transportation": { "product": { "class": 5 } }
            }
          ]
        }
      ]
    }
    """

    let data = try #require(json.data(using: .utf8))
    let response = try JSONDecoder().decode(TripResponse.self, from: data)

    let departures = TfNSWClient.extractTrainDepartures(from: response)

    #expect(departures.count == 2)
    #expect(iso(departures[0].departureDate) == "2026-02-10T17:35:00Z")
    #expect(iso(departures[1].departureDate) == "2026-02-10T17:50:00Z")
}

@Test("Client init from app configuration requires API key")
func configurationApiKeyRequired() {
    let configuration = AppConfiguration(
        route: .default,
        ui: .default,
        apiKey: nil
    )

    #expect(throws: TfNSWError.missingApiKey) {
        _ = try TfNSWClient.from(configuration: configuration)
    }
}

private func iso(_ date: Date) -> String {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime]
    return formatter.string(from: date)
}
