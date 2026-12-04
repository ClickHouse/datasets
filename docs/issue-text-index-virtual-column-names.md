# EXPLAIN shows a text-index search as an opaque hashed column, so a query that uses the index looks as if it does not

## Summary

When a full-text predicate is answered from a text index (`query_plan_direct_read_from_text_index`,
on by default), the planner replaces it with a virtual column. That column's internal name is
what `EXPLAIN` prints in place of the predicate:

```
Prewhere filter column:  position(lower(text), 'columnar database') > 0
    AND __text_index_text_text_hasAllTokens_4a4bb5266ec09bf4967c8f553a9fe579
    AND __topKFilter(date)
```

The name is `__text_index_<index name>_<function>_<hash of the arguments>`. Three things about it
are a problem.

1. **The search terms are gone.** `hasAllTokens(text, 'columnar database')` turns into
   `hasAllTokens_4a4bb5266ec09bf4967c8f553a9fe579`. With two searches on the same index, the
   plan cannot tell you which hash is which term. The hash depends only on the arguments: the
   same `'columnar database'` gives the same `4a4bb526…` on an unrelated table with a
   differently named index.
2. **It reads as a sign the index is not used.** The original function call disappears, an
   unfamiliar `__`-prefixed identifier takes its place, and the plan never says "answered from
   the text index". A user who saw this on a slow query concluded the index was ignored. In
   fact it was used: `EXPLAIN indexes = 1` showed it keeping 87,809 of 1,376,064 granules. The
   slowness was elsewhere (see below), but nothing in the plan pointed there.
3. **The column name is not what users see in the plan.** The `__text_index_` prefix and the
   hash are an internal identifier. It concatenates the index name with the function name, so
   a common naming style reads badly. In this collection, text indexes are named
   `<column>_text`, so the index on column `text` is `text_text`. The result is
   `__text_index_text_text_hasAllTokens_…`, which has "text" three times. Our naming causes two
   of the three, but the plan should not depend on how the index name happens to combine with
   a prefix.

None of this is a correctness bug, because the results are right. It is a usability bug in how
the plan is displayed.

## Reproduction

ClickHouse 26.12.1.1286, `clickhouse local`:

```sql
CREATE TABLE docs (id UInt64, body String,
    INDEX body_idx(body) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(body)))
ENGINE = MergeTree ORDER BY id SETTINGS index_granularity = 128;

INSERT INTO docs SELECT number,
    if(number % 1000 = 0, 'A Columnar Database page', 'something else entirely')
FROM numbers(100000);

EXPLAIN actions = 1
SELECT id FROM docs
WHERE hasAllTokens(body, 'columnar database') AND hasAnyTokens(body, ['page', 'site']);
```

```
ReadFromMergeTree (default.docs)
   ...
   Prewhere filter column:  __text_index_body_idx_hasAnyTokens_2d1f550ee13552aea28678ad48a8120e
       AND __text_index_body_idx_hasAllTokens_4a4bb5266ec09bf4967c8f553a9fe579
```

Neither search term appears anywhere in the output.

## What would help

Show the predicate and say where it was evaluated. For example:

```
Prewhere filter column:  hasAnyTokens(body, ['page', 'site']) AND hasAllTokens(body, 'columnar database')
Text index direct read:  body_idx: hasAnyTokens(body, ['page', 'site']), hasAllTokens(body, 'columnar database')
```

If the internal column has to appear, give it a readable alias, such as
`hasAllTokens(body, 'columnar database') [text index body_idx]`. Keep the hash for internal use
only.

## The slow query, for context

The query that prompted this ran on the `fineweb` table, which held 4.37 billion pages at the
time:

```sql
SELECT domain, url, date FROM fineweb
WHERE hasAllTokens(text, 'columnar database') AND position(lower(text), 'columnar database') > 0
ORDER BY date DESC LIMIT 20;
```

The table is on object storage (R2). Here is where the time went:

| variant | time | S3 GETs |
|---|---|---|
| `count()` with `hasAllTokens` only (answered from the index alone; 71,016 matches) | 17 s | 128 |
| `hasAllTokens` + `ORDER BY date DESC LIMIT 20` | > 600 s (timeout) | 6,662 at the timeout |
| `hasAllTokens` + `position()` + `LIMIT 20`, no `ORDER BY` | 21 s | 890 |

The index matched 71,016 pages in 87,809 granules, close to one match per granule. Sorting every
match by date means reading `date` from all of those granules, as scattered ranges on object
storage. Without the sort, the read stops at the 20th match. This is the expected cost of a
global sort over a non-selective search. The plan did not show it, though, and the hashed
column drew attention away from it.
