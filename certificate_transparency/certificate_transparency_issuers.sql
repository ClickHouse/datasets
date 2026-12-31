-- The issuing certificates that the static logs refer to by hash instead of repeating them in every
-- entry: DER bytes, by their SHA-256.
ATTACH TABLE datasets.certificate_transparency_issuers UUID '3cc46ad2-fba1-53b2-9602-492698f2a998'
(
    sha256 FixedString(32),
    der String CODEC(ZSTD(3))
)
ENGINE = ReplacingMergeTree
ORDER BY sha256
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
