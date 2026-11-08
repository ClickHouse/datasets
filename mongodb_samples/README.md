# MongoDB sample databases — the seven Atlas samples, as relational tables

The seven sample databases MongoDB ships with Atlas — Airbnb listings, a movie catalogue with ratings
and comments, bank accounts and transactions, shipwrecks, restaurant inspections, weather readings and
a supply-order log — as one table of JSON documents.

They are teaching datasets rather than large ones: half a million documents in total, and the point of
having them here is that they are the documents everybody writing a MongoDB tutorial has already seen,
kept in their original shape so a query written against Mongo translates directly.

- Source: the Atlas sample data. The official distribution is a `mongorestore` archive, which needs
  `mongorestore` to open, so this loads a JSON mirror of the same collections:
  https://github.com/neelabalan/mongodb-sample-dataset
- Updates: none (static)
- License: the sample data is published by MongoDB for use with Atlas

## Tables

| Table | Rows | Description |
|---|---|---|
| `mongodb_samples` | ~500 k | `database`, `collection` and the document itself as `data JSON` |

MongoDB's extended JSON keeps types as wrapper objects — `{"$oid": …}`, `{"$numberInt": …}`,
`{"$date": …}` — and they survive the load intact, which is what makes this a faithful copy rather than
a flattened approximation. Read through them the way the documents are written:

```sql
SELECT data.title::String, data.imdb.rating::Float64
FROM mongodb_samples WHERE collection = 'movies';
```

A wrapper object is a path, not a value, so reach through it rather than at it — `data._id` reads as
nothing at all, and the id is at `data._id.$oid`:

```sql
SELECT data.`_id`.`$oid`::String AS id, data.name::String
FROM mongodb_samples WHERE collection = 'users' LIMIT 5;
```

## Attach

```sql
-- the whole collection (see the top-level README for the disk configuration)
ATTACH DATABASE datasets UUID 'e053c139-f7b8-4c82-acb7-6b259c5b19e8' ENGINE = Atomic
SETTINGS disk = 'datasets', lazy_load_tables = true;
```

or a single table with `./attach.sh table mongodb_samples`.

## Example queries

See [`queries/`](queries/).
