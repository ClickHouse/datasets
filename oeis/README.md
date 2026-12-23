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
| `oeis_bfiles` | ~1.2 billion | the b-files: every term OEIS publishes, not just the ~60 on screen |
| `oeis_bfiles_files` | ~221,000 | the b-file ledger: which version of each file is loaded |
| `oeis_bfiles_loaded` | ~400 | the same summed up per thousand sequences |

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

## The b-files: the rest of the encyclopedia

An entry stores its terms in three lines (`%S`, `%T`, `%U`) capped at about 260 characters,
because the format was designed for 80-column terminals in the 1970s. For A000040, the primes,
that is **58 terms**. The b-file `b000040.txt` has **10,000**.

**About 221,000 of the 403,000 sequences have one, 29 GB between them** — about a hundred times the
terms in the entries themselves. They live in `oeis_bfiles`.

### Which table should I use?

If the sequence has a b-file, `oeis_bfiles`: it is a **strict superset** of `oeis` for that
sequence — same indices, same values, more of them. If it does not, `oeis` is all there is.

```sql
-- All the terms of a sequence, whichever table has them.
SELECT n, value_str FROM datasets.oeis_bfiles WHERE a_number = 45
UNION DISTINCT
SELECT n, value_str FROM datasets.oeis WHERE a_number = 45
  AND a_number NOT IN (SELECT a_number FROM datasets.oeis_bfiles);
```

The monitor asserts the two **agree exactly everywhere they overlap**, and that the b-files
genuinely extend the entries rather than repeating them. Without those two checks there would be
no reason to trust a query that picks between the tables.

### Why it is a crawl, and why it took weeks

There is **no bulk download** for the b-files. The git export carries only Git LFS pointers, and
`git lfs fetch` against `oeis.org` enumerated for ten minutes without transferring a single
object. So every file is an HTTP request to a server run by a volunteer
foundation — and that server states its terms:

```
User-Agent: *
Crawl-Delay: 10
```

**Ten seconds between requests**, in total rather than per connection. For 218,086 files that is
**twenty-five days** of crawling. The first full pass finished on 2026-12-10.

That is not a problem engineered around. It is the price of the data, set by the people who pay
for the server. The concurrency is **fixed at one in the library** and cannot be configured up,
and the delay is read from `robots.txt` at run time so it follows the Foundation's wishes rather
than this loader's assumptions. `OEIS_BFILE_PAUSE` can only raise it.

> **This was learned the hard way.** The first version ran two workers a third of a second apart
> — sixty times faster than permitted — and `oeis.org` answered with HTTP 429. Worse, it treated
> the 429 as "file unavailable" and skipped it. A rate limit is now a reason to wait and retry,
> and a file is recorded only once its terms are in the table.

### Keeping them current

Every b-file in the git export has an LFS pointer with the file's **SHA-256**. `oeis_bfiles_files`
records the hash of the version that is loaded, so comparing the two says which b-files are new,
changed or withdrawn without asking `oeis.org` anything. `oeis/bfiles/run.sh` does that every day
after the entries are reloaded: about sixty files, about ten minutes. It writes only the terms
that differ.

The hash also decides whether a download is complete. The pointer states a size too, but some of
those are wrong: A369233 is listed at 280,670 bytes and is 3,939, with the right hash.

For a sequence without a b-file `oeis.org` generates one from the entry and says so in its first
line. Those are not loaded, because `oeis` already has the same terms.

## Loading

```
oeis/populate/run.sh       # the entries: one 207 MB tarball, a few minutes
oeis/bfiles/run.sh         # the b-files: whatever is new or changed; weeks on an empty table
```

The export is a complete snapshot regenerated daily, so for the entries there is nothing
incremental to do: all three tables are replaced whole on every run. The loader refuses to replace them if the
conversion yields fewer than 300,000 sequences or 10 million terms — the encyclopedia does not
shrink, so a short parse is a parse that has stopped understanding the format.

## Credits

[`10_uninteresting_numbers.sql`](queries/10_uninteresting_numbers.sql) and
[`11_the_extremes.sql`](queries/11_the_extremes.sql) reproduce the questions asked by Ben
Wiederhake's [OEIS fun facts](https://benwiederhake.github.io/oeis-funfacts/), which is where
the first uninteresting number and the rest of these records come from. Every figure in both
queries agrees with his, bar the count of the most common term, where this snapshot is a few
days behind his.

[`12_uninteresting_with_the_bfiles.sql`](queries/12_uninteresting_with_the_bfiles.sql) is the
part his page cannot ask, because it works from the `stripped` file and the b-files are 265
million terms rather than 18 million. Counting them, the first uninteresting number is not
20,990 but **500,753**, and of the first million integers the number missing from the
encyclopedia falls from 670,804 to 3,824.
