//
//  ContentView.swift
//  Air Quality Dashboard
//
//  Created by ALEKSANDER ONISZCZAK on 2026-07-18.
//

import SwiftUI

struct ContentView: View {
    @Environment(SensorStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if let message = store.statusMessage {
                VStack(spacing: 16) {
                    Image(systemName: "aqi.medium")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text(message)
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding()
            } else {
                GeometryReader { proxy in
                    let columnCount = proxy.size.width > proxy.size.height ? 5 : 3
                    let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: columnCount)
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(store.sensors) { sensor in
                                SensorTile(sensor: sensor)
                            }
                        }
                        .padding()
                    }
                }
            }
        }
        .onAppear {
            store.start()
        }
        .onChange(of: scenePhase) { _, phase in
            // Resuming from the background isn't a fresh launch, so re-sync
            // names and values with HomeKit whenever we come to the front.
            if phase == .active {
                store.reloadFromHomeKit()
            }
        }
        .task {
            // Periodic re-read as a safety net alongside HomeKit's pushed updates.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                store.refreshAll()
            }
        }
    }
}

struct SensorTile: View {
    let sensor: SensorReading

    var body: some View {
        if shouldCycle {
            // PM2.5 elevated and CO2 high: alternate the two warning colors.
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let showPMColor = Int(context.date.timeIntervalSinceReferenceDate) % 2 == 0
                content(background: showPMColor ? pm25Color : .gray)
            }
        } else {
            content(background: steadyColor)
        }
    }

    private var co2IsHigh: Bool { (sensor.co2 ?? 0) > 800 }
    private var pm25IsElevated: Bool { (sensor.pm25 ?? 0) > 15 }
    private var shouldCycle: Bool { pm25IsElevated && co2IsHigh }

    private var pm25Color: Color {
        guard let pm25 = sensor.pm25 else { return Color.gray.opacity(0.5) }
        if pm25 <= 15 { return .green }
        if pm25 < 100 { return .orange }
        return .red
    }

    private var steadyColor: Color {
        co2IsHigh ? .gray : pm25Color
    }

    private func content(background: Color) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                if !sensor.isReachable {
                    Image(systemName: "wifi.slash")
                        .font(.caption)
                }
                Text(sensor.name)
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }

            Spacer(minLength: 0)

            readingRow(value: sensor.pm25, fractionDigits: 1, label: "PM2.5")
            readingRow(value: sensor.co2, fractionDigits: 0, label: "CO₂ ppm")

            Spacer(minLength: 0)

            HStack(spacing: 8) {
                if let temperature = sensor.temperature {
                    HStack(spacing: 2) {
                        Image(systemName: "thermometer.medium")
                        Text(temperature.formatted(.number.precision(.fractionLength(1))) + "°")
                    }
                }
                if let humidity = sensor.humidity {
                    HStack(spacing: 2) {
                        Image(systemName: "humidity")
                        Text(humidity.formatted(.number.precision(.fractionLength(0))) + "%")
                    }
                }
            }
            .font(.caption)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .opacity(0.85)
        }
        .foregroundStyle(.white)
        .padding(10)
        .frame(maxWidth: .infinity)
        .aspectRatio(1, contentMode: .fit)
        .background(RoundedRectangle(cornerRadius: 16).fill(background))
        .opacity(sensor.isReachable ? 1 : 0.6)
    }

    private func readingRow(value: Double?, fractionDigits: Int, label: String) -> some View {
        VStack(spacing: 0) {
            Text(value.map { $0.formatted(.number.precision(.fractionLength(fractionDigits))) } ?? "—")
                .font(.system(.title, design: .rounded, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text(label)
                .font(.caption2)
                .opacity(0.85)
        }
    }
}

#Preview {
    ContentView()
        .environment(SensorStore())
}

#Preview("Tiles at iPhone width") {
    let samples = [
        SensorReading(id: UUID(), name: "Living Room", pm25: 4.2, co2: 512, temperature: 21.5, humidity: 45),
        SensorReading(id: UUID(), name: "Bedroom Sensor", pm25: 38, co2: 645, temperature: 19.8, humidity: 52),
        SensorReading(id: UUID(), name: "Attic Sensor", pm25: 6, co2: 1240, temperature: 27.3, humidity: 61),
    ]
    HStack(spacing: 12) {
        ForEach(samples) { SensorTile(sensor: $0) }
    }
    .frame(width: 402)
    .padding()
}
