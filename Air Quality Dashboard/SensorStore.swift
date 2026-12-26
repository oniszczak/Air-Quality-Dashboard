//
//  SensorStore.swift
//  Air Quality Dashboard
//
//  Created by ALEKSANDER ONISZCZAK on 2026-07-18.
//

import Foundation
import HomeKit
import Observation

/// The latest readings from one HomeKit accessory.
nonisolated struct SensorReading: Identifiable {
    let id: UUID
    let name: String
    var isReachable = true
    var pm25: Double?
    var co2: Double?
    var temperature: Double?
    var humidity: Double?
}

/// Discovers air quality sensors in the HomeKit home and keeps their
/// readings up to date, both via pushed notifications and a periodic re-read.
@Observable
final class SensorStore: NSObject {
    private(set) var sensors: [SensorReading] = []
    private(set) var trends = SensorTrends.load()
    private(set) var statusMessage: String? = "Connecting to HomeKit…"

    @ObservationIgnored private var homeManager: HMHomeManager?
    @ObservationIgnored private var trackedCharacteristics: [UUID: [HMCharacteristic]] = [:]

    private static let trackedTypes: Set<String> = [
        HMCharacteristicTypePM2_5Density,
        HMCharacteristicTypeCarbonDioxideLevel,
        HMCharacteristicTypeCurrentTemperature,
        HMCharacteristicTypeCurrentRelativeHumidity,
    ]

    @ObservationIgnored private var hasLoadedHomes = false

    /// Creating the HMHomeManager triggers the HomeKit permission prompt, so
    /// this is deferred until the UI is on screen. Call it from onAppear, not
    /// from a Task: HomeKit's initializer misbehaves in Swift Concurrency
    /// contexts ("unsafeForcedSync" warnings).
    func start() {
        guard homeManager == nil else { return }
        let manager = HMHomeManager()
        manager.delegate = self
        homeManager = manager
        scheduleConnectionHint()
    }

