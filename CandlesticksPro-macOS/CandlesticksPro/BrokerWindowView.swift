import SwiftUI

// MARK: - Broker Window (top-level view for the Broker window)

struct BrokerWindowView: View {
    @EnvironmentObject var api: APIService
    @AppStorage("serverURL") private var serverURL = "http://localhost:5000"
    @State private var selectedTab: Int? = 0

    var body: some View {
        NavigationView {
            // Left nav
            List(selection: $selectedTab) {
                Label("Connect",   systemImage: "link").tag(0)
                Label("Account",   systemImage: "person.crop.circle").tag(1)
                    .disabled(!api.isBrokerConnected)
                Label("Positions", systemImage: "chart.bar.fill").tag(2)
                    .disabled(!api.isBrokerConnected)
                Label("Orders",    systemImage: "list.bullet.clipboard").tag(3)
                    .disabled(!api.isBrokerConnected)
                Label("Trade",     systemImage: "arrow.up.arrow.down.circle.fill").tag(4)
                    .disabled(!api.isBrokerConnected)
            }
            .listStyle(.sidebar)
            .frame(minWidth: 160)

            // Content
            Group {
                switch selectedTab ?? 0 {
                case 0: BrokerConnectView(serverURL: serverURL)
                case 1: BrokerAccountView(serverURL: serverURL)
                case 2: BrokerPositionsView(serverURL: serverURL)
                case 3: BrokerOrdersView(serverURL: serverURL)
                case 4: BrokerTradeView(serverURL: serverURL)
                default: EmptyView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onReceive(NotificationCenter.default.publisher(for: .openBroker)) { _ in
            selectedTab = 0 as Int?
        }
        .onReceive(NotificationCenter.default.publisher(for: .refreshBrokerAccount)) { _ in
            Task {
                await api.refreshBrokerAccount(serverURL: serverURL)
                await api.fetchPositions(serverURL: serverURL)
                await api.fetchOrders(serverURL: serverURL)
            }
        }
    }
}

// MARK: - Connect

struct BrokerConnectView: View {
    @EnvironmentObject var api: APIService
    let serverURL: String
    @State private var brokerChoice = 0  // 0 = Alpaca, 1 = E*TRADE
    @State private var alpacaKey    = ""
    @State private var alpacaSecret = ""
    @State private var alpacaPaper  = true
    @State private var etradeKey    = ""
    @State private var etradeSecret = ""
    @State private var etradeSandbox = true
    @State private var etradeVerifier = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Status banner
                HStack(spacing: 8) {
                    Circle()
                        .fill(api.isBrokerConnected ? Color.green : Color.gray)
                        .frame(width: 10, height: 10)
                    Text(api.isBrokerConnected
                         ? "Connected — \(api.brokerAccount?.accountName ?? "")"
                         : "Not connected")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(api.isBrokerConnected ? .green : .secondary)
                    Spacer()
                    if api.isBrokerConnected {
                        Button("Disconnect") {
                            Task { await api.disconnectBroker(serverURL: serverURL) }
                        }
                        .foregroundColor(.red)
                        .buttonStyle(.plain)
                        .font(.system(size: 12))
                    }
                }
                .padding(12)
                .background(api.isBrokerConnected
                    ? Color.green.opacity(0.08)
                    : Color.gray.opacity(0.08))
                .cornerRadius(8)

                Picker("Broker", selection: $brokerChoice) {
                    Text("Alpaca").tag(0)
                    Text("E*TRADE").tag(1)
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 300)

                if brokerChoice == 0 {
                    alpacaForm
                } else {
                    etradeForm
                }

                if let err = api.brokerError {
                    HStack {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.red)
                        Text(err).font(.system(size: 11, design: .monospaced)).foregroundColor(.red)
                    }
                    .padding(10)
                    .background(Color.red.opacity(0.08))
                    .cornerRadius(6)
                }
            }
            .padding(24)
        }
        .navigationTitle("Broker Connection")
    }

    // MARK: Alpaca
    var alpacaForm: some View {
        GroupBox("Alpaca — Commission-Free Trading") {
            VStack(alignment: .leading, spacing: 14) {
                Text("Create keys at alpaca.markets/dashboard")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(.secondary)

                MacFieldView(label: "API Key",    text: $alpacaKey,    placeholder: "PK...",     secure: false)
                MacFieldView(label: "Secret Key", text: $alpacaSecret, placeholder: "••••••••",  secure: true)

                Toggle("Paper Trading (recommended for testing)", isOn: $alpacaPaper)
                    .font(.system(size: 12, design: .monospaced))
                    .tint(.cyan)

                HStack {
                    Button(api.isBrokerLoading ? "Connecting..." : "Connect Alpaca") {
                        Task { await api.connectAlpaca(apiKey: alpacaKey, secretKey: alpacaSecret,
                                                       paper: alpacaPaper, serverURL: serverURL) }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(api.isBrokerLoading || alpacaKey.isEmpty || alpacaSecret.isEmpty)
                }
            }
            .padding(8)
        }
        .frame(maxWidth: 480)
    }

    // MARK: E*TRADE
    var etradeForm: some View {
        GroupBox("E*TRADE — Full Service Broker") {
            VStack(alignment: .leading, spacing: 14) {
                Text("Get API keys from developer.etrade.com")
                    .font(.system(size: 11, design: .monospaced)).foregroundColor(.secondary)

                MacFieldView(label: "Consumer Key",    text: $etradeKey,    placeholder: "Consumer key", secure: false)
                MacFieldView(label: "Consumer Secret", text: $etradeSecret, placeholder: "••••••••",     secure: true)

                Toggle("Sandbox Mode", isOn: $etradeSandbox)
                    .font(.system(size: 12, design: .monospaced)).tint(.cyan)

                HStack {
                    Button(api.isBrokerLoading ? "Loading..." : "Step 1: Get Auth URL") {
                        Task { await api.etradeGetAuthURL(consumerKey: etradeKey,
                                                          consumerSecret: etradeSecret,
                                                          sandbox: etradeSandbox,
                                                          serverURL: serverURL) }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(api.isBrokerLoading || etradeKey.isEmpty || etradeSecret.isEmpty)
                }

                if let authURL = api.etradeAuthURL {
                    GroupBox("Step 2: Authorize") {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Open this URL in your browser, log in, and copy the verifier code shown:")
                                .font(.system(size: 11, design: .monospaced)).foregroundColor(.secondary)

                            Link(authURL, destination: URL(string: authURL)!)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundColor(.cyan).lineLimit(3)

                            MacFieldView(label: "Verifier Code", text: $etradeVerifier,
                                        placeholder: "Paste verifier code from browser", secure: false)

                            Button(api.isBrokerLoading ? "Verifying..." : "Verify & Connect") {
                                Task { await api.etradeVerify(verifierCode: etradeVerifier, serverURL: serverURL) }
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.green)
                            .disabled(api.isBrokerLoading || etradeVerifier.isEmpty)
                        }
                        .padding(6)
                    }
                }
            }
            .padding(8)
        }
        .frame(maxWidth: 480)
    }
}

