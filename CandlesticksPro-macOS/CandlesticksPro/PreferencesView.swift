import SwiftUI

struct PreferencesView: View {
    @EnvironmentObject var api: APIService
    @AppStorage("serverURL")      private var serverURL      = "http://localhost:5000"
    @AppStorage("defaultTicker")  private var defaultTicker  = "SPY"
    @AppStorage("autoRefreshSec") private var autoRefreshSec = 60
    @AppStorage("darkMode")       private var darkMode       = true

    @State private var testStatus: String?
    @State private var testSuccess = false
    @State private var isTesting   = false

    var body: some View {
        Form {
            Section("Server") {
                HStack(spacing: 8) {
                    TextField("Server URL", text: $serverURL)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12, design: .monospaced))
                        .frame(minWidth: 260)

                    Button(isTesting ? "Testing…" : "Test") {
                        testConnection()
                    }
                    .buttonStyle(.bordered)
                    .disabled(isTesting)
                }

                if let status = testStatus {
                    Label(status, systemImage: testSuccess ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(testSuccess ? .green : .red)
                }

                Text("Default: http://localhost:5000")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(.secondary)
                Text("For Railway: https://your-app.up.railway.app")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(.secondary)
            }

            Section("Chart Defaults") {
                HStack {
                    Text("Default Ticker")
                        .font(.system(size: 12, design: .monospaced))
                    Spacer()
                    TextField("SPY", text: $defaultTicker)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12, design: .monospaced))
                        .frame(width: 80)
                        .onChange(of: defaultTicker) { _, newValue in defaultTicker = newValue.uppercased() }
                }

                HStack {
                    Text("Auto-refresh every")
                        .font(.system(size: 12, design: .monospaced))
                    Spacer()
                    Picker("", selection: $autoRefreshSec) {
                        Text("Off").tag(0)
                        Text("30s").tag(30)
                        Text("60s").tag(60)
                        Text("2m").tag(120)
                        Text("5m").tag(300)
                    }
                    .frame(width: 100)
                }
            }

            Section("Environment Variables") {
                VStack(alignment: .leading, spacing: 6) {
                    Text("You can also set credentials via environment variables:")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(.secondary)

                    Group {
                        EnvVarRow(name: "ALPACA_API_KEY",        desc: "Alpaca API key")
                        EnvVarRow(name: "ALPACA_SECRET_KEY",     desc: "Alpaca secret key")
                        EnvVarRow(name: "ETRADE_CONSUMER_KEY",   desc: "E*TRADE consumer key")
                        EnvVarRow(name: "ETRADE_CONSUMER_SECRET",desc: "E*TRADE consumer secret")
                    }
                }
            }

            Section("About") {
                HStack {
                    Text("Candlesticks Pro").font(.system(size: 12, weight: .bold, design: .monospaced))
                    Spacer()
                    Text("v2.0 — macOS Universal").font(.system(size: 11, design: .monospaced)).foregroundColor(.secondary)
                }
                Text("Candlestick pattern detection · Technical indicators · Alpaca + E*TRADE broker integration")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .formStyle(.grouped)
        .padding()
        .navigationTitle("Preferences")
    }

    func testConnection() {
        isTesting   = true
        testStatus  = nil
        Task {
            guard let url = URL(string: "\(serverURL)/api/analyze?ticker=SPY&interval=1d") else {
                testStatus = "Invalid URL"
                testSuccess = false
                isTesting   = false
                return
            }
            do {
                let (_, response) = try await URLSession.shared.data(from: url)
                if let http = response as? HTTPURLResponse, http.statusCode == 200 {
                    testStatus  = "Connected successfully to \(serverURL)"
                    testSuccess = true
                } else {
                    testStatus  = "Server responded but returned an error"
                    testSuccess = false
                }
            } catch {
                testStatus  = "Cannot reach server: \(error.localizedDescription)"
                testSuccess = false
            }
            isTesting = false
        }
    }
}

private struct EnvVarRow: View {
    let name: String
    let desc: String
    var body: some View {
        HStack(spacing: 8) {
            Text(name)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundColor(.cyan)
                .frame(width: 210, alignment: .leading)
            Text("→ \(desc)")
                .font(.system(size: 10, design: .monospaced))
                .foregroundColor(.secondary)
        }
    }
}
