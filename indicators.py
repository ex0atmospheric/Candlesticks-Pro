"""
Technical indicators module for QQQ candlestick trading.
Computes RSI, MACD, Bollinger Bands, moving averages, ATR, and volume analysis.
"""

import pandas as pd
import numpy as np


def add_moving_averages(df: pd.DataFrame) -> pd.DataFrame:
    """Add SMA and EMA for key periods."""
    df["SMA_10"] = df["Close"].rolling(10).mean()
    df["SMA_20"] = df["Close"].rolling(20).mean()
    df["SMA_50"] = df["Close"].rolling(50).mean()
    df["SMA_200"] = df["Close"].rolling(200).mean()
    df["EMA_9"] = df["Close"].ewm(span=9, adjust=False).mean()
    df["EMA_21"] = df["Close"].ewm(span=21, adjust=False).mean()
    return df


def add_rsi(df: pd.DataFrame, period: int = 14) -> pd.DataFrame:
    """Relative Strength Index."""
    delta = df["Close"].diff()
    gain = delta.where(delta > 0, 0.0)
    loss = -delta.where(delta < 0, 0.0)
    avg_gain = gain.ewm(com=period - 1, min_periods=period).mean()
    avg_loss = loss.ewm(com=period - 1, min_periods=period).mean()
    rs = avg_gain / avg_loss
    df["RSI"] = 100 - (100 / (1 + rs))
    return df


def add_macd(df: pd.DataFrame) -> pd.DataFrame:
    """MACD with signal line and histogram."""
    ema12 = df["Close"].ewm(span=12, adjust=False).mean()
    ema26 = df["Close"].ewm(span=26, adjust=False).mean()
    df["MACD"] = ema12 - ema26
    df["MACD_Signal"] = df["MACD"].ewm(span=9, adjust=False).mean()
    df["MACD_Hist"] = df["MACD"] - df["MACD_Signal"]
    return df


def add_bollinger_bands(df: pd.DataFrame, period: int = 20, std_dev: float = 2.0) -> pd.DataFrame:
    """Bollinger Bands."""
    sma = df["Close"].rolling(period).mean()
    std = df["Close"].rolling(period).std()
    df["BB_Upper"] = sma + std_dev * std
    df["BB_Middle"] = sma
    df["BB_Lower"] = sma - std_dev * std
    df["BB_Width"] = (df["BB_Upper"] - df["BB_Lower"]) / df["BB_Middle"]
    df["BB_Pct"] = (df["Close"] - df["BB_Lower"]) / (df["BB_Upper"] - df["BB_Lower"])
    return df


def add_atr(df: pd.DataFrame, period: int = 14) -> pd.DataFrame:
    """Average True Range — volatility measure."""
    high_low = df["High"] - df["Low"]
    high_close = (df["High"] - df["Close"].shift()).abs()
    low_close = (df["Low"] - df["Close"].shift()).abs()
    true_range = pd.concat([high_low, high_close, low_close], axis=1).max(axis=1)
    df["ATR"] = true_range.rolling(period).mean()
    df["ATR_Pct"] = df["ATR"] / df["Close"] * 100
    return df


def add_volume_analysis(df: pd.DataFrame) -> pd.DataFrame:
    """Volume moving average and relative volume."""
    df["Vol_SMA_20"] = df["Volume"].rolling(20).mean()
    df["Rel_Volume"] = df["Volume"] / df["Vol_SMA_20"]
    # On-Balance Volume
    obv = [0]
    for i in range(1, len(df)):
        if df["Close"].iloc[i] > df["Close"].iloc[i - 1]:
            obv.append(obv[-1] + df["Volume"].iloc[i])
        elif df["Close"].iloc[i] < df["Close"].iloc[i - 1]:
            obv.append(obv[-1] - df["Volume"].iloc[i])
        else:
            obv.append(obv[-1])
    df["OBV"] = obv
    return df


def add_stochastic(df: pd.DataFrame, k_period: int = 14, d_period: int = 3) -> pd.DataFrame:
    """Stochastic Oscillator %K and %D."""
    low_min = df["Low"].rolling(k_period).min()
    high_max = df["High"].rolling(k_period).max()
    df["Stoch_K"] = 100 * (df["Close"] - low_min) / (high_max - low_min)
    df["Stoch_D"] = df["Stoch_K"].rolling(d_period).mean()
    return df


def add_all_indicators(df: pd.DataFrame) -> pd.DataFrame:
    """Apply all indicators to the dataframe."""
    df = add_moving_averages(df)
    df = add_rsi(df)
    df = add_macd(df)
    df = add_bollinger_bands(df)
    df = add_atr(df)
    df = add_volume_analysis(df)
    df = add_stochastic(df)
    return df


