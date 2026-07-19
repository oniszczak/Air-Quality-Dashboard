//
//  Air_Quality_DashboardApp.swift
//  Air Quality Dashboard
//
//  Created by ALEKSANDER ONISZCZAK on 2026-07-18.
//

import SwiftUI

@main
struct Air_Quality_DashboardApp: App {
    @State private var store = SensorStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(store)
        }
    }
}
