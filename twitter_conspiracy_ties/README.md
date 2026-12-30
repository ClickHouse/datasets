# Conspiracy theories on Polish political Twitter, by the strength of the tie

Every retweet, reply and quote between 1.15 million accounts in tweets that name Polish politicians or
parties, summed by pair of accounts and week, with how many carried a conspiracy narrative and how
strong the tie between the two accounts is. It is the data behind
[Virality Without Adhesion](https://ebooks.uni-lj.si/ZalozbaUL/catalog/download/837/1232/12317?inline=1)
by Paweł Matuszewski and Michał Rams-Ługowski, who find that conspiracy theories spread over weak ties
and do not stick: in a spike the strong ties do not move.

- Source: [Zenodo 19016530](https://zenodo.org/records/19016530) — one Parquet file
- Coverage: 80 weeks, April 2021 to October 2022; 73.6 million contacts, 0.26% of them with a
  conspiracy narrative
- Updates: none (see [`update/README.md`](update/README.md))
- License: **CC BY 4.0** — see [License and attribution](#license-and-attribution)

## Tables

| Table | Rows | Description |
|---|---|---|
| `twitter_conspiracy_ties` | 38,854,387 | one pair of accounts, one week, one type of contact |

## Notes

- **A contact is not a belief.** The narratives were found with 146 keywords, checked by hand at a
  precision of 0.79 by the authors: about one in five is a false alarm. A reply that argues against a
  conspiracy theory counts as much as one that spreads it. The numbers are for groups of accounts;
  they say nothing reliable about a single one.
- **Account ids are hashed**, with a random key that was not kept: the same account has the same number
  throughout the table, and it is not its Twitter id. The source publishes the ids; they are left out here
  because these counts should not be looked up by person.
- **Pairs have no direction.** The source sorts the two ids of a pair, so who retweeted whom is gone.
- **`pair_week_contacts` repeats.** It is the pair's total for the week over all types and stands on each
  of its rows, so summing it counts twice. Use `conspiracy_count + other_count`.
- **`week_start` is inferred.** The source has only week numbers, 120 to 199, without saying what they
  count from. Read as weeks since the start of 2019 they cover 12 April 2021 to 23 October 2022, which is
  the period of the paper, and the largest jump in volume falls on the invasion of Ukraine.
- **Ties** are defined in Table 1 of the paper from how one-sided, how long and how frequent the contact
  is, separately for each type: a pair can be a weak tie for retweets and a strong one for replies.

## How it is loaded

[`populate/run.sh`](populate/run.sh) downloads the file, checks the MD5 Zenodo publishes, and loads it
with [`extract/select.sql`](extract/select.sql) through a staging table that must hold exactly the
file's rows. The conspiracy contacts per type - 101,734 retweets, 76,323 replies, 11,918 quotes - are the
paper's.

## License and attribution

[Creative Commons Attribution 4.0](https://creativecommons.org/licenses/by/4.0/):

> Paweł Matuszewski, Michał Rams-Ługowski. Virality Without Adhesion: How Tie Strength Shapes The Spread
> Of Conspiracy Theories On X. Zenodo, 2026. https://zenodo.org/records/19016530

Changes made here: converted to a ClickHouse table, the pair split into two accounts and their ids hashed, a date added to the week
number, and columns renamed.

## See also

- [`schwurbelarchiv`](../schwurbelarchiv/) — German conspiracy channels on Telegram
- [`twitter_mpi`](../twitter_mpi/) — the follower graph of Twitter in 2009
