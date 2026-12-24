# The Schwurbelarchiv — eight years of German conspiracy Telegram, without the texts

57.8 million messages from 5,835 German-language Telegram channels and groups where conspiracy
theories circulate: when each was posted, by whom (hashed), what it links to, what it forwards, how
long its voice or video runs, and whether a classifier calls it conspiracy content. *Schwurbeln* is to
talk convincing-sounding nonsense. Collected by Joao Pinheiro Neto, Mathias Angermaier, Elisabeth
Höldrich and Jana Lasser at the University of Graz for a
[paper in EPJ Data Science](https://doi.org/10.1140/epjds/s13688-026-00686-7).

- Source: [Zenodo 25108286](https://zenodo.org/records/25108286), version 2.1 of December 2026 — one
  Parquet file
- Coverage: 2015-09-23 to 2022-08-05, nearly all of it from 2020 and 2021
- Updates: none (see [`update/README.md`](update/README.md))
- License: **CC BY-SA 4.0** — see [License and attribution](#license-and-attribution)

## Tables

| Table | Rows | Description |
|---|---|---|
| `schwurbelarchiv` | 57,793,448 | one message, as found in one export of one chat |

## Notes

- **Filter on `NOT is_duplicate`.** Some chats were exported more than once; 3,741,554 rows are another
  copy of a message. The authors kept them because `replied_to` can point at either copy.
- **`is_conspiracy` is about a message's own text.** It is set for 26,979,305 messages and NULL for the
  rest, which includes all 16.3 million forwards. A share is `countIf(is_conspiracy) /
  countIf(is_conspiracy IS NOT NULL)`, and it says nothing about what is forwarded.
- **It is a classifier's opinion**, not a verdict on a message or a person, and the archive is a
  selection of chats, not German Telegram.
- **`author` is a hashed display name.** Equal names share a hash, a renamed user has two, and 1.4 million
  rows say `Deleted Account`. There are 349,463 of them outside the duplicates.
- **`replied_to` is the `uuid` of another row**, though the source's description calls it a message id.
- **The texts are not here.** The authors give the version with texts and transcriptions to researchers
  [on request](https://zenodo.org/records/25108289); the `has_...` columns say where there is one.
- **Contact details are left out.** Links that are an e-mail address or a phone number keep only their
  scheme (`mailto:`, `tel:`), and `website` is empty for them. This is the only change to the content.

## How it is loaded

[`populate/run.sh`](populate/run.sh) downloads the file, checks the MD5 Zenodo publishes, and loads it
with [`extract/select.sql`](extract/select.sql) through a staging table that must hold exactly the
file's rows. The monitor checks the counts the authors state.

## License and attribution

[Creative Commons Attribution-ShareAlike 4.0](https://creativecommons.org/licenses/by-sa/4.0/): credit
the authors, and share what you build from it under the same terms.

> Joao Pinheiro Neto, Jana Lasser, Mathias Angermaier, Elisabeth Höldrich. Dataset for the "The
> Schwurbelarchiv: a German Language Telegram dataset for the Study of Conspiracy Theories" paper.
> Metadata. Version 2.1, Zenodo, 2026. https://zenodo.org/records/25108286

Changes made here: converted to a ClickHouse table, NULL text became empty, contact details removed.

## See also

- [`twitter_conspiracy_ties`](../twitter_conspiracy_ties/) — conspiracy narratives on Polish Twitter
- [`fourchan_pol`](../fourchan_pol/) — another place where they come from, with the texts
