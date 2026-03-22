import SwiftUI

struct DashboardView: View {
    @EnvironmentObject var api: APIService
    @State private var ticker = "QQQ"
    @State private var selectedInterval = "1d"

    private let intervals = ["5m", "15m", "1h", "1d", "1wk", "1mo"]

    var body: some View {
        NavigationStack {
            Group {
                if api.isLoading && api.analysis == nil {
                    loadingView
                } else if let error = api.errorMessage, api.analysis == nil {
                    errorView(error)
                } else if let data = api.analysis {
                    analysisView(data)
                } else {
                    loadingView
                }
            }
            .navigationTitle("Candlestick Analyzer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    HStack(spacing: 4) {
                        TextField("Ticker", text: $ticker)
                            .font(.system(size: 14, weight: .bold, design: .monospaced))
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 70)
                            .autocapitalization(.allCharacters)
                            .onSubmit { refresh() }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: refresh) {
                        Image(systemName: api.isLoading ? "arrow.trianglehead.2.clockwise" : "arrow.clockwise")
                    }
                    .disabled(api.isLoading)
                }
            }
        }
        .preferredColorScheme(.dark)
        .task { await api.fetchAnalysis(ticker: ticker, interval: selectedInterval) }
    }

    // MARK: - Subviews

    private var loadingView: some View {
        VStack(spacing: 16) {
            ProgressView()
                .scaleEffect(1.5)
            Text("Analyzing \(ticker)...")
                .font(.system(size: 14, design: .monospaced))
                .foregroundColor(.secondary)
        }
    }

    private func errorView(_ message: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 40))
                .foregroundColor(.red)
            Text(message)
                .font(.system(size: 13, design: .monospaced))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
            Button("Retry") { refresh() }
                .buttonStyle(.bordered)
        }
        .padding()
    }

    private func analysisView(_ data: AnalysisResponse) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                // Price Banner
                priceBanner(data)

                // Interval selector
                intervalSelector

                // Chart
                Section {
                    CandlestickChartView(candles: data.candles)
                        .frame(height: 260)
                        .padding(.horizontal, 8)
                }

                // Decision
                section("Trading Decision") {
                    DecisionCardView(decision: data.decision, volatility: data.volatility)
                }

                // Patterns
                section("Candlestick Patterns") {
                    PatternListView(patterns: data.patterns, patternScore: data.patternScore)
                }

                // Indicator Signals
                section("Indicator Signals") {
                    SignalListView(signals: data.indicatorSignals, keyLevels: data.keyLevels, reasoning: data.decision.reasoning)
                }

                // Key Levels
                section("Key Technical Levels") {
                    KeyLevelsView(levels: data.keyLevels)
                }

                // Reasoning
                section("Decision Reasoning") {
                    ReasoningView(reasons: data.decision.reasoning)
                }

                // Disclaimer
                disclaimer
            }
        }
    }

    private func priceBanner(_ data: AnalysisResponse) -> some View {
        let latest = data.latest
        let isPositive = latest.change >= 0

        return VStack(spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(data.ticker)
                    .font(.system(size: 18, weight: .bold, design: .monospaced))
                Text("$\(latest.close, specifier: "%.2f")")
                    .font(.system(size: 26, weight: .bold, design: .monospaced))
                    .foregroundColor(isPositive ? .green : .red)
                VStack(alignment: .leading) {
                    Text("\(isPositive ? "+" : "")$\(latest.change, specifier: "%.2f")")
                        .font(.system(size: 14, weight: .semibold, design: .monospaced))
                        .foregroundColor(isPositive ? .green : .red)
                    Text("(\(isPositive ? "+" : "")\(latest.changePct, specifier: "%.2f")%)")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(isPositive ? .green : .red)
                }
                Spacer()
            }

            HStack(spacing: 16) {
                MiniStat(label: "O", value: String(format: "$%.2f", latest.open))
                MiniStat(label: "H", value: String(format: "$%.2f", latest.high))
                MiniStat(label: "L", value: String(format: "$%.2f", latest.low))
                MiniStat(label: "Vol", value: formatVolume(latest.volume))
                Spacer()
            }
        }
        .padding()
        .background(Color(.systemGray6).opacity(0.3))
    }

    private var intervalSelector: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(intervals, id: \.self) { interval in
                    Button(interval.uppercased()) {
                        selectedInterval = interval
                        refresh()
                    }
                    .font(.system(size: 12, weight: selectedInterval == interval ? .bold : .medium, design: .monospaced))
                    .foregroundColor(selectedInterval == interval ? .black : .secondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(selectedInterval == interval ? Color.cyan : Color(.systemGray5))
                    .cornerRadius(6)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundColor(.secondary)
                .tracking(2)
                .padding(.horizontal)
                .padding(.top, 16)

            content()
                .padding(.horizontal)
                .padding(.bottom, 4)

            Divider().opacity(0.3)
        }
    }

    private var disclaimer: some View {
        Text("DISCLAIMER: Educational/research purposes only. Not financial advice. Trade at your own risk.")
            .font(.system(size: 9, design: .monospaced))
            .foregroundColor(.red.opacity(0.7))
            .multilineTextAlignment(.center)
            .padding()
    }

    // MARK: - Helpers

    private func refresh() {
        Task {
            await api.fetchAnalysis(ticker: ticker.uppercased(), interval: selectedInterval)
        }
    }

    private func formatVolume(_ vol: Int) -> String {
        if vol >= 1_000_000 {
            return String(format: "%.1fM", Double(vol) / 1_000_000)
        } else if vol >= 1_000 {
            return String(format: "%.0fK", Double(vol) / 1_000)
        }
        return "\(vol)"
    }
}

struct MiniStat: View {
    let label: String
    let value: String

    var body: some View {
        HStack(spacing: 4) {
            Text(label)
                .font(.system(size: 10, design: .monospaced))
                .foregroundColor(.secondary)
            Text(value)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
        }
    }
}
