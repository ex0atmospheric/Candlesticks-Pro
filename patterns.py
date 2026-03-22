"""
Candlestick pattern detection engine for QQQ trading.
Identifies 15+ classic candlestick patterns and scores their bullish/bearish significance.
"""

import pandas as pd
import numpy as np


class CandlestickPattern:
    def __init__(self, name: str, signal: str, strength: int, description: str):
        self.name = name
        self.signal = signal  # "bullish", "bearish", "neutral"
        self.strength = strength  # 1-3 (weak to strong)
        self.description = description

    def __repr__(self):
        return f"{self.name} ({self.signal}, strength={self.strength})"


def _body(row):
    return abs(row["Close"] - row["Open"])


def _upper_shadow(row):
    return row["High"] - max(row["Close"], row["Open"])


def _lower_shadow(row):
    return min(row["Close"], row["Open"]) - row["Low"]


def _range(row):
    return row["High"] - row["Low"]


def _is_bullish(row):
    return row["Close"] > row["Open"]


def _is_bearish(row):
    return row["Close"] < row["Open"]


def detect_patterns(df: pd.DataFrame) -> list[dict]:
    """
    Detect candlestick patterns on the most recent candles.
    Returns a list of detected patterns with metadata.
    """
    if len(df) < 5:
        return []

    patterns = []
    latest = df.iloc[-1]
    prev = df.iloc[-2]
    prev2 = df.iloc[-3]

    body = _body(latest)
    upper = _upper_shadow(latest)
    lower = _lower_shadow(latest)
    rng = _range(latest)
    avg_body = df["Close"].sub(df["Open"]).abs().rolling(14).mean().iloc[-1]

    if rng == 0:
        return []

    body_pct = body / rng

    # --- Single candle patterns ---

    # Doji
    if body_pct < 0.1 and rng > 0:
        patterns.append(CandlestickPattern(
            "Doji", "neutral", 1,
            "Indecision — open and close nearly equal. Trend reversal possible."
        ))

    # Dragonfly Doji
    if body_pct < 0.1 and lower > body * 3 and upper < body * 0.5:
        patterns.append(CandlestickPattern(
            "Dragonfly Doji", "bullish", 2,
            "Long lower shadow, no upper shadow. Bullish reversal signal at support."
        ))

    # Gravestone Doji
    if body_pct < 0.1 and upper > body * 3 and lower < body * 0.5:
        patterns.append(CandlestickPattern(
            "Gravestone Doji", "bearish", 2,
            "Long upper shadow, no lower shadow. Bearish reversal signal at resistance."
        ))

    # Hammer (at potential bottom)
    if (_is_bullish(latest) and lower >= body * 2 and upper < body * 0.5
            and body_pct > 0.1):
        patterns.append(CandlestickPattern(
            "Hammer", "bullish", 2,
            "Small body at top, long lower shadow. Bullish reversal after downtrend."
        ))

    # Inverted Hammer
    if (_is_bullish(latest) and upper >= body * 2 and lower < body * 0.5
            and body_pct > 0.1):
        patterns.append(CandlestickPattern(
            "Inverted Hammer", "bullish", 1,
            "Small body at bottom, long upper shadow. Potential bullish reversal."
        ))

    # Hanging Man (at potential top)
    if (_is_bearish(latest) and lower >= body * 2 and upper < body * 0.5
            and body_pct > 0.1):
        patterns.append(CandlestickPattern(
            "Hanging Man", "bearish", 2,
            "Small body at top, long lower shadow. Bearish reversal after uptrend."
        ))

    # Shooting Star
    if (_is_bearish(latest) and upper >= body * 2 and lower < body * 0.5
            and body_pct > 0.1):
        patterns.append(CandlestickPattern(
            "Shooting Star", "bearish", 2,
            "Small body at bottom, long upper shadow. Bearish reversal signal."
        ))

    # Marubozu (strong momentum)
    if body_pct > 0.9:
        if _is_bullish(latest):
            patterns.append(CandlestickPattern(
                "Bullish Marubozu", "bullish", 3,
                "Full-body bullish candle with no shadows. Strong buying pressure."
            ))
        else:
            patterns.append(CandlestickPattern(
                "Bearish Marubozu", "bearish", 3,
                "Full-body bearish candle with no shadows. Strong selling pressure."
            ))

    # --- Two candle patterns ---

    prev_body = _body(prev)
    prev_rng = _range(prev)

    # Bullish Engulfing
    if (_is_bearish(prev) and _is_bullish(latest)
            and latest["Open"] <= prev["Close"]
            and latest["Close"] >= prev["Open"]
            and body > prev_body):
        patterns.append(CandlestickPattern(
            "Bullish Engulfing", "bullish", 3,
            "Bullish candle fully engulfs prior bearish candle. Strong reversal signal."
        ))

    # Bearish Engulfing
    if (_is_bullish(prev) and _is_bearish(latest)
            and latest["Open"] >= prev["Close"]
            and latest["Close"] <= prev["Open"]
            and body > prev_body):
        patterns.append(CandlestickPattern(
            "Bearish Engulfing", "bearish", 3,
            "Bearish candle fully engulfs prior bullish candle. Strong reversal signal."
        ))

    # Piercing Line
    if (_is_bearish(prev) and _is_bullish(latest)
            and latest["Open"] < prev["Low"]
            and latest["Close"] > (prev["Open"] + prev["Close"]) / 2
            and latest["Close"] < prev["Open"]):
        patterns.append(CandlestickPattern(
            "Piercing Line", "bullish", 2,
            "Bullish candle opens below prior low, closes above midpoint. Reversal signal."
        ))

    # Dark Cloud Cover
    if (_is_bullish(prev) and _is_bearish(latest)
            and latest["Open"] > prev["High"]
            and latest["Close"] < (prev["Open"] + prev["Close"]) / 2
            and latest["Close"] > prev["Open"]):
        patterns.append(CandlestickPattern(
            "Dark Cloud Cover", "bearish", 2,
            "Bearish candle opens above prior high, closes below midpoint. Reversal signal."
        ))

    # Tweezer Bottom
    if (abs(latest["Low"] - prev["Low"]) / rng < 0.02
            and _is_bearish(prev) and _is_bullish(latest)):
        patterns.append(CandlestickPattern(
            "Tweezer Bottom", "bullish", 2,
            "Two candles share same low. Support level confirmed, bullish reversal."
        ))

    # Tweezer Top
    if (abs(latest["High"] - prev["High"]) / rng < 0.02
            and _is_bullish(prev) and _is_bearish(latest)):
        patterns.append(CandlestickPattern(
            "Tweezer Top", "bearish", 2,
            "Two candles share same high. Resistance confirmed, bearish reversal."
        ))

    # --- Three candle patterns ---

    # Morning Star
    if (_is_bearish(prev2) and _body(prev) < avg_body * 0.5
            and _is_bullish(latest) and latest["Close"] > (prev2["Open"] + prev2["Close"]) / 2):
        patterns.append(CandlestickPattern(
            "Morning Star", "bullish", 3,
            "Bearish candle, small body, then bullish candle. Strong bottom reversal."
        ))

    # Evening Star
    if (_is_bullish(prev2) and _body(prev) < avg_body * 0.5
            and _is_bearish(latest) and latest["Close"] < (prev2["Open"] + prev2["Close"]) / 2):
        patterns.append(CandlestickPattern(
            "Evening Star", "bearish", 3,
            "Bullish candle, small body, then bearish candle. Strong top reversal."
        ))

    # Three White Soldiers
    if (_is_bullish(prev2) and _is_bullish(prev) and _is_bullish(latest)
            and prev["Close"] > prev2["Close"] and latest["Close"] > prev["Close"]
            and _body(prev2) > avg_body * 0.5 and _body(prev) > avg_body * 0.5
            and body > avg_body * 0.5):
        patterns.append(CandlestickPattern(
            "Three White Soldiers", "bullish", 3,
            "Three consecutive bullish candles with higher closes. Strong uptrend continuation."
        ))

    # Three Black Crows
    if (_is_bearish(prev2) and _is_bearish(prev) and _is_bearish(latest)
            and prev["Close"] < prev2["Close"] and latest["Close"] < prev["Close"]
            and _body(prev2) > avg_body * 0.5 and _body(prev) > avg_body * 0.5
            and body > avg_body * 0.5):
        patterns.append(CandlestickPattern(
            "Three Black Crows", "bearish", 3,
            "Three consecutive bearish candles with lower closes. Strong downtrend continuation."
        ))

    return patterns


def pattern_score(patterns: list[CandlestickPattern]) -> float:
    """
    Compute a net score from detected patterns.
    Positive = bullish bias, Negative = bearish bias.
    Range roughly -9 to +9.
    """
    score = 0.0
    for p in patterns:
        if p.signal == "bullish":
            score += p.strength
        elif p.signal == "bearish":
            score -= p.strength
    return score
