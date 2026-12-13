-- The one response flag in this scan that varies. `ad` is "authenticated data": the resolver
-- validated the answer against DNSSEC. It is set on a small minority of answers, and which
-- organisations those belong to is the interesting part - signing the reverse zone is a
-- deliberate act, so this is close to a list of operators who bothered.
--
-- The other four flags are constant here: `tc` and `cd` are always false, `rd` and `ra` always
-- true, which is simply what a recursive resolver returns over DNS-over-HTTPS.
SELECT cutToFirstSignificantSubdomain(domain) AS org,
       count() AS validated
FROM reversedns
WHERE ad AND status = 0 AND domain != ''
GROUP BY org
ORDER BY validated DESC
LIMIT 1000;
