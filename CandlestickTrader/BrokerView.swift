import SwiftUI

// MARK: - BrokerView (top-level sheet)

struct BrokerView: View {
    @EnvironmentObject var api: APIService
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 20) {
                    if api.isBrokerConnected, let acct = api.brokerAccount {
                        AccountSummaryCard(account: acct)
                        PositionsCard(positions: api.brokerPositions)
                        PlaceOrderCard(currentTicker: "")
                        OpenOrdersCard(orders: api.brokerOrders)
                    } else {
                        BrokerConnectCard()
                    }
                }
                .padding()
            }
            .background(Color(hex: "0a0e17"))
            .navigationTitle("Broker")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundColor(Color(hex: "06b6d4"))
                }
                if api.isBrokerConnected {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button("Disconnect") {
                            Task { await api.disconnectBroker() }
                        }
                        .foregroundColor(Color(hex: "ef4444"))
                        .font(.caption)
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Broker Connect Card

struct BrokerConnectCard: View {
    @EnvironmentObject var api: APIService
    @State private var selectedBroker = 0  // 0 = Alpaca, 1 = E*TRADE
    @State private var alpacaAPIKey = ""
    @State private var alpacaSecretKey = ""
    @State private var alpacaPaper = true
    @State private var etradeConsumerKey = ""
    @State private var etradeConsumerSecret = ""
    @State private var etradeSandbox = true
    @State private var etradeVerifier = ""
    @State private var showingVerifierStep = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("CONNECT BROKER")
                .font(.caption)
                .fontWeight(.bold)
                .foregroundColor(Color(hex: "64748b"))
                .kerning(2)

            Picker("Broker", selection: $selectedBroker) {
                Text("Alpaca").tag(0)
                Text("E*TRADE").tag(1)
            }
            .pickerStyle(.segmented)

            if selectedBroker == 0 {
                alpacaForm
            } else {
                etradeForm
            }

            if let err = api.brokerError {
                Text(err)
                    .font(.caption)
                    .foregroundColor(Color(hex: "ef4444"))
                    .padding(8)
                    .background(Color(hex: "991b1b").opacity(0.3))
                    .cornerRadius(6)
            }
        }
        .padding()
        .background(Color(hex: "1a2332"))
        .cornerRadius(12)
    }

    // MARK: Alpaca form
    var alpacaForm: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Commission-free US equities. Paper or live trading.")
                .font(.caption)
                .foregroundColor(Color(hex: "64748b"))

            BrokerFieldView(label: "API Key", text: $alpacaAPIKey, placeholder: "PK...", secure: false)
            BrokerFieldView(label: "Secret Key", text: $alpacaSecretKey, placeholder: "••••••••", secure: true)

            HStack {
                Text("Paper Trading")
                    .font(.caption)
                    .foregroundColor(Color(hex: "94a3b8"))
                Spacer()
                Toggle("", isOn: $alpacaPaper)
                    .tint(Color(hex: "06b6d4"))
                    .labelsHidden()
            }

            Text(alpacaPaper ? "PAPER MODE" : "⚠️ LIVE MODE")
                .font(.caption2)
                .fontWeight(.bold)
                .foregroundColor(alpacaPaper ? Color(hex: "eab308") : Color(hex: "22c55e"))
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background((alpacaPaper ? Color(hex: "422006") : Color(hex: "14532d")).opacity(0.6))
                .cornerRadius(4)

            Button(action: {
                Task {
                    await api.connectAlpaca(apiKey: alpacaAPIKey, secretKey: alpacaSecretKey, paper: alpacaPaper)
                }
            }) {
                HStack {
                    if api.isBrokerLoading {
                        ProgressView().tint(.white).scaleEffect(0.8)
                    }
                    Text(api.isBrokerLoading ? "CONNECTING..." : "CONNECT ALPACA")
                        .font(.caption).fontWeight(.bold).kerning(1)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Color(hex: "3b82f6"))
                .foregroundColor(.white)
                .cornerRadius(8)
            }
            .disabled(api.isBrokerLoading || alpacaAPIKey.isEmpty || alpacaSecretKey.isEmpty)
        }
    }

    // MARK: E*TRADE form
    var etradeForm: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Two-step OAuth flow: get URL → enter verifier code.")
                .font(.caption)
                .foregroundColor(Color(hex: "64748b"))

            BrokerFieldView(label: "Consumer Key", text: $etradeConsumerKey, placeholder: "Consumer key", secure: false)
            BrokerFieldView(label: "Consumer Secret", text: $etradeConsumerSecret, placeholder: "••••••••", secure: true)

            HStack {
                Text("Sandbox Mode")
                    .font(.caption).foregroundColor(Color(hex: "94a3b8"))
                Spacer()
                Toggle("", isOn: $etradeSandbox)
                    .tint(Color(hex: "06b6d4")).labelsHidden()
            }

            Button(action: {
                Task {
                    await api.etradeGetAuthURL(consumerKey: etradeConsumerKey, consumerSecret: etradeConsumerSecret, sandbox: etradeSandbox)
                    showingVerifierStep = api.etradeAuthURL != nil
                }
            }) {
                Text(api.isBrokerLoading ? "LOADING..." : "GET AUTH URL")
                    .font(.caption).fontWeight(.bold).kerning(1)
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                    .background(Color(hex: "3b82f6")).foregroundColor(.white).cornerRadius(8)
            }
            .disabled(api.isBrokerLoading || etradeConsumerKey.isEmpty || etradeConsumerSecret.isEmpty)

            if let authURL = api.etradeAuthURL {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Step 1: Open this link and authorize:")
                        .font(.caption).foregroundColor(Color(hex: "94a3b8"))
                    Link(authURL, destination: URL(string: authURL) ?? URL(string: "https://etrade.com")!)
                        .font(.caption2)
                        .foregroundColor(Color(hex: "06b6d4"))
                        .lineLimit(2)

                    BrokerFieldView(label: "Verifier Code", text: $etradeVerifier, placeholder: "Paste code from browser", secure: false)

                    Button(action: {
                        Task { await api.etradeVerify(verifierCode: etradeVerifier) }
                    }) {
                        Text(api.isBrokerLoading ? "VERIFYING..." : "VERIFY & CONNECT")
                            .font(.caption).fontWeight(.bold).kerning(1)
                            .frame(maxWidth: .infinity).padding(.vertical, 12)
                            .background(Color(hex: "22c55e")).foregroundColor(.black).cornerRadius(8)
                    }
                    .disabled(api.isBrokerLoading || etradeVerifier.isEmpty)
                }
                .padding()
                .background(Color(hex: "0c2a3e"))
                .cornerRadius(8)
            }
        }
    }
}

