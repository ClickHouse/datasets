-- Months loaded, and which metrics each era actually carries. The empty columns are not gaps in
-- the load: CrUX simply did not publish those metrics yet.
SELECT month, formatReadableQuantity(count()) AS rows,
       countIf(length(largest_contentful_paint.density) > 0) > 0 AS has_lcp,
       countIf(length(cumulative_layout_shift.density) > 0) > 0 AS has_cls,
       countIf(length(interaction_to_next_paint.density) > 0) > 0 AS has_inp,
       countIf(length(first_input_delay.density) > 0) > 0 AS has_fid,
       countIf(effective_connection_type != '') > 0 AS has_ect
FROM crux_origins GROUP BY month ORDER BY month;
