import SwiftUI

struct DashboardView: View {
    @EnvironmentObject var api: APIService
    @State private var ticker = "SPY"
    @State private var selectedInterval = "1d"
    @State private var showBroker = false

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
            .navigationTitle("Candlesticks Pro")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    HStack(spacing: 6) {
                        TextField("Ticker", text: $ticker)
                            .font(.system(size: 14, weight: .bold, design: .monospaced))
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 70)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.characters)
                            .onSubmit { refresh() }

                        // Broker button
                        Button(action: { showBroker = true }) {
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(api.isBrokerConnected ? Color(hex: "22c55e") : Color(hex: "64748b"))
                                    .frame(width: 6, height: 6)
                                Text(api.isBrokerConnected ? (api.connectedBroker?.uppercased() ?? "BROKER") : "BROKER")
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .foregroundColor(api.isBrokerConnected ? Color(hex: "22c55e") : Color(hex: "64748b"))
                            }
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(Color(hex: "1a2332"))
                            .cornerRadius(6)
                            .overlay(RoundedRectangle(cornerRadius: 6)
                                .stroke(api.isBrokerConnected ? Color(hex: "22c55e") : Color(hex: "2a3a4e"), lineWidth: 1))
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: refresh) {
                        Image(systemName: api.isLoading ? "arrow.trianglehead.2.clockwise" : "arrow.clockwise")
                    }
                    .disabled(api.isLoading)
                }
            }
            .sheet(isPresented: $showBroker) {
                BrokerView()
                    .environmentObject(api)
            }
        }
        .preferredColorScheme(.dark)
        .task { await api.fetchAnalysis(ticker: ticker, interval: selectedInterval) }
    }

    // MARK: - Loading / Error

    private var loadingView: some View {
        VStack(spacing: 16) {
            ProgressView().scaleEffect(1.5)
            Text("Analyzing \(ticker)...")
                .font(.system(size: 14, design: .monospaced))
                .foregroundColor(.secondary)
        }
    }

    private func errorView(_ message: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 40)).foregroundColor(.red)
            Text(message)
                .font(.system(size: 13, design: .monospaced))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
            Button("Retry") { refresh() }.buttonStyle(.bordered)
        }
        .padding()
    }

    // MARK: - Analysis

    private func analysisView(_ data: AnalysisResponse) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                priceBanner(data)
                intervalSelector

                // Quick-trade bar (shown only when broker connected)
                if api.isBrokerConnected {
                    QuickTradeBar(ticker: ticker)
                        .environmentObject(api)
                }

                Section {
                    CandlestickChartView(candles: data.candles)
                        .frame(height: 260)
                        .padding(.horizontal, 8)
                }

                section("Trading Decision") {
                    DecisionCardView(decision: data.decision, volatility: data.volatility)
                }
                section("Candlestick Patterns") {
                    PatternListView(patterns: data.patterns, patternScore: data.patternScore)
                }
                section("Indicator Signals") {
                    SignalListView(signals: data.indicatorSignals, keyLevels: data.keyLevels, reasoning: data.decision.reasoning)
                }
                section("Key Technical Levels") {
                    KeyLevelsView(levels: data.keyLevels)
                }
                section("Decision Reasoning") {
                    ReasoningView(reasons: data.decision.reasoning)
                }

                disclaimer
            }
        }
    }

    // MARK: - Price Banner

    private func priceBanner(_ data: AnalysisResponse) -> some View {
        let latest = data.latest
        let isPositive = latest.change >= 0
        return VStack(spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(data.ticker)
                    .font(.system(size: 18, weight: .bold, design: .monospaced))
                Text("$\(latest.close, specifier: "%.4f")")
                    .font(.system(size: 24, weight: .bold, design: .monospaced))
                    .foregroundColor(isPositive ? .green : .red)
                VStack(alignment: .leading) {
                    Text("\(isPositive ? "+" : "")$\(latest.change, specifier: "%.4f")")
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                        .foregroundColor(isPositive ? .green : .red)
                    Text("(\(isPositive ? "+" : "")\(latest.changePct, specifier: "%.2f")%)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(isPositive ? .green : .red)
                }
                Spacer()
            }
            HStack(spacing: 16) {
                MiniStat(label: "O", value: String(format: "$%.4f", latest.open))
                MiniStat(label: "H", value: String(format: "$%.4f", latest.high))
                MiniStat(label: "L", value: String(format: "$%.4f", latest.low))
                MiniStat(label: "Vol", value: formatVolume(latest.volume))
                Spacer()
            }
        }
        .padding()
        .background(Color(.systemGray6).opacity(0.3))
    }

    // MARK: - Interval Selector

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
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(selectedInterval == interval ? Color.cyan : Color(.systemGray5))
                    .cornerRadius(6)
                }
            }
            .padding(.horizontal).padding(.vertical, 8)
        }
    }

    // MARK: - Section wrapper

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundColor(.secondary)
                .tracking(2)
                .padding(.horizontal).padding(.top, 16)
            content()
                .padding(.horizontal).padding(.bottom, 4)
            Divider().opacity(0.3)
        }
    }

    // MARK: - Disclaimer

    private var disclaimer: some View {
        Text("DISCLAIMER: Educational/research purposes only. Not financial advice. Candlesticks Pro does not guarantee accuracy. Trade at your own risk.")
            .font(.system(size: 9, design: .monospaced))
            .foregroundColor(.red.opacity(0.7))
            .multilineTextAlignment(.center)
            .padding()
    }

    // MARK: - Helpers

    private func refresh() {
        Task { await api.fetchAnalysis(ticker: ticker.uppercased(), interval: selectedInterval) }
    }

    private func formatVolume(_ vol: Int) -> String {
        if vol >= 1_000_000 { return String(format: "%.1fM", Double(vol) / 1_000_000) }
        if vol >= 1_000 { return String(format: "%.0fK", Double(vol) / 1_000) }
        return "\(vol)"
    }
}

