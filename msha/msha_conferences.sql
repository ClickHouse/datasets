-- MSHA Conferences: completed safety and health conferences since 2000 - the informal review a
-- contested citation can get before it is assessed - with who asked for it, the citation it was
-- about and its result.
--
-- Source: https://arlweb.msha.gov/OpenGovernmentData/DataSets/Conferences.zip, replaced whole every
-- week. Column names are MSHA's own, lower-cased; the comments are MSHA's definition file for the
-- data set, verbatim. Codes and their descriptions are kept side by side as MSHA publishes them,
-- including its placeholders ('?', 'NO VALUE FOUND'). Dates are Date32 (MSHA has dates back to
-- 1900 and a few typed outside any plausible range, which load as NULL); every value is trimmed and
-- every line is UTF-8 - see msha/lib.sh for the encoding repair.
ATTACH TABLE datasets.msha_conferences UUID 'e1abc79d-4c80-52bc-becb-e97f4dd44b91'
(
    conference_no           String COMMENT 'Unique identifier used in tracking this Conference. This identifier is generated as follows: ooooo-yyyy-99999 (District office-Year-Sequence No.).',
    conference_requested_by LowCardinality(String) COMMENT 'Entity requesting the conference.',
    conference_status_cd    LowCardinality(String) COMMENT 'Code for each conference status: Cancelled, Closed, Complete, Held, Pending and Scheduled.',
    conference_type_cd      LowCardinality(String) COMMENT 'Code showing if it is an Enhanced or Safety and Health conference.',
    completion_dt           Nullable(Date32) COMMENT 'Date all documentation was completed, reviewed and communicated for the conference.',
    issuance_no             String COMMENT 'Citation/order number associated with a specific conference.',
    conference_results      LowCardinality(String) COMMENT 'Description of the results of the conference.'
)
ENGINE = MergeTree
ORDER BY (conference_no)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
