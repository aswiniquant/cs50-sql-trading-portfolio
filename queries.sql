-- Quantitative Trading Portfolio & Market Analytics Queries (SQLite)

PRAGMA foreign_keys = ON;

-- ============================================================================
-- 1. OPERATIONAL WORKFLOWS (INSERT, SELECT, UPDATE, DELETE)
-- ============================================================================

-- 1a. Register a new tradable instrument
INSERT INTO "assets" ("symbol", "name", "asset_class", "exchange")
VALUES ('AAPL', 'Apple Inc.', 'Equity', 'NASDAQ');

-- 1b. Create a portfolio account with initial cash balance
INSERT INTO "portfolios" ("name", "cash_balance")
VALUES ('Core Quant Sleeve', 100000.00);

-- 1c. Record a daily OHLCV bar for an instrument
INSERT INTO "prices" ("asset_id", "date", "open", "high", "low", "close", "volume")
SELECT "id", '2026-12-04', 228.50, 232.10, 227.80, 231.40, 41250000
FROM "assets"
WHERE "symbol" = 'AAPL';

-- 1d. Record a trade execution (BUY or SELL)
INSERT INTO "trades" ("portfolio_id", "asset_id", "timestamp", "side", "quantity", "price")
VALUES (1, 1, '2026-12-04T10:30:00Z', 'BUY', 100, 229.25);

-- 1e. Update portfolio cash balance after a settlement or cash adjustment
UPDATE "portfolios"
SET "cash_balance" = "cash_balance" - (100 * 229.25)
WHERE "id" = 1;

-- 1f. Inspect recent price history for a specific symbol
SELECT
    a."symbol",
    p."date",
    p."open",
    p."high",
    p."low",
    p."close",
    p."volume"
FROM "prices" p
JOIN "assets" a ON p."asset_id" = a."id"
WHERE a."symbol" = 'AAPL'
ORDER BY p."date" DESC
LIMIT 30;

-- 1g. Delete a specific trade entry by ID when correcting a blotter error
DELETE FROM "trades"
WHERE "id" = -1;


-- ============================================================================
-- 2. NET POSITION & AVERAGE COST BASIS (PER PORTFOLIO & SYMBOL)
-- ============================================================================
-- Computes net signed share/unit position (+BUY, -SELL), total buy notional,
-- total buy quantity, and weighted average entry cost per BUY share/unit.

WITH trade_legs AS (
    SELECT
        t."portfolio_id",
        t."asset_id",
        CASE WHEN t."side" = 'BUY' THEN t."quantity" ELSE -t."quantity" END AS signed_qty,
        CASE WHEN t."side" = 'BUY' THEN t."quantity" ELSE 0 END AS buy_qty,
        CASE WHEN t."side" = 'BUY' THEN CAST(t."quantity" AS REAL) * CAST(t."price" AS REAL) ELSE 0.0 END AS buy_notional,
        CASE WHEN t."side" = 'SELL' THEN CAST(t."quantity" AS REAL) * CAST(t."price" AS REAL) ELSE 0.0 END AS sell_notional
    FROM "trades" t
)
SELECT
    pf."id" AS portfolio_id,
    pf."name" AS portfolio_name,
    a."symbol",
    a."asset_class",
    COALESCE(SUM(tl.signed_qty), 0) AS net_position,
    COALESCE(SUM(tl.buy_qty), 0) AS total_buy_qty,
    ROUND(
        CASE
            WHEN SUM(tl.buy_qty) > 0 THEN SUM(tl.buy_notional) / CAST(SUM(tl.buy_qty) AS REAL)
            ELSE 0.0
        END,
        4
    ) AS avg_buy_cost_basis,
    ROUND(COALESCE(SUM(tl.buy_notional), 0.0), 2) AS gross_buy_notional,
    ROUND(COALESCE(SUM(tl.sell_notional), 0.0), 2) AS gross_sell_notional
FROM "portfolios" pf
CROSS JOIN "assets" a
LEFT JOIN trade_legs tl
    ON tl."portfolio_id" = pf."id"
   AND tl."asset_id" = a."id"
GROUP BY
    pf."id",
    pf."name",
    a."id",
    a."symbol",
    a."asset_class"
HAVING COALESCE(SUM(tl.signed_qty), 0) != 0 OR COALESCE(SUM(tl.buy_qty), 0) > 0
ORDER BY
    pf."id",
    a."symbol";


-- ============================================================================
-- 3. MARK-TO-MARKET (MTM) PORTFOLIO VALUATION
-- ============================================================================
-- Joins net positions with latest_prices and portfolio cash_balance to report
-- market value per holding, unrealized mark-to-market spread vs. avg buy cost,
-- and total account NAV (cash + gross market value).

