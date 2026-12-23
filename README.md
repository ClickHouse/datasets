# Datasets for research and testing in ClickHouse

Public example datasets, shared and continuously updated in ClickHouse.

Every dataset is one or a few MergeTree tables stored on Cloudflare R2. Anyone can attach a single table, or the whole collection as a database, to their own ClickHouse server and query it in place: there is nothing to download or import, and the tables follow the source data as it is updated.

This repository holds, for each dataset, its description, the table definitions to attach, example queries, and the scripts that populate, update, and monitor it.

The datasets can also be browsed and queried without installing anything at [trillionrows.com](https://trillionrows.com/).

## Attaching the data

You need ClickHouse 26.11 or newer. It does not require any additional setup.

**The whole collection as a database** ([attach-database.sql](infra/reader/attach-database.sql)):

```sql
ATTACH DATABASE datasets UUID 'e053c139-f7b8-4c82-acb7-6b259c5b19e8' ENGINE = Atomic
SETTINGS disk = disk(type = 's3_plain_rewritable',
                     endpoint = 'https://data.clickhouse.com/public-datasets/db/',
                     no_sign_request = true, readonly = true,
                     use_adaptive_timeouts = false, request_timeout_ms = 10000),
         lazy_load_tables = true;

SELECT count() FROM datasets.menus_menu_item_denorm;
```

That disk holds only the database's metadata: one small object per table. Each table inside it carries its own disk, pointing at that dataset's own prefix, so `lazy_load_tables` means attaching the database opens nothing else: a dataset's storage is read when one of its tables is first queried, and never for the datasets you do not touch. Attaching all 1,800 tables takes about three seconds.

To put a local cache in front of the whole collection, as play.clickhouse.com does, use [`infra/reader/attach-cached.sh`](infra/reader/attach-cached.sh).

Tables *added* to the collection after your server started are found by dropping the disk's metadata cache and re-attaching the database, which is cheap because that disk holds nothing but metadata:

```sql
DETACH DATABASE datasets;
SELECT name FROM system.disks WHERE path = 'db/';  -- __tmp_internal_6740253206599577...
SYSTEM DROP DISK METADATA CACHE '__tmp_internal_6740253206599577...';
ATTACH DATABASE datasets UUID '...' ENGINE = Atomic SETTINGS disk = disk(...), lazy_load_tables = true;
```

Restarting the server does the same thing with less ceremony.

The same data can be attached by any number of readers at the same time; only the writer machine of this project writes to the bucket.

## Datasets

Each dataset is a directory of this repository, with its own `README.md`. The list, with descriptions, sizes, and the time of the last update, is at [trillionrows.com](https://trillionrows.com/).

## Documentation

[docs.md](docs.md) describes how the data is stored and refreshed, full-text search, the layout of the bucket and of
this repository, how to run the scripts, and how to add a dataset.

## License

The contents of this repository (scripts, table definitions, queries, documentation) are licensed under the
[Creative Commons Attribution-NonCommercial-ShareAlike 4.0 International](LICENSE) license (CC BY-NC-SA 4.0),
the same as [adsb.exposed](https://github.com/ClickHouse/adsb.exposed). The data itself belongs to its
original publishers and is redistributed under each dataset's own license, stated in its README.

## Sources

The initial collection comes from the ClickHouse [example datasets](https://clickhouse.com/docs/getting-started/example-datasets),
and the datasets behind [adsb.exposed](https://adsb.exposed/) ([source](https://github.com/ClickHouse/adsb.exposed)). Licenses are
per dataset; see each README.
