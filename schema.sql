-- Quantitative Trading Portfolio & Market Data Schema (SQLite)

PRAGMA foreign_keys = ON;

-- Master table of tradable financial instruments (equities, ETFs, crypto)
CREATE TABLE "assets" (
    "id" INTEGER PRIMARY KEY AUTOINCREMENT,
    "symbol" TEXT NOT NULL UNIQUE CHECK (length(trim("symbol")) > 0),
    "name" TEXT NOT NULL CHECK (length(trim("name")) > 0),
    "asset_class" TEXT NOT NULL CHECK ("asset_class" IN ('Equity', 'ETF', 'Crypto', 'FX', 'Futures', 'Bond', 'Other')),
    "exchange" TEXT NOT NULL CHECK (length(trim("exchange")) > 0)
);

-- Daily historical OHLCV bars per instrument
CREATE TABLE "prices" (
    "id" INTEGER PRIMARY KEY AUTOINCREMENT,
    "asset_id" INTEGER NOT NULL,
    "date" NUMERIC NOT NULL,
    "open" NUMERIC NOT NULL CHECK ("open" >= 0),
    "high" NUMERIC NOT NULL CHECK ("high" >= 0 AND "high" >= "low"),
    "low" NUMERIC NOT NULL CHECK ("low" >= 0),
    "close" NUMERIC NOT NULL CHECK ("close" >= 0 AND "close" <= "high" AND "close" >= "low"),
    "volume" INTEGER NOT NULL CHECK ("volume" >= 0),
    UNIQUE ("asset_id", "date"),
    FOREIGN KEY ("asset_id") REFERENCES "assets"("id") ON DELETE RESTRICT
);

-- Portfolio accounts and available cash balances
CREATE TABLE "portfolios" (
    "id" INTEGER PRIMARY KEY AUTOINCREMENT,
    "name" TEXT NOT NULL UNIQUE CHECK (length(trim("name")) > 0),
    "cash_balance" NUMERIC NOT NULL DEFAULT 0.00 CHECK ("cash_balance" >= 0)
);

-- Trade execution log across portfolios and assets
CREATE TABLE "trades" (
    "id" INTEGER PRIMARY KEY AUTOINCREMENT,
    "portfolio_id" INTEGER NOT NULL,
    "asset_id" INTEGER NOT NULL,
    "timestamp" NUMERIC NOT NULL,
    "side" TEXT NOT NULL CHECK ("side" IN ('BUY', 'SELL')),
    "quantity" INTEGER NOT NULL CHECK ("quantity" > 0),
    "price" NUMERIC NOT NULL CHECK ("price" >= 0),
    FOREIGN KEY ("portfolio_id") REFERENCES "portfolios"("id") ON DELETE RESTRICT,
    FOREIGN KEY ("asset_id") REFERENCES "assets"("id") ON DELETE RESTRICT
);

-- Indexes for time-series and account-level lookups
CREATE INDEX "idx_prices_asset_date" ON "prices" ("asset_id", "date");
CREATE INDEX "idx_trades_portfolio" ON "trades" ("portfolio_id");

-- Snapshot view of each instrument's latest recorded closing price
CREATE VIEW "latest_prices" AS
SELECT "asset_id", MAX("date") AS "latest_date", "close" AS "latest_close"
FROM "prices"
GROUP BY "asset_id";
