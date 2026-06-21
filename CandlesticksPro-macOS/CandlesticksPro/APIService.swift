import Foundation

@MainActor
class APIService: ObservableObject {

    // MARK: - Analysis state
    @Published var analysis: AnalysisResponse?
    @Published var isLoading = false
    @Published var errorMessage: String?

    // MARK: - Broker state
    @Published var brokerAccount: BrokerAccount?
    @Published var brokerPositions: [BrokerPosition] = []
    @Published var brokerOrders: [BrokerOrder] = []
    @Published var isBrokerConnected = false
    @Published var brokerError: String?
    @Published var isBrokerLoading = false
    @Published var etradeAuthURL: String?

    @Published private(set) var brokerSessionId: String?
    @Published private(set) var connectedBroker: String?

    // MARK: - Analysis

    func fetchAnalysis(
        ticker: String = "SPY",
        interval: String = "1d",
        serverURL: String = "http://localhost:5000"
    ) async {
        isLoading = true
        errorMessage = nil
        let cleanTicker = ticker.uppercased().trimmingCharacters(in: .whitespaces)
        guard let url = URL(string: "\(serverURL)/api/analyze?ticker=\(cleanTicker)&interval=\(interval)") else {
            errorMessage = "Invalid URL — check server address in Preferences"
            isLoading = false
            return
        }
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
            if http.statusCode != 200 {
                let msg = (try? JSONDecoder().decode([String: String].self, from: data))?["error"] ?? "Server error \(http.statusCode)"
                errorMessage = msg
            } else {
                analysis = try JSONDecoder().decode(AnalysisResponse.self, from: data)
            }
        } catch let err as DecodingError {
            errorMessage = "Parse error: \(err.localizedDescription)"
        } catch {
            errorMessage = "Cannot reach server at \(serverURL) — is it running?\n\(error.localizedDescription)"
        }
        isLoading = false
    }

    // MARK: - Alpaca

    func connectAlpaca(apiKey: String, secretKey: String, paper: Bool, serverURL: String) async {
        isBrokerLoading = true
        brokerError = nil
        guard let url = URL(string: "\(serverURL)/api/broker/alpaca/connect") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: [
            "api_key": apiKey, "secret_key": secretKey, "paper": paper
        ])
        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                brokerError = (try? JSONDecoder().decode([String: String].self, from: data))?["error"] ?? "Connection failed"
                isBrokerLoading = false; return
            }
            struct Resp: Codable { let session_id: String; let account: BrokerAccount }
            let resp = try JSONDecoder().decode(Resp.self, from: data)
            brokerSessionId  = resp.session_id
            connectedBroker  = "alpaca"
            brokerAccount    = resp.account
            isBrokerConnected = true
            await fetchPositions(serverURL: serverURL)
            await fetchOrders(serverURL: serverURL)
        } catch { brokerError = error.localizedDescription }
        isBrokerLoading = false
    }

    // MARK: - E*TRADE OAuth step 1

    func etradeGetAuthURL(consumerKey: String, consumerSecret: String, sandbox: Bool, serverURL: String) async {
        isBrokerLoading = true
        brokerError = nil
        etradeAuthURL = nil
        guard let url = URL(string: "\(serverURL)/api/broker/etrade/auth-url") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: [
            "consumer_key": consumerKey, "consumer_secret": consumerSecret, "sandbox": sandbox
        ])
        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                brokerError = (try? JSONDecoder().decode([String: String].self, from: data))?["error"] ?? "Auth failed"
                isBrokerLoading = false; return
            }
            struct Resp: Codable { let session_id: String; let auth_url: String }
            let resp = try JSONDecoder().decode(Resp.self, from: data)
            brokerSessionId = resp.session_id
            etradeAuthURL   = resp.auth_url
        } catch { brokerError = error.localizedDescription }
        isBrokerLoading = false
    }

    // MARK: - E*TRADE OAuth step 2

    func etradeVerify(verifierCode: String, serverURL: String) async {
        guard let sessionId = brokerSessionId else { brokerError = "No session — start auth again"; return }
        isBrokerLoading = true; brokerError = nil
        guard let url = URL(string: "\(serverURL)/api/broker/etrade/verify") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: [
            "session_id": sessionId, "verifier_code": verifierCode
        ])
        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                brokerError = (try? JSONDecoder().decode([String: String].self, from: data))?["error"] ?? "Verification failed"
                isBrokerLoading = false; return
            }
            struct Resp: Codable { let account: BrokerAccount }
            let resp = try JSONDecoder().decode(Resp.self, from: data)
            connectedBroker   = "etrade"
            brokerAccount     = resp.account
            isBrokerConnected = true
            etradeAuthURL     = nil
            await fetchPositions(serverURL: serverURL)
            await fetchOrders(serverURL: serverURL)
        } catch { brokerError = error.localizedDescription }
        isBrokerLoading = false
    }

    // MARK: - Disconnect

    func disconnectBroker(serverURL: String = "http://localhost:5000") async {
        guard let sessionId = brokerSessionId else { return }
        if let url = URL(string: "\(serverURL)/api/broker/disconnect") {
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try? JSONSerialization.data(withJSONObject: ["session_id": sessionId])
            _ = try? await URLSession.shared.data(for: req)
        }
        brokerSessionId   = nil
        connectedBroker   = nil
        brokerAccount     = nil
        brokerPositions   = []
        brokerOrders      = []
        isBrokerConnected = false
    }

    // MARK: - Positions / Orders / Account

    func refreshBrokerAccount(serverURL: String) async {
        guard let sid = brokerSessionId,
              let url = URL(string: "\(serverURL)/api/broker/account?session_id=\(sid)") else { return }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            brokerAccount = try JSONDecoder().decode(BrokerAccount.self, from: data)
        } catch { brokerError = error.localizedDescription }
    }

    func fetchPositions(serverURL: String) async {
        guard let sid = brokerSessionId,
              let url = URL(string: "\(serverURL)/api/broker/positions?session_id=\(sid)") else { return }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            brokerPositions = try JSONDecoder().decode([BrokerPosition].self, from: data)
        } catch { brokerError = error.localizedDescription }
    }

    func fetchOrders(status: String = "open", serverURL: String) async {
        guard let sid = brokerSessionId,
              let url = URL(string: "\(serverURL)/api/broker/orders?session_id=\(sid)&status=\(status)") else { return }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            brokerOrders = try JSONDecoder().decode([BrokerOrder].self, from: data)
        } catch { brokerError = error.localizedDescription }
    }

    // MARK: - Place Order

    func placeOrder(symbol: String, qty: Double, side: String,
                    orderType: String = "market", limitPrice: Double? = nil,
                    serverURL: String) async -> BrokerOrder? {
        guard let sid = brokerSessionId,
              let url = URL(string: "\(serverURL)/api/broker/order") else { return nil }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var body: [String: Any] = [
            "session_id": sid, "symbol": symbol.uppercased(),
            "qty": qty, "side": side, "order_type": orderType
        ]
        if let lp = limitPrice { body["limit_price"] = lp }
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                brokerError = (try? JSONDecoder().decode([String: String].self, from: data))?["error"] ?? "Order failed"
                return nil
            }
            let order = try JSONDecoder().decode(BrokerOrder.self, from: data)
            await fetchOrders(serverURL: serverURL)
            await refreshBrokerAccount(serverURL: serverURL)
            return order
        } catch {
            brokerError = error.localizedDescription
            return nil
        }
    }

    // MARK: - Cancel Order

    func cancelOrder(orderId: String, serverURL: String) async -> Bool {
        guard let sid = brokerSessionId,
              let url = URL(string: "\(serverURL)/api/broker/order/\(orderId)?session_id=\(sid)") else { return false }
        var req = URLRequest(url: url)
        req.httpMethod = "DELETE"
        do {
            let (_, response) = try await URLSession.shared.data(for: req)
            if let http = response as? HTTPURLResponse, http.statusCode == 200 {
                await fetchOrders(serverURL: serverURL)
                return true
            }
        } catch {}
        return false
    }
}
