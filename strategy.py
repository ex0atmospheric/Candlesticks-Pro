"""
Trading decision engine for QQQ.
Combines candlestick patterns with technical indicators to produce
actionable BUY / SELL / HOLD signals with confidence scores and risk parameters.
"""

from dataclasses import dataclass
from patterns import CandlestickPattern, pattern_score
from indicators import indicator_signals
import pandas as pd


@dataclass
class TradeDecision:
    action: str  # "STRONG BUY", "BUY", "HOLD", "SELL", "STRONG SELL"
    confidence: float  # 0-100
    entry_price: float
    stop_loss: float
    take_profit_1: float
    take_profit_2: float
    risk_reward: float
    reasoning: list[str]


SIGNAL_WEIGHTS = {
    "bullish": 2.0,
    "slightly_bullish": 0.75,
    "neutral": 0.0,
    "slightly_bearish": -0.75,
    "bearish": -2.0,
    "confirming": 0.0,  # volume is a modifier, not directional
    "weak": 0.0,
}


def compute_decision(
    df: pd.DataFrame,
    patterns: list[CandlestickPattern],
    ind_signals: dict,
) -> TradeDecision:
    """
    Produce a final trading decision from pattern + indicator analysis.
    """
    latest = df.iloc[-1]
    price = latest["Close"]
    atr = latest["ATR"]

    reasoning = []

    # --- Score from candlestick patterns ---
    pat_score = pattern_score(patterns)
    if patterns:
        names = ", ".join(p.name for p in patterns)
        reasoning.append(f"Candlestick patterns: {names} (net score: {pat_score:+.1f})")
    else:
        reasoning.append("No significant candlestick patterns detected")

    # --- Score from technical indicators ---
    ind_score = 0.0
    for name, (signal, desc) in ind_signals.items():
        weight = SIGNAL_WEIGHTS.get(signal, 0.0)
        # Volume acts as a multiplier
        if name == "Volume":
            continue
        ind_score += weight
        reasoning.append(f"{name}: {desc}")

    # Volume multiplier
    vol_signal, vol_desc = ind_signals.get("Volume", ("neutral", ""))
    reasoning.append(f"Volume: {vol_desc}")
    rel_vol = latest.get("Rel_Volume", 1.0)
    if rel_vol > 1.5:
        vol_mult = 1.3
    elif rel_vol < 0.7:
        vol_mult = 0.7
    else:
        vol_mult = 1.0

    # --- Combine scores ---
    # Patterns weighted 40%, indicators 60%
    max_pat = 9.0  # theoretical max from patterns
    max_ind = 12.0  # theoretical max from indicators
    norm_pat = (pat_score / max_pat) * 100 if max_pat else 0
    norm_ind = (ind_score / max_ind) * 100 if max_ind else 0

    raw_score = (0.4 * norm_pat + 0.6 * norm_ind) * vol_mult
    raw_score = max(-100, min(100, raw_score))

    # --- Determine action ---
    if raw_score >= 50:
        action = "STRONG BUY"
    elif raw_score >= 20:
        action = "BUY"
    elif raw_score <= -50:
        action = "STRONG SELL"
    elif raw_score <= -20:
        action = "SELL"
    else:
        action = "HOLD"

    confidence = min(abs(raw_score), 100)

    # --- Risk management (ATR-based) ---
    if action in ("STRONG BUY", "BUY"):
        stop_loss = price - 2.0 * atr
        tp1 = price + 2.0 * atr
        tp2 = price + 3.5 * atr
    elif action in ("STRONG SELL", "SELL"):
        stop_loss = price + 2.0 * atr
        tp1 = price - 2.0 * atr
        tp2 = price - 3.5 * atr
    else:
        stop_loss = price - 1.5 * atr
        tp1 = price + 1.5 * atr
        tp2 = price + 2.5 * atr

    risk = abs(price - stop_loss)
    reward = abs(tp1 - price)
    rr = reward / risk if risk > 0 else 0

    reasoning.append(f"Composite score: {raw_score:+.1f}/100 (patterns {norm_pat:+.1f}, indicators {norm_ind:+.1f}, vol mult {vol_mult:.1f}x)")

    return TradeDecision(
        action=action,
        confidence=confidence,
        entry_price=round(price, 2),
        stop_loss=round(stop_loss, 2),
        take_profit_1=round(tp1, 2),
        take_profit_2=round(tp2, 2),
        risk_reward=round(rr, 2),
        reasoning=reasoning,
    )
