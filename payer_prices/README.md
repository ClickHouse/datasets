# payer_prices — what US health insurers have agreed to pay, starting with the map of it

Since July 2022 every US health insurer and self-insured employer plan has had to publish,
monthly, machine-readable files of the rates it has negotiated with every doctor, hospital and
facility in its networks, and of what it has actually paid out-of-network — the Transparency in
Coverage rule ([45 CFR 147.212](https://www.ecfr.gov/current/title-45/subtitle-A/subchapter-B/part-147/section-147.212)).
It is the same information as [`hospital_prices`](../hospital_prices/README.md) seen from the
insurer's side, for every provider rather than for hospitals, and it is enormous: in November 2026
UnitedHealthcare alone listed 7,547 in-network files totalling 96.6 TB compressed.

**This is phase 1: the indexes.** Insurers publish "tables of contents" naming every plan and the
files that price it; this dataset collects every one of them, every month, in full, and catalogues
the rate files they point to with their sizes. The rate files themselves are the next phases (see
below). The indexes are collected first because they are cheap and because they disappear: Anthem
keeps only the current month online, and from April 2027 the rule moves to quarterly files per
provider network, so the plan-level indexes of the years before exist only where someone kept them.

## Sources

| source | Insurer | How the edition is found | Edition date |
|---|---|---|---|
| `uhc` | UnitedHealthcare | one JSON API listing every blob with its size; ~69,000 index files a month | the 1st |
| `anthem` | Elevance / Anthem | one gzipped index for everything, 11.5 GB | the 1st |
| `aetna_alicsi`, `aetna_alicfi`, `aetna_asa` | Aetna / CVS | `latest_metadata.json` per brand on HealthSparq — Aetna's own format | the 5th |
| `cigna` | Cigna, plus HealthPartners, MVP, Priority Health and Sagamore | `latest.json` → a zip of five indexes | the 1st |
| `hcsc_illinois`, `_texas`, `_oklahoma`, `_new_mexico`, `_montana` | Blue Cross Blue Shield (HCSC) | one index per state | the 20th |
| `centene` | Ambetter, Health Net, Fidelis, QualChoice | the indexes linked from centene.com | ~the 27th |

Not yet collected: **Humana** (its file browser is behind a bot wall), **Kaiser Permanente** (its
links go through a single sign-on hop), **Molina**, and the long tail of Blue Cross Blue Shield
plans, third-party administrators and rental networks. Each is a discovery function in `lib.sh`
away once its publication point is found and reachable.

## Tables

| Table | One row per |
|---|---|
| `payer_prices_indexes` | index document per source and edition — its header, size, hash, and where the original is kept |
| `payer_prices_toc` | file per reporting structure per index: which in-network and allowed amounts files a structure points to |
| `payer_prices_plans` | plan per reporting structure — join to `payer_prices_toc` on `(source, edition, index_id, structure)` |
| `payer_prices_files` | distinct rate file per source and edition, how many structures reference it, and its size |

Every edition is a full snapshot. A copy of every document as downloaded is kept in the bucket at
`raw/payer_prices/<source>/<edition>.tar.zst`.

## Things to know

- **One file prices many plans, and one plan many files.** Cigna's November 2026 indexes list
  151,848 file references to 1,507 distinct files. Count files with `uniqExact(file_key)`, not rows.
- **`file_key` is the file; `file_url` may expire.** Anthem's and Cigna's links are signed;
  Anthem's signatures last about a month. The key is the URL without its query string.
- **Plan identifiers are as written.** `plan_id_type` is `EIN`, `ein`, `HIOS` or `hios` depending on
  the insurer; an EIN is the employer's, a HIOS id a marketplace plan's.
- **Sizes are compressed, as served**, from the insurer's listing where it has one and from a HEAD
  request otherwise. A file that answered a HEAD with an error has no size and its `http_status`.

## License

The rule requires the files to be public and free to access without conditions; no insurer page
we read states a license or restricts reuse. They are published here as facts.

## The rates (phase 2)

The in-network rate files themselves, loaded edition by edition, one row per negotiated price:

| Table | One row per |
|---|---|
| `payer_prices_rate_files` | rate file loaded per source and edition — its header, size, hash and row counts |
| `payer_prices_items` | `in_network` element: a billing code, its name, and the arrangement it is negotiated under |
| `payer_prices_rates` | negotiated price: the item, the provider groups it applies to, the rate and its terms |
| `payer_prices_providers` | provider group: its NPIs and the TIN they bill under |

Loaded now: **Centene and Cigna**, every in-network file of every edition. The others are a
matter of capacity, not of code — the same loader takes any source in `PP_RATE_SOURCES`:
HCSC's files are about 0.6 TB a month gzipped, Aetna's 14 TB, UnitedHealthcare's 97 TB, and a row
here costs about 7.6 bytes compressed (measured on Cigna's 480 million). The large insurers need
a fleet of machines and are the next phase.

Some links in the insurers' own indexes go nowhere: a file that answers 403, 404 or 410, or one on
a host that does not exist (Centene's 2026-12 index points a QualChoice file at `test.com`). Such a
file has a `payer_prices_rate_files` row with no prices and the reason in `error`, and is not
retried:

```sql
SELECT source, edition, file_key, error FROM payer_prices_rate_files WHERE error != ''
```

The files are read by `tic2tsv.c`, a streaming parser in C compiled on first use: no file is held
whole, a 1.75 GB download that is 41 GB of JSON loads in about six minutes, and it keeps what the
CMS schema does not name in `extra` rather than dropping it.

**What a price costs, across insurers.** Find the items by code, then their rates through the
primary key:

```sql
SELECT f.source, f.file_name, i.name, r.negotiated_type, r.negotiated_rate, r.billing_class
FROM payer_prices_rates AS r
INNER JOIN payer_prices_items AS i USING (file_id, item)
INNER JOIN payer_prices_rate_files AS f USING (file_id)
WHERE (r.file_id, r.item) IN (
    SELECT file_id, item FROM payer_prices_items
    WHERE billing_code_type = 'CPT' AND billing_code = '99213')
LIMIT 100;
```

**Per provider.** A price is stored once for all the providers it covers. To see it per NPI,
expand its provider groups:

```sql
SELECT r.negotiated_rate, p.tin_value, npi
FROM payer_prices_rates AS r
ARRAY JOIN r.provider_groups AS gid
INNER JOIN payer_prices_providers AS p ON p.file_id = r.file_id AND p.provider_group_id = gid
ARRAY JOIN p.npi AS npi
WHERE r.file_id = <file_id> AND r.item = <item>;
```

Things to know:

- **`negotiated_type` says what `negotiated_rate` is**: dollars for `negotiated`, `fee schedule` and
  `derived`, a percentage of billed charges for `percentage`, a daily amount for `per diem`.
- **Some insurers write the same rate many times.** UnitedHealthcare's files for different
  employers differ only in their header; each is loaded as a file of that edition.
- **A provider reference can point elsewhere.** A few insurers put the provider groups in separate
  files; those references have `location` set and no NPIs, and the files are not fetched yet.