def indicator_signals(df: pd.DataFrame) -> dict:
    """
    Analyze the latest row's indicators and return signal assessments.
    Returns dict of indicator_name -> (signal, description).
    """
    latest = df.iloc[-1]
    prev = df.iloc[-2]
    signals = {}

    # RSI
    rsi = latest["RSI"]
    if rsi < 30:
        signals["RSI"] = ("bullish", f"RSI={rsi:.1f} — Oversold territory, potential bounce")
    elif rsi > 70:
        signals["RSI"] = ("bearish", f"RSI={rsi:.1f} — Overbought territory, potential pullback")
    elif rsi < 45:
        signals["RSI"] = ("slightly_bullish", f"RSI={rsi:.1f} — Below midline, approaching oversold")
    elif rsi > 55:
        signals["RSI"] = ("slightly_bearish", f"RSI={rsi:.1f} — Above midline, approaching overbought")
    else:
        signals["RSI"] = ("neutral", f"RSI={rsi:.1f} — Neutral zone")

    # MACD
    macd_hist = latest["MACD_Hist"]
    prev_hist = prev["MACD_Hist"]
    if macd_hist > 0 and prev_hist <= 0:
        signals["MACD"] = ("bullish", "MACD histogram crossed above zero — Bullish crossover")
    elif macd_hist < 0 and prev_hist >= 0:
        signals["MACD"] = ("bearish", "MACD histogram crossed below zero — Bearish crossover")
    elif macd_hist > 0 and macd_hist > prev_hist:
        signals["MACD"] = ("bullish", f"MACD histogram rising ({macd_hist:.2f}) — Bullish momentum increasing")
    elif macd_hist < 0 and macd_hist < prev_hist:
        signals["MACD"] = ("bearish", f"MACD histogram falling ({macd_hist:.2f}) — Bearish momentum increasing")
    elif macd_hist > 0:
        signals["MACD"] = ("slightly_bullish", f"MACD positive but fading ({macd_hist:.2f})")
    elif macd_hist < 0:
        signals["MACD"] = ("slightly_bearish", f"MACD negative but improving ({macd_hist:.2f})")
    else:
        signals["MACD"] = ("neutral", "MACD at zero line")

    # Moving Average Trend
    price = latest["Close"]
    if pd.notna(latest["SMA_50"]) and pd.notna(latest["SMA_200"]):
        if latest["SMA_50"] > latest["SMA_200"]:
            if price > latest["SMA_50"]:
                signals["MA_Trend"] = ("bullish", "Golden cross active, price above 50 SMA — Strong uptrend")
            else:
                signals["MA_Trend"] = ("slightly_bullish", "Golden cross active but price below 50 SMA — Weakening")
        else:
            if price < latest["SMA_50"]:
                signals["MA_Trend"] = ("bearish", "Death cross active, price below 50 SMA — Strong downtrend")
            else:
                signals["MA_Trend"] = ("slightly_bearish", "Death cross active but price above 50 SMA — Recovery attempt")
    elif pd.notna(latest["SMA_50"]):
        if price > latest["SMA_50"]:
            signals["MA_Trend"] = ("slightly_bullish", "Price above 50 SMA")
        else:
            signals["MA_Trend"] = ("slightly_bearish", "Price below 50 SMA")

    # EMA crossover
    if latest["EMA_9"] > latest["EMA_21"] and prev["EMA_9"] <= prev["EMA_21"]:
        signals["EMA_Cross"] = ("bullish", "EMA 9/21 bullish crossover — Short-term momentum shift up")
    elif latest["EMA_9"] < latest["EMA_21"] and prev["EMA_9"] >= prev["EMA_21"]:
        signals["EMA_Cross"] = ("bearish", "EMA 9/21 bearish crossover — Short-term momentum shift down")
    elif latest["EMA_9"] > latest["EMA_21"]:
        signals["EMA_Cross"] = ("slightly_bullish", "EMA 9 above EMA 21 — Short-term bullish")
    else:
        signals["EMA_Cross"] = ("slightly_bearish", "EMA 9 below EMA 21 — Short-term bearish")

    # Bollinger Band position
    bb_pct = latest["BB_Pct"]
    if bb_pct > 1.0:
        signals["Bollinger"] = ("bearish", f"Price above upper band ({bb_pct:.2f}) — Overextended, mean reversion likely")
    elif bb_pct < 0.0:
        signals["Bollinger"] = ("bullish", f"Price below lower band ({bb_pct:.2f}) — Oversold, bounce likely")
    elif bb_pct > 0.8:
        signals["Bollinger"] = ("slightly_bearish", f"Price near upper band ({bb_pct:.2f}) — Approaching resistance")
    elif bb_pct < 0.2:
        signals["Bollinger"] = ("slightly_bullish", f"Price near lower band ({bb_pct:.2f}) — Approaching support")
    else:
        signals["Bollinger"] = ("neutral", f"Price in middle of bands ({bb_pct:.2f})")

    # Stochastic
    stoch_k = latest["Stoch_K"]
    stoch_d = latest["Stoch_D"]
    if stoch_k < 20 and stoch_k > stoch_d:
        signals["Stochastic"] = ("bullish", f"%K={stoch_k:.1f} — Oversold with bullish crossover")
    elif stoch_k > 80 and stoch_k < stoch_d:
        signals["Stochastic"] = ("bearish", f"%K={stoch_k:.1f} — Overbought with bearish crossover")
    elif stoch_k < 20:
        signals["Stochastic"] = ("slightly_bullish", f"%K={stoch_k:.1f} — Oversold")
    elif stoch_k > 80:
        signals["Stochastic"] = ("slightly_bearish", f"%K={stoch_k:.1f} — Overbought")
    else:
        signals["Stochastic"] = ("neutral", f"%K={stoch_k:.1f} — Neutral")

    # Volume confirmation
    rel_vol = latest["Rel_Volume"]
    if rel_vol > 1.5:
        signals["Volume"] = ("confirming", f"Relative volume {rel_vol:.1f}x — High conviction move")
    elif rel_vol > 1.0:
        signals["Volume"] = ("neutral", f"Relative volume {rel_vol:.1f}x — Normal activity")
    else:
        signals["Volume"] = ("weak", f"Relative volume {rel_vol:.1f}x — Low conviction, beware fakeouts")

    return signals
