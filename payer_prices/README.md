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

## Licence

The rule requires the files to be public and free to access without conditions; no insurer page
we read states a licence or restricts reuse. They are published here as facts.

## The next phases

The rate files are tens of terabytes of gzipped JSON a month per large insurer (43× larger
uncompressed) and need a compiled streaming parser and a fleet of machines; they will be added as
`payer_prices_rates` (one row per negotiated price) and `payer_prices_providers` (the provider
groups — every NPI and TIN — a price applies to), edition by edition, starting with the small
insurers. The plan is in the pull request that added this dataset.
