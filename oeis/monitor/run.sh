#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows oeis 17000000
assert_min_rows oeis_sequences 390000
assert_min_rows oeis_keywords 600000

# The three tables are one snapshot and must describe the same encyclopedia. A sequence with
# terms but no entry, or an entry claiming more terms than were loaded, means the converter read
# part of the export and not the rest.
assert_query "every sequence with terms has an entry" "
    SELECT count() = 0 FROM (
        SELECT DISTINCT a_number FROM \`$DB\`.oeis
        EXCEPT SELECT a_number FROM \`$DB\`.oeis_sequences)"
assert_query "every keyword belongs to a sequence that exists" "
    SELECT count() = 0 FROM (
        SELECT DISTINCT a_number FROM \`$DB\`.oeis_keywords
        EXCEPT SELECT a_number FROM \`$DB\`.oeis_sequences)"
assert_query "the entry's term count matches the terms loaded" "
    WITH counted AS (SELECT a_number, count() AS n FROM \`$DB\`.oeis GROUP BY a_number)
    SELECT countIf(s.terms != c.n) = 0
    FROM \`$DB\`.oeis_sequences s INNER JOIN counted c ON c.a_number = s.a_number"
assert_unique oeis "a_number, n" "a term appears once"

# The two value columns. value_str is always present and exact; value is the same number when it
# fits in 256 bits and NULL when it does not. Both halves of that have to hold, or one of the
# columns is quietly lying.
assert_query "every term has an exact string" "
    SELECT countIf(value_str = '') = 0 FROM \`$DB\`.oeis"
assert_query "a term that fits agrees with its string" "
    SELECT countIf(toString(value) != value_str) = 0
    FROM \`$DB\`.oeis WHERE value IS NOT NULL"
# NULL means too big, not missing. Every NULL must be a number that genuinely overflows an
# Int256 - which, checked against the type's own bounds, means more than 77 digits or a 77-digit
# value above the maximum.
assert_query "every NULL is a number too large for an Int256" "
    SELECT countIf(length(replaceAll(value_str, '-', '')) < 77) = 0
    FROM \`$DB\`.oeis WHERE value IS NULL"
assert_query "the terms that overflow are a tiny minority, and there are some" "
    SELECT countIf(value IS NULL) BETWEEN 100 AND 100000
       AND countIf(value IS NULL) / count() < 0.001
    FROM \`$DB\`.oeis"
assert_query "every string is a signed integer and nothing else" "
    SELECT countIf(NOT match(value_str, '^-?[0-9]+\$')) = 0 FROM \`$DB\`.oeis"

# The index is the sequence's own n, taken from the entry's offset rather than from the row's
# position. So the first term of a sequence must sit at its declared offset, and the terms must
# run consecutively from there.
assert_query "each sequence starts at its declared offset" "
    WITH firsts AS (SELECT a_number, min(n) AS first_n FROM \`$DB\`.oeis GROUP BY a_number)
    SELECT countIf(f.first_n != s.offset_first) = 0
    FROM firsts f INNER JOIN \`$DB\`.oeis_sequences s ON s.a_number = f.a_number"
# `count() AS n` would collide with the column called n and ClickHouse reads it as an aggregate
# inside an aggregate, so the alias has to be something else.
assert_query "the indices of a sequence are consecutive" "
    WITH spans AS (SELECT a_number, max(n) - min(n) + 1 AS span, count() AS terms
                   FROM \`$DB\`.oeis GROUP BY a_number)
    SELECT countIf(span != terms) = 0 FROM spans"
# Most sequences are indexed from 0 or 1, and a handful start negative - which is why n is
# signed. Both facts asserted, because a loader that used the row's position would make every
# offset 0 and look perfectly tidy.
assert_query "offsets are mostly 0 or 1, and some are negative" "
    SELECT countIf(offset_first IN (0, 1)) / count() > 0.9
       AND countIf(offset_first < 0) > 0
    FROM \`$DB\`.oeis_sequences"

# Spot checks against mathematics, which is the one source that cannot drift.
assert_query "A000040 is the primes" "
    SELECT groupArray(value_str) = ['2','3','5','7','11','13','17','19','23','29']
    FROM (SELECT value_str FROM \`$DB\`.oeis WHERE a_number = 40 ORDER BY n LIMIT 10)"
assert_query "A000045 is the Fibonacci numbers, starting at zero" "
    SELECT groupArray(value_str) = ['0','1','1','2','3','5','8','13','21','34']
    FROM (SELECT value_str FROM \`$DB\`.oeis WHERE a_number = 45 ORDER BY n LIMIT 10)"
# a(n) = n * a(n-1), checked across every factorial that fits an Int256 - which is 0! through
# 57!, after which they stop fitting. lagInFrame rather than neighbor(), which is deprecated.
assert_query "A000142 is the factorials, and they are computed correctly" "
    SELECT countIf(value != prev * n) = 0
    FROM (SELECT n, value,
                 lagInFrame(value) OVER (ORDER BY n ASC ROWS BETWEEN 1 PRECEDING AND CURRENT ROW) AS prev
          FROM \`$DB\`.oeis WHERE a_number = 142 AND value IS NOT NULL)
    WHERE n >= 1"
# A000215 is the Fermat numbers, 2^(2^n)+1. Its ninth term is 2^256+1, which is the first term
# in the whole encyclopedia that this collection cannot put in an Int256 - a useful canary for
# the NULL path being real rather than theoretical.
assert_query "the Fermat numbers overflow exactly where they should" "
    SELECT countIf(value IS NULL AND n < 8) = 0 AND countIf(value IS NULL AND n >= 8) > 0
    FROM \`$DB\`.oeis WHERE a_number = 215"

assert_query "the core sequences are there" "
    SELECT count() BETWEEN 100 AND 400 FROM \`$DB\`.oeis_keywords WHERE keyword = 'core'"
assert_query "keywords are short lowercase tags" "
    SELECT countIf(NOT match(keyword, '^[a-z]{3,10}\$')) = 0
    FROM (SELECT DISTINCT keyword FROM \`$DB\`.oeis_keywords)"
assert_query "every sequence has a name" "
    SELECT countIf(name = '') / count() < 0.001 FROM \`$DB\`.oeis_sequences"
assert_query "the A-numbers are dense and start at one" "
    SELECT min(a_number) = 1 AND max(a_number) > 390000 FROM \`$DB\`.oeis_sequences"
# ----------------------------------------------------------------------------------------
# The b-files. Crawled one at a time from oeis.org until 2026-12-10 and kept in step since by
# oeis/bfiles/run.sh, which runs between the daily reload of the entries and this.
# ----------------------------------------------------------------------------------------
if [ "$(ch_query "SELECT count() FROM \`$DB\`.oeis_bfiles_loaded FINAL" 2>/dev/null || echo 0)" != 0 ]; then
    assert_query "the b-file ledger and table agree on how many terms there are" "
        WITH (SELECT sum(terms_loaded) FROM \`$DB\`.oeis_bfiles_loaded FINAL) AS claimed,
             (SELECT count() FROM \`$DB\`.oeis_bfiles) AS actual
        SELECT actual = claimed"
    assert_query "a b-file slice was loaded once" "
        SELECT count() = uniqExact(prefix) FROM \`$DB\`.oeis_bfiles_loaded FINAL"
    assert_query "no slice loaded only part of what it parsed" "
        SELECT countIf(terms_loaded != terms) = 0 FROM \`$DB\`.oeis_bfiles_loaded FINAL"
    assert_unique oeis_bfiles "a_number, n" "a b-file term appears once"
    assert_query "every b-file term has an exact string" "
        SELECT countIf(value_str = '') = 0
           AND countIf(NOT match(value_str, '^-?[0-9]+\$')) = 0
        FROM \`$DB\`.oeis_bfiles"
    assert_query "a b-file term that fits agrees with its string" "
        SELECT countIf(toString(value) != value_str) = 0
        FROM \`$DB\`.oeis_bfiles WHERE value IS NOT NULL"

    # The check that makes the two tables trustworthy together. A b-file is supposed to be a
    # strict superset of the entry's terms: same sequence, same indices, same values, just more
    # of them. Where they overlap they must agree exactly - if they ever disagree, one of the
    # two is stale or the index arithmetic is wrong, and every query that picks between them is
    # quietly wrong too.
    # Held at zero deliberately. It has been broken exactly once, by A273770 term 41: the table
    # had 16 where the entry said 18, and OEIS's own b-file says 18 today - the crawl caught a
    # copy that has since been corrected. One term in 4,603,454 overlapping ones, patched to
    # match the source rather than tolerated, because the value of this check is that it is
    # absolute.
    assert_query "the b-files agree with the entries everywhere they overlap" "
        SELECT countIf(b.value_str != e.value_str) = 0
        FROM \`$DB\`.oeis_bfiles b
        INNER JOIN \`$DB\`.oeis e ON e.a_number = b.a_number AND e.n = b.n"
    # And they really do go further out, which is the entire point of loading them. Held at
    # zero: the two sequences that broke it - A000112 and A327281 - had b-files that OEIS has
    # extended since the crawl, and the missing terms were fetched and inserted rather than
    # tolerated. A b-file shorter than its own entry means one of the two is stale, which is
    # worth knowing about every time rather than once a threshold is crossed.
    assert_query "the b-files extend the entries rather than repeating them" "
        WITH per AS (
            SELECT b.a_number AS a,
                   max(b.n) AS b_max,
                   (SELECT max(n) FROM \`$DB\`.oeis WHERE a_number = b.a_number) AS e_max
            FROM \`$DB\`.oeis_bfiles b GROUP BY b.a_number)
        SELECT countIf(b_max < e_max) = 0 AND avg(b_max - e_max) > 100 FROM per"

    # A b-file reaches much further out than an entry, so it overflows an Int256 far more often -
    # and the NULL path has to be exercised rather than theoretical.
    assert_query "b-file terms overflow an Int256 more often than entry terms do" "
        WITH (SELECT countIf(value IS NULL) / count() FROM \`$DB\`.oeis_bfiles) AS bf,
             (SELECT countIf(value IS NULL) / count() FROM \`$DB\`.oeis) AS entry
        SELECT bf > entry"
    assert_query "every b-file NULL is a number too large for an Int256" "
        SELECT countIf(length(replaceAll(value_str, '-', '')) < 77) = 0
        FROM \`$DB\`.oeis_bfiles WHERE value IS NULL"

    # The file ledger says which version of which b-file is in the table. Every file it claims has
    # to be there and nothing else may be.
    assert_query "the b-file ledger and table hold the same sequences and terms" "
        SELECT count() = 0
        FROM (SELECT a_number, terms FROM \`$DB\`.oeis_bfiles_files FINAL WHERE oid != '') AS l
        FULL JOIN (SELECT a_number, count() AS terms FROM \`$DB\`.oeis_bfiles GROUP BY a_number) AS t
            ON t.a_number = l.a_number
        WHERE l.terms != t.terms"
    assert_query "nearly every b-file OEIS has is loaded" "
        SELECT count() >= 221000 FROM \`$DB\`.oeis_bfiles_files FINAL WHERE oid != ''"
    # OEIS gains or changes about sixty b-files a day, so a quiet week is a refresh that stopped.
    assert_fresh oeis_bfiles_files loaded_at "7 DAY"
    # 104729 is a fact about arithmetic and cannot drift.
    assert_query "the ten-thousandth prime is 104729" "
        SELECT value_str = '104729' FROM \`$DB\`.oeis_bfiles WHERE a_number = 40 AND n = 10000"
fi

monitor_finish
