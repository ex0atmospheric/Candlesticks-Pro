"""
Candlesticks Pro — E*TRADE Broker Integration
Uses OAuth 1.0a flow via pyetrade SDK.

Required env vars:
    ETRADE_CONSUMER_KEY     — from developer.etrade.com
    ETRADE_CONSUMER_SECRET  — from developer.etrade.com

OAuth Flow (two-step):
    1. Call get_oauth_url()  → returns URL user must visit in browser
    2. User copies verifier code from page
    3. Call complete_auth(verifier_code) → connects to API

Set sandbox=True (default) for the sandbox environment.
Set sandbox=False for live trading (use with caution).
"""

import os
import time
from typing import Optional, List

from brokers.base import BrokerBase, BrokerAccount, BrokerPosition, BrokerOrder


class ETradeBroker(BrokerBase):
    name = "etrade"

    def __init__(
        self,
        consumer_key: Optional[str] = None,
        consumer_secret: Optional[str] = None,
        sandbox: bool = True,
    ):
        self.consumer_key = consumer_key or os.getenv("ETRADE_CONSUMER_KEY", "")
        self.consumer_secret = consumer_secret or os.getenv("ETRADE_CONSUMER_SECRET", "")
        self.sandbox = sandbox
        self._oauth = None
        self._accounts_api = None
        self._orders_api = None
        self._market_api = None
        self._connected = False
        self._error: Optional[str] = None
        self._account_id_key: Optional[str] = None
        self._account_id: Optional[str] = None

    # ------------------------------------------------------------------
    # OAuth
    # ------------------------------------------------------------------

    def get_oauth_url(self) -> str:
        """
        Step 1: returns the E*TRADE authorization URL.
        User must visit this URL, log in, and copy the verifier code.
        Then call complete_auth(verifier_code).
        """
        try:
            import pyetrade
            self._oauth = pyetrade.ETradeOAuth(
                self.consumer_key,
                self.consumer_secret,
                callback_url="oob",
            )
            url = self._oauth.get_request_token()
            return url
        except ImportError:
            return "error:pyetrade not installed. Run: pip install pyetrade"
        except Exception as e:
            return f"error:{e}"

    def complete_auth(self, verifier_code: str) -> bool:
        """
        Step 2: exchange the verifier code for access tokens.
        Returns True on success, False on failure (check self._error).
        """
        try:
            import pyetrade

            tokens = self._oauth.get_access_token(verifier_code)
            dev = self.sandbox

            self._accounts_api = pyetrade.ETradeAccounts(
                self.consumer_key,
                self.consumer_secret,
                tokens["oauth_token"],
                tokens["oauth_token_secret"],
                dev=dev,
            )
            self._orders_api = pyetrade.ETradeOrder(
                self.consumer_key,
                self.consumer_secret,
                tokens["oauth_token"],
                tokens["oauth_token_secret"],
                dev=dev,
            )
            self._market_api = pyetrade.ETradeMarket(
                self.consumer_key,
                self.consumer_secret,
                tokens["oauth_token"],
                tokens["oauth_token_secret"],
                dev=dev,
            )

            # Cache the first account ID key for subsequent calls
            accts = self._accounts_api.list_accounts(resp_format="json")
            first = accts["AccountListResponse"]["Accounts"]["Account"][0]
            self._account_id_key = first["accountIdKey"]
            self._account_id = first["accountId"]
            self._connected = True
            return True

        except Exception as e:
            self._error = str(e)
            self._connected = False
            return False

    # ------------------------------------------------------------------
    # Account
    # ------------------------------------------------------------------

    def get_account(self) -> BrokerAccount:
        bal_resp = self._accounts_api.get_account_balance(
            self._account_id_key, resp_format="json"
        )
        bal = bal_resp.get("BalanceResponse", {})
        computed = bal.get("Computed", {})

        cash = float(
            computed.get("cashAvailableForWithdrawal")
            or bal.get("cashBuyingPower", 0)
            or 0
        )
        portfolio_value = float(computed.get("RealizedProfitLoss") or 0)
        buying_power = float(computed.get("cashBuyingPower") or bal.get("cashBuyingPower", 0) or 0)

        # Try OpenCalls for portfolio value
        open_calls = bal.get("OpenCalls", {})
        if open_calls:
            portfolio_value = float(open_calls.get("minEquityCall", portfolio_value) or portfolio_value)

        account_value = float(bal.get("accountBalance", {}).get("netMv", portfolio_value) or portfolio_value)

        return BrokerAccount(
            broker="etrade",
            account_id=self._account_id or "",
            account_name=f"E*TRADE {'Sandbox' if self.sandbox else 'Live'}",
            cash=cash,
            portfolio_value=account_value,
            buying_power=buying_power,
        )

    # ------------------------------------------------------------------
    # Positions
    # ------------------------------------------------------------------

    def get_positions(self) -> List[BrokerPosition]:
        try:
            portfolio = self._accounts_api.get_account_portfolio(
                self._account_id_key, resp_format="json"
            )
            account_portfolios = (
                portfolio.get("PortfolioResponse", {})
                .get("AccountPortfolio", [])
            )
            if not account_portfolios:
                return []

            positions = account_portfolios[0].get("Position", [])
            result = []
            for p in positions:
                complete = p.get("Complete", {})
                result.append(
                    BrokerPosition(
                        symbol=p.get("symbolDescription", ""),
                        qty=float(p.get("quantity", 0)),
                        avg_entry_price=float(p.get("costPerShare", 0)),
                        current_price=float(p.get("Quick", {}).get("lastTrade", 0) or 0),
                        market_value=float(complete.get("marketValue", 0) or 0),
                        unrealized_pl=float(complete.get("totalGain", 0) or 0),
                        unrealized_plpc=float(complete.get("totalGainPct", 0) or 0),
                    )
                )
            return result
        except Exception:
            return []

    # ------------------------------------------------------------------
    # Orders
    # ------------------------------------------------------------------

    def get_orders(self, status: str = "open") -> List[BrokerOrder]:
        status_map = {
            "open": "OPEN",
            "closed": "EXECUTED",
            "all": "ALL",
        }
        try:
            orders_resp = self._orders_api.list_orders(
                self._account_id_key,
                resp_format="json",
                status=status_map.get(status, "OPEN"),
            )
            orders = (
                orders_resp.get("OrdersResponse", {}).get("Order", []) or []
            )
            result = []
            for o in orders:
                detail = (o.get("OrderDetail") or [{}])[0]
                instrument = (detail.get("Instrument") or [{}])[0]
                product = instrument.get("Product", {})
                action = instrument.get("orderAction", "BUY")
                result.append(
                    BrokerOrder(
                        order_id=str(o.get("orderId", "")),
                        symbol=product.get("symbol", ""),
                        side="buy" if action in ("BUY", "BUY_TO_OPEN") else "sell",
                        qty=float(instrument.get("orderedQuantity", 0)),
                        order_type=detail.get("priceType", "MARKET").lower(),
                        status=detail.get("status", "UNKNOWN").lower(),
                        limit_price=(
                            float(detail["limitPrice"])
                            if detail.get("limitPrice")
                            else None
                        ),
                        created_at=str(o.get("placedTime", "")),
                    )
                )
            return result
        except Exception:
            return []

    def place_order(
        self,
        symbol: str,
        qty: float,
        side: str,
        order_type: str = "market",
        limit_price: Optional[float] = None,
    ) -> BrokerOrder:
        client_order_id = f"cpro_{symbol}_{int(time.time())}"
        action = "BUY" if side.lower() == "buy" else "SELL"
        price_type = "MARKET" if order_type == "market" else "LIMIT"

        kwargs = dict(
            resp_format="json",
            accountIdKey=self._account_id_key,
            symbol=symbol.upper(),
            orderAction=action,
            clientOrderId=client_order_id,
            priceType=price_type,
            quantity=int(qty),
            orderTerm="GOOD_FOR_DAY",
            marketSession="REGULAR",
        )
        if price_type == "LIMIT" and limit_price:
            kwargs["limitPrice"] = limit_price

        resp = self._orders_api.place_equity_order(**kwargs)
        order_ids = resp.get("PlaceOrderResponse", {}).get("OrderIds", {})
        order_id = str(order_ids.get("orderId", client_order_id))

        return BrokerOrder(
            order_id=order_id,
            symbol=symbol.upper(),
            side=side.lower(),
            qty=qty,
            order_type=order_type,
            status="pending",
            limit_price=limit_price,
            created_at=str(int(time.time())),
        )

    def cancel_order(self, order_id: str) -> bool:
        try:
            self._orders_api.cancel_order(
                self._account_id_key, order_id, resp_format="json"
            )
            return True
        except Exception:
            return False

    # ------------------------------------------------------------------
    # Quote
    # ------------------------------------------------------------------

    def get_quote(self, symbol: str) -> dict:
        resp = self._market_api.get_quote([symbol.upper()], resp_format="json")
        quote_data = (
            resp.get("QuoteResponse", {})
            .get("QuoteData", [{}])[0]
            .get("All", {})
        )
        return {
            "symbol": symbol.upper(),
            "bid": float(quote_data.get("bid", 0) or 0),
            "ask": float(quote_data.get("ask", 0) or 0),
            "last": float(quote_data.get("lastTrade", 0) or 0),
            "change": float(quote_data.get("changeClose", 0) or 0),
            "change_pct": float(quote_data.get("changeClosePercentage", 0) or 0),
        }
