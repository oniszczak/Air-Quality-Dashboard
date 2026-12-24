import SwiftUI

/// The colors a tile can take. White text sits on all of them.
struct TileStyle {
    let top: Color
    let bottom: Color
    let glow: Color

    static let good = TileStyle(top: Color(red: 0.07, green: 0.56, blue: 0.36),
                                bottom: Color(red: 0.02, green: 0.31, blue: 0.25),
                                glow: Color(red: 0.15, green: 0.95, blue: 0.58))
    static let elevated = TileStyle(top: Color(red: 0.85, green: 0.42, blue: 0.04),
                                    bottom: Color(red: 0.52, green: 0.20, blue: 0.02),
                                    glow: Color(red: 1.00, green: 0.62, blue: 0.15))
    static let high = TileStyle(top: Color(red: 0.86, green: 0.14, blue: 0.22),
                                bottom: Color(red: 0.48, green: 0.03, blue: 0.12),
                                glow: Color(red: 1.00, green: 0.25, blue: 0.32))
    static let highCO2 = TileStyle(top: Color(red: 0.50, green: 0.30, blue: 0.90),
                                   bottom: Color(red: 0.25, green: 0.12, blue: 0.56),
                                   glow: Color(red: 0.70, green: 0.50, blue: 1.00))
    /// No air quality reading: temperature and humidity only.
    static let climate = TileStyle(top: Color(red: 0.18, green: 0.33, blue: 0.52),
                                   bottom: Color(red: 0.09, green: 0.17, blue: 0.31),
                                   glow: Color(red: 0.35, green: 0.62, blue: 0.95))
}

struct SensorTile: View {
    let sensor: SensorReading
    let trends: SensorTrends
    let size: CGSize

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Everything scales with the tile, so numbers are as large as will fit.
    private var unit: CGFloat {
        isCompact ? min(size.width / 150, size.height / 230) : min(size.width / 210, size.height / 215)
    }

    /// iPhone tiles: too narrow to center the number with an arrow beside it.
    private var isCompact: Bool { size.width < 150 }

    private var co2IsHigh: Bool { (sensor.co2 ?? 0) > 800 }
    private var pm25IsElevated: Bool { (sensor.pm25 ?? 0) > 15 }
    private var needsAttention: Bool { co2IsHigh || (sensor.pm25 ?? 0) >= 100 }

    private var pm25Style: TileStyle {
        guard let pm25 = sensor.pm25 else { return sensor.co2 == nil ? .climate : .good }
        if pm25 <= 15 { return .good }
        return pm25 < 100 ? .elevated : .high
    }

    var body: some View {
        content
            .frame(width: size.width, height: size.height)
            .background(background)
            .opacity(sensor.isReachable ? 1 : 0.5)
    }

    // MARK: Background