// MARK: - Account Summary Card

struct AccountSummaryCard: View {
    let account: BrokerAccount

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading) {
                    Text(account.broker.uppercased())
                        .font(.caption2).fontWeight(.bold)
                        .foregroundColor(Color(hex: "06b6d4"))
                        .kerning(2)
                    Text(account.accountName)
                        .font(.subheadline).fontWeight(.semibold)
                        .foregroundColor(Color(hex: "e2e8f0"))
                    Text(account.accountId)
                        .font(.caption2).foregroundColor(Color(hex: "64748b"))
                }
                Spacer()
                Circle()
                    .fill(Color(hex: "22c55e"))
                    .frame(width: 8, height: 8)
                Text("Live")
                    .font(.caption2).foregroundColor(Color(hex: "22c55e"))
            }

            HStack(spacing: 0) {
                AccountStatCell(label: "Cash", value: account.cash.currencyFormatted)
                Divider().frame(height: 40).background(Color(hex: "2a3a4e"))
                AccountStatCell(label: "Portfolio", value: account.portfolioValue.currencyFormatted)
                Divider().frame(height: 40).background(Color(hex: "2a3a4e"))
                AccountStatCell(label: "Buying Power", value: account.buyingPower.currencyFormatted)
            }
            .background(Color(hex: "111827"))
            .cornerRadius(8)

            if account.patternDayTrader {
                Label("Pattern Day Trader", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundColor(Color(hex: "eab308"))
            }
        }
        .padding()
        .background(Color(hex: "1a2332"))
        .cornerRadius(12)
    }
}

