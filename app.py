#!/usr/bin/env python3
"""
QQQ Candlestick Trading Analyzer
=================================
Fetches live QQQ data, detects candlestick patterns, computes technical
indicators, and produces actionable trading signals with a terminal dashboard.

Usage:
    python app.py                # Daily analysis (default)
    python app.py --interval 1h  # Hourly candles
    python app.py --interval 5m  # 5-minute candles (intraday)
    python app.py --interval 1wk # Weekly candles
    python app.py --chart        # Include ASCII price chart

Disclaimer: This is for educational/research purposes only.
            Not financial advice. Trade at your own risk.
"""

import argparse
import sys
from datetime import datetime

import yfinance as yf
import pandas as pd
import numpy as np

from patterns import detect_patterns, pattern_score
from indicators import add_all_indicators, indicator_signals
from strategy import compute_decision

try:
    import plotext as plt
    HAS_PLOTEXT = True
except ImportError:
    HAS_PLOTEXT = False

from rich.console import Console
from rich.table import Table
from rich.panel import Panel
from rich.columns import Columns
from rich.text import Text
from rich import box

console = Console()

# Map intervals to appropriate lookback periods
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


def fetch_data(ticker: str = "QQQ", interval: str = "1d") -> pd.DataFrame:
    """Fetch OHLCV data from Yahoo Finance."""
    period = INTERVAL_PERIODS.get(interval, "1y")
    console.print(f"[dim]Fetching {ticker} data — interval={interval}, period={period}...[/dim]")
    t = yf.Ticker(ticker)
    df = t.history(period=period, interval=interval)
    if df.empty:
        console.print("[red]Error: No data returned. Market may be closed or invalid interval.[/red]")
        sys.exit(1)
    return df


def render_price_chart(df: pd.DataFrame):
    """Render an ASCII candlestick-style chart using plotext."""
    if not HAS_PLOTEXT:
        console.print("[dim]Install plotext for charts: pip install plotext[/dim]")
        return

    recent = df.tail(60)
    dates = list(range(len(recent)))
    closes = recent["Close"].tolist()
    highs = recent["High"].tolist()
    lows = recent["Low"].tolist()

    plt.clear_figure()
    plt.plot_size(100, 25)
    plt.theme("dark")
    plt.title("QQQ Price Action")

    # Plot close as main line
    plt.plot(dates, closes, label="Close", color="cyan")

    # Plot high/low range as a band
    plt.plot(dates, highs, label="High", color="green")
    plt.plot(dates, lows, label="Low", color="red")

    # Add SMAs if available
    if "SMA_20" in recent.columns:
        sma20 = recent["SMA_20"].tolist()
        plt.plot(dates, sma20, label="SMA 20", color="yellow")
    if "SMA_50" in recent.columns and recent["SMA_50"].notna().sum() > 10:
        sma50 = recent["SMA_50"].tolist()
        plt.plot(dates, sma50, label="SMA 50", color="magenta")

    plt.show()
    print()


def render_volume_chart(df: pd.DataFrame):
    """Render volume bars."""
    if not HAS_PLOTEXT:
        return

    recent = df.tail(60)
    dates = list(range(len(recent)))
    vols = recent["Volume"].tolist()

    plt.clear_figure()
    plt.plot_size(100, 10)
    plt.theme("dark")
    plt.title("Volume")
    plt.bar(dates, vols, color="blue")
    plt.show()
    print()


def signal_color(signal: str) -> str:
    colors = {
        "bullish": "green",
        "slightly_bullish": "green",
        "bearish": "red",
        "slightly_bearish": "red",
        "neutral": "yellow",
        "confirming": "cyan",
        "weak": "dim",
    }
    return colors.get(signal, "white")


def action_style(action: str) -> str:
    styles = {
        "STRONG BUY": "bold white on green",
        "BUY": "bold green",
        "HOLD": "bold yellow",
        "SELL": "bold red",
        "STRONG SELL": "bold white on red",
    }
    return styles.get(action, "white")


