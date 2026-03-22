import SwiftUI

struct PatternListView: View {
    let patterns: [PatternData]
    let patternScore: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if patterns.isEmpty {
                HStack {
                    Image(systemName: "chart.bar.xaxis")
                        .foregroundColor(.secondary)
                    Text("No candlestick patterns detected")
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundColor(.secondary)
                }
                .padding(.vertical, 12)
            } else {
                ForEach(patterns) { pattern in
                    PatternRow(pattern: pattern)
                    if pattern.id != patterns.last?.id {
                        Divider().opacity(0.3)
                    }
                }

                HStack {
                    Text("Net Score")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(.secondary)
                    Spacer()
                    Text(patternScore > 0 ? "+\(patternScore, specifier: "%.1f")" : "\(patternScore, specifier: "%.1f")")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundColor(patternScore > 0 ? .green : (patternScore < 0 ? .red : .yellow))
                }
                .padding(.top, 8)
            }
        }
    }
}

struct PatternRow: View {
    let pattern: PatternData

    private var signalColor: Color {
        switch SignalType(from: pattern.signal) {
        case .bullish, .slightlyBullish: return .green
        case .bearish, .slightlyBearish: return .red
        default: return .yellow
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(pattern.name)
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))

                Spacer()

                // Strength stars
                HStack(spacing: 1) {
                    ForEach(0..<3, id: \.self) { i in
                        Image(systemName: i < pattern.strength ? "star.fill" : "star")
                            .font(.system(size: 8))
                            .foregroundColor(.yellow)
                    }
                }

                Text(pattern.signal.uppercased())
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundColor(signalColor)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(signalColor.opacity(0.15))
                    .cornerRadius(4)
            }

            Text(pattern.description)
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(.secondary)
                .lineLimit(2)
        }
        .padding(.vertical, 8)
    }
}
