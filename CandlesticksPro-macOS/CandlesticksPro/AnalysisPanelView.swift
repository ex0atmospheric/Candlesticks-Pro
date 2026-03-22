import SwiftUI

// MARK: - Analysis Panel (right sidebar)

struct AnalysisPanelView: View {
    @EnvironmentObject var api: APIService

    var body: some View {
        if let data = api.analysis {
            ScrollView {
                VStack(spacing: 0) {
                    DecisionSection(decision: data.decision)
                    PatternsSection(patterns: data.patterns, score: data.patternScore)
                    SignalsSection(signals: data.indicatorSignals)
                    LevelsSection(levels: data.keyLevels, close: data.latest.close)
                    VolatilitySection(vol: data.volatility)
                    ReasoningSection(reasons: data.decision.reasoning)
                }
            }
            .background(Color(nsColor: .windowBackgroundColor))
        } else {
            VStack {
                Spacer()
                if api.isLoading {
                    ProgressView("Analyzing...")
                        .font(.system(size: 12, design: .monospaced))
                } else if let err = api.errorMessage {
                    VStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.system(size: 28)).foregroundColor(.red)
                        Text(err).font(.system(size: 11, design: .monospaced))
                            .foregroundColor(.secondary).multilineTextAlignment(.center)
                            .padding(.horizontal, 12)
                    }
                } else {
                    Text("No data yet").font(.system(size: 12, design: .monospaced)).foregroundColor(.secondary)
                }
                Spacer()
            }
        }
    }
}

// MARK: - Section wrapper

private struct PanelSection<Content: View>: View {
    let title: String
    let content: Content
    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundColor(.secondary)
                .tracking(2)
                .padding(.horizontal, 12)
                .padding(.top, 12)
            content
                .padding(.horizontal, 12)
                .padding(.bottom, 10)
            Divider().opacity(0.4)
        }
    }
}

// MARK: - Decision Section

private struct DecisionSection: View {
    let decision: DecisionData

    var body: some View {
        PanelSection("Trading Decision") {
            VStack(spacing: 10) {
                // Action badge
                Text(decision.action)
                    .font(.system(size: 18, weight: .black, design: .monospaced))
                    .tracking(2)
                    .foregroundColor(actionFG)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(actionBG)
                    .cornerRadius(8)
                    .frame(maxWidth: .infinity)

                // Confidence bar
                VStack(spacing: 4) {
                    HStack {
                        Text("Confidence").font(.system(size: 10, design: .monospaced)).foregroundColor(.secondary)
                        Spacer()
                        Text("\(Int(decision.confidence))%").font(.system(size: 11, weight: .bold, design: .monospaced))
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 3).fill(Color.gray.opacity(0.2)).frame(height: 5)
                            RoundedRectangle(cornerRadius: 3)
                                .fill(confColor)
                                .frame(width: geo.size.width * decision.confidence / 100, height: 5)
                        }
                    }.frame(height: 5)
                }

                // Price levels grid
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    PriceCell(label: "Entry",      value: decision.entryPrice,  color: .primary)
                    PriceCell(label: "Stop Loss",  value: decision.stopLoss,    color: .red)
                    PriceCell(label: "Target 1",   value: decision.takeProfit1, color: .green)
                    PriceCell(label: "Target 2",   value: decision.takeProfit2, color: .green)
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("R/R").font(.system(size: 9, design: .monospaced)).foregroundColor(.secondary)
                            Text("\(decision.riskReward, specifier: "%.2f"):1")
                                .font(.system(size: 13, weight: .bold, design: .monospaced))
                                .foregroundColor(.cyan)
                        }
                        Spacer()
                    }
                    .padding(8).background(Color.gray.opacity(0.08)).cornerRadius(6)
                }
            }
        }
    }

    var actionFG: Color {
        switch decision.action {
        case "STRONG BUY": return Color(nsColor: .black)
        case "BUY": return .green
        case "SELL": return .red
        case "STRONG SELL": return .white
        default: return .yellow
        }
    }

    var actionBG: Color {
        switch decision.action {
        case "STRONG BUY": return .green
        case "BUY": return Color.green.opacity(0.15)
        case "SELL": return Color.red.opacity(0.15)
        case "STRONG SELL": return .red
        default: return Color.yellow.opacity(0.15)
        }
    }

    var confColor: Color {
        decision.action.contains("BUY") ? .green : decision.action.contains("SELL") ? .red : .yellow
    }
}

private struct PriceCell: View {
    let label: String
    let value: Double
    let color: Color
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(.system(size: 9, design: .monospaced)).foregroundColor(.secondary)
                Text("$\(value, specifier: "%.4f")")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundColor(color)
            }
            Spacer()
        }
        .padding(8)
        .background(Color.gray.opacity(0.08))
        .cornerRadius(6)
    }
}

// MARK: - Patterns Section

private struct PatternsSection: View {
    let patterns: [PatternData]
    let score: Double

