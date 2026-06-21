"""
Candlesticks Pro — Abstract Broker Base
All broker integrations implement this interface.
"""

from abc import ABC, abstractmethod
from dataclasses import dataclass, asdict
from typing import Optional, List


@dataclass
class BrokerAccount:
    broker: str
    account_id: str
    account_name: str
    cash: float
    portfolio_value: float
    buying_power: float
    day_trade_count: int = 0
    pattern_day_trader: bool = False

    def to_dict(self) -> dict:
        return asdict(self)


@dataclass
class BrokerPosition:
    symbol: str
    qty: float
    avg_entry_price: float
    current_price: float
    market_value: float
    unrealized_pl: float
    unrealized_plpc: float
    side: str = "long"

    def to_dict(self) -> dict:
        return asdict(self)


@dataclass
class BrokerOrder:
    order_id: str
    symbol: str
    side: str
    qty: float
    order_type: str
    status: str
    filled_avg_price: Optional[float] = None
    limit_price: Optional[float] = None
    created_at: str = ""

    def to_dict(self) -> dict:
        return asdict(self)


class BrokerBase(ABC):
    name: str = "base"

    @abstractmethod
    def get_account(self) -> BrokerAccount:
        """Return account balance and metadata."""
        pass

    @abstractmethod
    def get_positions(self) -> List[BrokerPosition]:
        """Return all open positions."""
        pass

    @abstractmethod
    def get_orders(self, status: str = "open") -> List[BrokerOrder]:
        """Return orders. status: 'open' | 'closed' | 'all'"""
        pass

    @abstractmethod
    def place_order(
        self,
        symbol: str,
        qty: float,
        side: str,
        order_type: str = "market",
        limit_price: Optional[float] = None,
    ) -> BrokerOrder:
        """Place a buy or sell order."""
        pass

    @abstractmethod
    def cancel_order(self, order_id: str) -> bool:
        """Cancel an open order by ID."""
        pass

    @abstractmethod
    def get_quote(self, symbol: str) -> dict:
        """Return latest bid/ask/last for a symbol."""
        pass