WITH positions AS (
    SELECT
        t."portfolio_id",
        t."asset_id",
        SUM(CASE WHEN t."side" = 'BUY' THEN t."quantity" ELSE -t."quantity" END) AS net_qty,
        SUM(CASE WHEN t."side" = 'BUY' THEN t."quantity" ELSE 0 END) AS buy_qty,
        SUM(CASE WHEN t."side" = 'BUY' THEN CAST(t."quantity" AS REAL) * CAST(t."price" AS REAL) ELSE 0.0 END) AS buy_notional
    FROM "trades" t
    GROUP BY t."portfolio_id", t."asset_id"
    HAVING SUM(CASE WHEN t."side" = 'BUY' THEN t."quantity" ELSE -t."quantity" END) != 0
),
holdings_mtm AS (
    SELECT
        pf."id" AS portfolio_id,
        pf."name" AS portfolio_name,
        CAST(pf."cash_balance" AS REAL) AS cash_balance,
        a."symbol",
        p.net_qty,
        lp."latest_date",
        CAST(lp."latest_close" AS REAL) AS latest_close,
        CASE
            WHEN p.buy_qty > 0 THEN p.buy_notional / CAST(p.buy_qty AS REAL)
            ELSE 0.0
        END AS avg_buy_cost,
        CAST(p.net_qty AS REAL) * CAST(lp."latest_close" AS REAL) AS market_value
    FROM "portfolios" pf
    LEFT JOIN positions p ON p."portfolio_id" = pf."id"
    LEFT JOIN "assets" a ON a."id" = p."asset_id"
    LEFT JOIN "latest_prices" lp ON lp."asset_id" = p."asset_id"
)
SELECT
    portfolio_id,
    portfolio_name,
    symbol,
    net_qty,
    latest_date,
    ROUND(latest_close, 4) AS latest_close,
    ROUND(avg_buy_cost, 4) AS avg_buy_cost,
    ROUND(market_value, 2) AS position_market_value,
    ROUND((latest_close - avg_buy_cost) * net_qty, 2) AS unrealized_mtm_vs_cost,
    ROUND(cash_balance, 2) AS cash_balance,
    ROUND(
        cash_balance + COALESCE(SUM(market_value) OVER (PARTITION BY portfolio_id), 0.0),
        2
    ) AS total_portfolio_nav
FROM holdings_mtm
ORDER BY
    portfolio_id,
    symbol;


-- ============================================================================
-- 4. DAILY RETURNS, INTRADAY RANGE & ROLLING VOLATILITY PROXIES (WINDOW SQL)
-- ============================================================================
-- Uses LAG() and window frames PARTITION BY asset_id ORDER BY date to compute:
--   * Daily simple return: (close_t - close_{t-1}) / close_{t-1}
--   * Price ratio (close_t / close_{t-1}) for log-return workflows
--   * Intraday true-range proxy: (high - low) / NULLIF(close_{t-1}, 0)
--   * 5-day and 20-day rolling mean return and rolling return dispersion (stdev proxy)

WITH daily_series AS (
    SELECT
        a."symbol",
        p."asset_id",
        p."date",
        CAST(p."open" AS REAL) AS open_px,
        CAST(p."high" AS REAL) AS high_px,
        CAST(p."low" AS REAL) AS low_px,
        CAST(p."close" AS REAL) AS close_px,
        p."volume",
        LAG(CAST(p."close" AS REAL)) OVER (
            PARTITION BY p."asset_id"
            ORDER BY p."date" ASC
        ) AS prev_close
    FROM "prices" p
    JOIN "assets" a ON a."id" = p."asset_id"
),
returns_series AS (
    SELECT
        symbol,
        asset_id,
        date,
        open_px,
        high_px,
        low_px,
        close_px,
        volume,
        prev_close,
        CASE
            WHEN prev_close IS NOT NULL AND prev_close != 0
                THEN (close_px - prev_close) / prev_close
            ELSE NULL
        END AS daily_return,
        CASE
            WHEN prev_close IS NOT NULL AND prev_close != 0
                THEN close_px / prev_close
            ELSE NULL
        END AS close_to_prev_close_ratio,
        CASE
            WHEN prev_close IS NOT NULL AND prev_close != 0
                THEN (high_px - low_px) / prev_close
            ELSE (high_px - low_px) / NULLIF(close_px, 0)
        END AS normalized_day_range
    FROM daily_series
)
SELECT
    symbol,
    date,
    ROUND(close_px, 4) AS close_px,
    ROUND(daily_return * 100.0, 4) AS daily_return_pct,
    ROUND(close_to_prev_close_ratio, 6) AS price_ratio,
    ROUND(normalized_day_range * 100.0, 4) AS norm_range_pct,
    ROUND(
        AVG(daily_return) OVER (
            PARTITION BY asset_id
            ORDER BY date ASC
            ROWS BETWEEN 4 PRECEDING AND CURRENT ROW
        ) * 100.0,
        4
    ) AS roll_5d_mean_ret_pct,
    ROUND(
        AVG(daily_return) OVER (
            PARTITION BY asset_id
            ORDER BY date ASC
            ROWS BETWEEN 19 PRECEDING AND CURRENT ROW
        ) * 100.0,
        4
    ) AS roll_20d_mean_ret_pct,
    ROUND(
        AVG(ABS(daily_return)) OVER (
            PARTITION BY asset_id
            ORDER BY date ASC
            ROWS BETWEEN 19 PRECEDING AND CURRENT ROW
        ) * 100.0,
        4
    ) AS roll_20d_mean_abs_ret_pct
FROM returns_series
ORDER BY
    symbol ASC,
    date DESC;