def render_dashboard(df: pd.DataFrame, patterns, ind_sigs, decision, interval: str, show_chart: bool):
    """Render the full terminal dashboard."""
    latest = df.iloc[-1]
    prev = df.iloc[-2]
    change = latest["Close"] - prev["Close"]
    change_pct = (change / prev["Close"]) * 100

    console.print()
    console.rule("[bold cyan]QQQ CANDLESTICK TRADING ANALYZER[/bold cyan]")
    console.print()

    # --- Header: Price info ---
    price_color = "green" if change >= 0 else "red"
    header = Text()
    header.append("QQQ  ", style="bold white")
    header.append(f"${latest['Close']:.2f}  ", style=f"bold {price_color}")
    header.append(f"{'▲' if change >= 0 else '▼'} ${abs(change):.2f} ({change_pct:+.2f}%)  ", style=price_color)
    header.append(f"  O: ${latest['Open']:.2f}  H: ${latest['High']:.2f}  L: ${latest['Low']:.2f}  ", style="dim")
    header.append(f"Vol: {latest['Volume']:,.0f}", style="dim")
    console.print(Panel(header, title=f"[bold]Latest Candle ({interval})[/bold]", border_style="cyan"))

    # --- Charts ---
    if show_chart:
        render_price_chart(df)
        render_volume_chart(df)

    # --- Candlestick Patterns ---
    if patterns:
        pat_table = Table(title="Candlestick Patterns Detected", box=box.ROUNDED, border_style="yellow")
        pat_table.add_column("Pattern", style="bold")
        pat_table.add_column("Signal", justify="center")
        pat_table.add_column("Strength", justify="center")
        pat_table.add_column("Description")

        for p in patterns:
            sig_style = "green" if p.signal == "bullish" else ("red" if p.signal == "bearish" else "yellow")
            stars = "★" * p.strength + "☆" * (3 - p.strength)
            pat_table.add_row(p.name, Text(p.signal.upper(), style=sig_style), stars, p.description)

        console.print(pat_table)
        console.print(f"  [dim]Net pattern score: {pattern_score(patterns):+.1f}[/dim]")
    else:
        console.print(Panel("[yellow]No significant candlestick patterns detected on the latest candles.[/yellow]",
                           title="Candlestick Patterns", border_style="yellow"))
    console.print()

    # --- Technical Indicators ---
    ind_table = Table(title="Technical Indicator Signals", box=box.ROUNDED, border_style="blue")
    ind_table.add_column("Indicator", style="bold")
    ind_table.add_column("Signal", justify="center")
    ind_table.add_column("Analysis")

    for name, (signal, desc) in ind_sigs.items():
        color = signal_color(signal)
        label = signal.upper().replace("_", " ")
        ind_table.add_row(name, Text(label, style=color), desc)

    console.print(ind_table)
    console.print()

    # --- Key Levels ---
    levels_table = Table(title="Key Technical Levels", box=box.ROUNDED, border_style="magenta")
    levels_table.add_column("Level", style="bold")
    levels_table.add_column("Price", justify="right")
    levels_table.add_column("Distance", justify="right")

    level_data = []
    if pd.notna(latest.get("SMA_200")):
        level_data.append(("SMA 200", latest["SMA_200"]))
    if pd.notna(latest.get("SMA_50")):
        level_data.append(("SMA 50", latest["SMA_50"]))
    if pd.notna(latest.get("SMA_20")):
        level_data.append(("SMA 20", latest["SMA_20"]))
    if pd.notna(latest.get("BB_Upper")):
        level_data.append(("BB Upper", latest["BB_Upper"]))
    if pd.notna(latest.get("BB_Lower")):
        level_data.append(("BB Lower", latest["BB_Lower"]))
    if pd.notna(latest.get("EMA_9")):
        level_data.append(("EMA 9", latest["EMA_9"]))
    if pd.notna(latest.get("EMA_21")):
        level_data.append(("EMA 21", latest["EMA_21"]))

    for lname, lprice in sorted(level_data, key=lambda x: x[1], reverse=True):
        dist = ((latest["Close"] - lprice) / lprice) * 100
        dist_color = "green" if dist > 0 else "red"
        levels_table.add_row(lname, f"${lprice:.2f}", Text(f"{dist:+.2f}%", style=dist_color))

    console.print(levels_table)
    console.print()

    # --- Trading Decision ---
    action_text = Text(f"  {decision.action}  ", style=action_style(decision.action))

    decision_content = Text()
    decision_content.append("\n")
    decision_content.append("  Signal:      ")
    decision_content.append(f"{decision.action}", style=action_style(decision.action))
    decision_content.append(f"\n  Confidence:  {decision.confidence:.0f}%\n")
    decision_content.append(f"  Entry:       ${decision.entry_price:.2f}\n")
    decision_content.append(f"  Stop Loss:   ${decision.stop_loss:.2f}", style="red")
    decision_content.append(f"\n  Target 1:    ${decision.take_profit_1:.2f}", style="green")
    decision_content.append(f"\n  Target 2:    ${decision.take_profit_2:.2f}", style="green")
    decision_content.append(f"\n  Risk/Reward: {decision.risk_reward:.2f}:1\n")
    decision_content.append(f"  ATR:         ${latest['ATR']:.2f} ({latest['ATR_Pct']:.2f}%)\n")

    console.print(Panel(decision_content, title="[bold]TRADING DECISION[/bold]", border_style="cyan", padding=(0, 2)))
    console.print()

    # --- Reasoning ---
    reasoning_table = Table(title="Decision Reasoning", box=box.ROUNDED, border_style="dim")
    reasoning_table.add_column("#", justify="right", style="dim")
    reasoning_table.add_column("Factor")

    for i, r in enumerate(decision.reasoning, 1):
        reasoning_table.add_row(str(i), r)

    console.print(reasoning_table)
    console.print()

    # --- Disclaimer ---
    console.print(
        Panel(
            "[dim]This analysis is for educational and research purposes only. "
            "It is NOT financial advice. Past performance does not guarantee future results. "
            "Always do your own research and consider your risk tolerance before trading. "
            "Never risk more than you can afford to lose.[/dim]",
            title="[bold red]DISCLAIMER[/bold red]",
            border_style="red",
        )
    )
    console.print()


def main():
    parser = argparse.ArgumentParser(description="QQQ Candlestick Trading Analyzer")
    parser.add_argument("--interval", "-i", default="1d",
                        choices=["1m", "2m", "5m", "15m", "30m", "1h", "1d", "1wk", "1mo"],
                        help="Candle interval (default: 1d)")
    parser.add_argument("--chart", "-c", action="store_true",
                        help="Show ASCII price and volume charts")
    parser.add_argument("--ticker", "-t", default="QQQ",
                        help="Ticker symbol (default: QQQ)")
    args = parser.parse_args()

    # Fetch data
    df = fetch_data(args.ticker, args.interval)

    # Add indicators
    df = add_all_indicators(df)

    # Detect candlestick patterns
    patterns = detect_patterns(df)

    # Get indicator signals
    ind_sigs = indicator_signals(df)

    # Compute trading decision
    decision = compute_decision(df, patterns, ind_sigs)

    # Render dashboard
    render_dashboard(df, patterns, ind_sigs, decision, args.interval, args.chart)


if __name__ == "__main__":
    main()
