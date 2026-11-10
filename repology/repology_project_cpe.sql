-- The hand-maintained map from a Repology project to its Common Platform Enumeration identity:
-- 4,046 bindings, each one entered by a person.
--
-- CPE is the naming scheme the CVE catalogue uses, and it does not agree with anybody's
-- package names: `010editor` is `sweetscape:010_editor`, `1password-cli` is
-- `1password:command-line`. Without a binding, a vulnerability cannot be attached to a
-- package, which is why `repology_problems` has a `cpe_missing` type and why this table is
-- small and growing.
--
-- The fields after the vendor and product are the rest of the CPE 2.3 tuple, and `*` in one
-- of them means "any". Join to `datasets.cve_affected.cpes` through vendor and product, or to
-- `repology_vulnerable_cpes` to find the version ranges.
--
-- `repology_packages` carries the same eight fields per package, filled from the repository's
-- own metadata where it supplies one; this table is the curated fallback for the projects
-- where nobody does.
ATTACH TABLE datasets.repology_project_cpe UUID 'ae9b2eb0-702a-5816-912f-07afbd9ac9f7'
(
    project String,
    cpe_vendor String,
    cpe_product String,
    cpe_edition String COMMENT '* means any',
    cpe_lang String,
    cpe_sw_edition String,
    cpe_target_sw String,
    cpe_target_hw String,
    cpe_other String,
    added_ts DateTime('UTC') COMMENT 'When somebody added the binding'
)
ENGINE = MergeTree
ORDER BY (project, cpe_vendor, cpe_product)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
