-- Has this password been breached, and how often? The table is ordered by hash, so this is an index
-- lookup. Nothing is sent anywhere: hash locally and compare.
SELECT hash, count AS times_seen
FROM pwned_passwords
WHERE hash IN (upper(hex(SHA1('password'))), upper(hex(SHA1('correct horse battery staple'))),
               upper(hex(SHA1('hunter2'))), upper(hex(SHA1('Tr0ub4dor&3'))));
