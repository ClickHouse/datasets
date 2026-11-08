# Mini-crawl of the top million websites — the front page of each, fetched every day

Every day, the front page of each of the one million most popular websites (from the Tranco list) is fetched
with `curl`. The raw table keeps the verbose curl transcript (DNS, TLS handshake, certificate, headers,
redirects) and the HTML; the processed table parses them into 120+ typed columns: server software, TLS
version and cipher, certificate issuer, HTTP version and headers, HSTS/CSP, redirects, doctype, charset,
language, generator, linked scripts/styles/images and their domains, and more. A longitudinal record of the web.

- Source: the sites themselves (HTTP GET of `http://<domain>/`, following redirects), 10 s timeout
- Updates: daily (the crawl takes most of a day)

## Tables

| Table | Rows | Description |
|---|---|---|
| `minicrawl` | 1 M/day | Raw: date, rank, domain, curl log, HTML content |
| `minicrawl_processed` | 1 M/day | Parsed features of the crawl (see the table definition for all columns) |

## Example queries

See [`queries/`](queries/): web server and CMS market share, HTTPS/HSTS adoption, third-party scripts, certificate issuers.
