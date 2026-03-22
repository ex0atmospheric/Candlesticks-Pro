import SwiftUI

struct SignalListView: View {
    let signals: [String: SignalData]
    let keyLevels: [KeyLevel]
    let reasoning: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(signals.keys.sorted()), id: \.self) { key in
                if let signal = signals[key] {
                    SignalRow(name: key, signal: signal)
                    Divider().opacity(0.3)
                }
            }
        }
    }
}

struct SignalRow: View {
    let name: String
    let signal: SignalData

    private var signalColor: Color {
        switch SignalType(from: signal.signal) {
        case .bullish: return .green
        case .slightlyBullish: return .green.opacity(0.7)
        case .bearish: return .red
        case .slightlyBearish: return .red.opacity(0.7)
        case .confirming: return .cyan
        case .weak: return .gray
        case .neutral: return .yellow
        }
    }

    private var displayName: String {
        name.replacingOccurrences(of: "_", with: " ")
    }

    private var displaySignal: String {
        signal.signal.replacingOccurrences(of: "_", with: " ").uppercased()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(displayName)
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                Spacer()
                Text(displaySignal)
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundColor(signalColor)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(signalColor.opacity(0.15))
                    .cornerRadius(4)
            }
            Text(signal.description)
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(.secondary)
                .lineLimit(2)
        }
        .padding(.vertical, 8)
    }
}

struct KeyLevelsView: View {
    let levels: [KeyLevel]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(levels) { level in
                HStack {
                    Text(level.label)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(.secondary)
                    Spacer()
                    Text("$\(level.price, specifier: "%.2f")")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    Text("\(level.distancePct > 0 ? "+" : "")\(level.distancePct, specifier: "%.2f")%")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundColor(level.distancePct >= 0 ? .green : .red)
                        .frame(width: 65, alignment: .trailing)
                }
                .padding(.vertical, 5)

                if level.id != levels.last?.id {
                    Divider().opacity(0.2)
                }
            }
        }
    }
}

struct ReasoningView: View {
    let reasons: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(reasons.enumerated()), id: \.offset) { index, reason in
                HStack(alignment: .top, spacing: 6) {
                    Text(">")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(.cyan)
                    Text(reason)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(.secondary)
                }
            }
        }
    }
}
