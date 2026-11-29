-- MSHA 107(a) Orders: imminent-danger withdrawal orders - section 107(a) of the Mine Act, the order
-- that clears miners out of an area until the danger is gone - issued since July 2010, excluding
-- vacated orders. This is a report rather than a data set: an Excel-style CSV (sep=| on its first
-- line, a title, a 'Data as of' line, then a header of display names), with every identifier
-- prefixed by a tab to stop Excel eating its leading zeros. The loader strips all of that; the
-- column names here are chosen to match the other msha_ tables.
--
-- Source: https://arlweb.msha.gov/OpenGovernmentData/DataSets/OrdersIssued.zip, replaced whole every
-- week. Column names are MSHA's own, lower-cased; the comments are MSHA's definition file for the
-- data set, verbatim. Codes and their descriptions are kept side by side as MSHA publishes them,
-- including its placeholders ('?', 'NO VALUE FOUND'). Dates are Date32 (MSHA has dates back to
-- 1900 and a few typed outside any plausible range, which load as NULL); every value is trimmed and
-- every line is UTF-8 - see msha/lib.sh for the encoding repair.
ATTACH TABLE datasets.msha_orders_107a UUID 'e69ec769-d6d5-5874-9d23-3d956975d86e'
(
    coal_metal_ind     LowCardinality(String) COMMENT 'Identifies if the 107(a) order was at a Coal or Metal/Non-Metal mine.',
    mine_id            String COMMENT 'Identification number assigned to the operation inspected by MSHA . Use mine id to join to Mines table.',
    mine_name          String COMMENT 'Name of the mine where the violation was issued.',
    operator_name      String COMMENT 'Name of the operator active at the time the violation was cited. May contain null values if this record pertains to a violation issued to a contractor.',
    controller_id      String COMMENT 'Identification number assigned by MSHA Assessments for a Legal Entity acting as a controller of an operator at the time the violation was cited. May contain null values if this record pertains to a violation issued to a contractor.',
    controller_name    String COMMENT 'Name of the controller active at the time the violation was cited. May contain null values if this record pertains to a violation issued to a contractor.',
    contractor_id      LowCardinality(String) COMMENT 'Code identifying the contractor to whom the order was issued. May contain null values if the contractor was not cited.',
    contractor_name    LowCardinality(String) COMMENT 'The name of the contractor to whom the order was issued.',
    state_abbr         LowCardinality(String) COMMENT 'State in which the mine is located. Standard state abbreviation code.',
    violator_type      LowCardinality(String) COMMENT 'Type of Violator (Operator, Contractor) to whom order was issued.',
    violation_no       String COMMENT 'Order number assigned for this violation issued during an inspection. This is a unique key to the file.',
    violation_issue_dt Nullable(Date32) COMMENT 'Date on which the Order was issued.',
    termination_dt     Nullable(Date32) COMMENT 'Date on which the Order was terminated. May contain null values if Order has not yet been terminated.'
)
ENGINE = MergeTree
ORDER BY (mine_id, violation_no)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