    @ViewBuilder private var background: some View {
        if needsAttention && sensor.isReachable {
            // Pulse slowly. When PM2.5 and CO₂ are both up, alternate colors.
            TimelineView(.periodic(from: .now, by: 2)) { context in
                let phase = Int(context.date.timeIntervalSinceReferenceDate / 2) % 2 == 0
                ZStack {
                    card(co2IsHigh ? .highCO2 : pm25Style)
                    if co2IsHigh && pm25IsElevated {
                        card(pm25Style).opacity(phase ? 1 : 0)
                    }
                    shape
                        .stroke(Color.white, lineWidth: 4)
                        .blur(radius: 5)
                        .opacity(phase ? 0.65 : 0.1)
                }
                .animation(reduceMotion ? nil : .easeInOut(duration: 1.6), value: phase)
            }
        } else {
            card(co2IsHigh ? .highCO2 : pm25Style)
        }
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: min(22 * max(unit, 0.8), 34), style: .continuous)
    }

    private func card(_ style: TileStyle) -> some View {
        shape
            .fill(LinearGradient(colors: [style.top, style.bottom], startPoint: .top, endPoint: .bottom))
            .overlay(shape.strokeBorder(style.glow.opacity(0.75), lineWidth: 1.5))
            .shadow(color: style.glow.opacity(0.5), radius: 9)
    }

    // MARK: Content

    private var content: some View {
        VStack(spacing: 0) {
            HStack(spacing: 5) {
                if !sensor.isReachable {
                    Image(systemName: "wifi.slash")
                }
                Text(sensor.name)
            }
            .font(.system(size: 19 * unit, weight: .semibold, design: .rounded))
            .lineLimit(1)
            .minimumScaleFactor(0.6)

            Spacer(minLength: 0)

            if sensor.pm25 == nil && sensor.co2 == nil {
                // Nothing else to show, so these get the big numbers.
                if let temperature = sensor.temperature {
                    metric(.temperature, temperature, suffix: "°", label: "Temperature")
                }
                Spacer(minLength: 0)
                if let humidity = sensor.humidity {
                    metric(.humidity, humidity, suffix: "%", label: "Humidity")
                }
                Spacer(minLength: 0)
            } else {
                if let pm25 = sensor.pm25 {
                    metric(.pm25, pm25, label: "PM2.5")
                    Spacer(minLength: 0)
                }
                if let co2 = sensor.co2 {
                    metric(.co2, co2, label: "CO₂ ppm")
                    Spacer(minLength: 0)
                }
                climateRow
            }
        }
        .foregroundColor(.white)
        .padding(.horizontal, isCompact ? 6 : 10 * max(unit, 1))
        .padding(.vertical, 10 * unit)
    }

    private func metric(_ metric: Metric, _ value: Double, suffix: String = "", label: String) -> some View {
        VStack(spacing: -7 * unit) {
            let trend = trends.trend(of: metric, for: sensor.id)
            let arrow = trend.map { TrendArrow(trend: $0, color: arrowColor(metric, $0), size: 30 * unit) }
            HStack(spacing: 3 * unit) {
                Text(Self.format(value, metric) + suffix)
                    .font(.system(size: 43 * unit, weight: .bold, design: .rounded).monospacedDigit())
                    .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                    .minimumScaleFactor(0.6)
                if isCompact { arrow }
            }
            // With room to spare, the arrow hangs outside so the number stays centered.
            .overlay(alignment: .trailing) {
                if !isCompact { arrow?.offset(x: 33 * unit) }
            }
            Text(label)
                .font(.system(size: 15 * unit, weight: .semibold, design: .rounded))
                .opacity(0.9)
        }
        .lineLimit(1)
    }

    private var isTall: Bool { size.height > size.width * 1.4 }

    /// Side by side normally; on two lines in landscape's tall, narrow tiles.
    @ViewBuilder private var climateRow: some View {
        Group {
            if isTall {
                VStack(spacing: 2 * unit) { climateValues }
            } else {
                HStack(spacing: (isCompact ? 10 : 14) * unit) { climateValues }
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.vertical, (isTall ? 7 : 4) * unit)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.black.opacity(0.28)))
    }

    @ViewBuilder private var climateValues: some View {
        if let temperature = sensor.temperature {
            climateValue(.temperature, temperature, suffix: "°", icon: "thermometer.medium",
                         tint: Color(red: 1.0, green: 0.80, blue: 0.45))
        }
        if let humidity = sensor.humidity {
            climateValue(.humidity, humidity, suffix: "%", icon: "drop.fill",
                         tint: Color(red: 0.55, green: 0.85, blue: 1.0))
        }
    }

    private func climateValue(_ metric: Metric, _ value: Double, suffix: String, icon: String, tint: Color) -> some View {
        HStack(spacing: 3 * unit) {
            // iPhone landscape has no room for icons; ° and % say enough.
            if isTall || !isCompact {
                Image(systemName: icon)
                    .font(.system(size: 15 * unit, weight: .semibold))
                    .foregroundColor(tint)
            }
            Text(Self.format(value, metric) + suffix)
                .font(.system(size: 21 * unit, weight: .bold, design: .rounded).monospacedDigit())
            if let trend = trends.trend(of: metric, for: sensor.id) {
                Image(systemName: trend.symbol)
                    .font(.system(size: 14 * unit, weight: .black))
                    .foregroundColor(arrowColor(metric, trend))
                    .accessibilityLabel(trend.spoken)
            }
        }
    }

    /// Amber when air quality is getting worse, mint when it's improving.
    /// Temperature and humidity have no good direction, so they stay white.
    private func arrowColor(_ metric: Metric, _ trend: Trend) -> Color {
        switch metric {
        case .temperature, .humidity:
            return .white
        case .pm25, .co2:
            return trend == .up ? Color(red: 1.0, green: 0.80, blue: 0.30) : Color(red: 0.50, green: 1.0, blue: 0.80)
        }
    }

    private static func format(_ value: Double, _ metric: Metric) -> String {
        value.formatted(.number.precision(.fractionLength(metric.digits)).grouping(.never))
    }
}

extension Trend {
    var symbol: String { self == .up ? "arrow.up" : "arrow.down" }
    var spoken: String { self == .up ? "Rising" : "Falling" }
}

/// The arrow beside a large number.
struct TrendArrow: View {
    let trend: Trend
    let color: Color
    let size: CGFloat

    var body: some View {
        Image(systemName: trend.symbol)
            .font(.system(size: size * 0.6, weight: .black))
            .foregroundColor(color)
            .frame(width: size, height: size)
            .background(Circle().fill(Color.black.opacity(0.38)))
            .shadow(color: color.opacity(0.7), radius: 4)
            .accessibilityLabel(trend.spoken)
    }
}