    /// If HomeKit never delivers home data (e.g. Simulator, or no iCloud Home
    /// sync on this machine), explain that instead of spinning forever.
    private func scheduleConnectionHint() {
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(10))
            guard let self, !self.hasLoadedHomes else { return }
            self.statusMessage = """
            Still connecting to HomeKit…

            The Simulator can't reach your home — run the app on a real device. \
            On this device, make sure you're signed into iCloud and that Home \
            is enabled in iCloud settings.
            """
        }
    }

    /// Rebuilds the sensor list from current HomeKit data — picks up renamed,
    /// added, and removed accessories — and re-reads all values. Called when
    /// the app returns to the foreground.
    func reloadFromHomeKit() {
        guard hasLoadedHomes else { return }
        rebuildSensorList()
    }

    /// Fallback for bridges that don't push characteristic updates reliably.
    func refreshAll() {
        for characteristic in trackedCharacteristics.values.joined() {
            readCharacteristic(characteristic)
        }
    }

    private func rebuildSensorList() {
        guard let manager = homeManager else { return }
        guard let home = manager.homes.first else {
            // HomeKit can deliver an empty list while iCloud data is still
            // syncing, so don't treat this as final (hasLoadedHomes stays false).
            sensors = []
            statusMessage = "No HomeKit home found. Add your sensors in the Home app first."
            return
        }
        hasLoadedHomes = true

        var readings: [SensorReading] = []
        trackedCharacteristics = [:]

        for accessory in home.accessories {
            let name = Self.displayName(for: accessory)

            // Duplicated accessories are marked with a trailing "2" in the
            // Home app; skip them.
            if name.trimmingCharacters(in: .whitespaces).hasSuffix("2") {
                continue
            }

            let characteristics = accessory.services
                .flatMap { $0.characteristics }
                .filter { Self.trackedTypes.contains($0.characteristicType) }
            guard !characteristics.isEmpty else { continue }

            accessory.delegate = self
            trackedCharacteristics[accessory.uniqueIdentifier] = characteristics

            var reading = SensorReading(id: accessory.uniqueIdentifier, name: Self.shortened(name))
            reading.isReachable = accessory.isReachable
            for characteristic in characteristics {
                apply(characteristic.value, of: characteristic.characteristicType, to: &reading)
                // Ask HomeKit to push value changes to us in real time.
                characteristic.enableNotification(true) { _ in }
                readCharacteristic(characteristic)
            }
            readings.append(reading)
        }

        sensors = readings.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        recordTrends(of: sensors)
        statusMessage = sensors.isEmpty ? "No air quality sensors found in “\(home.name)”." : nil
    }

    /// The name shown in the Home app. Renaming there changes the primary
    /// service's name, not HMAccessory.name (which keeps its pairing name).
    private static func displayName(for accessory: HMAccessory) -> String {
        accessory.services.first(where: { $0.isPrimaryService })?.name ?? accessory.name
    }

    /// Leaves out the word "Sensor", which every tile would otherwise repeat.
    /// The names in the Home app stay as they are.
    private static func shortened(_ name: String) -> String {
        name.replacingOccurrences(of: #"\s+Sensor\b"#, with: "", options: [.regularExpression, .caseInsensitive])
    }

    private func readCharacteristic(_ characteristic: HMCharacteristic, attempt: Int = 0) {
        guard let accessory = characteristic.service?.accessory else { return }
        characteristic.readValue { [weak self] error in
            guard let self else { return }
            guard let error else {
                self.updateReading(for: accessory, from: characteristic)
                return
            }
            // Bridged sensors often time out when many reads arrive at once,
            // so back off and retry a few times before giving up until the
            // next periodic refresh.
            if attempt < 3 {
                Task {
                    try? await Task.sleep(for: .seconds(Double(attempt + 1) * 2))
                    self.readCharacteristic(characteristic, attempt: attempt + 1)
                }
            } else {
                print("Read failed for \(accessory.name) – \(characteristic.localizedDescription): \(error.localizedDescription)")
            }
        }
    }

    private func updateReading(for accessory: HMAccessory, from characteristic: HMCharacteristic) {
        guard let index = sensors.firstIndex(where: { $0.id == accessory.uniqueIdentifier }) else { return }
        apply(characteristic.value, of: characteristic.characteristicType, to: &sensors[index])
        recordTrends(of: [sensors[index]])
    }

    private func recordTrends(of readings: [SensorReading]) {
        trends.record(readings)
        trends.save()
    }

    private func apply(_ value: Any?, of characteristicType: String, to reading: inout SensorReading) {
        guard let number = value as? NSNumber else { return }
        switch characteristicType {
        case HMCharacteristicTypePM2_5Density:
            reading.pm25 = number.doubleValue
        case HMCharacteristicTypeCarbonDioxideLevel:
            reading.co2 = number.doubleValue
        case HMCharacteristicTypeCurrentTemperature:
            reading.temperature = number.doubleValue
        case HMCharacteristicTypeCurrentRelativeHumidity:
            reading.humidity = number.doubleValue
        default:
            break
        }
    }
}

extension SensorStore: HMHomeManagerDelegate {
    func homeManagerDidUpdateHomes(_ manager: HMHomeManager) {
        rebuildSensorList()
    }

    func homeManager(_ manager: HMHomeManager, didUpdate status: HMHomeManagerAuthorizationStatus) {
        if status.contains(.determined) && !status.contains(.authorized) {
            statusMessage = "HomeKit access was denied. Allow it for this app in Settings → Privacy & Security → HomeKit."
        }
    }
}

extension SensorStore: HMAccessoryDelegate {
    func accessory(_ accessory: HMAccessory, service: HMService, didUpdateValueFor characteristic: HMCharacteristic) {
        updateReading(for: accessory, from: characteristic)
    }

    func accessoryDidUpdateName(_ accessory: HMAccessory) {
        rebuildSensorList()
    }

    func accessory(_ accessory: HMAccessory, didUpdateNameFor service: HMService) {
        rebuildSensorList()
    }

    func accessoryDidUpdateReachability(_ accessory: HMAccessory) {
        guard let index = sensors.firstIndex(where: { $0.id == accessory.uniqueIdentifier }) else { return }
        sensors[index].isReachable = accessory.isReachable
        // Re-read everything for an accessory that just came back online.
        if accessory.isReachable {
            for characteristic in trackedCharacteristics[accessory.uniqueIdentifier] ?? [] {
                readCharacteristic(characteristic)
            }
        }
    }
}
