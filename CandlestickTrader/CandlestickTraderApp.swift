import SwiftUI

@main
struct CandlestickTraderApp: App {
    @StateObject private var apiService = APIService()

    var body: some Scene {
        WindowGroup {
            DashboardView()
                .environmentObject(apiService)
        }
    }
}
