import Foundation
import MapKit
import TodoCalendarCore

@MainActor
final class LocationSearchService: ObservableObject {
    @Published private(set) var results: [TaskLocation] = []
    @Published private(set) var isSearching = false

    func clear() {
        results = []
        isSearching = false
    }

    func search(_ query: String) async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            results = []
            return
        }

        isSearching = true
        defer { isSearching = false }

        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = trimmed

        do {
            let response = try await MKLocalSearch(request: request).start()
            results = response.mapItems.prefix(6).map { item in
                TaskLocation(
                    name: item.name ?? trimmed,
                    address: item.placemark.title ?? "",
                    latitude: item.placemark.coordinate.latitude,
                    longitude: item.placemark.coordinate.longitude
                )
            }
        } catch {
            results = []
        }
    }

    func nearestLocation(for query: String) async -> TaskLocation? {
        await search(query)
        return results.first
    }

    func candidateLocations(for query: String) async -> [TaskLocation] {
        await search(query)
        return results
    }
}
