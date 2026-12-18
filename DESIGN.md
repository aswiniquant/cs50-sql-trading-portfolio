# Design Document: Quantitative Trading Portfolio & Market Data System

## Video Overview

Video Demo: https://youtu.be/vH_ch_6V428

---

## Scope

* The Quantitative Trading Portfolio and Market Data System is a relational database designed in SQLite to store financial market data, historical daily price series, trading portfolio accounts, and trade execution logs. The purpose of this system is to provide a structured, queryable foundation for quantitative research, strategy backtesting, and portfolio accounting within a single local database (`project.db`).

* Rather than scattering historical market prices across CSV files or spreadsheets, this database organizes tradable financial instruments and time-series price bars alongside account balances and executed trades. Analysts, researchers, and portfolio managers can query historical price behavior for specific instruments, inspect account cash balances, log buy and sell executions, and retrieve the latest recorded closing price per asset using consistent SQL statements.

* The scope of the database focuses on core relational modeling for market data and trading activity rather than building a full brokerage front end, live order-matching engine, or automated execution router. It is intended for individuals or small research teams working with historical daily market data and simulated or personal trading portfolios.

---

## Functional Requirements

### The database supports the following core workflows and data operations:

* **Instrument Catalog Management:** Store unique tradable instruments—such as equities, exchange-traded funds (ETFs), and cryptocurrencies—along with their ticker symbols, descriptive names, asset classes, and listing exchanges.
* **Historical Market Data Storage:** Record daily OHLCV (Open, High, Low, Close, and Volume) price bars linked to each instrument so researchers can analyze price trends and historical distributions over time.
* **Portfolio Account Tracking:** Maintain separate portfolio records with account names and available cash balances, defaulting new accounts to a starting cash balance of `0.00` unless specified otherwise.
* **Trade Execution Logging:** Record individual `BUY` and `SELL` trade executions tied to a specific portfolio and asset, capturing execution timestamps, share or unit quantities, and execution prices.
* **Latest Price Retrieval:** Provide a view (`latest_prices`) that summarizes each asset's latest recorded date and closing price without requiring callers to rewrite aggregation logic every time.
* **Analytical and Operational Queries:** Support standard `SELECT`, `INSERT`, `UPDATE`, and `DELETE` operations defined in `queries.sql` for looking up assets, filtering price history, updating cash balances or records, and reviewing portfolio trade activity.

---

## Representation, ER Narrative & Normalization (3NF)

### The schema consists of four core tables, two indexes, and one view:

* **`assets`:** Master lookup table for tradable financial instruments with an integer primary key (`id`), a `NOT NULL UNIQUE` ticker `symbol` to prevent duplicate instruments, a `NOT NULL` instrument `name`, an `asset_class` column (for example, `'Equity'`, `'ETF'`, or `'Crypto'`), and an `exchange` column.
* **`prices`:** Stores daily historical market bars for each instrument (`1:N` relationship from `assets` to `prices`). Each row references `assets(id)` via `asset_id` and records `date`, `open`, `high`, `low`, and `close` as `NUMERIC` values alongside an integer `volume`.
* **`portfolios`:** Represents trading accounts or strategy sleeves with an integer primary key (`id`), a `NOT NULL` account `name`, and a `cash_balance` (`NUMERIC`, `NOT NULL`, defaulting to `0.00`).
* **`trades`:** Resolves the many-to-many trading relationship between `portfolios` and `assets` (`1:N` from `portfolios` to `trades` and `1:N` from `assets` to `trades`), storing execution `timestamp`, `side` (`'BUY'` or `'SELL'`), `quantity`, and execution `price`.
* **View (`latest_prices`):** Groups rows from `prices` by `asset_id` and projects `asset_id`, `MAX("date")` as `latest_date`, and `close` as `latest_close` to expose a quick snapshot of recent price data.
* **3NF Rationale:** Instrument metadata (`symbol`, `name`, `asset_class`, `exchange`) is isolated in `assets` rather than repeated on every price bar or trade execution, eliminating update anomalies and transitive dependencies. Portfolio cash balances live on `portfolios` rather than being duplicated across every trade row, keeping the schema in Third Normal Form (3NF).

---

## Optimizations & Index Selectivity Analysis

### To keep queries fast as the `prices` and `trades` tables grow, the schema defines two indexes and one view:

* **`idx_prices_asset_date` on `prices ("asset_id", "date")`:** Composite index with high selectivity on `(asset_id, date)` for single-instrument time-series slices and range scans. Because `asset_id` narrows rows to a single instrument and `date` orders them chronologically, this index avoids full-table scans on `prices` and supports range filtering (`WHERE asset_id = ? AND date BETWEEN ...`).
* **`idx_trades_portfolio` on `trades ("portfolio_id")`:** Single-column index on `portfolio_id` to accelerate per-portfolio trade blotter and position queries. Its selectivity depends on trade skew across accounts—high when a strategy has many trades inside a large `trades` table, and moderate if an account holds a large share of total rows—while still avoiding full scans when filtering by account.
* **`latest_prices` View:** Centralizes the `GROUP BY "asset_id"` query in one database object so downstream queries can read from `latest_prices` consistently.

---

## Limitations & Numeric / Concurrency Trade-Offs

### Several practical limitations and architectural trade-offs apply to the current design:

* **Daily Granularity Only:** The `prices` table is structured around daily OHLCV bars rather than sub-second or tick-by-tick order book updates, making it unsuitable for high-frequency tick microstructure analysis without schema changes.
* **No External Ingestion Pipeline in Pure SQL:** SQLite stores and queries data, but fetching live market feeds, streaming WebSocket ticks, or connecting to broker APIs requires an external script or application layer.
* **Constraint & Cash-Accounting Scope:** Certain domain rules—such as enforcing `BUY`/`SELL` semantics, positive quantities/prices, or automatic `cash_balance` adjustments on trade insertion—are handled at the query/application layer rather than via triggers or strict column checks in the current schema.
* **Decimal Precision (`NUMERIC` / `REAL` vs. Integer Basis Points or Cents):** Floating-point or approximate decimal representations (`REAL` or binary floating-point conversions in host languages) can introduce tiny rounding drift in cumulative P&L, basis-point fee calculations, or exact cash accounting. For institutional-grade accounting, storing monetary amounts in integer minor units (e.g., cents or `1e-4` / `1e-8` scaled integers) or basis points avoids binary float rounding error.
* **SQLite Concurrency Model:** SQLite uses database-level or WAL-mode write serialization (`single writer` at a time), which is ideal for local research, backtesting, and single-user workflows (`project.db`), but less suited to high-concurrency multi-writer ingestion or low-latency concurrent order execution compared to client-server RDBMS engines like PostgreSQL.
* **SQLite `GROUP BY` Behavior:** In SQLite, selecting `close` alongside `MAX("date")` inside a `GROUP BY "asset_id"` view relies on SQLite's bare-column selection behavior rather than a window function (`ROW_NUMBER()` / `QUALIFY`) or correlated subquery, which can be sensitive to tie-breaking if two rows share the maximum date or if ported to stricter SQL dialects.

---

## Background & Provenance

Originally developed as my final project for Harvard's CS50's Introduction to Programming with SQL (CS50 SQL), with the linked walkthrough video recorded for that submission. This design document refines the architectural notes for portfolio presentation while preserving the core schema structure.

---
