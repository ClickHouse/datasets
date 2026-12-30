WITH
    -- __KEY__ is random and thrown away after the load, see populate/run.sh.
    arraySort(arrayMap(id -> sipHash64Keyed((__KEY__), id), splitByChar('_', assumeNotNull(pair)))) AS accounts
SELECT
    accounts[1] AS account_a,
    accounts[2] AS account_b,
    accurateCast(assumeNotNull(week), 'UInt16') AS week,
    toDate('2018-12-31') + 7 * (week - 1) AS week_start,
    assumeNotNull(contact_type) AS contact_type,
    accurateCast(assumeNotNull(ct_count), 'UInt32') AS conspiracy_count,
    accurateCast(assumeNotNull(non_ct_count), 'UInt32') AS other_count,
    accurateCast(assumeNotNull(total_contact_in_pair_weekly), 'UInt32') AS pair_week_contacts,
    assumeNotNull(class_tie) AS tie
FROM file('__FILE__', Parquet)
