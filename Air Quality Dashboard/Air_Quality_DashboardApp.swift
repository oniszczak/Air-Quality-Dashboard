//
//  Air_Quality_DashboardApp.swift
//  Air Quality Dashboard
//
//  Created by ALEKSANDER ONISZCZAK on 2026-07-18.
//

import SwiftUI
import SwiftData

@main
struct Air_Quality_DashboardApp: App {
    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            Item.self,
        ])
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

        do {
            return try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(sharedModelContainer)
    }
}
