//
//  Item.swift
//  Air Quality Dashboard
//
//  Created by ALEKSANDER ONISZCZAK on 2026-07-18.
//

import Foundation
import SwiftData

@Model
final class Item {
    var timestamp: Date
    
    init(timestamp: Date) {
        self.timestamp = timestamp
    }
}
