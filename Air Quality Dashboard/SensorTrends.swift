import Foundation

nonisolated enum Trend: String, Codable {
    case up, down
}

nonisolated enum Metric: String, CaseIterable {
    case pm25, co2, temperature, humidity

    /// Decimal places shown on screen, and so compared for trends.
    var digits: Int {
        switch self {
        case .pm25, .temperature: return 1
        case .co2, .humidity: return 0
        }
    }

    func value(in sensor: SensorReading) -> Double? {
        switch self {
        case .pm25: return sensor.pm25
        case .co2: return sensor.co2
        case .temperature: return sensor.temperature
        case .humidity: return sensor.humidity
        }
    }
}

/// Remembers which way each reading last moved. The trend compares the current
/// reading with the most recent one that was different, so it stays put while
/// the number on screen doesn't change.
nonisolated struct SensorTrends: Codable {
    private struct Entry: Codable {
        /// The displayed number without its decimal point: 21.5 is 215.
        var value: Int
        var trend: Trend?
    }

    private var entries: [String: Entry] = [:]

    private static func key(_ id: UUID, _ metric: Metric) -> String {
        "\(id.uuidString).\(metric.rawValue)"
    }

    func trend(of metric: Metric, for id: UUID) -> Trend? {
        entries[Self.key(id, metric)]?.trend
    }

    mutating func record(_ sensors: [SensorReading]) {
        for sensor in sensors {
            for metric in Metric.allCases {
                guard let reading = metric.value(in: sensor) else { continue }
                // Round exactly as the display does (halves go to even).
                let scale: Double = metric.digits == 0 ? 1 : 10
                let value = Int((reading * scale).rounded(.toNearestOrEven))
                let key = Self.key(sensor.id, metric)
                guard let last = entries[key] else {
                    entries[key] = Entry(value: value, trend: nil)
                    continue
                }
                if value != last.value {
                    entries[key] = Entry(value: value, trend: value > last.value ? .up : .down)
                }
            }
        }
    }

    // Saved so the arrows are still there after the app is reopened.
    private static let defaultsKey = "sensorTrends"

    static func load() -> SensorTrends {
        UserDefaults.standard.data(forKey: defaultsKey)
            .flatMap { try? JSONDecoder().decode(SensorTrends.self, from: $0) } ?? SensorTrends()
    }

    func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: Self.defaultsKey)
    }
}
