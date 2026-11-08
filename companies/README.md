# Companies — seventeen million of them, as they looked at the end of 2023

Seventeen million companies as they looked at the end of 2023: name, website domain, industry,
headcount band, legal type, founding year, head-office city and country. It is a business directory
big enough to be useful for joins — resolve a domain to a company, weight a sample by headcount, or
ask what an industry looks like in one country versus another.

- Source: BigPicture's free company dataset, 2023 Q4, published by BigPicture at
  https://huggingface.co/datasets/bigpictureio/companies-2023-q4-sm
- Documentation: https://docs.bigpicture.io/docs/free-datasets/companies/
- Updates: none. BigPicture was acquired in 2025 and the free dataset stopped at 2023 Q4.
- License: [ODC-BY 1.0](https://opendatacommons.org/licenses/by/1-0/) — redistribution with
  attribution to BigPicture

BigPicture's own download requires an account; the Hugging Face copy above is BigPicture's, is
ungated, and carries the same licence, so that is what the loader fetches.

## Tables

| Table | Rows | Description |
|---|---|---|
| `companies` | ~17 M | one company: `handle` (the tail of its LinkedIn URL), `name`, `website`, `industry`, `size`, `type`, `founded`, `city`, `state`, `country_code` |

Ordered by `(country_code, industry, handle)`, which is how the useful slices are cut.

## What it is and is not

The rows are assembled from public company profiles, mostly LinkedIn's, so the dataset inherits their
shape: the taxonomy in `industry` is LinkedIn's, `size` is a band rather than a number, and coverage
follows LinkedIn's own geography rather than the world's — see
[`queries/01_by_country.sql`](queries/01_by_country.sql).

The upstream documentation is explicit that it is a raw source dataset, and it shows:

- `website` is a bare domain that may not resolve, may redirect to an acquirer, or may be a free email
  provider or a shared host. [`queries/05_domain_shape.sql`](queries/05_domain_shape.sql) finds those
  by looking for domains claimed by many companies.
- `founded` is self-reported. The loader keeps 1000–2023 and zeroes the rest; round decades are
  visibly over-reported, and a handful of medieval dates are real.
- `city` and `state` are free text, not codes.
- Nothing is deduplicated upstream, though `handle` itself is unique.

## Attach

```sql
-- the whole collection (see the top-level README for the disk configuration)
ATTACH DATABASE datasets UUID 'e053c139-f7b8-4c82-acb7-6b259c5b19e8' ENGINE = Atomic
SETTINGS disk = 'datasets', lazy_load_tables = true;
```

or a single table with `./attach.sh table companies`.

## Example queries

See [`queries/`](queries/).
