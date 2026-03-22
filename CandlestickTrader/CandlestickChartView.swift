import SwiftUI

struct CandlestickChartView: View {
    let candles: [CandleData]

    private let candleWidth: CGFloat = 6
    private let candleSpacing: CGFloat = 2

    var body: some View {
        if candles.isEmpty {
            Text("No chart data")
                .foregroundColor(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            GeometryReader { geo in
                let displayCandles = Array(candles.suffix(60))
                let priceRange = priceRange(for: displayCandles)
                let totalWidth = CGFloat(displayCandles.count) * (candleWidth + candleSpacing)

                ScrollView(.horizontal, showsIndicators: false) {
                    ZStack(alignment: .bottomLeading) {
                        // Grid lines
                        gridLines(geo: geo, priceRange: priceRange)

                        // Candles
                        HStack(alignment: .bottom, spacing: candleSpacing) {
                            ForEach(Array(displayCandles.enumerated()), id: \.element.id) { _, candle in
                                candleView(candle: candle, height: geo.size.height - 20, priceRange: priceRange)
                            }
                        }
                        .padding(.bottom, 20)

                        // Price labels on right
                        priceLabels(geo: geo, priceRange: priceRange)
                    }
                    .frame(width: max(totalWidth, geo.size.width), height: geo.size.height)
                }
                .defaultScrollAnchor(.trailing)
            }
        }
    }

    private func priceRange(for candles: [CandleData]) -> (min: Double, max: Double) {
        let lows = candles.map(\.low)
        let highs = candles.map(\.high)
        let minPrice = (lows.min() ?? 0) * 0.998
        let maxPrice = (highs.max() ?? 1) * 1.002
        return (minPrice, maxPrice)
    }

    private func yPosition(price: Double, height: CGFloat, range: (min: Double, max: Double)) -> CGFloat {
        let pct = (price - range.min) / (range.max - range.min)
        return height * (1 - pct)
    }

    private func candleView(candle: CandleData, height: CGFloat, priceRange: (min: Double, max: Double)) -> some View {
        let bodyTop = max(candle.open, candle.close)
        let bodyBottom = min(candle.open, candle.close)
        let color: Color = candle.isBullish ? .green : .red

        let wickTopY = yPosition(price: candle.high, height: height, range: priceRange)
        let wickBottomY = yPosition(price: candle.low, height: height, range: priceRange)
        let bodyTopY = yPosition(price: bodyTop, height: height, range: priceRange)
        let bodyBottomY = yPosition(price: bodyBottom, height: height, range: priceRange)

        let bodyHeight = max(bodyBottomY - bodyTopY, 1)
        let wickHeight = wickBottomY - wickTopY

        return ZStack {
            // Wick
            Rectangle()
                .fill(color)
                .frame(width: 1, height: wickHeight)
                .offset(y: wickTopY + wickHeight / 2 - height / 2)

            // Body
            Rectangle()
                .fill(color)
                .frame(width: candleWidth, height: bodyHeight)
                .offset(y: bodyTopY + bodyHeight / 2 - height / 2)
        }
        .frame(width: candleWidth, height: height)
    }

    private func gridLines(geo: GeometryProxy, priceRange: (min: Double, max: Double)) -> some View {
        let height = geo.size.height - 20
        let steps = 5
        let priceStep = (priceRange.max - priceRange.min) / Double(steps)

        return ForEach(0...steps, id: \.self) { i in
            let price = priceRange.min + priceStep * Double(i)
            let y = yPosition(price: price, height: height, range: priceRange)

            Path { path in
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: geo.size.width, y: y))
            }
            .stroke(Color.white.opacity(0.05), lineWidth: 0.5)
        }
    }

    private func priceLabels(geo: GeometryProxy, priceRange: (min: Double, max: Double)) -> some View {
        let height = geo.size.height - 20
        let steps = 5
        let priceStep = (priceRange.max - priceRange.min) / Double(steps)

        return ForEach(0...steps, id: \.self) { i in
            let price = priceRange.min + priceStep * Double(i)
            let y = yPosition(price: price, height: height, range: priceRange)

            Text("$\(price, specifier: "%.0f")")
                .font(.system(size: 8, design: .monospaced))
                .foregroundColor(.secondary)
                .position(x: geo.size.width - 25, y: y)
        }
    }
}
