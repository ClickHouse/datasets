# The Open Gauquelin Database — births used to test astrology

25,869 people, most of them with the time of birth from the civil registry, collected between the
1940s and the 1990s to find out whether the planets have anything to do with it. Michel and Françoise
Gauquelin gathered physicians, soldiers, painters, politicians and athletes, and reported that Mars
was rising or culminating unusually often when sports champions were born: the **Mars effect**.
Skeptics in Belgium, the United States and France ran tests of their own and argued about the results
for decades. This is the data of both sides, person by person, assembled by Thierry Graff.

It is tagged `quack` because astrology is a pseudoscience; the data itself is real, and good for
seeing how selection, rounding and seasonality make a pattern out of nothing much.

- Source: [opengauquelin.org](https://opengauquelin.org), its PostgreSQL dump of 2023-08-20;
  built by [gauquelin5](https://github.com/tig12/g5), documented at
  [tig12.github.io/g5](https://tig12.github.io/g5)
- Coverage: births from 1572 to 1963, mostly 1800–1945; France 55%, Italy 16%, Germany 10%, Belgium 8%,
  United States 6%
- Updates: none (see [`update/README.md`](update/README.md))
- License: **CC BY-SA 4.0** — see [License and attribution](#license-and-attribution)

## Tables

| Table | Rows | Description |
|---|---|---|
| `gauquelin_persons` | 25,869 | one person: names, occupations, samples, time and place of birth |
| `gauquelin_records` | 36,555 | what each source file says about them, with its original fields |
| `gauquelin_issues` | 2,327 | names, dates and timezones the source doubts |
| `gauquelin_groups` | 166 | 46 published samples and 120 occupations |
| `gauquelin_sources` | 48 | the booklets, files, people and organizations behind it |

`gauquelin_persons.groups` and `occupations` hold slugs of `gauquelin_groups`.
`gauquelin_records.raw` is a map of the published fields, which differ by source: for the athletes
Suitbert Ertel compiled (`source = '3a_sports'`), `raw['MARS']` is the sector of Mars at birth, 1 to 36
from its rise, and `raw['ZITRANG']` the athlete's rank of eminence.

## What the data shows

Mars is in one of the "key sectors" (36, 1–3, 9–12) for 24.9% of the athletes here, and for 24.8% of
the soldiers and 24.5% of the physicians and scientists; artists and politicians have 20–21%.
[Query 04](queries/04_the_mars_effect_from_scratch.sql) computes that from orbital elements, sidereal
time and the place of birth, in SQL. For the 2,880 athletes where both exist, its sector is the one
Ertel published in 78% of cases and within one of it in 95%; most of the others are half a turn away,
as they would be if one side read a.m. for p.m.

## Notes

- **Three forms of the birth time.** `birth_local` and `birth_ut` are the source's text; many people
  have only one of them. `birth_julian_day` is the moment in UT, from `birth_ut` or else from the local
  time and `birth_utc_offset`. 24,534 people have a time, 21,483 have it in UT: for the rest the source
  could not tell which offset applied - 881 of the 882 priests of 1955 have a time and one has it in UT.
- **The two can disagree.** For 36 people the UT date is more than a day off the local one. Both are
  kept; `birth_date` is the local date, `birth_julian_day` follows UT.
- **Typing errors are kept as text.** Four dates no calendar has (`1893-12-47`) are NULL in
  `birth_date`. One longitude is 610.62. The source's 0, 0 coordinates are NULL.
- **1,405 people have no name**: the published file gave none, and they are called
  `Gauquelin-A6-207` after their number in it.
- **Almost nothing was checked against the certificate**: `trust` is 5, unchecked, for all but 70. The
  69 certificates that were found are transcribed in `birth_certificate`.
- **The samples overlap and were not drawn at random.** Ertel's list contains athletes from the
  Gauquelins' series and from all three skeptic tests.
- **Not loaded**: the dump's copy of GeoNames (see [`geonames`](../geonames/)), and its small tables
  that run the website: search, statistics, project pages.

## How it is loaded

[`populate/run.sh`](populate/run.sh) downloads the dump, checks its MD5 and mirrors it;
[`parse.py`](parse.py) flattens the JSON and stops at anything it does not know. Each table goes through
a staging table that must hold exactly the expected rows. It takes under a minute.

## License and attribution

> Open Gauquelin Database, Thierry Graff, https://opengauquelin.org

The site states three licenses: GPL, FDL and
[CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). The data is redistributed here under the last:
credit the source, and share what you build from it under the same terms. See
[LICENSE-gauquelin.txt](LICENSE-gauquelin.txt) for what was changed.
