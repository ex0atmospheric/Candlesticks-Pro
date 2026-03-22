import Foundation

@MainActor
class APIService: ObservableObject {

    // MARK: - Analysis State
    @Published var analysis: AnalysisResponse?
    @Published var isLoading = false
    @Published var errorMessage: String?

    // MARK: - Broker State
    @Published var brokerAccount: BrokerAccount?
    @Published var brokerPositions: [BrokerPosition] = []
    @Published var brokerOrders: [BrokerOrder] = []
    @Published var isBrokerConnected = false
    @Published var brokerError: String?
    @Published var isBrokerLoading = false
    @Published var etradeAuthURL: String?

    private(set) var brokerSessionId: String?
    private(set) var connectedBroker: String?

    // Change to your server's address.
    // Simulator: http://localhost:5000
    // Physical device: http://192.168.x.x:5000  (your Mac's local IP)
    // Railway: https://your-app.up.railway.app
    private let baseURL = "http://localhost:5000"

    // MARK: - Analysis

    func fetchAnalysis(ticker: String = "SPY", interval: String = "1d") async {
        isLoading = true
        errorMessage = nil

        guard let url = URL(string: "\(baseURL)/api/analyze?ticker=\(ticker.uppercased())&interval=\(interval)") else {
            errorMessage = "Invalid URL"
            isLoading = false
            return
        }

        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                if let errBody = try? JSONDecoder().decode([String: String].self, from: data),
                   let msg = errBody["error"] {
                    errorMessage = msg
                } else {
                    errorMessage = "Server returned an error"
                }
                isLoading = false
                return
            }
            let decoder = JSONDecoder()
            analysis = try decoder.decode(AnalysisResponse.self, from: data)
        } catch let decodingError as DecodingError {
            errorMessage = "Parse error: \(decodingError.localizedDescription)"
        } catch {
            errorMessage = "Network error: \(error.localizedDescription)"
        }
        isLoading = false
    }

    // MARK: - Alpaca Connect

    func connectAlpaca(apiKey: String, secretKey: String, paper: Bool) async {
        isBrokerLoading = true
        brokerError = nil

        guard let url = URL(string: "\(baseURL)/api/broker/alpaca/connect") else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = ["api_key": apiKey, "secret_key": secretKey, "paper": paper]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
            if http.statusCode != 200 {
                let err = (try? JSONDecoder().decode([String: String].self, from: data))?["error"] ?? "Connection failed"
                brokerError = err
                isBrokerLoading = false
                return
            }
            struct ConnectResponse: Codable {
                let session_id: String
                let account: BrokerAccount
            }
            let resp = try JSONDecoder().decode(ConnectResponse.self, from: data)
            brokerSessionId = resp.session_id
            connectedBroker = "alpaca"
            brokerAccount = resp.account
            isBrokerConnected = true
            await fetchPositions()
            await fetchOrders()
        } catch {
            brokerError = error.localizedDescription
        }
        isBrokerLoading = false
    }

    // MARK: - E*TRADE OAuth Step 1

    func etradeGetAuthURL(consumerKey: String, consumerSecret: String, sandbox: Bool) async {
        isBrokerLoading = true
        brokerError = nil
        etradeAuthURL = nil

        guard let url = URL(string: "\(baseURL)/api/broker/etrade/auth-url") else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = ["consumer_key": consumerKey, "consumer_secret": consumerSecret, "sandbox": sandbox]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                let err = (try? JSONDecoder().decode([String: String].self, from: data))?["error"] ?? "Auth URL request failed"
                brokerError = err
                isBrokerLoading = false
                return
            }
            struct AuthURLResponse: Codable {
                let session_id: String
                let auth_url: String
            }
            let resp = try JSONDecoder().decode(AuthURLResponse.self, from: data)
            brokerSessionId = resp.session_id
            etradeAuthURL = resp.auth_url
        } catch {
            brokerError = error.localizedDescription
        }
        isBrokerLoading = false
    }

    // MARK: - E*TRADE OAuth Step 2

    func etradeVerify(verifierCode: String) async {
        guard let sessionId = brokerSessionId else { brokerError = "No session. Start auth flow."; return }
        isBrokerLoading = true
        brokerError = nil

        guard let url = URL(string: "\(baseURL)/api/broker/etrade/verify") else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = ["session_id": sessionId, "verifier_code": verifierCode]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                let err = (try? JSONDecoder().decode([String: String].self, from: data))?["error"] ?? "Verification failed"
                brokerError = err
                isBrokerLoading = false
                return
            }
            struct VerifyResponse: Codable {
                let account: BrokerAccount
            }
            let resp = try JSONDecoder().decode(VerifyResponse.self, from: data)
            connectedBroker = "etrade"
            brokerAccount = resp.account
            isBrokerConnected = true
            etradeAuthURL = nil
            await fetchPositions()
            await fetchOrders()
        } catch {
            brokerError = error.localizedDescription
        }
        isBrokerLoading = false
    }

    // MARK: - Disconnect

    func disconnectBroker() async {
        guard let sessionId = brokerSessionId else { return }
        if let url = URL(string: "\(baseURL)/api/broker/disconnect") {
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try? JSONSerialization.data(withJSONObject: ["session_id": sessionId])
            _ = try? await URLSession.shared.data(for: request)
        }
        brokerSessionId = nil
        connectedBroker = nil
        brokerAccount = nil
        brokerPositions = []
        brokerOrders = []
        isBrokerConnected = false
    }

    // MARK: - Account / Positions / Orders

    func refreshBrokerAccount() async {
        guard let sessionId = brokerSessionId,
              let url = URL(string: "\(baseURL)/api/broker/account?session_id=\(sessionId)") else { return }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            brokerAccount = try JSONDecoder().decode(BrokerAccount.self, from: data)
        } catch { brokerError = error.localizedDescription }
    }

    func fetchPositions() async {
        guard let sessionId = brokerSessionId,
              let url = URL(string: "\(baseURL)/api/broker/positions?session_id=\(sessionId)") else { return }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            brokerPositions = try JSONDecoder().decode([BrokerPosition].self, from: data)
        } catch { brokerError = error.localizedDescription }
    }

    func fetchOrders(status: String = "open") async {
        guard let sessionId = brokerSessionId,
              let url = URL(string: "\(baseURL)/api/broker/orders?session_id=\(sessionId)&status=\(status)") else { return }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            brokerOrders = try JSONDecoder().decode([BrokerOrder].self, from: data)
        } catch { brokerError = error.localizedDescription }
    }

    // MARK: - Place Order

    func placeOrder(symbol: String, qty: Double, side: String,
                    orderType: String = "market", limitPrice: Double? = nil) async -> BrokerOrder? {
        guard let sessionId = brokerSessionId,
              let url = URL(string: "\(baseURL)/api/broker/order") else { return nil }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        var body: [String: Any] = [
            "session_id": sessionId,
            "symbol": symbol.uppercased(),
            "qty": qty,
            "side": side,
            "order_type": orderType,
        ]
        if let lp = limitPrice { body["limit_price"] = lp }
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                let err = (try? JSONDecoder().decode([String: String].self, from: data))?["error"] ?? "Order failed"
                brokerError = err
                return nil
            }
            let order = try JSONDecoder().decode(BrokerOrder.self, from: data)
            await fetchOrders()
            await refreshBrokerAccount()
            return order
        } catch {
            brokerError = error.localizedDescription
            return nil
        }
    }

    // MARK: - Cancel Order

    func cancelOrder(orderId: String) async -> Bool {
        guard let sessionId = brokerSessionId,
              let url = URL(string: "\(baseURL)/api/broker/order/\(orderId)?session_id=\(sessionId)") else { return false }
        var request = URLRequest(url: url)
        request.httpMethod = "DELETE"
        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, http.statusCode == 200 {
                await fetchOrders()
                return true
            }
        } catch {}
        return false
    }
}
