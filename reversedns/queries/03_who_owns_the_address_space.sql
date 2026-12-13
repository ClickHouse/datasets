-- The organisations behind the names, by registrable domain. `cutToFirstSignificantSubdomain`
-- knows the public suffix list, so `ec2-1-2-3-4.compute-1.amazonaws.com` becomes `amazonaws.com`
-- and `host.plus.co.uk` becomes `plus.co.uk` rather than `co.uk`.
--
-- The shape of the answer is one cloud and then a wall of consumer broadband: AWS first, then
-- Comcast, SoftBank, Spectrum and AT&T.
SELECT cutToFirstSignificantSubdomain(domain) AS org, count() AS addresses
FROM reversedns
WHERE status = 0 AND domain != ''
GROUP BY org
ORDER BY addresses DESC
LIMIT 1000;