    var body: some View {
        PanelSection("Candlestick Patterns") {
            if patterns.isEmpty {
                Text("No patterns on latest candles")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(.secondary)
            } else {
                VStack(spacing: 6) {
                    ForEach(patterns) { p in
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.name).font(.system(size: 12, weight: .semibold, design: .monospaced))
                                Text(p.description).font(.system(size: 10, design: .monospaced)).foregroundColor(.secondary).lineLimit(2)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 3) {
                                Text(String(repeating: "★", count: p.strength) + String(repeating: "☆", count: 3 - p.strength))
                                    .font(.system(size: 10)).foregroundColor(.yellow)
                                SignalBadge(signal: p.signal)
                            }
                        }
                        .padding(8)
                        .background(Color.gray.opacity(0.07))
                        .cornerRadius(6)
                    }
                    HStack {
                        Text("Net score:").font(.system(size: 10, design: .monospaced)).foregroundColor(.secondary)
                        Text("\(score > 0 ? "+" : "")\(score, specifier: "%.1f")")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(score > 0 ? .green : score < 0 ? .red : .secondary)
                        Spacer()
                    }
                    .padding(.top, 2)
                }
            }
        }
    }
}

// MARK: - Signals Section

private struct SignalsSection: View {
    let signals: [String: SignalData]

    var body: some View {
        PanelSection("Indicator Signals") {
            VStack(spacing: 5) {
                ForEach(Array(signals.keys.sorted()), id: \.self) { key in
                    if let s = signals[key] {
                        HStack {
                            Text(key.replacingOccurrences(of: "_", with: " "))
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            Spacer()
                            SignalBadge(signal: s.signal)
                        }
                        if !s.description.isEmpty {
                            Text(s.description)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundColor(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Key Levels Section

private struct LevelsSection: View {
    let levels: [KeyLevel]
    let close: Double

    var body: some View {
        PanelSection("Key Technical Levels") {
            VStack(spacing: 4) {
                ForEach(levels) { level in
                    HStack {
                        Text(level.label)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(.secondary)
                            .frame(width: 80, alignment: .leading)
                        Text("$\(level.price, specifier: "%.4f")")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        Spacer()
                        Text("\(level.distancePct > 0 ? "+" : "")\(level.distancePct, specifier: "%.2f")%")
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundColor(level.distancePct >= 0 ? .green : .red)
                    }
                    .padding(.vertical, 3)
                    .padding(.horizontal, 6)
                    .background(Color.gray.opacity(0.05))
                    .cornerRadius(4)
                }
            }
        }
    }
}

// MARK: - Volatility Section

private struct VolatilitySection: View {
    let vol: VolatilityData

    var body: some View {
        PanelSection("Volatility") {
            VStack(spacing: 4) {
                HStack {
                    Text("ATR (14)").font(.system(size: 11, design: .monospaced)).foregroundColor(.secondary)
                    Spacer()
                    Text("$\(vol.atr, specifier: "%.4f") (\(vol.atrPct, specifier: "%.2f")%)")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                }
                if let bb = vol.bbWidth {
                    HStack {
                        Text("BB Width").font(.system(size: 11, design: .monospaced)).foregroundColor(.secondary)
                        Spacer()
                        Text("\(bb, specifier: "%.4f")").font(.system(size: 11, weight: .medium, design: .monospaced))
                    }
                }
            }
        }
    }
}

// MARK: - Reasoning Section

private struct ReasoningSection: View {
    let reasons: [String]

    var body: some View {
        PanelSection("Decision Reasoning") {
            VStack(alignment: .leading, spacing: 5) {
                ForEach(Array(reasons.enumerated()), id: \.offset) { idx, reason in
                    HStack(alignment: .top, spacing: 6) {
                        Text(">").font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(.cyan)
                        Text(reason).font(.system(size: 11, design: .monospaced))
                            .foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}

// MARK: - Signal Badge

struct SignalBadge: View {
    let signal: String

    var body: some View {
        Text(signal.replacingOccurrences(of: "_", with: " ").uppercased())
            .font(.system(size: 9, weight: .bold, design: .monospaced))
            .tracking(0.5)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(badgeBG)
            .foregroundColor(badgeFG)
            .cornerRadius(4)
    }

    var badgeBG: Color {
        switch signal {
        case "bullish", "slightly_bullish":   return Color.green.opacity(0.15)
        case "bearish", "slightly_bearish":   return Color.red.opacity(0.15)
        case "confirming":                    return Color.cyan.opacity(0.15)
        case "weak":                          return Color.gray.opacity(0.12)
        default:                              return Color.yellow.opacity(0.15)
        }
    }

    var badgeFG: Color {
        switch signal {
        case "bullish", "slightly_bullish":   return .green
        case "bearish", "slightly_bearish":   return .red
        case "confirming":                    return .cyan
        case "weak":                          return .secondary
        default:                              return .yellow
        }
    }
}