struct AccountStatCell: View {
    let label: String
    let value: String

    var body: some View {
        VStack(spacing: 4) {
            Text(label)
                .font(.caption2)
                .foregroundColor(Color(hex: "64748b"))
                .kerning(1)
            Text(value)
                .font(.subheadline)
                .fontWeight(.bold)
                .foregroundColor(Color(hex: "06b6d4"))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
    }
}

// MARK: - Positions Card

struct PositionsCard: View {
    @EnvironmentObject var api: APIService
    let positions: [BrokerPosition]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("POSITIONS")
                    .font(.caption).fontWeight(.bold)
                    .foregroundColor(Color(hex: "64748b")).kerning(2)
                Spacer()
                Button(action: { Task { await api.fetchPositions() } }) {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption).foregroundColor(Color(hex: "06b6d4"))
                }
            }

            if positions.isEmpty {
                Text("No open positions")
                    .font(.caption).foregroundColor(Color(hex: "64748b"))
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 12)
            } else {
                ForEach(positions) { pos in
                    PositionRow(position: pos)
                }
            }
        }
        .padding()
        .background(Color(hex: "1a2332"))
        .cornerRadius(12)
    }
}

struct PositionRow: View {
    let position: BrokerPosition

    var body: some View {
        HStack(spacing: 12) {
            Text(position.symbol)
                .font(.subheadline).fontWeight(.bold)
                .foregroundColor(Color(hex: "e2e8f0"))
                .frame(width: 60, alignment: .leading)

            VStack(alignment: .leading, spacing: 2) {
                Text("\(position.qty, specifier: "%.0f") shares")
                    .font(.caption2).foregroundColor(Color(hex: "94a3b8"))
                Text("Avg $\(position.avgEntryPrice, specifier: "%.2f")")
                    .font(.caption2).foregroundColor(Color(hex: "64748b"))
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text("$\(position.marketValue, specifier: "%.2f")")
                    .font(.subheadline).fontWeight(.semibold)
                    .foregroundColor(Color(hex: "e2e8f0"))
                let plColor = position.unrealizedPl >= 0 ? Color(hex: "22c55e") : Color(hex: "ef4444")
                Text("\(position.unrealizedPl >= 0 ? "+" : "")$\(position.unrealizedPl, specifier: "%.2f") (\(position.unrealizedPlpc, specifier: "%.2f")%)")
                    .font(.caption2)
                    .foregroundColor(plColor)
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 10)
        .background(Color(hex: "111827"))
        .cornerRadius(8)
    }
}

// MARK: - Place Order Card

struct PlaceOrderCard: View {
    @EnvironmentObject var api: APIService
    var currentTicker: String

