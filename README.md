# Quantitative Trading Portfolio & Market Data System

**Video Demo:** https://youtu.be/vH_ch_6V428

A relational database system built in **SQLite** for storing financial market data, historical daily OHLCV price series, trading portfolio accounts, and trade execution records within a single database (`project.db`). Designed to provide a structured, queryable foundation for quantitative research, backtesting workflows, and portfolio accounting.

---

## Relational Architecture & Data Model

* **`assets`** — Master instrument table storing unique tradable symbols (`NOT NULL UNIQUE`), instrument names, asset classes (e.g., equities, ETFs, cryptocurrencies), and listing exchanges.
* **`prices`** — Daily historical OHLCV (`open`, `high`, `low`, `close`, `volume`) bars linked to `assets(id)` via foreign key (`asset_id`).
* **`portfolios`** — Trading accounts or strategy sleeves with account names and cash balances (`cash_balance`, defaulting to `0.00`).
* **`trades`** — Execution log linking `portfolios(id)` and `assets(id)` with execution timestamps, trade sides (`BUY` / `SELL`), quantities, and execution prices.
* **`latest_prices`** — View summarizing each instrument's latest recorded date and closing price for fast snapshot queries.

For full architectural rationale, indexing strategy, and SQLite design trade-offs, see [`DESIGN.md`](DESIGN.md).

---

## Indexes & Query Performance

* **`idx_prices_asset_date` on `prices ("asset_id", "date")`** — Accelerates time-series lookups and date-range filtering for individual instruments.
* **`idx_trades_portfolio` on `trades ("portfolio_id")`** — Speeds up retrieval of trade history and activity per portfolio account.

---

## Repository Structure

* `schema.sql` — DDL definitions for tables, foreign keys, views, and indexes.
* `queries.sql` — Analytical and operational SQL statements (`SELECT`, `INSERT`, `UPDATE`, `DELETE`) for market data and portfolio workflows.
* `DESIGN.md` — System scope, functional requirements, schema representation, indexing choices, and design limitations.
* `project.db` — SQLite database file.
* `test_database.py` — Automated SQLite test suite (`pytest` / `unittest`) covering schema objects, indexes, constraints, position/cost-basis/MTM logic, and window returns.
* `README.md` — Project overview, setup instructions, structure, and provenance.

---

## Usage (SQLite)

Initialize a database from `schema.sql` and run sample/operational queries from `queries.sql`:

```bash
sqlite3 portfolio.db < schema.sql
sqlite3 portfolio.db < queries.sql
https://docs.github.com/github/writing-on-github/getting-started-with-writing-and-formatting-on-github/basic-writing-and-formatting-syntax
Or inspect the existing database directly:
sqlite3 project.db ".schema"
```

---

## Background & Provenance 

Originally developed as my final project for Harvard's CS50's Introduction to Programming with SQL (CS50 SQL), with the linked walkthrough video recorded for that submission. This repository organizes the schema, queries, design documentation, and database artifacts cleanly as my own original work, with technical documentation refined for portfolio presentation.
