-- The individual people working for FARA registrants: every partner, officer, employee and
-- associate who files a short-form registration statement because they act for the registrant's
-- foreign principals. One row per person per registrant, active and terminated.
--
--     SELECT last_name, first_name, registrant_name, short_form_date
--     FROM datasets.fara_short_forms WHERE last_name = 'Manafort'
--
-- Names are as filed. The same person working for two registrants has two rows and nothing that
-- links them but the name.
--
-- US Department of Justice, FARA Unit (efile.fara.gov bulk data), public domain.
ATTACH TABLE datasets.fara_short_forms UUID 'fd1a9cf1-6c10-5140-86a8-7afa648088cf'
(
    registration_number UInt32 COMMENT 'The registrant the person works for; joins fara_registrants',
    last_name String,
    first_name String,
    short_form_date Nullable(Date32) COMMENT 'When the short form was filed; empty for 30 old rows',
    short_form_termination_date Nullable(Date32) COMMENT 'NULL while the person is active',
    registration_date Date32 COMMENT 'The registrant''s registration date',
    registrant_name String,
    address_1 String COMMENT 'The registrant''s address',
    address_2 String,
    city String,
    state LowCardinality(String),
    zip String
)
ENGINE = MergeTree
ORDER BY (registration_number, last_name, first_name)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