    @State private var symbol = ""
    @State private var qty = ""
    @State private var side = "buy"
    @State private var orderType = "market"
    @State private var limitPrice = ""
    @State private var isSubmitting = false
    @State private var orderResult: String?
    @State private var showResult = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("PLACE ORDER")
                .font(.caption).fontWeight(.bold)
                .foregroundColor(Color(hex: "64748b")).kerning(2)

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    BrokerFieldView(label: "Symbol", text: $symbol, placeholder: "AAPL", secure: false)
                    BrokerFieldView(label: "Quantity", text: $qty, placeholder: "1", secure: false)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("SIDE")
                        .font(.caption2).foregroundColor(Color(hex: "64748b")).kerning(1)
                    HStack(spacing: 0) {
                        SideToggleBtn(label: "BUY", active: side == "buy", color: Color(hex: "22c55e")) {
                            side = "buy"
                        }
                        SideToggleBtn(label: "SELL", active: side == "sell", color: Color(hex: "ef4444")) {
                            side = "sell"
                        }
                    }
                    .cornerRadius(6)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(hex: "2a3a4e"), lineWidth: 1))

                    Text("TYPE")
                        .font(.caption2).foregroundColor(Color(hex: "64748b")).kerning(1)
                    Picker("", selection: $orderType) {
                        Text("Market").tag("market")
                        Text("Limit").tag("limit")
                    }
                    .pickerStyle(.segmented)
                }
            }

            if orderType == "limit" {
                BrokerFieldView(label: "Limit Price", text: $limitPrice, placeholder: "0.00", secure: false)
            }

            Button(action: submitOrder) {
                HStack {
                    if isSubmitting { ProgressView().tint(.black).scaleEffect(0.8) }
                    Text(isSubmitting ? "SUBMITTING..." : "PLACE \(side.uppercased()) ORDER — \(symbol.isEmpty ? "?" : symbol.uppercased())")
                        .font(.caption).fontWeight(.bold).kerning(1)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 12)
                .background(side == "buy" ? Color(hex: "22c55e") : Color(hex: "ef4444"))
                .foregroundColor(side == "buy" ? .black : .white)
                .cornerRadius(8)
            }
            .disabled(isSubmitting || symbol.isEmpty || qty.isEmpty)

            if let result = orderResult {
                Text(result)
                    .font(.caption)
                    .foregroundColor(result.hasPrefix("✓") ? Color(hex: "22c55e") : Color(hex: "ef4444"))
                    .padding(8)
                    .background((result.hasPrefix("✓") ? Color(hex: "14532d") : Color(hex: "991b1b")).opacity(0.3))
                    .cornerRadius(6)
            }
        }
        .padding()
        .background(Color(hex: "1a2332"))
        .cornerRadius(12)
        .onAppear {
            if !currentTicker.isEmpty { symbol = currentTicker }
        }
    }

    func submitOrder() {
        guard let qtyVal = Double(qty), qtyVal > 0 else {
            orderResult = "✗ Invalid quantity."
            return
        }
        let lp = orderType == "limit" ? Double(limitPrice) : nil
        if orderType == "limit" && lp == nil {
            orderResult = "✗ Enter a valid limit price."
            return
        }

        isSubmitting = true
        orderResult = nil
        Task {
            let order = await api.placeOrder(
                symbol: symbol.uppercased(),
                qty: qtyVal,
                side: side,
                orderType: orderType,
                limitPrice: lp
            )
            isSubmitting = false
            if let o = order {
                orderResult = "✓ Order \(o.orderId.prefix(8))... — \(o.side.uppercased()) \(o.qty, specifier: "%.0f") \(o.symbol) [\(o.status)]"
            } else {
                orderResult = "✗ \(api.brokerError ?? "Order failed")"
            }
        }
    }
}

struct SideToggleBtn: View {
    let label: String
    let active: Bool
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.caption).fontWeight(.bold)
                .frame(maxWidth: .infinity).padding(.vertical, 8)
                .background(active ? color : Color(hex: "111827"))
                .foregroundColor(active ? (label == "BUY" ? .black : .white) : Color(hex: "64748b"))
        }
    }
}

// MARK: - Open Orders Card

