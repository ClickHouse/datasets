-- date_filed reaches back to the 1750s, so it is Date32 and parsed with the Date32 variant;
-- toDateOrZero would clamp everything before 1970 to the epoch.
SELECT
    toUInt64OrZero(id) AS id,
    toUInt64OrZero(docket_id) AS docket_id,
    toDate32OrZero(date_filed) AS date_filed,
    date_filed_is_approximate = 't' AS date_filed_is_approximate,
    case_name, case_name_short, case_name_full,
    judges,
    precedential_status,
    toUInt32OrZero(citation_count) AS citation_count,
    source,
    attorneys, nature_of_suit, posture, syllabus, headnotes, summary, disposition,
    history, procedural_history, other_dates, cross_reference, correction,
    arguments, headmatter,
    scdb_id,
    toUInt8OrZero(scdb_decision_direction) AS scdb_decision_direction,
    toUInt8OrZero(scdb_votes_majority) AS scdb_votes_majority,
    toUInt8OrZero(scdb_votes_minority) AS scdb_votes_minority,
    blocked = 't' AS blocked,
    slug,
    parseDateTimeBestEffortOrZero(date_created) AS date_created
FROM table