// MARK: - Quick Trade Bar (shown when broker connected)

struct QuickTradeBar: View {
    @EnvironmentObject var api: APIService
    let ticker: String
    @State private var qty = "1"
    @State private var isSubmitting = false
    @State private var lastResult: String?

    var body: some View {
        HStack(spacing: 10) {
            // Account cash chip
            if let acct = api.brokerAccount {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Cash")
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundColor(Color(hex: "64748b"))
                    Text(acct.cash.currencyFormatted)
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundColor(Color(hex: "06b6d4"))
                }

                Divider().frame(height: 30)
            }

            TextField("Qty", text: $qty)
                .font(.system(size: 13, design: .monospaced))
                .keyboardType(.decimalPad)
                .frame(width: 50)
                .textFieldStyle(.roundedBorder)

            Spacer()

            Button("BUY") {
                placeQuickOrder(side: "buy")
            }
            .font(.system(size: 12, weight: .bold, design: .monospaced))
            .foregroundColor(.black)
            .padding(.horizontal, 14).padding(.vertical, 7)
            .background(Color(hex: "22c55e"))
            .cornerRadius(6)
            .disabled(isSubmitting)

            Button("SELL") {
                placeQuickOrder(side: "sell")
            }
            .font(.system(size: 12, weight: .bold, design: .monospaced))
            .foregroundColor(.white)
            .padding(.horizontal, 14).padding(.vertical, 7)
            .background(Color(hex: "ef4444"))
            .cornerRadius(6)
            .disabled(isSubmitting)
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(Color(hex: "1a2332"))
        .overlay(
            Rectangle()
                .frame(height: 1)
                .foregroundColor(Color(hex: "2a3a4e")),
            alignment: .bottom
        )

        if let result = lastResult {
            Text(result)
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(result.hasPrefix("✓") ? Color(hex: "22c55e") : Color(hex: "ef4444"))
                .padding(.horizontal, 16).padding(.bottom, 6)
        }
    }

    func placeQuickOrder(side: String) {
        guard let qtyVal = Double(qty), qtyVal > 0 else { lastResult = "✗ Invalid qty"; return }
        isSubmitting = true
        lastResult = nil
        Task {
            let order = await api.placeOrder(symbol: ticker, qty: qtyVal, side: side, orderType: "market")
            isSubmitting = false
            if let o = order {
                lastResult = "✓ \(o.side.uppercased()) \(o.qty, specifier: "%.0f") \(o.symbol) [market]"
            } else {
                lastResult = "✗ \(api.brokerError ?? "Failed")"
            }
        }
    }
}

// MARK: - MiniStat

struct MiniStat: View {
    let label: String
    let value: String

    var body: some View {
        HStack(spacing: 4) {
            Text(label)
                .font(.system(size: 10, design: .monospaced)).foregroundColor(.secondary)
            Text(value)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
        }
    }
}
