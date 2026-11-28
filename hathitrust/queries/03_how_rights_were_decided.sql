-- Why each volume is open or closed: the rights code, crossed with how it was determined.
--
-- `bib` is automatic, from the publication date and place in the catalogue record. `crms` is
-- HathiTrust's Copyright Review Management System - people checking renewal records volume by
-- volume - and `ren`/`ncn` are renewal research. Those reviews are where most of the post-1930
-- public domain in the collection comes from.
SELECT
    rights,
    rights_reason_code AS reason,
    count() AS volumes,
    any(access) AS access,
    min(rights_timestamp) AS first_decided,
    max(rights_timestamp) AS last_decided
FROM hathitrust_volumes
GROUP BY rights, reason
HAVING volumes >= 10000
ORDER BY volumes DESC;
