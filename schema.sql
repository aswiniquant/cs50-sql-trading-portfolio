-- Quantitative Trading Portfolio Database Schema

-- Assets table storing financial instruments (stocks, ETFs, crypto)
CREATE TABLE "assets" (
    "id" INTEGER PRIMARY KEY AUTOINCREMENT,
    "symbol" TEXT NOT NULL UNIQUE,
    "name" TEXT NOT NULL,
    "asset_class" TEXT NOT NULL, -- e.g., 'Equity', 'ETF', 'Crypto'
    "exchange" TEXT NOT NULL
);

-- Historical daily prices for quantitative analysis
CREATE TABLE "prices" (
    "id" INTEGER PRIMARY KEY AUTOINCREMENT,
    "asset_id" INTEGER NOT NULL,
    "date" NUMERIC NOT NULL,
    "open" NUMERIC NOT NULL,
    "high" NUMERIC NOT NULL,
    "low" NUMERIC NOT NULL,
    "close" NUMERIC NOT NULL,
    "volume" INTEGER NOT NULL,
    FOREIGN KEY ("asset_id") REFERENCES "assets"("id")
);

-- Portfolio accounts
CREATE TABLE "portfolios" (
    "id" INTEGER PRIMARY KEY AUTOINCREMENT,
    "name" TEXT NOT NULL,
    "cash_balance" NUMERIC NOT NULL DEFAULT 0.00
);

-- Trade executions log
CREATE TABLE "trades" (
    "id" INTEGER PRIMARY KEY AUTOINCREMENT,
    "portfolio_id" INTEGER NOT NULL,
    "asset_id" INTEGER NOT NULL,
    "timestamp" NUMERIC NOT NULL,
    "side" TEXT NOT NULL, -- 'BUY' or 'SELL'
    "quantity" INTEGER NOT NULL,
    "price" NUMERIC NOT NULL,
    FOREIGN KEY ("portfolio_id") REFERENCES "portfolios"("id"),
    FOREIGN KEY ("asset_id") REFERENCES "assets"("id")
);

-- Indexes for scaling and fast querying
CREATE INDEX "idx_prices_asset_date" ON "prices" ("asset_id", "date");
CREATE INDEX "idx_trades_portfolio" ON "trades" ("portfolio_id");

-- View for current asset latest prices
CREATE VIEW "latest_prices" AS
SELECT "asset_id", MAX("date") AS "latest_date", "close" AS "latest_close"
FROM "prices"
GROUP BY "asset_id";
