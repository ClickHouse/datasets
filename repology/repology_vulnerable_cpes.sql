-- The version ranges the CVE catalogue says are vulnerable, reduced to the form Repology
-- compares package versions against: 176,587 ranges.
--
-- One row is "this CPE product, from `start_version` to `end_version`, is vulnerable". Either
-- bound may be NULL for an open-ended range, and the `_excluded` flags say whether the bound
-- itself is affected - `end_version = '2.4.1'` with `end_version_excluded` true means
-- everything below 2.4.1.
--
-- This is the input to the `vulnerable` status in `repology_packages.flags` and the
-- `num_*_vulnerable` counters: match a package's eight CPE fields against the eight here, then
-- compare its version against the range. Repology does the comparison with libversion, which
-- is the part that is harder than it looks - `1.0.10` is after `1.0.9`, `1.0rc1` is before
-- `1.0`, and `2026a` is a version too.
--
-- Derived by Repology from the NVD feed. `datasets.cve` has the catalogue itself, with the
-- descriptions, the CVSS scores and the references.
ATTACH TABLE datasets.repology_vulnerable_cpes UUID '3ec43ea7-39f5-50f8-bc2b-ad5eb1789ad8'
(
    cpe_vendor String,
    cpe_product String,
    cpe_edition String,
    cpe_lang String,
    cpe_sw_edition String,
    cpe_target_sw String,
    cpe_target_hw String,
    cpe_other String,
    start_version String COMMENT 'Empty for an open range',
    end_version String,
    start_version_excluded Bool COMMENT 'True when the bound itself is not affected',
    end_version_excluded Bool
)
ENGINE = MergeTree
ORDER BY (cpe_vendor, cpe_product, start_version)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
