import Foundation

@MainActor
class APIService: ObservableObject {
    @Published var analysis: AnalysisResponse?
    @Published var isLoading = false
    @Published var errorMessage: String?

    // Change this to your server's address
    // For simulator: http://localhost:5000
    // For physical device: use your Mac's local IP, e.g. http://192.168.1.100:5000
    private let baseURL = "http://localhost:5000"

    func fetchAnalysis(ticker: String = "QQQ", interval: String = "1d") async {
        isLoading = true
        errorMessage = nil

        guard let url = URL(string: "\(baseURL)/api/analyze?ticker=\(ticker)&interval=\(interval)") else {
            errorMessage = "Invalid URL"
            isLoading = false
            return
        }

        do {
            let (data, response) = try await URLSession.shared.data(from: url)

            guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
                errorMessage = "Server returned an error"
                isLoading = false
                return
            }

            let decoded = try JSONDecoder().decode(AnalysisResponse.self, from: data)
            analysis = decoded
        } catch let decodingError as DecodingError {
            errorMessage = "Failed to parse response: \(decodingError.localizedDescription)"
        } catch {
            errorMessage = "Network error: \(error.localizedDescription)"
        }

        isLoading = false
    }
}
