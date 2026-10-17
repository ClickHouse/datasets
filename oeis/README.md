# OEIS — the Online Encyclopedia of Integer Sequences

Every integer sequence anyone has bothered to write down: 400,379 of them, 17.8 million terms,
one row per term.

- Source: [OEIS](https://oeis.org/), via the OEIS Foundation's [git export](https://github.com/oeis/oeisdata)
- Coverage: the complete database, regenerated daily
- Updates: daily
- License: **CC BY-SA 4.0**, © the [OEIS Foundation](https://oeisf.org/)

## Tables

| Table | Rows | Description |
|---|---|---|
| `oeis` | 17,807,561 | one term: sequence, index, value |
| `oeis_sequences` | 400,379 | one sequence: name, offset, term count, author |
| `oeis_keywords` | 683,649 | one keyword of one sequence |

## Why this one

Neil Sloane started collecting integer sequences on punched cards in 1964. Sixty years on, the
OEIS is the reference work of its field — if a sequence of integers has ever appeared in a paper,
this is where you find out what it was and who else has met it.

```sql
-- The thing the OEIS is actually for: you have some numbers and want to know what they are.
SELECT concat('A', leftPad(toString(a_number), 6, '0')) AS id, head
FROM (
    SELECT a_number, arraySlice(groupArray(value_str), 1, 6) AS head
    FROM (SELECT a_number, n, value_str FROM datasets.oeis ORDER BY a_number, n)
    GROUP BY a_number
)
WHERE head = ['1', '1', '2', '5', '14', '42'];
```

More in [`queries/`](queries/): the keyword vocabulary, how fast sequences grow, the terms no
integer type can hold, and the `core` sequences with their first few terms.

## Two value columns, because the numbers outgrow every integer type

| column | type | always correct? |
|---|---|---|
| `value` | `Nullable(Int256)` | only when the term fits — **NULL** when it does not |
| `value_str` | `String` | **yes** |

Of the 17,807,561 terms, **17,805,555 fit in an `Int256` and 2,006 do not**. The longest term has
**285 digits**. `Int256` reaches ±5.79 × 10⁷⁶, so the first casualty is the ninth Fermat number,
2²⁵⁶ + 1 — one past the maximum.

Use `value` for arithmetic and `value_str` for anything that must never be wrong: equality,
prefix matching, display. A `NULL` in `value` means **too large**, not missing; `value_str` is
populated for every single row.

The test is by **value, not digit count**. `Int256` holds every 76-digit number and only some
77-digit ones, so counting digits would wrongly reject about a thousand terms that fit perfectly
well.

## Flat, not nested

The source publishes a sequence as one line of comma-separated terms, and every tool that has
loaded it has made an array column. This is a row per term instead, which makes "the 40th term of
every sequence" an ordinary `WHERE`, lets the sort key do the work, and means reading one term of
one sequence touches one granule rather than an entire array.

`oeis_keywords` is flat for the same reason: `WHERE keyword = 'core'` on a sorted column beats
`has(keywords, 'core')`.

## `n` is the sequence's index, not the row's position

This is the reason the loader reads the git export rather than the much smaller `stripped.gz`.

A sequence has an **offset**: the index of its first term. A000040 is 1-indexed because there is
no zeroth prime; A000004 starts at 0; a few sequences start negative. `stripped.gz` and
`names.gz` are convenient and carry no offset at all, so the only honest index they support is
"position in the list" — which is not `n`, and would silently make every sequence 0-indexed.

The git export has the `%O` line, so `n` is the real thing, and `oeis_sequences.offset_first`
records it. The monitor asserts that every sequence's first row sits at its declared offset and
that the indices run consecutively from there.

## A-numbers are stored as integers

`a_number` is `40`, not `'A000040'` — it sorts, joins and compresses as one number. Format it
back with:

```sql
concat('A', leftPad(toString(a_number), 6, '0'))
```

## What is not here: the b-files

Many entries have a **b-file** extending them from the ~45 terms the entry itself shows to
thousands. The git export references them but keeps their contents in Git LFS, excluded from a
clone by default and running to many gigabytes on the OEIS Foundation's own servers. Fetching
400,000 of them individually is not a thing to do to a volunteer-funded project.

So this holds the terms the entries publish — 44.5 per sequence on average. For more terms of a
particular sequence, fetch its b-file from `oeis.org` directly.

## Loading

```
oeis/populate/run.sh       # one 207 MB tarball, a few minutes
```

The export is a complete snapshot regenerated daily, so there is nothing incremental to do: all
three tables are replaced whole on every run. The loader refuses to replace them if the
conversion yields fewer than 300,000 sequences or 10 million terms — the encyclopedia does not
shrink, so a short parse is a parse that has stopped understanding the format.
