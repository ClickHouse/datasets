-- Reserved N-numbers (RESERVED): registration numbers held for someone, by fee, by a
-- manufacturer, or for two years after a cancellation, before any aircraft carries them.
--
-- FAA Aircraft Registry, Releasable Aircraft Database. Public domain (work of the US government).
ATTACH TABLE datasets.faa_reserved UUID '43cd384d-63f7-56ae-b46b-0a512ebe7e9f'
(
    n_number String COMMENT 'Registration number without the leading N',
    registration String COMMENT 'N followed by n_number',
    registrant String COMMENT 'Who holds the reservation',
    street String,
    street2 String,
    city String,
    state LowCardinality(String),
    zip_code String,
    reserved_date Nullable(Date32),
    reservation_type LowCardinality(String) COMMENT 'AA no fee, FP fee paid, MF/MT manufacturer, HD two-year hold after cancellation, NC/NN/CN/CE number change; the README has the list',
    expiration_notice_date Nullable(Date32),
    change_to_n_number String COMMENT 'For a number change in process, the number being changed to',
    purge_date Nullable(Date32)
)
ENGINE = MergeTree
ORDER BY n_number
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
