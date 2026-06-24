import Foundation

public struct TaskLocation: Codable, Hashable, Sendable {
    public var name: String
    public var address: String
    public var latitude: Double?
    public var longitude: Double?

    public init(
        name: String = "",
        address: String = "",
        latitude: Double? = nil,
        longitude: Double? = nil
    ) {
        self.name = name
        self.address = address
        self.latitude = latitude
        self.longitude = longitude
    }

    public var isEmpty: Bool {
        name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