struct OpenOrdersCard: View {
    @EnvironmentObject var api: APIService
    let orders: [BrokerOrder]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("OPEN ORDERS")
                    .font(.caption).fontWeight(.bold)
                    .foregroundColor(Color(hex: "64748b")).kerning(2)
                Spacer()
                Button(action: { Task { await api.fetchOrders() } }) {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption).foregroundColor(Color(hex: "06b6d4"))
                }
            }

            if orders.isEmpty {
                Text("No open orders")
                    .font(.caption).foregroundColor(Color(hex: "64748b"))
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 12)
            } else {
                ForEach(orders) { order in
                    OrderRow(order: order)
                }
            }
        }
        .padding()
        .background(Color(hex: "1a2332"))
        .cornerRadius(12)
    }
}

struct OrderRow: View {
    @EnvironmentObject var api: APIService
    let order: BrokerOrder
    @State private var isCancelling = false

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(order.symbol)
                        .font(.subheadline).fontWeight(.bold)
                        .foregroundColor(Color(hex: "e2e8f0"))
                    Text(order.side.uppercased())
                        .font(.caption2).fontWeight(.bold)
                        .foregroundColor(order.side == "buy" ? Color(hex: "22c55e") : Color(hex: "ef4444"))
                }
                Text("\(order.qty, specifier: "%.0f") shares · \(order.orderType)")
                    .font(.caption2).foregroundColor(Color(hex: "64748b"))
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 4) {
                OrderStatusBadge(status: order.status)
                Button(isCancelling ? "..." : "Cancel") {
                    isCancelling = true
                    Task {
                        await api.cancelOrder(orderId: order.orderId)
                        isCancelling = false
                    }
                }
                .font(.caption2)
                .foregroundColor(Color(hex: "ef4444"))
                .disabled(isCancelling)
            }
        }
        .padding(.vertical, 8).padding(.horizontal, 10)
        .background(Color(hex: "111827"))
        .cornerRadius(8)
    }
}

struct OrderStatusBadge: View {
    let status: String

    var body: some View {
        Text(status.uppercased())
            .font(.caption2).fontWeight(.bold).kerning(0.5)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(badgeBG)
            .foregroundColor(badgeFG)
            .cornerRadius(4)
    }

    var badgeBG: Color {
        switch status {
        case "filled": return Color(hex: "14532d")
        case "partially_filled": return Color(hex: "422006")
        case "cancelled", "canceled": return Color(hex: "1e293b")
        default: return Color(hex: "0c2a3e")
        }
    }

    var badgeFG: Color {
        switch status {
        case "filled": return Color(hex: "22c55e")
        case "partially_filled": return Color(hex: "eab308")
        case "cancelled", "canceled": return Color(hex: "64748b")
        default: return Color(hex: "06b6d4")
        }
    }
}

// MARK: - Shared form field

struct BrokerFieldView: View {
    let label: String
    @Binding var text: String
    let placeholder: String
    let secure: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption2)
                .foregroundColor(Color(hex: "64748b"))
                .kerning(1)
                .textCase(.uppercase)
            if secure {
                SecureField(placeholder, text: $text)
                    .font(.system(.caption, design: .monospaced))
                    .padding(8)
                    .background(Color(hex: "111827"))
                    .cornerRadius(6)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(hex: "2a3a4e"), lineWidth: 1))
            } else {
                TextField(placeholder, text: $text)
                    .font(.system(.caption, design: .monospaced))
                    .padding(8)
                    .background(Color(hex: "111827"))
                    .cornerRadius(6)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(hex: "2a3a4e"), lineWidth: 1))
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
            }
        }
    }
}

// MARK: - Color extension

extension Color {
    init(hex: String) {
        let scanner = Scanner(string: hex)
        var rgb: UInt64 = 0
        scanner.scanHexInt64(&rgb)
        let r = Double((rgb >> 16) & 0xFF) / 255
        let g = Double((rgb >> 8) & 0xFF) / 255
        let b = Double(rgb & 0xFF) / 255
        self.init(red: r, green: g, blue: b)
    }
}

extension Double {
    var currencyFormatted: String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencySymbol = "$"
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        return formatter.string(from: NSNumber(value: self)) ?? "$\(String(format: "%.2f", self))"
    }
}
