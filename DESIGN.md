# Design Document: Quantitative Trading Portfolio & Market Data System

## Video Overview
Video Demo: https://youtu.be/vH_ch_6V428

## Scope
The Quantitative Trading Portfolio and Market Data System is a relational database designed in SQLite to store financial market data, historical price series, trading portfolios, and trade execution logs. The purpose of this system is to provide a structured, reliable foundation for quantitative research, strategy backtesting, and portfolio tracking within a single local database (`project.db`).

Rather than scattering historical market prices across CSV files or spreadsheets, this database organizes tradable financial instruments and time-series price bars alongside account balances and executed trades. Analysts, researchers, and portfolio managers can query historical price behavior for specific instruments, inspect account cash balances, log buy and sell executions, and retrieve the most recent closing price per asset using consistent SQL statements.

The scope of the database focuses on core relational modeling for market data and trading activity rather than building a full brokerage front end or live order-matching engine. It is intended for individuals or small research teams working with historical daily market data and simulated or personal trading portfolios.

## Functional Requirements
The database supports the following core workflows and data operations:

- **Instrument Catalog Management:** Store unique tradable instruments—such as equities, exchange-traded funds (ETFs), and cryptocurrencies—along with their ticker symbols, descriptive names, asset classes, and listing exchanges.
- **Historical Market Data Storage:** Record daily OHLCV (Open, High, Low, Close, and Volume) price bars linked to each instrument so researchers can analyze price trends and historical distributions over time.
- **Portfolio Account Tracking:** Maintain separate portfolio records with account names and available cash balances, defaulting new accounts to a starting cash balance of `0.00` unless specified otherwise.
- **Trade Execution Logging:** Record individual `BUY` and `SELL` trade executions tied to a specific portfolio and asset, capturing execution timestamps, share or unit quantities, and execution prices.
- **Latest Price Retrieval:** Provide a convenient view (`latest_prices`) that summarizes each asset's latest recorded date and closing price without requiring callers to rewrite aggregation logic every time.
- **Analytical and Operational Queries:** Support standard `SELECT`, `INSERT`, `UPDATE`, and `DELETE` operations defined in `queries.sql` for looking up assets, filtering price history, updating cash balances or records, and reviewing portfolio trade activity.

## Representation
The schema consists of four core tables, two indexes, and one view:

- **`assets`:** Serves as the master lookup table for financial instruments. It uses an auto-incrementing integer primary key (`id`), a `NOT NULL UNIQUE` ticker `symbol` to prevent duplicate instrument entries, a `NOT NULL` descriptive `name`, an `asset_class` column (for example, `'Equity'`, `'ETF'`, or `'Crypto'`), and an `exchange` column.
- **`prices`:** Stores daily historical market bars for each instrument. Each row references `assets(id)` via the `asset_id` foreign key and records `date`, `open`, `high`, `low`, and `close` as `NUMERIC` values along with an integer `volume`.
- **`portfolios`:** Represents trading accounts or strategy sleeves using an auto-incrementing `id`, a `NOT NULL` account `name`, and a `cash_balance` (`NUMERIC`, `NOT NULL`, defaulting to `0.00`).
- **`trades`:** Logs individual trade executions with an auto-incrementing `id`, foreign keys `portfolio_id` referencing `portfolios(id)` and `asset_id` referencing `assets(id)`, a `timestamp` (`NUMERIC`), a `side` indicator (`'BUY'` or `'SELL'`), an integer `quantity`, and an execution `price` (`NUMERIC`).
- **View (`latest_prices`):** Groups rows from `prices` by `asset_id` and projects `asset_id`, `MAX("date")` as `latest_date`, and `close` as `latest_close` to expose a quick snapshot of recent price data.

## Optimizations
To keep queries fast as the `prices` and `trades` tables grow, the schema defines two indexes:

- **`idx_prices_asset_date` on `prices ("asset_id", "date")`:** Composite index ordered by asset first and date second. Because time-series lookups and backtesting queries frequently filter a single instrument across a date range or sort by date, this index reduces full-table scans on `prices`.
- **`idx_trades_portfolio` on `trades ("portfolio_id")`:** Single-column index on `portfolio_id` to speed up retrieval of all trades belonging to a specific portfolio account when calculating trade history or account activity.
- **`latest_prices` View:** Centralizes the `GROUP BY "asset_id"` query in one database object so downstream queries can read from `latest_prices` consistently.

## Limitations
Several practical limitations apply to the current design:

- **Daily Granularity Only:** The `prices` table is structured around daily OHLCV bars rather than sub-second or tick-by-tick order book updates, making it unsuitable for high-frequency tick microstructure analysis without schema changes.
- **No External Ingestion Pipeline in Pure SQL:** SQLite stores and queries data, but fetching live market feeds, streaming WebSocket ticks, or connecting to broker APIs requires an external script or application layer.
- **Minimal Constraint Enforcement:** Because SQLite is lightweight, certain domain rules—such as restricting `side` strictly to `'BUY'` or `'SELL'`, enforcing positive quantities/prices via `CHECK` constraints, or automatically adjusting `cash_balance` when a trade is inserted—are left to application logic or separate triggers rather than enforced inside the table definitions.
- **SQLite `GROUP BY` Behavior:** In SQLite, selecting `close` alongside `MAX("date")` inside a `GROUP BY "asset_id"` view relies on SQLite's non-standard bare-column behavior rather than a window function or correlated join, which may behave differently if migrated to stricter SQL engines or when multiple entries share the same maximum date.
