# Photos — 217 million geotagged Flickr photos, with tags and every size's URL

217 million geotagged Flickr photos: position, title, description, tags, the URLs of every size Flickr
generated, and how many views, favourites and comments each one got. This is the dataset behind the
*Photos* layer of [adsb.exposed](https://adsb.exposed/?dataset=Photos), with the same Web Mercator
columns and Morton-ordered key, so a map tile is a short range scan and the thumbnails of an area come
back in milliseconds.

- Source: https://huggingface.co/datasets/bigdata-pw/Flickr (ODC-By v1.0)
- Updates: none (static)

## The source is gated

**`populate` has never been run.** The Hugging Face repository answers `401` to every anonymous request,
including the datasets server, which reports it as "private or gated". Loading it needs `HF_TOKEN` from
an account that has accepted the dataset's terms:

```bash
HF_TOKEN=hf_... lib/run.sh photos populate
```

The loader discovers the Parquet files from the repository at run time rather than hardcoding a layout,
and selects columns by name, so a source column that is named differently fails loudly instead of
shifting the schema silently. The table definition matches the one adsb.exposed serves, column for
column. Until someone with access runs it, treat both as unverified.

## Tables

| Table | Rows | Description |
|---|---|---|
| `photos` | 217 M | one photo: `id`, `owner`, `url_<size>`/`width_<size>`/`height_<size>` for Flickr's seventeen sizes, `sizes` listing the ones that exist, `title`, `description`, `tags`, `machine_tags`, `lat`/`lon`, `datetaken`, `count_views`, `count_faves`, `count_comments`, `license` |

`sizes` is the list of size suffixes a photo actually has, so `has(sizes, 'k')` is the test for whether
`url_k` (the 1024 px version) is usable — that is how the map decides which photos it can show.

## Attach

```sql
-- the whole collection (see the top-level README for the disk configuration)
ATTACH DATABASE datasets UUID 'e053c139-f7b8-4c82-acb7-6b259c5b19e8' ENGINE = Atomic
SETTINGS disk = 'datasets', lazy_load_tables = true;
```

or a single table with `./attach.sh table photos photos`.

## Example queries

See [`queries/`](queries/).
