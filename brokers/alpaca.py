"""
Candlesticks Pro — Alpaca Broker Integration
Supports both paper trading and live trading via alpaca-py SDK.

Required env vars:
    ALPACA_API_KEY     — API key from alpaca.markets
    ALPACA_SECRET_KEY  — Secret key from alpaca.markets

Set paper=True (default) for the paper trading environment.
Set paper=False for live trading (use with caution).
"""

import os
from typing import Optional, List

from brokers.base import BrokerBase, BrokerAccount, BrokerPosition, BrokerOrder


class AlpacaBroker(BrokerBase):
    name = "alpaca"

    def __init__(
        self,
        api_key: Optional[str] = None,
        secret_key: Optional[str] = None,
        paper: bool = True,
    ):
        self.api_key = api_key or os.getenv("ALPACA_API_KEY", "")
        self.secret_key = secret_key or os.getenv("ALPACA_SECRET_KEY", "")
        self.paper = paper
        self._connected = False
        self._error: Optional[str] = None

        try:
            from alpaca.trading.client import TradingClient
            from alpaca.data.historical import StockHistoricalDataClient

            self.trading = TradingClient(
                api_key=self.api_key,
                secret_key=self.secret_key,
                paper=self.paper,
            )
            self.data_client = StockHistoricalDataClient(
                api_key=self.api_key,
                secret_key=self.secret_key,
            )
            # Validate credentials by fetching account
            self.trading.get_account()
            self._connected = True
        except ImportError:
            self._error = "alpaca-py not installed. Run: pip install alpaca-py"
        except Exception as e:
            self._error = str(e)

    # ------------------------------------------------------------------
    # Account
    # ------------------------------------------------------------------

    def get_account(self) -> BrokerAccount:
        acct = self.trading.get_account()
        return BrokerAccount(
            broker="alpaca",
            account_id=str(acct.id),
            account_name=f"Alpaca {'Paper' if self.paper else 'Live'}",
            cash=float(acct.cash),
            portfolio_value=float(acct.portfolio_value),
            buying_power=float(acct.buying_power),
            day_trade_count=int(acct.daytrade_count),
            pattern_day_trader=bool(acct.pattern_day_trader),
        )

    # ------------------------------------------------------------------
    # Positions
    # ------------------------------------------------------------------

    def get_positions(self) -> List[BrokerPosition]:
        positions = self.trading.get_all_positions()
        result = []
        for p in positions:
            result.append(
                BrokerPosition(
                    symbol=p.symbol,
                    qty=float(p.qty),
                    avg_entry_price=float(p.avg_entry_price),
                    current_price=float(p.current_price),
                    market_value=float(p.market_value),
                    unrealized_pl=float(p.unrealized_pl),
                    unrealized_plpc=round(float(p.unrealized_plpc) * 100, 2),
                    side=p.side.value if hasattr(p.side, "value") else str(p.side),
                )
            )
        return result

    # ------------------------------------------------------------------
    # Orders
    # ------------------------------------------------------------------

    def get_orders(self, status: str = "open") -> List[BrokerOrder]:
        from alpaca.trading.requests import GetOrdersRequest
        from alpaca.trading.enums import QueryOrderStatus

        status_map = {
            "open": QueryOrderStatus.OPEN,
            "closed": QueryOrderStatus.CLOSED,
            "all": QueryOrderStatus.ALL,
        }
        req = GetOrdersRequest(status=status_map.get(status, QueryOrderStatus.OPEN))
        orders = self.trading.get_orders(filter=req)

        result = []
        for o in orders:
            result.append(
                BrokerOrder(
                    order_id=str(o.id),
                    symbol=o.symbol,
                    side=o.side.value if hasattr(o.side, "value") else str(o.side),
                    qty=float(o.qty or 0),
                    order_type=(
                        o.order_type.value
                        if hasattr(o.order_type, "value")
                        else str(o.order_type)
                    ),
                    status=(
                        o.status.value if hasattr(o.status, "value") else str(o.status)
                    ),
                    filled_avg_price=(
                        float(o.filled_avg_price) if o.filled_avg_price else None
                    ),
                    limit_price=float(o.limit_price) if o.limit_price else None,
                    created_at=(
                        o.created_at.isoformat()
                        if o.created_at and hasattr(o.created_at, "isoformat")
                        else str(o.created_at or "")
                    ),
                )
            )
        return result

    def place_order(
        self,
        symbol: str,
        qty: float,
        side: str,
        order_type: str = "market",
        limit_price: Optional[float] = None,
    ) -> BrokerOrder:
        from alpaca.trading.requests import MarketOrderRequest, LimitOrderRequest
        from alpaca.trading.enums import OrderSide, TimeInForce

        side_enum = OrderSide.BUY if side.lower() == "buy" else OrderSide.SELL

        if order_type == "market":
            req = MarketOrderRequest(
                symbol=symbol.upper(),
                qty=qty,
                side=side_enum,
                time_in_force=TimeInForce.DAY,
            )
        else:
            if not limit_price:
                raise ValueError("limit_price required for limit orders")
            req = LimitOrderRequest(
                symbol=symbol.upper(),
                qty=qty,
                side=side_enum,
                time_in_force=TimeInForce.DAY,
                limit_price=limit_price,
            )

        order = self.trading.submit_order(req)
        return BrokerOrder(
            order_id=str(order.id),
            symbol=order.symbol,
            side=order.side.value if hasattr(order.side, "value") else str(order.side),
            qty=float(order.qty or 0),
            order_type=(
                order.order_type.value
                if hasattr(order.order_type, "value")
                else str(order.order_type)
            ),
            status=(
                order.status.value
                if hasattr(order.status, "value")
                else str(order.status)
            ),
            limit_price=float(order.limit_price) if order.limit_price else None,
            created_at=(
                order.created_at.isoformat()
                if order.created_at and hasattr(order.created_at, "isoformat")
                else str(order.created_at or "")
            ),
        )

    def cancel_order(self, order_id: str) -> bool:
        try:
            self.trading.cancel_order_by_id(order_id)
            return True
        except Exception:
            return False

    # ------------------------------------------------------------------
    # Quote
    # ------------------------------------------------------------------

    def get_quote(self, symbol: str) -> dict:
        from alpaca.data.requests import StockLatestQuoteRequest

        req = StockLatestQuoteRequest(symbol_or_symbols=[symbol.upper()])
        quotes = self.data_client.get_stock_latest_quote(req)
        q = quotes[symbol.upper()]
        return {
            "symbol": symbol.upper(),
            "bid": float(q.bid_price),
            "ask": float(q.ask_price),
            "bid_size": int(q.bid_size),
            "ask_size": int(q.ask_size),
        }
