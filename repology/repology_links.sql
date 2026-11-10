-- Every URL that appears in any package's metadata, and whether it still answers: 12.3 million
-- homepages, download links, issue trackers and git repositories, checked over IPv4 and IPv6.
--
-- This is link rot across free software, measured. Repology extracts the URLs from package
-- metadata and re-checks them on a schedule, which makes the table a census of how much of the
-- web that distributions point at is still there - and, because `ipv4_status` and `ipv6_status`
-- are recorded separately, of how much of it is reachable without IPv4.
--
-- The status is an HTTP code when there was one, and a negative number when the request never
-- got that far:
--
--     0  not yet processed              -200..-208  DNS: domain not found, no address record,
--    -1  skipped                                    refused, timeout, non-global address
--    -2  out of sample                  -300..-307  connection: refused, unreachable, reset
--    -3  satisfied with IPv6 success    -400..-403  HTTP: too many redirects, protocol error
--    -4  unsupported scheme             -500..-508  TLS: expired, hostname mismatch,
--    -5  protocol disabled                          self-signed, unknown issuer
--  -100  connect timeout (60 s)         -102        host blacklisted for having been taken
--  -101  invalid URL                                over by an unrelated party
--  -104  hijacked domain
--
-- Two of those will ruin a query if they are not understood.
--
-- `-2` dominates: 6,994,681 of the 12,305,820 rows. The checker works through a sample each
-- cycle rather than all twelve million, so `ipv4_status = -2` means not judged, not failed.
-- Everything between -99 and 0 is "no verdict".
--
-- `-3` is the subtler one. The checker tries IPv6 first and, when that answers, does not try
-- IPv4 at all - it writes -3. 2,725,408 rows are in that state, so `countIf(ipv4_status = 200)`
-- returns 1.6 million and understates the live links by 2.7 million. The effective status is
--
--     if(ipv4_status = -3, ipv6_status, ipv4_status)
--
-- and `last_success` and `last_failure`, which only a real check sets, are the other way in.
--
-- `refcount` is how many packages point here now; `orphaned_since` is set once nothing does,
-- and such a row is eventually deleted. `repology_packages.links` holds the `link_id` values.
--
-- Ordered by URL rather than by id, so that a whole domain is contiguous - which is what makes
-- `WHERE url LIKE 'https://sourceforge.net/%'` cheap and a join on `link_id` a scan.
ATTACH TABLE datasets.repology_links UUID '9969005b-ea26-5863-9dac-8b9af3875bb0'
(
    link_id UInt32 COMMENT 'What repology_packages.links refers to. Stable between dumps, but regenerated upstream',
    url String,
    refcount UInt32 COMMENT 'Packages pointing at this URL now',
    ipv4_status Nullable(Int16) COMMENT 'HTTP code, or a negative Repology code; see the table above',
    ipv6_status Nullable(Int16),
    ipv4_redirect String COMMENT 'Where a permanent redirect went, when there was one',
    ipv6_redirect String,
    first_extracted DateTime('UTC') COMMENT 'When this URL first appeared in any package',
    orphaned_since Nullable(DateTime('UTC')) COMMENT 'When the last package stopped pointing at it',
    last_checked Nullable(DateTime('UTC')),
    next_check Nullable(DateTime('UTC')) COMMENT 'When the checker intends to try again - further out for hosts that ask for it',
    last_success Nullable(DateTime('UTC')) COMMENT 'The last check that returned 200',
    last_failure Nullable(DateTime('UTC')),
    failure_streak UInt16 COMMENT 'Consecutive failed checks',
    priority Bool COMMENT 'Checked more often, because something depends on the answer'
)
ENGINE = MergeTree
ORDER BY url
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
