#!/usr/bin/env python3
"""
Candlesticks Pro — Flask API Server
Serves technical analysis, candlestick patterns, trading decisions,
and broker integration (Alpaca + E*TRADE) as JSON.
Also serves the web frontend.
"""

import json
import os
import uuid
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

# ---------------------------------------------------------------------------
# In-memory broker session store  {session_id: broker_instance}
# In production, replace with Redis or a database.
# ---------------------------------------------------------------------------
_broker_sessions: dict = {}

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


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

def _json_safe(val):
    """Convert numpy/pandas types to JSON-serializable Python types."""
    if isinstance(val, np.integer):
        return int(val)
    if isinstance(val, np.floating):
        return float(val) if not np.isnan(val) else None
    if isinstance(val, np.bool_):
        return bool(val)
    if isinstance(val, pd.Timestamp):
        return val.isoformat()
    try:
        if pd.isna(val):
            return None
    except Exception:
        pass
    return val


def _session_broker(session_id: str):
    """Return broker from session or None."""
    return _broker_sessions.get(session_id)


# ---------------------------------------------------------------------------
# Web frontend
# ---------------------------------------------------------------------------

@app.route("/")
def index():
    return send_from_directory("web", "index.html")


# ---------------------------------------------------------------------------
# Analysis endpoint
# ---------------------------------------------------------------------------