// MARK: - Account

struct BrokerAccountView: View {
    @EnvironmentObject var api: APIService
    let serverURL: String

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let acct = api.brokerAccount {
                    // Header
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(acct.accountName)
                                .font(.system(size: 16, weight: .bold, design: .monospaced))
                            Text("ID: \(acct.accountId)")
                                .font(.system(size: 11, design: .monospaced)).foregroundColor(.secondary)
                            Text(acct.broker.uppercased())
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundColor(.cyan).tracking(2)
                        }
                        Spacer()
                        Button(action: {
                            Task { await api.refreshBrokerAccount(serverURL: serverURL) }
                        }) {
                            Image(systemName: "arrow.clockwise")
                        }
                        .buttonStyle(.borderless)
                    }

                    // Stats grid
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        MacStatBox(label: "Cash",         value: acct.cash.asCurrency)
                        MacStatBox(label: "Portfolio",    value: acct.portfolioValue.asCurrency)
                        MacStatBox(label: "Buying Power", value: acct.buyingPower.asCurrency)
                    }

                    if acct.patternDayTrader {
                        Label("Pattern Day Trader account", systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 11, design: .monospaced)).foregroundColor(.yellow)
                    }
                } else {
                    Text("No account data").foregroundColor(.secondary)
                }
            }
            .padding(24)
        }
        .navigationTitle("Account")
    }
}

