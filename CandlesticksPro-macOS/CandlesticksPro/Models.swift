import Foundation

// MARK: - Analysis Response

struct AnalysisResponse: Codable {
    let ticker: String
    let interval: String
    let timestamp: String
    let latest: LatestCandle
    let candles: [CandleData]
    let patterns: [PatternData]
    let patternScore: Double
    let indicatorSignals: [String: SignalData]
    let keyLevels: [KeyLevel]
    let decision: DecisionData
    let volatility: VolatilityData

    enum CodingKeys: String, CodingKey {
        case ticker, interval, timestamp, latest, candles, patterns
        case patternScore      = "pattern_score"
        case indicatorSignals  = "indicator_signals"
        case keyLevels         = "key_levels"
        case decision, volatility
    }
}

struct LatestCandle: Codable {
    let open: Double
    let high: Double
    let low: Double
    let close: Double
    let volume: Int
    let change: Double
    let changePct: Double

    enum CodingKeys: String, CodingKey {
        case open, high, low, close, volume, change
        case changePct = "change_pct"
    }
}

struct CandleData: Codable, Identifiable {
    let time: String
    let open: Double
    let high: Double
    let low: Double
    let close: Double
    let volume: Int
    var id: String { time }
    var isBullish: Bool { close >= open }
}

struct PatternData: Codable, Identifiable {
    let name: String
    let signal: String
    let strength: Int
    let description: String
    var id: String { name }
}

struct SignalData: Codable {
    let signal: String
    let description: String
}

struct KeyLevel: Codable, Identifiable {
    let label: String
    let price: Double
    let distancePct: Double
    var id: String { label }
    enum CodingKeys: String, CodingKey {
        case label, price
        case distancePct = "distance_pct"
    }
}

struct DecisionData: Codable {
    let action: String
    let confidence: Double
    let entryPrice: Double
    let stopLoss: Double
    let takeProfit1: Double
    let takeProfit2: Double
    let riskReward: Double
    let reasoning: [String]

    enum CodingKeys: String, CodingKey {
        case action, confidence, reasoning
        case entryPrice   = "entry_price"
        case stopLoss     = "stop_loss"
        case takeProfit1  = "take_profit_1"
        case takeProfit2  = "take_profit_2"
        case riskReward   = "risk_reward"
    }
}

struct VolatilityData: Codable {
    let atr: Double
    let atrPct: Double
    let bbWidth: Double?
    enum CodingKeys: String, CodingKey {
        case atr
        case atrPct  = "atr_pct"
        case bbWidth = "bb_width"
    }
}

// MARK: - Broker Models

struct BrokerAccount: Codable, Identifiable {
    let broker: String
    let accountId: String
    let accountName: String
    let cash: Double
    let portfolioValue: Double
    let buyingPower: Double
    let dayTradeCount: Int
    let patternDayTrader: Bool
    var id: String { accountId }
    enum CodingKeys: String, CodingKey {
        case broker
        case accountId        = "account_id"
        case accountName      = "account_name"
        case cash
        case portfolioValue   = "portfolio_value"
        case buyingPower      = "buying_power"
        case dayTradeCount    = "day_trade_count"
        case patternDayTrader = "pattern_day_trader"
    }
}

struct BrokerPosition: Codable, Identifiable {
    let symbol: String
    let qty: Double
    let avgEntryPrice: Double
    let currentPrice: Double
    let marketValue: Double
    let unrealizedPl: Double
    let unrealizedPlpc: Double
    let side: String
    var id: String { symbol }
    enum CodingKeys: String, CodingKey {
        case symbol, qty, side
        case avgEntryPrice  = "avg_entry_price"
        case currentPrice   = "current_price"
        case marketValue    = "market_value"
        case unrealizedPl   = "unrealized_pl"
        case unrealizedPlpc = "unrealized_plpc"
    }
}

struct BrokerOrder: Codable, Identifiable {
    let orderId: String
    let symbol: String
    let side: String
    let qty: Double
    let orderType: String
    let status: String
    let filledAvgPrice: Double?
    let limitPrice: Double?
    let createdAt: String
    var id: String { orderId }
    enum CodingKeys: String, CodingKey {
        case symbol, side, qty, status
        case orderId        = "order_id"
        case orderType      = "order_type"
        case filledAvgPrice = "filled_avg_price"
        case limitPrice     = "limit_price"
        case createdAt      = "created_at"
    }
}

// MARK: - Helpers

extension Double {
    var asCurrency: String {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.currencySymbol = "$"
        f.minimumFractionDigits = 2
        f.maximumFractionDigits = 2
        return f.string(from: NSNumber(value: self)) ?? "$\(String(format: "%.2f", self))"
    }
}

enum TradeAction: String {
    case strongBuy = "STRONG BUY"
    case buy       = "BUY"
    case hold      = "HOLD"
    case sell      = "SELL"
    case strongSell = "STRONG SELL"

    init(from string: String) {
        self = TradeAction(rawValue: string) ?? .hold
    }
}
