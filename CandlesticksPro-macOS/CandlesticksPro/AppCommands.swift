import SwiftUI

struct AppCommands: Commands {
    let api: APIService

    var body: some Commands {
        // ── File ─────────────────────────────────────────────────────
        CommandGroup(after: .newItem) {
            Button("Refresh Analysis") {
                NotificationCenter.default.post(name: .refreshAnalysis, object: nil)
            }
            .keyboardShortcut("r", modifiers: .command)
        }

        // ── View ─────────────────────────────────────────────────────
        CommandMenu("View") {
            Button("Toggle Analysis Panel") {
                NotificationCenter.default.post(name: .toggleAnalysisPanel, object: nil)
            }
            .keyboardShortcut("\\", modifiers: .command)

            Divider()

            ForEach(["1m","5m","15m","1h","1d","1wk","1mo"], id: \.self) { interval in
                Button("Interval: \(interval.uppercased())") {
                    NotificationCenter.default.post(name: .changeInterval, object: interval)
                }
            }
        }

        // ── Trading ───────────────────────────────────────────────────
        CommandMenu("Trading") {
            Button("Open Broker Panel") {
                NotificationCenter.default.post(name: .openBroker, object: nil)
            }
            .keyboardShortcut("b", modifiers: [.command, .shift])

            Divider()

            if api.isBrokerConnected {
                Button("Refresh Account") {
                    NotificationCenter.default.post(name: .refreshBrokerAccount, object: nil)
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])

                Button("Disconnect Broker") {
                    Task { await api.disconnectBroker() }
                }
            }

            Divider()

            Text("Status: \(api.isBrokerConnected ? "Connected — \(api.connectedBroker?.uppercased() ?? "")" : "Not connected")")
                .foregroundColor(api.isBrokerConnected ? .green : .secondary)
        }
    }
}

// MARK: - Notification names

extension Notification.Name {
    static let refreshAnalysis      = Notification.Name("candlestickspro.refreshAnalysis")
    static let toggleAnalysisPanel  = Notification.Name("candlestickspro.toggleAnalysisPanel")
    static let changeInterval       = Notification.Name("candlestickspro.changeInterval")
    static let openBroker           = Notification.Name("candlestickspro.openBroker")
    static let refreshBrokerAccount = Notification.Name("candlestickspro.refreshBrokerAccount")
}
