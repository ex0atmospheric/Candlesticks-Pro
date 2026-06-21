import SwiftUI

@main
struct CandlesticksPro: App {
    @StateObject private var api = APIService()
    @AppStorage("serverURL") private var serverURL = "http://localhost:5000"

    var body: some Scene {
        // ── Main analysis window ──────────────────────────────────────
        WindowGroup("Candlesticks Pro") {
            ContentView()
                .environmentObject(api)
                .frame(minWidth: 1100, minHeight: 680)
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified(showsTitle: true))
        .commands {
            AppCommands(api: api)
        }

        // ── Broker window ─────────────────────────────────────────────
        Window("Broker", id: "broker") {
            BrokerWindowView()
                .environmentObject(api)
                .frame(minWidth: 700, minHeight: 580)
        }
        .windowStyle(.titleBar)
        .defaultSize(width: 800, height: 650)

        // ── Preferences ───────────────────────────────────────────────
        Settings {
            PreferencesView()
                .environmentObject(api)
                .frame(width: 460, height: 300)
        }
    }
}
