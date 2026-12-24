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
                    grid(in: proxy.size)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            LinearGradient(colors: [Color(red: 0.06, green: 0.08, blue: 0.14), .black],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        )
        .preferredColorScheme(.dark)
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

    /// Sizes the tiles to fill the screen, scrolling only if they'd get too small.
    private func grid(in size: CGSize) -> some View {
        let spacing: CGFloat = size.width < 500 || size.height < 500 ? 10 : 16
        let columnCount = size.width > size.height ? 5 : 3
        let rowCount = max(1, (store.sensors.count + columnCount - 1) / columnCount)
        let width = max(1, (size.width - spacing * CGFloat(columnCount + 1)) / CGFloat(columnCount))
        let height = (size.height - spacing * CGFloat(rowCount + 1)) / CGFloat(rowCount)
        let minHeight = min(190, max(width * 1.1, 165))
        let tileSize = CGSize(width: width, height: min(max(height, minHeight), width * 1.7))
        let columns = Array(repeating: GridItem(.fixed(width), spacing: spacing), count: columnCount)
        return ScrollView {
            LazyVGrid(columns: columns, spacing: spacing) {
                ForEach(store.sensors) { sensor in
                    SensorTile(sensor: sensor, trends: store.trends, size: tileSize)
                }
            }
            .padding(.vertical, spacing)
            .frame(maxWidth: .infinity, minHeight: size.height)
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
        ForEach(samples) { SensorTile(sensor: $0, trends: SensorTrends(), size: CGSize(width: 120, height: 180)) }
    }
    .frame(width: 402)
    .padding()
}
