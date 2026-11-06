-- The archive as it stands: how many element sets, for how many objects, over what span.
SELECT
    count() AS element_sets,
    uniqExact(norad_cat_id) AS objects,
    toDate(min(epoch)) AS earliest_epoch,
    toDate(max(epoch)) AS latest_epoch,
    uniqExact(toDate(retrieved_at)) AS days_collected
FROM celestrak_gp FINAL ;
