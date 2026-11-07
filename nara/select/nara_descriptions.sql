-- One line of NARA's JSONL is one archival description, and everything about it is nested:
-- the hierarchy it sits in, the agency that created it, the dates it covers, the restrictions
-- on seeing it. This flattens the part that is worth querying and leaves the rest.
--
-- `ancestors` is the path from the record group down to the immediate parent, each entry
-- carrying its own distance, level and title. The record group is the one at the top, and the
-- parent is the one at distance 1 - which is how a box in a series in a record group finds
-- both of them without a recursive join.
WITH JSONExtractArrayRaw(record, 'ancestors') AS anc
SELECT
    JSONExtractUInt(record, 'naId') AS na_id,
    JSONExtractString(record, 'title') AS title,
    JSONExtractString(record, 'levelOfDescription') AS level_of_description,
    JSONExtractString(record, 'recordType') AS record_type,

    toUInt32OrZero(arrayFirst(x -> x != '', arrayMap(a ->
        if(JSONExtractString(a, 'levelOfDescription') = 'recordGroup',
           toString(JSONExtractUInt(a, 'recordGroupNumber')), ''), anc))) AS record_group,
    arrayFirst(x -> x != '', arrayMap(a ->
        if(JSONExtractString(a, 'levelOfDescription') = 'recordGroup',
           JSONExtractString(a, 'title'), ''), anc)) AS record_group_title,
    arrayFirst(x -> x != '', arrayMap(a ->
        if(JSONExtractString(a, 'levelOfDescription') = 'series',
           JSONExtractString(a, 'title'), ''), anc)) AS series_title,
    toUInt64OrZero(arrayFirst(x -> x != '', arrayMap(a ->
        if(JSONExtractInt(a, 'distance') = 1, toString(JSONExtractUInt(a, 'naId')), ''), anc))) AS parent_na_id,
    length(anc) AS depth,

    toDate32OrZero(JSONExtractString(record, 'inclusiveStartDate', 'logicalDate')) AS start_date,
    toDate32OrZero(JSONExtractString(record, 'inclusiveEndDate', 'logicalDate')) AS end_date,
    toDate32OrZero(JSONExtractString(record, 'coverageStartDate', 'logicalDate')) AS coverage_start_date,
    toDate32OrZero(JSONExtractString(record, 'coverageEndDate', 'logicalDate')) AS coverage_end_date,

    JSONExtractString(record, 'scopeAndContentNote') AS scope_and_content,
    JSONExtractString(record, 'arrangement') AS arrangement,
    JSONExtractString(record, 'localIdentifier') AS local_identifier,

    arrayMap(c -> JSONExtractString(c, 'heading'), JSONExtractArrayRaw(record, 'creators')) AS creators,
    arrayMap(s -> JSONExtractString(s, 'heading'), JSONExtractArrayRaw(record, 'subjects')) AS subjects,
    JSONExtract(record, 'generalRecordsTypes', 'Array(String)') AS general_records_types,

    JSONExtractString(record, 'accessRestriction', 'status') AS access_restriction,
    JSONExtractString(record, 'useRestriction', 'status') AS use_restriction,
    toUInt32(length(JSONExtractArrayRaw(record, 'digitalObjects'))) AS digital_objects,
    arrayFirst(x -> x != '', arrayMap(p -> JSONExtractString(p, 'referenceUnits', 1, 'name'),
        JSONExtractArrayRaw(record, 'physicalOccurrences'))) AS holding_unit,
    arrayFirst(x -> x != '', arrayMap(p -> JSONExtractString(p, 'mediaOccurrences', 1, 'specificMediaType'),
        JSONExtractArrayRaw(record, 'physicalOccurrences'))) AS medium,
    {source:String} AS source_prefix
FROM s3({url:String}, NOSIGN, 'JSONEachRow', 'record String')