@app.route("/api/analyze")
def analyze():
    ticker = request.args.get("ticker", "SPY").upper().strip()
    interval = request.args.get("interval", "1d")

    if interval not in INTERVAL_PERIODS:
        return jsonify({"error": f"Invalid interval: {interval}"}), 400

    period = INTERVAL_PERIODS[interval]

    try:
        t = yf.Ticker(ticker)
        df = t.history(period=period, interval=interval)
        if df.empty:
            return jsonify({"error": "No data returned. Check ticker or market hours."}), 404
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

    # OHLCV candles (last 120)
    chart_df = df.tail(120)
    candles = []
    for ts, row in chart_df.iterrows():
        candles.append({
            "time": ts.isoformat() if hasattr(ts, "isoformat") else str(ts),
            "open": round(float(row["Open"]), 4),
            "high": round(float(row["High"]), 4),
            "low": round(float(row["Low"]), 4),
            "close": round(float(row["Close"]), 4),
            "volume": int(row["Volume"]),
        })

    # Overlay data (MAs, Bollinger)
    overlays = {}
    for col in ["SMA_20", "SMA_50", "SMA_200", "EMA_9", "EMA_21",
                "BB_Upper", "BB_Middle", "BB_Lower"]:
        if col in chart_df.columns:
            overlays[col] = [
                {
                    "time": ts.isoformat() if hasattr(ts, "isoformat") else str(ts),
                    "value": round(float(v), 4) if pd.notna(v) else None,
                }
                for ts, v in chart_df[col].items()
            ]

    # Sub-chart indicators
    sub_indicators = {}
    for col in ["RSI", "MACD", "MACD_Signal", "MACD_Hist", "Stoch_K", "Stoch_D"]:
        if col in chart_df.columns:
            sub_indicators[col] = [
                {
                    "time": ts.isoformat() if hasattr(ts, "isoformat") else str(ts),
                    "value": round(float(v), 4) if pd.notna(v) else None,
                }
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
    for label, col in [
        ("SMA 200", "SMA_200"), ("SMA 50", "SMA_50"), ("SMA 20", "SMA_20"),
        ("EMA 9", "EMA_9"), ("EMA 21", "EMA_21"),
        ("BB Upper", "BB_Upper"), ("BB Lower", "BB_Lower"),
    ]:
        val = latest.get(col)
        if val is not None and pd.notna(val):
            dist = ((latest["Close"] - val) / val) * 100
            key_levels.append({
                "label": label,
                "price": round(float(val), 4),
                "distance_pct": round(float(dist), 2),
            })
    key_levels.sort(key=lambda x: x["price"], reverse=True)

    response = {
        "ticker": ticker,
        "interval": interval,
        "timestamp": datetime.now().isoformat(),
        "latest": {
            "open": round(float(latest["Open"]), 4),
            "high": round(float(latest["High"]), 4),
            "low": round(float(latest["Low"]), 4),
            "close": round(float(latest["Close"]), 4),
            "volume": int(latest["Volume"]),
            "change": round(float(change), 4),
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
            "atr": round(float(latest["ATR"]), 4),
            "atr_pct": round(float(latest["ATR_Pct"]), 2),
            "bb_width": (
                round(float(latest["BB_Width"]), 4)
                if pd.notna(latest.get("BB_Width"))
                else None
            ),
        },
    }

    return jsonify(response)


# ---------------------------------------------------------------------------
# Broker — Alpaca
# ---------------------------------------------------------------------------

@app.route("/api/broker/alpaca/connect", methods=["POST"])
def alpaca_connect():
    """Connect to Alpaca. Body: {api_key, secret_key, paper: bool}"""
    body = request.get_json(silent=True) or {}
    api_key = body.get("api_key", os.getenv("ALPACA_API_KEY", ""))
    secret_key = body.get("secret_key", os.getenv("ALPACA_SECRET_KEY", ""))
    paper = bool(body.get("paper", True))

    try:
        from brokers.alpaca import AlpacaBroker
        broker = AlpacaBroker(api_key=api_key, secret_key=secret_key, paper=paper)
        if not broker._connected:
            return jsonify({"error": broker._error or "Failed to connect"}), 400

        session_id = str(uuid.uuid4())
        _broker_sessions[session_id] = broker
        acct = broker.get_account()
        return jsonify({
            "session_id": session_id,
            "broker": "alpaca",
            "paper": paper,
            "account": acct.to_dict(),
        })
    except Exception as e:
        return jsonify({"error": str(e)}), 500


# ---------------------------------------------------------------------------
# Broker — E*TRADE OAuth (two-step)
# ---------------------------------------------------------------------------

@app.route("/api/broker/etrade/auth-url", methods=["POST"])
def etrade_auth_url():
    """
    Step 1 of E*TRADE OAuth.
    Body: {consumer_key, consumer_secret, sandbox: bool}
    Returns: {session_id, auth_url}
    """
    body = request.get_json(silent=True) or {}
    consumer_key = body.get("consumer_key", os.getenv("ETRADE_CONSUMER_KEY", ""))
    consumer_secret = body.get("consumer_secret", os.getenv("ETRADE_CONSUMER_SECRET", ""))
    sandbox = bool(body.get("sandbox", True))

    try:
        from brokers.etrade import ETradeBroker
        broker = ETradeBroker(
            consumer_key=consumer_key,
            consumer_secret=consumer_secret,
            sandbox=sandbox,
        )
        url = broker.get_oauth_url()
        if url.startswith("error:"):
            return jsonify({"error": url[6:]}), 400

        session_id = str(uuid.uuid4())
        _broker_sessions[session_id] = broker  # store partially-initialized broker
        return jsonify({"session_id": session_id, "auth_url": url})
    except Exception as e:
        return jsonify({"error": str(e)}), 500


@app.route("/api/broker/etrade/verify", methods=["POST"])
def etrade_verify():
    """
    Step 2 of E*TRADE OAuth.
    Body: {session_id, verifier_code}
    Returns: {account}
    """
    body = request.get_json(silent=True) or {}
    session_id = body.get("session_id", "")
    verifier = body.get("verifier_code", "")

    broker = _session_broker(session_id)
    if not broker:
        return jsonify({"error": "Session not found. Start auth flow again."}), 404

    try:
        success = broker.complete_auth(verifier)
        if not success:
            return jsonify({"error": broker._error or "Verification failed"}), 400
        acct = broker.get_account()
        return jsonify({"broker": "etrade", "account": acct.to_dict()})
    except Exception as e:
        return jsonify({"error": str(e)}), 500


# ---------------------------------------------------------------------------
# Broker — Shared endpoints (session-based)
# ---------------------------------------------------------------------------

def _get_broker_or_error(session_id: str):
    broker = _session_broker(session_id)
    if not broker:
        return None, (jsonify({"error": "No active broker session. Connect first."}), 401)
    if not broker._connected:
        return None, (jsonify({"error": "Broker not connected."}), 401)
    return broker, None


@app.route("/api/broker/account")
def broker_account():
    session_id = request.args.get("session_id", "")
    broker, err = _get_broker_or_error(session_id)
    if err:
        return err
    try:
        acct = broker.get_account()
        return jsonify(acct.to_dict())
    except Exception as e:
        return jsonify({"error": str(e)}), 500


@app.route("/api/broker/positions")
def broker_positions():
    session_id = request.args.get("session_id", "")
    broker, err = _get_broker_or_error(session_id)
    if err:
        return err
    try:
        positions = broker.get_positions()
        return jsonify([p.to_dict() for p in positions])
    except Exception as e:
        return jsonify({"error": str(e)}), 500


@app.route("/api/broker/orders")
def broker_orders():
    session_id = request.args.get("session_id", "")
    status = request.args.get("status", "open")
    broker, err = _get_broker_or_error(session_id)
    if err:
        return err
    try:
        orders = broker.get_orders(status=status)
        return jsonify([o.to_dict() for o in orders])
    except Exception as e:
        return jsonify({"error": str(e)}), 500


@app.route("/api/broker/order", methods=["POST"])
def broker_place_order():
    """
    Body: {session_id, symbol, qty, side, order_type, limit_price?}
    side: 'buy' | 'sell'
    order_type: 'market' | 'limit'
    """
    body = request.get_json(silent=True) or {}
    session_id = body.get("session_id", "")
    broker, err = _get_broker_or_error(session_id)
    if err:
        return err

    symbol = body.get("symbol", "").upper().strip()
    qty = float(body.get("qty", 0))
    side = body.get("side", "buy").lower()
    order_type = body.get("order_type", "market").lower()
    limit_price = body.get("limit_price")
    if limit_price is not None:
        limit_price = float(limit_price)

    if not symbol:
        return jsonify({"error": "symbol is required"}), 400
    if qty <= 0:
        return jsonify({"error": "qty must be > 0"}), 400
    if side not in ("buy", "sell"):
        return jsonify({"error": "side must be 'buy' or 'sell'"}), 400
    if order_type == "limit" and not limit_price:
        return jsonify({"error": "limit_price required for limit orders"}), 400

    try:
        order = broker.place_order(
            symbol=symbol,
            qty=qty,
            side=side,
            order_type=order_type,
            limit_price=limit_price,
        )
        return jsonify(order.to_dict())
    except Exception as e:
        return jsonify({"error": str(e)}), 500


@app.route("/api/broker/order/<order_id>", methods=["DELETE"])
def broker_cancel_order(order_id: str):
    session_id = request.args.get("session_id", "")
    broker, err = _get_broker_or_error(session_id)
    if err:
        return err
    try:
        success = broker.cancel_order(order_id)
        return jsonify({"cancelled": success, "order_id": order_id})
    except Exception as e:
        return jsonify({"error": str(e)}), 500


@app.route("/api/broker/quote")
def broker_quote():
    session_id = request.args.get("session_id", "")
    symbol = request.args.get("symbol", "").upper().strip()
    broker, err = _get_broker_or_error(session_id)
    if err:
        return err
    if not symbol:
        return jsonify({"error": "symbol is required"}), 400
    try:
        quote = broker.get_quote(symbol)
        return jsonify(quote)
    except Exception as e:
        return jsonify({"error": str(e)}), 500


@app.route("/api/broker/disconnect", methods=["POST"])
def broker_disconnect():
    body = request.get_json(silent=True) or {}
    session_id = body.get("session_id", "")
    if session_id in _broker_sessions:
        del _broker_sessions[session_id]
    return jsonify({"disconnected": True})


# ---------------------------------------------------------------------------
# Start
# ---------------------------------------------------------------------------

if __name__ == "__main__":
    port = int(os.environ.get("PORT", 5000))
    debug = os.environ.get("FLASK_DEBUG", "false").lower() == "true"
    print(f"Candlesticks Pro API — port {port} | debug={debug}")
    app.run(host="0.0.0.0", port=port, debug=debug)
