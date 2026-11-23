-- Every file in both taps, including the ones that did not become lines.
--
-- The inventory; `homebrew_lines` is the corpus. Unlike the other code datasets this is a
-- whole git repository rather than a per-package archive, so it holds the taps' own
-- machinery too: the CI workflows, the audit exceptions, the upstream patches under
-- `Patches/`. `path` is relative to the tap root, so `Formula/a/a2ps.rb` joins to
-- `homebrew_formulae.ruby_source_path` exactly.
ATTACH TABLE datasets.homebrew_files UUID 'ad862328-1f9b-5a4c-bbd0-974d56fe5e9d'
(
    tap LowCardinality(String),
    path String,
    size UInt32,
    lines UInt32,
    language LowCardinality(String),
    skipped LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (tap, path)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
