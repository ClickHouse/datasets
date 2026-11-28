-- The sanctions lists behind the data: 86 official lists from 52 publishing countries and bodies
-- (2026-11-28), by how many targets each contributes. The US Consolidated Screening List and
-- Ukraine's NSDC list are larger than OFAC's SDN list; coverage_start is when OpenSanctions began
-- crawling a list, not when the list began.
SELECT
    name,
    title,
    publisher,
    publisher_country,
    target_count,
    coverage_start,
    coverage_frequency,
    updated_at
FROM opensanctions_datasets
WHERE type = 'source' AND has(tags, 'list.sanction')
ORDER BY target_count DESC;
