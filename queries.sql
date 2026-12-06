INSERT INTO "assets" ("symbol", "name", "asset_class", "exchange")
VALUES ('AAPL', 'Apple Inc.', 'Equity', 'NASDAQ');

-- 2. Record a buy trade execution
INSERT INTO "trades" ("portfolio_id", "asset_id", "timestamp", "side", "quantity", "price")
VALUES (1, 1, CURRENT_TIMESTAMP, 'BUY', 100, 175.50);

-- 3. Calculate total portfolio value and cash
SELECT "id", "name", "cash_balance" FROM "portfolios" WHERE "id" = 1;

-- 4. Query historical returns or price trends for a specific symbol
SELECT "date", "close", "volume" FROM "prices"
JOIN "assets" ON "prices"."asset_id" = "assets"."id"
WHERE "assets"."symbol" = 'AAPL'
ORDER BY "date" DESC
LIMIT 30;
