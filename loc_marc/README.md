# Library of Congress MARC records — the national catalogue, its authorities and its classification

23,523,048 MARC 21 records from the Library of Congress, as they stood at the start of 2016:

- **13,008,974 bibliographic records**: 10.5 million books, 1.3 million serials, 576,000 music
  scores and recordings, 315,000 maps, 236,000 films, photographs and other visual materials, and
  11,000 computer files. LC's own cataloguing: national-level records for almost every
  English-language imprint, and materials in hundreds of languages in their original scripts.
- **9,864,742 authority records**: 9.4 million names (the LC Name Authority File, LCNAF) and
  420,000 subject headings (LCSH, with genre/form terms) — the controlled headings libraries
  everywhere use to call the same person, organisation, place or topic by the same name, with all
  the other names it goes by.
- **649,332 classification records**: the Library of Congress Classification, the schedule a call
  number such as QA76.73 is read against.

MARC is the format libraries have exchanged catalogue records in since the 1960s. Every record is
here whole — every field, indicator and subfield, in order — next to columns for the parts most
queries want.

## Where it comes from

[MDSConnect](https://www.loc.gov/cds/products/marcDist.php) is the open-access side of LC's MARC
Distribution Service: "nearly 25 million MARC records, as distributed in the unabridged 2016
Retrospective file sets", free of charge, in MARC 21 binary (UTF-8) and MARCXML. We read the 103
binary part files of the 2016 sets — Books All (43 parts), Names (40), Serials (12), Music,
Subjects, Maps, Visual Materials, Computer Files and Classification — about 6 GB of gzip, with a
parser of our own (`parse-marc.py`, standard library only).

**A snapshot, and the only open one.** LC sells the records it has made since as a subscription;
nothing after 2016 is open. So this dataset does not update.

**What was deliberately not read**, each because it would double or damage the data, not to
leave any out:

- the *combined* files, which are truncated: `BooksAll.2016.combined.utf8.gz` is exactly
  2,147,483,648 bytes — 2 GiB — where its 43 parts add up to 3,074,197,217;
- the 2014 retrospective, which the 2016 one supersedes;
- the MARCXML copies, which hold the same records.

## Licence

The records are works of the United States government. LC's MDSConnect FAQ: "we encourage you to
use the data for research, educational and development purposes. We also appreciate your
attributing the Library of Congress as the source for the original records." Please do.

## Tables

| Table | Rows | Description |
|---|---|---|
| `loc_marc_bibliographic` | 13,008,974 | books, serials, music, maps, visual materials, computer files |
| `loc_marc_authorities` | 9,864,742 | name and subject headings with their variants and related headings |
| `loc_marc_classification` | 649,332 | LC Classification numbers and captions |
| `loc_marc_files` | 103 | the source file each record came from, with its record count |

6.3 GiB compressed in all, most of it `fields`.

## Two layers: columns and `fields`

`fields` is the record: an array of `(tag, ind1, ind2, subfields)`, every field in the order it
was catalogued, `subfields` an array of `(code, value)`. Control fields (001–009) are one subfield
with an empty code holding the whole value — so the 008 fixed field is
`arrayFirst(f -> f.tag = '008', fields).subfields[1].value`. Anything the columns leave out is
reached this way: `f.tag = '520'` is a summary, `'505'` a table of contents, `'700'` the added
authors, `'856'` a link.

```sql
SELECT title, arrayMap(f -> f.subfields[1].value, arrayFilter(f -> f.tag = '700', fields)) AS added_authors
FROM loc_marc_bibliographic WHERE collection = 'BooksAll' AND lccn = '00000004'
```

The columns are extracted from those fields with the ISBD punctuation trimmed (MARC writes
`Chicago,` and `Botanical materia medica /` because the punctuation is part of the transcription).
On bibliographic records: the title (245), statement of responsibility, main author (1XX),
edition, place, publisher and date (260 or 264), the coded dates, country and language from 008,
extent (300), LC call number (050), Dewey number (082), ISBNs, ISSNs, OCLC numbers, subjects (every
6XX, subdivisions after ` -- `) and series. On authorities: the heading, its type, its `see_from`
variants (4XX), its `see_also` related headings (5XX) and the sources it was established from
(670). On classification records: the number or span, its caption, and the captions above it.

The field meanings are LC's: [bibliographic](https://www.loc.gov/marc/bibliographic/),
[authority](https://www.loc.gov/marc/authority/),
[classification](https://www.loc.gov/marc/classification/).

## Things to know before you count

- **This is LC's catalogue, not every book.** It is what the Library of Congress acquired and
  catalogued, which is close to everything published in the United States since the 1960s and a
  great deal from elsewhere, but it is one library's collection.
- **`year` comes from 008, not from the imprint.** `date1` is coded, with `u` for unknown digits
  (`19uu`), so `year` is NULL where it is not a full year, and `date_type` says what the dates
  mean: `s` a single date, `m` a range, `r` a reprint (date1 is the reprint, date2 the original),
  `q` a guess between two years. 458 records have a `year` below 1000, 13 of them the placeholder `0000`, so put a floor on `year` before taking a minimum.
- **Pseudonyms are separate identities.** LC gives "Twain, Mark, 1835-1910" and "Clemens, Samuel
  Langhorne, 1835-1910" each their own record, linked through `see_also`; `see_from` holds the
  variant spellings and scripts of the same name — 23 for Twain, among them `Твен, Марк` and
  `馬克吐温`.
- **Name authorities include works.** A heading with a title in it — `Bach, Johann Sebastian,
  1685-1750. Organ music. Selections` — is a name/title authority (100 with a `$t`), which is how
  LC controls the titles of works. Filter them out to count people.
- **The record is kept as sent.** Eleven Maps records end their 001 with a stray subfield
  delimiter; `control_number` has it stripped and `fields` does not. No record in the 103 files
  failed to parse.

## Example queries

`queries/` has: what is in each collection, one record printed field by field the way a
cataloguer reads it (the 1851 Moby-Dick), the leading subjects of each decade's books, the people
with the most variant names, and books per LC class with the class captions from the schedule.
