#!/usr/bin/env python3
"""
Flask API server for the QQQ Candlestick Trading Analyzer.
Serves trading data, patterns, indicators, and decisions as JSON.
Also serves the web frontend.
"""

import json
from datetime import datetime

import numpy as np
import pandas as pd
import yfinance as yf
from flask import Flask, jsonify, request, send_from_directory
from flask_cors import CORS

from indicators import add_all_indicators, indicator_signals
from patterns import detect_patterns, pattern_score
from strategy import compute_decision

app = Flask(__name__, static_folder="web", static_url_path="")
CORS(app)

INTERVAL_PERIODS = {
    "1m": "1d",
    "2m": "5d",
    "5m": "5d",
    "15m": "5d",
    "30m": "1mo",
    "1h": "1mo",
    "1d": "1y",
    "1wk": "2y",
    "1mo": "5y",
}


def _json_safe(val):
    """Convert numpy/pandas types to JSON-serializable Python types."""
    if isinstance(val, (np.integer,)):
        return int(val)
    if isinstance(val, (np.floating,)):
        return float(val) if not np.isnan(val) else None
    if isinstance(val, (np.bool_,)):
        return bool(val)
    if isinstance(val, pd.Timestamp):
        return val.isoformat()
    if pd.isna(val):
        return None
    return val


@app.route("/")
def index():
    return send_from_directory("web", "index.html")


@app.route("/api/analyze")
def analyze():
    ticker = request.args.get("ticker", "QQQ")
    interval = request.args.get("interval", "1d")

    if interval not in INTERVAL_PERIODS:
        return jsonify({"error": f"Invalid interval: {interval}"}), 400

    period = INTERVAL_PERIODS[interval]

    try:
        t = yf.Ticker(ticker)
        df = t.history(period=period, interval=interval)
        if df.empty:
            return jsonify({"error": "No data returned. Market may be closed."}), 404
    except Exception as e:
        return jsonify({"error": str(e)}), 500

    df = add_all_indicators(df)
    patterns = detect_patterns(df)
    ind_sigs = indicator_signals(df)
    decision = compute_decision(df, patterns, ind_sigs)

    latest = df.iloc[-1]
    prev = df.iloc[-2]
    change = latest["Close"] - prev["Close"]
    change_pct = (change / prev["Close"]) * 100

    # Build OHLCV candles for charting (last 120 candles)
    chart_df = df.tail(120)
    candles = []
    for ts, row in chart_df.iterrows():
        candles.append({
            "time": ts.isoformat() if hasattr(ts, "isoformat") else str(ts),
            "open": round(float(row["Open"]), 2),
            "high": round(float(row["High"]), 2),
            "low": round(float(row["Low"]), 2),
            "close": round(float(row["Close"]), 2),
            "volume": int(row["Volume"]),
        })

    # Overlay data (MAs, Bollinger)
    overlays = {}
    for col in ["SMA_20", "SMA_50", "SMA_200", "EMA_9", "EMA_21", "BB_Upper", "BB_Middle", "BB_Lower"]:
        if col in chart_df.columns:
            overlays[col] = [
                {"time": ts.isoformat() if hasattr(ts, "isoformat") else str(ts),
                 "value": round(float(v), 2) if pd.notna(v) else None}
                for ts, v in chart_df[col].items()
            ]

    # Sub-chart indicators
    sub_indicators = {}
    for col in ["RSI", "MACD", "MACD_Signal", "MACD_Hist", "Stoch_K", "Stoch_D"]:
        if col in chart_df.columns:
            sub_indicators[col] = [
                {"time": ts.isoformat() if hasattr(ts, "isoformat") else str(ts),
                 "value": round(float(v), 4) if pd.notna(v) else None}
                for ts, v in chart_df[col].items()
            ]

    # Patterns
    patterns_data = [
        {
            "name": p.name,
            "signal": p.signal,
            "strength": p.strength,
            "description": p.description,
        }
        for p in patterns
    ]

    # Indicator signals
    ind_signals_data = {
        name: {"signal": sig, "description": desc}
        for name, (sig, desc) in ind_sigs.items()
    }

    # Key levels
    key_levels = []
    for label, col in [("SMA 200", "SMA_200"), ("SMA 50", "SMA_50"), ("SMA 20", "SMA_20"),
                        ("EMA 9", "EMA_9"), ("EMA 21", "EMA_21"),
                        ("BB Upper", "BB_Upper"), ("BB Lower", "BB_Lower")]:
        val = latest.get(col)
        if pd.notna(val):
            dist = ((latest["Close"] - val) / val) * 100
            key_levels.append({"label": label, "price": round(float(val), 2), "distance_pct": round(float(dist), 2)})
    key_levels.sort(key=lambda x: x["price"], reverse=True)

    response = {
        "ticker": ticker,
        "interval": interval,
        "timestamp": datetime.now().isoformat(),
        "latest": {
            "open": round(float(latest["Open"]), 2),
            "high": round(float(latest["High"]), 2),
            "low": round(float(latest["Low"]), 2),
            "close": round(float(latest["Close"]), 2),
            "volume": int(latest["Volume"]),
            "change": round(float(change), 2),
            "change_pct": round(float(change_pct), 2),
        },
        "candles": candles,
        "overlays": overlays,
        "sub_indicators": sub_indicators,
        "patterns": patterns_data,
        "pattern_score": round(float(pattern_score(patterns)), 1),
        "indicator_signals": ind_signals_data,
        "key_levels": key_levels,
        "decision": {
            "action": decision.action,
            "confidence": round(decision.confidence, 1),
            "entry_price": decision.entry_price,
            "stop_loss": decision.stop_loss,
            "take_profit_1": decision.take_profit_1,
            "take_profit_2": decision.take_profit_2,
            "risk_reward": decision.risk_reward,
            "reasoning": decision.reasoning,
        },
        "volatility": {
            "atr": round(float(latest["ATR"]), 2),
            "atr_pct": round(float(latest["ATR_Pct"]), 2),
            "bb_width": round(float(latest["BB_Width"]), 4) if pd.notna(latest.get("BB_Width")) else None,
        },
    }

    return jsonify(response)


if __name__ == "__main__":
    import os
    port = int(os.environ.get("PORT", 5000))
    debug = os.environ.get("FLASK_DEBUG", "false").lower() == "true"
    print(f"Starting QQQ Trading Analyzer API on port {port}")
    app.run(host="0.0.0.0", port=port, debug=debug)