// MARK: - Positions

struct BrokerPositionsView: View {
    @EnvironmentObject var api: APIService
    let serverURL: String

    var body: some View {
        VStack(spacing: 0) {
            // Toolbar
            HStack {
                Text("\(api.brokerPositions.count) positions")
                    .font(.system(size: 11, design: .monospaced)).foregroundColor(.secondary)
                Spacer()
                Button(action: { Task { await api.fetchPositions(serverURL: serverURL) } }) {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.borderless).font(.system(size: 12))
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
            .background(Color(nsColor: .windowBackgroundColor))

            Divider()

            if api.brokerPositions.isEmpty {
                Spacer()
                Text("No open positions").font(.system(size: 13, design: .monospaced)).foregroundColor(.secondary)
                Spacer()
            } else {
                Table(api.brokerPositions) {
                    TableColumn("Symbol") { Text($0.symbol).font(.system(.body, design: .monospaced)).bold() }
                    TableColumn("Qty")    { Text(String(format: "%.0f", $0.qty)).font(.system(.body, design: .monospaced)) }
                    TableColumn("Avg Cost") { Text("$\(String(format: "%.2f", $0.avgEntryPrice))").font(.system(.body, design: .monospaced)) }
                    TableColumn("Price") { Text("$\(String(format: "%.2f", $0.currentPrice))").font(.system(.body, design: .monospaced)) }
                    TableColumn("Mkt Value") { Text($0.marketValue.asCurrency).font(.system(.body, design: .monospaced)) }
                    TableColumn("Unreal. P&L") { pos in
                        Text("\(pos.unrealizedPl >= 0 ? "+" : "")\(String(format: "%.2f", pos.unrealizedPl))")
                            .font(.system(.body, design: .monospaced))
                            .foregroundColor(pos.unrealizedPl >= 0 ? .green : .red)
                    }
                }
            }
        }
        .navigationTitle("Positions")
    }
}

// MARK: - Orders

struct BrokerOrdersView: View {
    @EnvironmentObject var api: APIService
    let serverURL: String

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("\(api.brokerOrders.count) open orders")
                    .font(.system(size: 11, design: .monospaced)).foregroundColor(.secondary)
                Spacer()
                Button(action: { Task { await api.fetchOrders(serverURL: serverURL) } }) {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.borderless).font(.system(size: 12))
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
            Divider()

            if api.brokerOrders.isEmpty {
                Spacer()
                Text("No open orders").font(.system(size: 13, design: .monospaced)).foregroundColor(.secondary)
                Spacer()
            } else {
                Table(api.brokerOrders) {
                    TableColumn("Symbol") { Text($0.symbol).font(.system(.body, design: .monospaced)).bold() }
                    TableColumn("Side") { order in
                        Text(order.side.uppercased())
                            .font(.system(.body, design: .monospaced))
                            .foregroundColor(order.side == "buy" ? .green : .red)
                    }
                    TableColumn("Qty") { Text(String(format: "%.0f", $0.qty)).font(.system(.body, design: .monospaced)) }
                    TableColumn("Type") { Text($0.orderType).font(.system(.body, design: .monospaced)) }
                    TableColumn("Status") { order in
                        Text(order.status.uppercased())
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(statusColor(order.status))
                    }
                    TableColumn("Cancel") { order in
                        Button("Cancel") {
                            Task { await api.cancelOrder(orderId: order.orderId, serverURL: serverURL) }
                        }
                        .buttonStyle(.borderless)
                        .foregroundColor(.red)
                        .font(.system(size: 11))
                    }
                }
            }
        }
        .navigationTitle("Open Orders")
    }

    func statusColor(_ s: String) -> Color {
        switch s {
        case "filled":           return .green
        case "partially_filled": return .yellow
        case "cancelled","canceled": return .secondary
        default:                 return .cyan
        }
    }
}

// MARK: - Trade

struct BrokerTradeView: View {
    @EnvironmentObject var api: APIService
    let serverURL: String

    @State private var symbol     = ""
    @State private var qty        = ""
    @State private var side       = "buy"
    @State private var orderType  = "market"
    @State private var limitPrice = ""
    @State private var isSubmitting = false
    @State private var lastResult: String?
    @State private var isSuccess = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Place Order")
                    .font(.system(size: 16, weight: .bold, design: .monospaced))

