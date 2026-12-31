# Certificate Transparency — every certificate logged since 2024

Browsers accept a TLS certificate only if it has been published in Certificate Transparency logs, so
the logs together list practically every certificate of the public web, within seconds of its being
issued. This is the content of those logs, entry by entry, as read by ClickHouse's crawler: over 75
billion entries of more than a hundred logs, from April 2024 on, and about 20 million more every hour.

- Source: the public CT logs (Google, Cloudflare, DigiCert, Sectigo, Let's Encrypt, TrustAsia, Geomys, IPng,
  and others), through the `ct_v2` database of ClickHouse's crawler
- Coverage: the logs that accept certificates expiring in 2026 or later. Logs are split by the
  certificates' expiry date and shut down when it has passed, so certificates that expired before 2026 are not here
- Updates: hourly, about half an hour behind the crawler, which is itself seconds to an hour behind the logs
- License: the entries are public records that the logs exist to publish, and no log states terms for them

## Tables

| Table | Rows | Description |
|---|---|---|
| `certificate_transparency` | 75 B | One per log entry: the bytes, and the certificate taken apart |
| `certificate_transparency_domains` | ~20 B | One per domain name and certificate, ordered by name |
| `certificate_transparency_logs` | ~100 | The logs and the newest signed tree head of each |
| `certificate_transparency_issuers` | ~12 K | Issuers' certificates (DER) by SHA-256 |
| `certificate_transparency_loads` | | What has been loaded, unit by unit |

## Reading it

- **To look up a domain, use `certificate_transparency_domains`.** It is ordered by the name with its labels
  reversed, so `domain_reversed = 'com.example' OR startsWith(domain_reversed, 'com.example.')` finds
  a domain and all its subdomains at once. `first_logged` then leads to the entries themselves.
- **In `certificate_transparency`, always give a range of `timestamp`.** It is ordered by hour, then issuer
  and serial number. There is no fast way to find an entry by `log_id` without the time.
- **A certificate is about ten rows.** It is logged as a precertificate (`is_precert`) and mostly again as
  the final certificate, each in several logs. Count `uniq(cert_issuer, cert_serial)`, not rows.
- **A range the crawler read twice can be there twice** until parts merge. Add `FINAL` where it matters.
- `timestamp` is when the log accepted the certificate, not when it was issued (`cert_not_before`) nor
  when the crawler read it (`timestamp_fetched`). Certificates are also logged late, or logged again in new
  logs, months after they were issued.
- **The recent past still grows.** The crawler is filling in some logs from their beginning, so entries
  arrive every hour for weeks already loaded.
- **`cert_san` holds DNS names only.** Where it is empty (1.3% of the entries of one hour of November 2026) the
  certificate is for an IP address, which can be read out of `leaf_input`: see `queries/09`.

## Verifying the entries

`leaf_input` is the `MerkleTreeLeaf` of RFC 6962, unchanged, so the leaf hash that a log signs is
`SHA256('\0' || leaf_input)`. With all entries of a log from 0 to `tree_size` the root hash in
`certificate_transparency_logs` can be computed again. `extra_data` is the certificate chain; for the
static logs, which refer to issuers by hash, the crawler has put the certificates in.

## How it is loaded

The crawler's table is 56 TiB ordered by log and index. Here the entries are ordered by the hour, the
issuer and the serial number, which puts the copies of one certificate from different logs side by
side: 185 bytes per entry instead of 779, for the same content.

- `history/` copies what had been fetched before the first run, newest hours first, and is what `populate/` starts.
  It has its own lock, and the hourly `update/` runs beside it: the two are divided by `timestamp_fetched`.
- Every unit is staged on local disk, compared with the source by count and hash, and attached as finished parts.
- Left out: the crawler's host names, and its reversed copy of `cert_san`. Its lookup tables (`serve_exact`,
  `serve_family`, `domain_index`, `cert_entries`) stopped in August 2026; `certificate_transparency_domains` takes their place.
