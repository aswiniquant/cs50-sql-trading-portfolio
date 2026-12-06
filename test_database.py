import sqlite3
import tempfile
import unittest
from pathlib import Path

REPO_DIR = Path(__file__).resolve().parent
SCHEMA_PATH = REPO_DIR / "schema.sql"
QUERIES_PATH = REPO_DIR / "queries.sql"


class TradingPortfolioSQLTests(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = tempfile.NamedTemporaryFile(suffix=".db", delete=False)
        self.tmp.close()
        self.db_path = Path(self.tmp.name)
        self.conn = sqlite3.connect(self.db_path)
        self.conn.execute("PRAGMA foreign_keys = ON;")
        self.conn.executescript(SCHEMA_PATH.read_text(encoding="utf-8"))
        self.conn.commit()

    def tearDown(self) -> None:
        self.conn.close()
        if self.db_path.exists():
            self.db_path.unlink()

    def test_schema_objects_and_indexes_exist(self) -> None:
        cur = self.conn.cursor()
        objects = {
            row[0]
            for row in cur.execute(
                "SELECT name FROM sqlite_master WHERE type IN ('table', 'view') AND name NOT LIKE 'sqlite_%';"
            ).fetchall()
        }
        self.assertEqual(
            objects,
            {"assets", "prices", "portfolios", "trades", "latest_prices"},
        )

        indexes = {
            row[0]
            for row in cur.execute(
                "SELECT name FROM sqlite_master WHERE type = 'index' AND name NOT LIKE 'sqlite_%';"
            ).fetchall()
        }
        self.assertEqual(
            indexes,
            {"idx_prices_asset_date", "idx_trades_portfolio"},
        )

    def test_check_and_foreign_key_constraints(self) -> None:
        cur = self.conn.cursor()
        cur.execute(
            "INSERT INTO portfolios (name, cash_balance) VALUES (?, ?);",
            ("Quant Book", 50000.0),
        )
        cur.execute(
            "INSERT INTO assets (symbol, name, asset_class, exchange) VALUES (?, ?, ?, ?);",
            ("AAPL", "Apple Inc.", "Equity", "NASDAQ"),
        )
        portfolio_id = cur.execute("SELECT id FROM portfolios WHERE name = 'Quant Book';").fetchone()[0]
        asset_id = cur.execute("SELECT id FROM assets WHERE symbol = 'AAPL';").fetchone()[0]

        # Invalid trade side
        with self.assertRaises(sqlite3.IntegrityError):
            cur.execute(
                "INSERT INTO trades (portfolio_id, asset_id, timestamp, side, quantity, price) VALUES (?, ?, ?, ?, ?, ?);",
                (portfolio_id, asset_id, "2026-12-01", "HOLD", 10, 200.0),
            )

        # Non-positive quantity
        with self.assertRaises(sqlite3.IntegrityError):
            cur.execute(
                "INSERT INTO trades (portfolio_id, asset_id, timestamp, side, quantity, price) VALUES (?, ?, ?, ?, ?, ?);",
                (portfolio_id, asset_id, "2026-12-01", "BUY", 0, 200.0),
            )

        # Invalid OHLCV bar (high < low)
        with self.assertRaises(sqlite3.IntegrityError):
            cur.execute(
                "INSERT INTO prices (asset_id, date, open, high, low, close, volume) VALUES (?, ?, ?, ?, ?, ?, ?);",
                (asset_id, "2026-12-01", 200.0, 195.0, 198.0, 199.0, 10000),
            )

        # Valid trade followed by ON DELETE RESTRICT check on referenced asset
        cur.execute(
            "INSERT INTO trades (portfolio_id, asset_id, timestamp, side, quantity, price) VALUES (?, ?, ?, ?, ?, ?);",
            (portfolio_id, asset_id, "2026-12-01", "BUY", 10, 200.0),
        )
        with self.assertRaises(sqlite3.IntegrityError):
            cur.execute("DELETE FROM assets WHERE id = ?;", (asset_id,))

    def test_position_cost_basis_mtm_and_returns(self) -> None:
        cur = self.conn.cursor()
        cur.execute(
            "INSERT INTO portfolios (name, cash_balance) VALUES (?, ?);",
            ("Alpha Sleeve", 80000.0),
        )
        cur.execute(
            "INSERT INTO assets (symbol, name, asset_class, exchange) VALUES (?, ?, ?, ?);",
            ("MSFT", "Microsoft Corp.", "Equity", "NASDAQ"),
        )
        pid = cur.execute("SELECT id FROM portfolios WHERE name = 'Alpha Sleeve';").fetchone()[0]
        aid = cur.execute("SELECT id FROM assets WHERE symbol = 'MSFT';").fetchone()[0]

        # Buy 100 @ 400, Buy 100 @ 420, Sell 50 @ 430 -> net 150 shares, avg buy cost = 410.0
        cur.executemany(
            "INSERT INTO trades (portfolio_id, asset_id, timestamp, side, quantity, price) VALUES (?, ?, ?, ?, ?, ?);",
            [
                (pid, aid, "2026-12-01T10:00:00Z", "BUY", 100, 400.0),
                (pid, aid, "2026-12-02T10:00:00Z", "BUY", 100, 420.0),
                (pid, aid, "2026-12-03T10:00:00Z", "SELL", 50, 430.0),
            ],
        )

        # Two daily closes: 400 -> 440 (+10% daily return on day 2)
        cur.executemany(
            "INSERT INTO prices (asset_id, date, open, high, low, close, volume) VALUES (?, ?, ?, ?, ?, ?, ?);",
            [
                (aid, "2026-12-02", 398.0, 405.0, 396.0, 400.0, 1000000),
                (aid, "2026-12-03", 402.0, 445.0, 401.0, 440.0, 1500000),
            ],
        )
        self.conn.commit()

        latest = cur.execute(
            "SELECT latest_date, latest_close FROM latest_prices WHERE asset_id = ?;",
            (aid,),
        ).fetchone()
        self.assertEqual(latest, ("2026-12-03", 440))

        # Market value = 150 * 440 = 66,000; Total NAV = 80,000 + 66,000 = 146,000
        mtm = cur.execute(
            """
            SELECT
                SUM(CASE WHEN t.side = 'BUY' THEN t.quantity ELSE -t.quantity END) AS net_qty,
                CAST(SUM(CASE WHEN t.side = 'BUY' THEN t.quantity * t.price ELSE 0 END) AS REAL)
                    / SUM(CASE WHEN t.side = 'BUY' THEN t.quantity ELSE 0 END) AS avg_buy_cost,
                pf.cash_balance + SUM(CASE WHEN t.side = 'BUY' THEN t.quantity ELSE -t.quantity END) * lp.latest_close AS nav
            FROM trades t
            JOIN portfolios pf ON pf.id = t.portfolio_id
            JOIN latest_prices lp ON lp.asset_id = t.asset_id
            WHERE t.portfolio_id = ? AND t.asset_id = ?
            GROUP BY pf.id, lp.latest_close;
            """,
            (pid, aid),
        ).fetchone()
        self.assertEqual(mtm[0], 150)
        self.assertAlmostEqual(mtm[1], 410.0, places=4)
        self.assertAlmostEqual(mtm[2], 146000.0, places=2)

        # Window LAG return on 2026-12-03 should be (440 - 400) / 400 = 0.10
        ret_row = cur.execute(
            """
            WITH s AS (
                SELECT
                    date,
                    close,
                    LAG(close) OVER (PARTITION BY asset_id ORDER BY date ASC) AS prev_close
                FROM prices
                WHERE asset_id = ?
            )
            SELECT date, (CAST(close AS REAL) - prev_close) / prev_close AS ret
            FROM s
            WHERE date = '2026-12-03';
            """,
            (aid,),
        ).fetchone()
        self.assertEqual(ret_row[0], "2026-12-03")
        self.assertAlmostEqual(ret_row[1], 0.10, places=6)


if __name__ == "__main__":
    unittest.main(verbosity=2)
