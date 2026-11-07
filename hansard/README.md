# Hansard

Everything said in the United Kingdom's parliaments, as the official report recorded it: the
House of Commons from 1919, the Lords, Westminster Hall, Holyrood and Stormont, plus the
written answers and written ministerial statements of each. One row a speech.

- Source: [TheyWorkForYou's scraped XML](https://www.theyworkforyou.com/pwdata/scrapedxml/)
  — nine series, about 52,000 files
- Coverage: **1919 to last week** for the Commons; the devolved chambers from their creation
- Updates: daily — Parliament sits most weekdays and the scrape follows within a day or two
- License: **Open Parliament Licence** — Hansard is Crown copyright and the licence requires
  attribution

> Contains Parliamentary information licensed under the Open Parliament Licence v3.0.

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
century**, because the scrape only matches speakers to members for the period its member
database covers. Count people with `person_id` and you are counting the modern Parliament;
count them with `speaker_name` and you are counting spellings.

## Hansard is revised, and so is the scrape

The official report is corrected after the fact, and the scrape records that as a letter on
the file name: `debates2015-05-27a.xml`, then `b` when the day was reissued. Only the newest
letter is loaded. An older one is not an older transcript but a file of nothing but
redirects, which is how the loader recognises it.

`hansard_files` records the version it loaded, so an update re-fetches a day whose version
has moved on and leaves the rest alone. That matters: 52,000 small files is a lot of requests
to make of a small charity, and `HANSARD_JOBS` is 4 for the same reason.

## See also

- [`courtlistener`](../courtlistener/) — the other primary record of a state's business here
- [`textusenet`](../textusenet/) — the other corpus of people talking at length
