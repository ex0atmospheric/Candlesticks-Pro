import SwiftUI

struct ContentView: View {
    @EnvironmentObject var api: APIService
    @AppStorage("serverURL") private var serverURL = "http://localhost:5000"
    @AppStorage("defaultTicker") private var defaultTicker = "SPY"

    @State private var ticker = "SPY"
    @State private var selectedInterval = "1d"
    @State private var showBroker = false
    @State private var analysisPanelVisible = true

    private let intervals = ["1m","5m","15m","1h","1d","1wk","1mo"]

    var body: some View {
        NavigationSplitView(columnVisibility: .constant(.all)) {
            // ── Left sidebar (hidden — reserved for watchlist in future) ──
            EmptyView()
                .navigationSplitViewColumnWidth(min: 0, ideal: 0, max: 0)
        } detail: {
            HSplitView {
                // ── Chart area ────────────────────────────────────────
                VStack(spacing: 0) {
                    // Price banner
                    if let data = api.analysis {
                        PriceBannerView(data: data)
                    }
                    // Chart (WKWebView)
                    ChartWebView(
                        serverURL: serverURL,
                        ticker: ticker,
                        interval: selectedInterval,
                        analysis: api.analysis
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                // ── Right analysis panel ──────────────────────────────
                if analysisPanelVisible {
                    AnalysisPanelView()
                        .environmentObject(api)
                        .frame(minWidth: 280, idealWidth: 320, maxWidth: 380)
                }
            }
        }
        .toolbar {
            mainToolbar
        }
        .onAppear {
            ticker = defaultTicker
            Task { await api.fetchAnalysis(ticker: ticker, interval: selectedInterval, serverURL: serverURL) }
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    var mainToolbar: some ToolbarContent {
        // App brand
        ToolbarItem(placement: .navigation) {
            HStack(spacing: 6) {
                Image(systemName: "chart.xyaxis.line")
                    .foregroundColor(.cyan)
                    .font(.system(size: 15, weight: .bold))
                Text("CANDLESTICKS PRO")
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundColor(.cyan)
            }
        }

        // Ticker input
        ToolbarItem(placement: .principal) {
            HStack(spacing: 6) {
                TextField("Ticker", text: $ticker)
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 75)
                    .onSubmit { refresh() }

                // Interval picker
                ForEach(intervals, id: \.self) { interval in
                    Button(interval.uppercased()) {
                        selectedInterval = interval
                        refresh()
                    }
                    .font(.system(size: 11, weight: selectedInterval == interval ? .bold : .regular, design: .monospaced))
                    .foregroundColor(selectedInterval == interval ? Color(nsColor: .controlBackgroundColor) : .secondary)
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .background(selectedInterval == interval ? Color.cyan : Color(nsColor: .controlColor))
                    .cornerRadius(5)
                    .buttonStyle(.plain)
                }
            }
        }

        // Analyze button
        ToolbarItem(placement: .primaryAction) {
            Button(action: refresh) {
                Label(api.isLoading ? "Loading..." : "Analyze",
                      systemImage: api.isLoading ? "arrow.2.clockwise" : "magnifyingglass")
            }
            .disabled(api.isLoading)
            .keyboardShortcut("r", modifiers: .command)
        }

        // Toggle analysis panel
        ToolbarItem(placement: .primaryAction) {
            Button(action: { withAnimation { analysisPanelVisible.toggle() } }) {
                Label("Analysis Panel", systemImage: "sidebar.right")
            }
            .help("Toggle analysis panel")
        }

        // Broker status
        ToolbarItem(placement: .primaryAction) {
            Button(action: { showBroker = true }) {
                HStack(spacing: 4) {
                    Circle()
                        .fill(api.isBrokerConnected ? Color.green : Color.gray)
                        .frame(width: 7, height: 7)
                    Text(api.isBrokerConnected
                         ? (api.connectedBroker?.uppercased() ?? "BROKER")
                         : "BROKER")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                }
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(Color(nsColor: .controlColor))
                .cornerRadius(6)
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(api.isBrokerConnected ? Color.green : Color.gray.opacity(0.4), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .help(api.isBrokerConnected ? "Broker connected — click to manage" : "Connect a broker")
            .sheet(isPresented: $showBroker) {
                BrokerWindowView()
                    .environmentObject(api)
                    .frame(minWidth: 700, minHeight: 560)
            }
        }
    }

    // MARK: - Helpers

    func refresh() {
        ticker = ticker.uppercased().trimmingCharacters(in: .whitespaces)
        guard !ticker.isEmpty else { return }
        Task { await api.fetchAnalysis(ticker: ticker, interval: selectedInterval, serverURL: serverURL) }
    }
}

// MARK: - Price Banner

struct PriceBannerView: View {
    let data: AnalysisResponse

    var body: some View {
        let latest = data.latest
        let isPos = latest.change >= 0

        HStack(spacing: 16) {
            // Ticker + price
            Text(data.ticker)
                .font(.system(size: 16, weight: .bold, design: .monospaced))
                .foregroundColor(.primary)

            Text("$\(latest.close, specifier: "%.4f")")
                .font(.system(size: 20, weight: .bold, design: .monospaced))
                .foregroundColor(isPos ? .green : .red)

            Text("\(isPos ? "+" : "")$\(latest.change, specifier: "%.4f") (\(isPos ? "+" : "")\(latest.changePct, specifier: "%.2f")%)")
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .foregroundColor(isPos ? .green : .red)

            Divider().frame(height: 20)

            // OHLV
            HStack(spacing: 12) {
                BannerStat(label: "O", value: String(format: "%.4f", latest.open))
                BannerStat(label: "H", value: String(format: "%.4f", latest.high))
                BannerStat(label: "L", value: String(format: "%.4f", latest.low))
                BannerStat(label: "Vol", value: formatVol(latest.volume))
            }

            Spacer()

            Text(data.timestamp.prefix(16).replacingOccurrences(of: "T", with: " "))
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color(nsColor: .windowBackgroundColor))
        .overlay(Rectangle().frame(height: 1).foregroundColor(Color.gray.opacity(0.2)), alignment: .bottom)
    }

    func formatVol(_ v: Int) -> String {
        if v >= 1_000_000 { return String(format: "%.1fM", Double(v)/1_000_000) }
        if v >= 1_000 { return String(format: "%.0fK", Double(v)/1_000) }
        return "\(v)"
    }
}

struct BannerStat: View {
    let label: String
    let value: String
    var body: some View {
        HStack(spacing: 3) {
            Text(label).font(.system(size: 10, design: .monospaced)).foregroundColor(.secondary)
            Text(value).font(.system(size: 11, weight: .medium, design: .monospaced))
        }
    }
}
