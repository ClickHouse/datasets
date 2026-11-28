-- Statements a company files instead of, or alongside, naming a PSC, and PSC exemptions: the
-- non-person records of Companies House's daily PSC snapshot.
--
-- `kind` is persons-with-significant-control-statement or exemptions. A statement says why
-- there is no PSC to name, in Companies House's codes - e.g.
-- no-individual-or-entity-with-signficant-control (sic: the code is misspelt at the source),
-- steps-to-find-psc-not-yet-completed, psc-exists-but-not-identified, psc-details-not-confirmed,
-- or a restrictions notice served on a shareholder who will not say. An exemption is a company
-- that does not keep a PSC register because its shares trade on a regulated market; its
-- `exemptions` are the JSON as published, with the periods each applied.
--
-- Companies House, PSC snapshot. Open Government Licence v3.0 / public register.
ATTACH TABLE datasets.companies_house_psc_statements UUID '15648e0c-8d34-504b-9ae6-ce314627f4a5'
(
    company_number String,
    statement_id String COMMENT 'Identifier of the statement; empty for exemptions',
    kind LowCardinality(String),
    statement LowCardinality(String),
    notified_on Nullable(Date32),
    ceased_on Nullable(Date32) COMMENT 'When the statement was withdrawn; NULL if current',
    linked_psc_name String COMMENT 'For statements about a particular PSC (a restrictions notice, unconfirmed details), that PSC',
    restrictions_notice_withdrawal_reason LowCardinality(String),
    exemption_types Array(LowCardinality(String)) COMMENT 'Exemptions: e.g. psc-exempt-as-shares-admitted-on-market',
    exemptions String COMMENT 'Exemptions: the JSON as published, with the from/to dates of each',
    snapshot_date Date
)
ENGINE = MergeTree
ORDER BY (company_number, kind, statement_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
