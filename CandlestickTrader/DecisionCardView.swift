import SwiftUI

struct DecisionCardView: View {
    let decision: DecisionData
    let volatility: VolatilityData

    private var action: TradeAction {
        TradeAction(from: decision.action)
    }

    private var actionColor: Color {
        switch action {
        case .strongBuy, .buy: return .green
        case .hold: return .yellow
        case .sell, .strongSell: return .red
        }
    }

    var body: some View {
        VStack(spacing: 16) {
            // Action badge
            Text(decision.action)
                .font(.system(size: 22, weight: .black, design: .monospaced))
                .foregroundColor(actionBadgeForeground)
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .background(actionBadgeBackground)
                .cornerRadius(8)

            // Confidence bar
            VStack(spacing: 4) {
                ProgressView(value: decision.confidence, total: 100)
                    .tint(actionColor)
                Text("Confidence: \(Int(decision.confidence))%")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(.secondary)
            }

            // Price levels grid
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                LevelItem(label: "Entry", value: String(format: "$%.2f", decision.entryPrice), color: .primary)
                LevelItem(label: "Stop Loss", value: String(format: "$%.2f", decision.stopLoss), color: .red)
                LevelItem(label: "Target 1", value: String(format: "$%.2f", decision.takeProfit1), color: .green)
                LevelItem(label: "Target 2", value: String(format: "$%.2f", decision.takeProfit2), color: .green)
                LevelItem(label: "Risk/Reward", value: String(format: "%.2f:1", decision.riskReward), color: .cyan)
                LevelItem(label: "ATR", value: String(format: "$%.2f (%.1f%%)", volatility.atr, volatility.atrPct), color: .purple)
            }
        }
        .padding()
        .background(Color(.systemGray6).opacity(0.5))
        .cornerRadius(12)
    }

    private var actionBadgeForeground: Color {
        switch action {
        case .strongBuy, .strongSell: return .white
        default: return actionColor
        }
    }

    private var actionBadgeBackground: Color {
        switch action {
        case .strongBuy: return .green
        case .strongSell: return .red
        default: return actionColor.opacity(0.15)
        }
    }
}

struct LevelItem: View {
    let label: String
    let value: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 10, design: .monospaced))
                .foregroundColor(.secondary)
            Text(value)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .foregroundColor(color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
