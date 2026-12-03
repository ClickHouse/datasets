# abuse_ch — botnet C2 servers, malicious TLS certificates and YARA rules from abuse.ch

The three abuse.ch projects whose data is free of restrictions:
[Feodo Tracker](https://feodotracker.abuse.ch/)'s list of botnet command-and-control servers
(Dridex, Emotet, TrickBot, QakBot and their successors, first seen 2021-2026),
the [SSL Blacklist](https://sslbl.abuse.ch/)'s SHA-1 fingerprints of the TLS certificates malware
C&C servers presented (since 2014, growing daily) and its JA3 client fingerprints, and every
community rule published to [YARAhub](https://yaraify.abuse.ch/yarahub/), with its source text,
metadata and the licence its author chose.

- Source: four bulk exports, fetched anonymously:
  [ipblocklist_aggressive.csv](https://feodotracker.abuse.ch/downloads/ipblocklist_aggressive.csv),
  [sslblacklist.csv](https://sslbl.abuse.ch/blacklist/sslblacklist.csv),
  [ja3_fingerprints.csv](https://sslbl.abuse.ch/blacklist/ja3_fingerprints.csv) and
  [yaraify-rules.zip](https://yaraify.abuse.ch/yarahub/yaraify-rules.zip)
- License: **CC0** for the Feodo Tracker and SSLBL lists. abuse.ch's
  [terms of use](https://abuse.ch/terms-of-use/) (updated 2026-10-21), section 3.4: "Feodo
  Tracker, SSL Blacklist and YARAify are all currently free to use without limitations ...
  according to Creative Commons principles (CC0) for both commercial and non-commercial purposes."
  **Each YARA rule also carries its author's own licence**, in `abuse_ch_yara_rules.license`:
  1,298 of 2,080 rules are CC0 and 661 CC BY 4.0, but about a hundred are CC BY-NC, BY-NC-SA or
  BY-NC-ND (non-commercial) and 28 are BY-SA. Check it before reusing a rule.
- Updates: daily at 11:45 UTC; every run rebuilds all four tables from the full exports.

**Not here:** URLhaus, MalwareBazaar and ThreatFox, abuse.ch's larger platforms. The same terms
make them available for not-for-profit use only and forbid copies and derivative works of their
data without abuse.ch's consent (section 7.3), so they cannot be republished.

## Tables

| Table | Rows | Description |
|---|---|---|
| `abuse_ch_ssl_certificates` | 11.4 K | One per blacklisted certificate: when SSLBL listed it, its SHA-1, and the malware family |
| `abuse_ch_feodo_c2` | 8.0 K | One per C2 server (IP and port) Feodo Tracker followed: first seen, last seen online, family |
| `abuse_ch_ja3_fingerprints` | 97 | JA3 TLS client fingerprints of malware, with first and last sighting |
| `abuse_ch_yara_rules` | 2.1 K | One per YARAhub rule: name, tags, imports, author, licence, TLP, all meta pairs, full source |
| `abuse_ch_files` | 4 per build | The load ledger: each export's "Last updated", size, announced and loaded row counts |

## Reading it

**Two of the four lists are frozen.** Feodo Tracker's list has not changed since 2026-03-04 and
only 104 of its servers were first seen after 2023; the JA3 list was last updated on 2021-08-03,
with sightings from 2017-07 to 2021-08. Both are history, not a blocklist. SSLBL and YARAhub are live.

**SSLBL's `malware` is the listing reason without " C&C".** The raw reason is kept in `reason`.
"Malware" by itself is SSLBL's label for a C&C server it could not attribute to a family.

**A Feodo `last_online` of NULL means never confirmed online**, not "still online"; the `status`
column is the tracker's state at the time the list froze.

**A YARA file can hold several rules.** `file` is the `.yar` file in the archive and `rule_index`
its position; helper rules (often `private`, see `modifiers`) inherit their file's licence. `date`
is the author's own meta value and is not always a date. The meta keys YARAhub requires are pulled
out into columns; `meta` keeps every pair in order, including those.

## Example queries

See [queries/](queries/): certificates by family, the blacklist year by year, how long each
family's C2 servers lived, rule licences, and what the rules are written to catch.
