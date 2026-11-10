-- Repology's own size over time: 97,671 samples since March 2017, with the totals across every
-- repository.
--
-- The link counters are the interesting half. `num_links_checkable` is how many of the URLs in
-- `repology_links` the checker is willing to try, `num_links_alive` how many answered, and
-- `num_links_alive_ipv6` how many answered over IPv6 - so the ratio of the last two is the
-- share of the free-software web that is reachable without IPv4, measured hourly.
--
-- The `_extracted` variants count only URLs taken out of package metadata, leaving out the
-- ones Repology constructs itself from a template.
--
-- Columns are NULL before the counter existed, and that is the thing to check before plotting:
-- `num_packages`, `num_projects`, `num_problems` and `num_maintainers` go back to 2017, but
-- every link counter starts on 2026-05-14, when the rewritten link checker began reporting
-- them. 7,000 of the 97,671 rows have them.
ATTACH TABLE datasets.repology_statistics_history UUID '5c1fac16-1d5a-5031-88ad-d607740adda3'
(
    ts DateTime('UTC'),
    num_packages Nullable(UInt64),
    num_projects Nullable(UInt64),
    num_problems Nullable(UInt64),
    num_maintainers Nullable(UInt64),
    num_reports_total Nullable(UInt64),
    num_reports_open Nullable(UInt64),
    num_links_total Nullable(UInt64),
    num_links_alive Nullable(UInt64),
    num_links_alive_ipv6 Nullable(UInt64),
    num_links_checkable Nullable(UInt64),
    num_links_overdue Nullable(UInt64),
    num_links_extracted_checkable Nullable(UInt64),
    num_links_extracted_alive Nullable(UInt64),
    num_links_extracted_alive_ipv6 Nullable(UInt64)
)
ENGINE = MergeTree
ORDER BY ts
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
