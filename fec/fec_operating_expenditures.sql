-- What campaigns actually spend money on: one row a disbursement, with the purpose the
-- committee wrote on the form.
--
-- `purpose` is free text and is the interesting column - "MEDIA BUY", "CATERING",
-- "POLLING", "SALARY" - and it is written by whoever filed, so it is not a taxonomy.
-- `category` is the FEC's own code where the filer supplied one, which is often not.
ATTACH TABLE datasets.fec_operating_expenditures UUID 'f33dac24-d647-5cd8-9851-43ce0eb1776a'
(
    cycle UInt16,
    cmte_id LowCardinality(String),
    amendment LowCardinality(String),
    report_year UInt16,
    report_type LowCardinality(String),
    image_num String,
    line_num LowCardinality(String),
    form_type LowCardinality(String),
    schedule_type LowCardinality(String),
    name String COMMENT 'The payee',
    city String,
    state LowCardinality(String),
    zip String,
    date Date32,
    amount Decimal(18, 2) COMMENT 'Disbursements are filed to the cent, unlike the contribution files',
    primary_general LowCardinality(String),
    purpose String,
    category LowCardinality(String),
    category_desc LowCardinality(String),
    memo_code LowCardinality(String),
    memo_text String,
    entity_type LowCardinality(String),
    sub_id UInt64,
    file_num UInt64,
    tran_id String,
    back_ref_tran_id String
)
ENGINE = MergeTree
ORDER BY (cycle, cmte_id, date, sub_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
