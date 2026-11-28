-- The recent part of the registry's document index (DOCINDEX): bills of sale, liens, lien
-- releases and repossessions filed for recordation, by collateral - usually an N-number.
--
-- The FAA publishes only a window of recent filings here, a few thousand rows, and has stopped
-- publishing the party names (49 U.S.C. 44114(b)), so `party` is empty.
--
-- FAA Aircraft Registry, Releasable Aircraft Database. Public domain (work of the US government).
ATTACH TABLE datasets.faa_documents UUID 'f4f4fce2-418c-59ab-b3ec-c101f99c21a9'
(
    collateral_type LowCardinality(String) COMMENT 'Aircraft, Engine, Propeller, Spare parts, Document or Unidentified',
    collateral String COMMENT 'For an aircraft, its N-number without the N',
    party String COMMENT 'No longer published; empty',
    document_id String,
    received_date Nullable(Date32) COMMENT 'When the document was filed for recordation',
    processing_date Nullable(Date32),
    correction_date Nullable(Date32),
    correction LowCardinality(String) COMMENT 'A added, C changed',
    serial_id String COMMENT 'Engine or propeller serial number',
    document_type LowCardinality(String) COMMENT 'BOS ownership, S/A lien, REL lien release, REP repossession, CSC ownership with lien, DIS disclaimer, CRT court documents'
)
ENGINE = MergeTree
ORDER BY (collateral, document_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