                GroupBox {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(spacing: 20) {
                            MacFieldView(label: "Symbol", text: $symbol, placeholder: "AAPL", secure: false)
                                .frame(width: 140)
                            MacFieldView(label: "Quantity", text: $qty, placeholder: "1", secure: false)
                                .frame(width: 100)
                        }

                        HStack(spacing: 20) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("SIDE").font(.system(size: 10, design: .monospaced)).foregroundColor(.secondary).tracking(1)
                                Picker("", selection: $side) {
                                    Text("Buy").tag("buy")
                                    Text("Sell").tag("sell")
                                }
                                .pickerStyle(.segmented)
                                .frame(width: 140)
                            }

                            VStack(alignment: .leading, spacing: 6) {
                                Text("ORDER TYPE").font(.system(size: 10, design: .monospaced)).foregroundColor(.secondary).tracking(1)
                                Picker("", selection: $orderType) {
                                    Text("Market").tag("market")
                                    Text("Limit").tag("limit")
                                }
                                .pickerStyle(.segmented)
                                .frame(width: 160)
                            }
                        }

                        if orderType == "limit" {
                            MacFieldView(label: "Limit Price", text: $limitPrice, placeholder: "0.00", secure: false)
                                .frame(width: 140)
                        }

                        // Submit button
                        Button(action: submitOrder) {
                            HStack {
                                if isSubmitting { ProgressView().scaleEffect(0.8) }
                                Text(isSubmitting ? "Submitting..." : "Place \(side.uppercased()) Order — \(symbol.isEmpty ? "?" : symbol.uppercased())")
                                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                            }
                            .frame(maxWidth: 300)
                            .padding(.vertical, 10)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(side == "buy" ? .green : .red)
                        .disabled(isSubmitting || symbol.isEmpty || qty.isEmpty)
                    }
                    .padding(8)
                }
                .frame(maxWidth: 500)

                // Result
                if let result = lastResult {
                    HStack(spacing: 8) {
                        Image(systemName: isSuccess ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundColor(isSuccess ? .green : .red)
                        Text(result)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(isSuccess ? .green : .red)
                    }
                    .padding(10)
                    .background((isSuccess ? Color.green : Color.red).opacity(0.08))
                    .cornerRadius(6)
                    .frame(maxWidth: 500)
                }
            }
            .padding(24)
        }
        .navigationTitle("Place Order")
    }

    func submitOrder() {
        guard let qtyVal = Double(qty), qtyVal > 0 else { lastResult = "Invalid quantity"; isSuccess = false; return }
        let lp = orderType == "limit" ? Double(limitPrice) : nil
        if orderType == "limit" && lp == nil { lastResult = "Enter a valid limit price"; isSuccess = false; return }

        isSubmitting = true; lastResult = nil
        Task {
            let order = await api.placeOrder(
                symbol: symbol.uppercased(), qty: qtyVal, side: side,
                orderType: orderType, limitPrice: lp, serverURL: serverURL
            )
            isSubmitting = false
            if let o = order {
                lastResult = "Order \(o.orderId.prefix(8))… — \(o.side.uppercased()) \(o.qty, specifier: "%.0f") \(o.symbol) [\(o.status)]"
                isSuccess = true
            } else {
                lastResult = api.brokerError ?? "Order failed"
                isSuccess = false
            }
        }
    }
}

// MARK: - Shared subviews

struct MacFieldView: View {
    let label: String
    @Binding var text: String
    let placeholder: String
    let secure: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label.uppercased())
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .foregroundColor(.secondary).tracking(1)
            if secure {
                SecureField(placeholder, text: $text)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12, design: .monospaced))
            } else {
                TextField(placeholder, text: $text)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12, design: .monospaced))
                    .autocorrectionDisabled()
            }
        }
    }
}

struct MacStatBox: View {
    let label: String
    let value: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label.uppercased())
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .foregroundColor(.secondary).tracking(1)
            Text(value)
                .font(.system(size: 16, weight: .bold, design: .monospaced))
                .foregroundColor(.cyan)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.gray.opacity(0.08))
        .cornerRadius(8)
    }
}
