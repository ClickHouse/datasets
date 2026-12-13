-- Which formulae people want, and which they merely end up with.
--
-- Homebrew counts two things separately: every installation of a formula, and only those
-- where somebody typed its name. The ratio between them says what a package IS.
--
-- Near 1.00 means nobody depends on it - a tool you install deliberately and that nothing
-- else pulls in. Near 0.00 means almost nobody has heard of it and it is on millions of Macs
-- anyway, which is the signature of infrastructure: a TLS library, a compression format, a
-- certificate bundle.
--
-- Restricted to formulae with real volume, because the ratio is noise below a few thousand.
SELECT name,
       formatReadableQuantity(installs_365d) AS installs,
       installs_on_request_365d AS asked_for,
       round(installs_on_request_365d / installs_365d, 3) AS requested_share,
       substring(desc, 1, 46) AS what_it_is
FROM homebrew_formulae
WHERE installs_365d > 200000
ORDER BY requested_share ASC
LIMIT 1000;
