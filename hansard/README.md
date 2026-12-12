# Hansard — everything said in the UK's parliaments, as the official report recorded it

Everything said in the United Kingdom's parliaments, as the official report recorded it: the
House of Commons from 1919, the Lords, Westminster Hall, Holyrood and Stormont, plus the
written answers and written ministerial statements of each. One row a speech.

- Source: [TheyWorkForYou's parsed XML](https://www.theyworkforyou.com/pwdata/scrapedxml/)
  — nine series, about 52,000 files
- Coverage: **1919 to last week** for the Commons; the devolved chambers from their creation
- Updates: daily — Parliament sits most weekdays and TheyWorkForYou's XML follows within a day or two
- License: **Open Parliament License** — Hansard is Crown copyright and the license requires
  attribution

> Contains Parliamentary information licensed under the Open Parliament License v3.0.

The XML is mySociety's, built for [TheyWorkForYou](https://www.theyworkforyou.com/); it is the
only machine-readable form of the record there is.

## Tables

| Table | Description |
|---|---|
| `hansard_speeches` | one speech: who, when, in which chamber, under what heading, and the words |
| `hansard_files` | the loader's ledger, one row a sitting day a chamber |

## Headings are carried forward, not nested

The XML is flat: `<major-heading>`, `<minor-heading>` and `<speech>` are siblings, and a
speech belongs to whichever headings last preceded it. The loader carries them forward, which
is how a reader of Hansard knows what is being debated — so `major_heading` is the order of
business and `minor_heading` the item within it.

A speech with an empty `speaker_name` is the clerk narrating rather than a member speaking:
*"The Speaker, with the House, went up to attend Her Majesty."* About one in ten.

## `person_id` only exists for the modern era

`speaker_name` is what Hansard printed — "Sir C. Mott-Radclyffe", "Mr. Low" — and is present
for about 89% of speeches. `person_id` is TheyWorkForYou's own number for the member, stable
across a career and across changes of name or seat, and it is **0 for most of the twentieth
century**, because TheyWorkForYou only matches speakers to members for the period its member
database covers. Count people with `person_id` and you are counting the modern Parliament;
count them with `speaker_name` and you are counting spellings.

## Hansard is revised, and so is the XML

The official report is corrected after the fact, and TheyWorkForYou records that as a letter on
the file name: `debates2015-05-27a.xml`, then `b` when the day was reissued. Only the newest
letter is loaded. An older one is not an older transcript but a file of nothing but
redirects, which is how the loader recognises it.

`hansard_files` records the version it loaded, so an update re-fetches a day whose version
has moved on and leaves the rest alone. That matters: 52,000 small files is a lot of requests
to make of a small charity, and `HANSARD_JOBS` is 2 for the same reason.

## What is loaded right now

The nine series offer 40,838 sitting days between them, and the first backfill is still
working through them in series order:

| Series | Days available | Range |
|---|---|---|
| Commons debates | 16,066 | 1919-02-04 to 2026-11-06 |
| Lords | 4,006 | 1999-11-17 to 2026-11-06 |
| Lords written answers | 4,732 | 1999-11-18 to 2026-11-07 |
| Commons written answers | 4,703 | 2001-06-21 to 2026-11-07 |
| Commons written statements | 3,414 | 2002-11-14 to 2026-11-05 |
| Lords written statements | 3,195 | 2004-01-05 to 2026-11-05 |
| Westminster Hall | 2,670 | 2000-11-29 to 2026-11-05 |
| Northern Ireland Assembly | 1,230 | 1998-07-01 to 2026-11-04 |
| Scottish Parliament | 822 | 1999-05-12 to 2015-05-22 |

Commons is complete. Query `hansard_files` for where the rest has reached — it is the
loader's ledger and the table and the ledger are written together.

A run that mySociety stops serving now gives up rather than walking the remainder of the
queue turning each day into a warning. The threshold is 50 consecutive failures, not one,
because a single 503 under load is ordinary and the retry gets it.

## See also

- [`courtlistener`](../courtlistener/) — the other primary record of a state's business here
- [`textusenet`](../textusenet/) — the other corpus of people talking at length
