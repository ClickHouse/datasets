-- Tests over time. The number of functional, integration and unit tests at the end of every month,
-- and how many new ones appeared in it.
--
-- A functional test is a file in `tests/queries/0_stateless/` or `1_stateful/` (earlier under
-- `dbms/`) named like `00001_name.sql`, `.sh`, `.py` or `.j2`. An integration test is a
-- `tests/integration/test_*/` directory with a `test*.py` file in it. A unit test is one gtest case:
-- a `TEST`, `TEST_F`, `TEST_P`, `TYPED_TEST` or `GTEST_TEST` line in a `.cpp` file.
--
-- Functional and integration totals are counted in the month's last snapshot of the tree, so they
-- are exact - except that scc does not recognise `.expect` files, which leaves out about 180 tests.
-- The unit total is a running sum of added and deleted `TEST(` lines, within 0.5% of the tree.
--
-- Added means the first appearance of a name, so a test that is renamed, moved from `dbms/tests/`
-- to `tests/`, or deleted and later restored is not counted again.
WITH
    '/(?:0_stateless|1_stateful)/([0-9]+_[^/]+)\\.(?:sql|sh|py|python|expect|j2)$' AS functional_test,
    '/integration/(test_[^/]+)/test[^/]*\\.py$' AS integration_test,
    snapshots AS
    (
        SELECT toStartOfMonth(time) AS month,
               countIf(match(path, functional_test)) AS functional,
               uniqExactIf(extract(path, integration_test), match(path, integration_test)) AS integration
        FROM clickhouse_files
        WHERE time IN (SELECT max(time) FROM clickhouse_files GROUP BY toStartOfMonth(time))
          AND match(path, '^(dbms/)?tests/(queries|integration)/')
        GROUP BY month
    ),
    first_added AS
    (
        SELECT toStartOfMonth(time) AS month,
               countIf(kind = 'functional') AS functional_added,
               countIf(kind = 'integration') AS integration_added
        FROM
        (
            SELECT if(match(path, functional_test), 'functional', 'integration') AS kind,
                   if(kind = 'functional', extract(path, functional_test), extract(path, integration_test)) AS name,
                   min(time) AS time
            FROM clickhouse_file_changes
            WHERE change_type IN ('Add', 'Copy') AND match(path, '^(dbms/)?tests/(queries|integration)/')
              AND (match(path, functional_test) OR match(path, integration_test))
            GROUP BY kind, name
        )
        GROUP BY month
    ),
    unit AS
    (
        SELECT month, sum(net) AS unit_net, countIf(first) AS unit_added
        FROM
        (
            SELECT line, toStartOfMonth(time) AS month, sum(sign) AS net,
                   month = min(month) OVER (PARTITION BY line) AS first
            FROM clickhouse_line_changes
            WHERE file_extension = 'cpp' AND match(line, '^(TEST|TEST_F|TEST_P|TYPED_TEST|GTEST_TEST)\\(')
            GROUP BY line, month
        )
        GROUP BY month
    )
SELECT month, functional, integration,
       sum(unit_net) OVER (ORDER BY month ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS unit,
       functional + integration + unit AS all,
       functional_added, integration_added, unit_added,
       functional_added + integration_added + unit_added AS all_added
FROM snapshots ANY LEFT JOIN first_added USING (month) ANY LEFT JOIN unit USING (month)
WHERE month >= '2014-01-01'
ORDER BY month
FORMAT Chart
SETTINGS chart_y = 'functional, integration, unit';
