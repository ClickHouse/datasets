-- Have I Been Pwned's password corpus: the SHA-1 of every password seen in a public breach, and how
-- many times. There are no passwords here, only their hashes and their frequencies.
ATTACH TABLE datasets.pwned_passwords UUID 'cf4dbfe9-43c4-5998-a8f0-5aa76304992c'
(
    hash FixedString(40),   -- uppercase hex SHA-1: hex(SHA1('password')) matches directly
    count UInt32            -- times this hash appeared across the breaches HIBP has ingested
)
ENGINE = MergeTree
ORDER BY hash
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi', refresh_parts_interval = 86400;
