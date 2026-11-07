# United States law, as the government publishes it

What Congress was asked to do, what it wrote, what it enacted, and what the agencies made of
it afterwards — from four of govinfo's fifteen bulk collections.

- Source: [govinfo bulk data](https://www.govinfo.gov/bulkdata) — the Government Publishing
  Office's own machine-readable record
- Coverage: **1789 to now** for the enacted laws, 2000 for the Federal Register, 2003 for the
  bill record, 2013 for the text of bills
- Updates: daily for the bill record; the rest as govinfo publishes
- License: **public domain**, as works of the US government

## Tables

| Table | Description |
|---|---|
| `govinfo_bills` | one bill: title, sponsor, dates, latest action, whether it became law |
| `govinfo_bill_actions` | every step: referral, markup, votes, veto, signature |
| `govinfo_bill_sponsors` | the sponsor and every cosponsor, with the date each signed on |
| `govinfo_bill_subjects` | the CRS subject terms |
| `govinfo_bill_summaries` | the CRS plain-language summary, rewritten at each stage |
| `govinfo_bill_text` | **the full text of every version of every measure**, 113th Congress on |
| `govinfo_fr_documents` | **every Federal Register document since 2000** — rules, proposed rules, notices, executive orders |
| `govinfo_statutes` | **every law Congress has enacted since 1789**, in full |
| `govinfo_files`, `govinfo_units` | the loaders' ledgers |

The five bill tables join on `congress`, `bill_type` and `number`, and on `bill_id` —
`118-hr-1` — which is how a bill is cited everywhere else. `govinfo_bill_text` joins on the
first three.

## The four collections, and what each is for

**`govinfo_bills` and its four companions** are the record *about* a bill. Start here to ask
who, when and what happened.

**`govinfo_bill_text`** is one row a *version*, not a bill. A measure that moved through both
chambers is here several times over — introduced, reported, engrossed, enrolled — and the
differences between those rows are precisely what the legislative process did to it. The
version is the GPO's two-letter code, `ih` for introduced in House through `enr` for
enrolled, and `stage` spells the same thing out.

**`govinfo_fr_documents`** is where United States regulation actually happens: a rule is not
law until it appears in the Federal Register. Every rule, proposed rule and notice since 2000,
with the agency that issued it, the parts of the Code of Federal Regulations it touches and
the Regulation Identifier Number that follows a rulemaking across the Unified Agenda — plus
every executive order and proclamation, which the Register also prints.

**`govinfo_statutes`** is every law Congress has passed, from `Chapter I` of 1789 — *to
regulate the Time and Manner of administering certain Oaths* — to the ones signed this year.

## Most bills are referred to a committee and never heard of again

That is the central fact of the dataset and it is visible in `action_count`: a bill with one
action was introduced and referred, and that was the end of it. Around 3% become law. If you
are counting "what Congress did", count `became_law`; if you are counting what it was asked
to do, count rows.

## Two collections, one table of laws

`govinfo_statutes` is fed by two of them, because neither is complete on its own. STATUTE is
the Statutes at Large — the bound volumes, one a session, printed since the First Congress and
reaching volume 138 for 2024. PLAW is the slip laws, published as each is signed, and it is
where the laws too recent for a bound volume live.

They overlap, and the overlap is dropped at load rather than stored: a law already in from a
Statutes volume is skipped when PLAW is read, so every law is in exactly once and `source`
says which collection it came from. The monitor checks that `(congress, law_type, number)` is
unique, which is the assertion that would catch the skip list failing.

What changes over 235 years is the vocabulary, not the schema. A law of 1789 is a `Chapter`
numbered in Roman numerals; a modern one is a `Public Law` numbered in Arabic. So `number` is
a string, and the sort key is the Statutes at Large citation — volume and page — which is the
one way of pointing at a law that has worked throughout.

Early volumes carry the marginal notes of the printed page inline, because that is where the
digitisation put them. In Chapter I of 1789 the phrase *Constitution of the U.S. article 6,
page 19.* appears in the middle of the enacting clause; it is a note in the margin of the
original, not something the First Congress said.

## The CRS summaries are still the best short read

`govinfo_bill_summaries` is not superseded by `govinfo_bill_text`. The Congressional Research
Service writes a plain-language account of what a bill does and rewrites it each time the
bill is amended, which is a different and often more useful thing than the bill itself.

The summary text is the HTML the CRS wrote. `extractTextFromHTML(text)` gives the prose.

## Thirteen records that are not bills

BILLSTATUS carries a few placeholders alongside the real thing — "Reserved for the Speaker",
"Reserved for the Minority Leader", and a handful of strays with a title and nothing else.
They have no bill type and no number, so they have no identity: eleven of them in the 117th
Congress collapse onto the same key. The loader skips them and counts them as `placeholders`
in its output. Thirteen rows across twelve congresses.

## What is still not here

Eleven of govinfo's fifteen bulk collections. The ones worth knowing about:

- **CFR** and **ECFR** — the Code of Federal Regulations. CFR is 31 annual snapshots of the
  whole body of federal regulation, about 150 MB a year; ECFR is the current one. Both are
  available and neither is loaded. `govinfo_fr_documents.cfr_refs` records which parts each
  Federal Register document amended, which is the change rather than the state.
- **COMPS** — 2,723 compiled statutes, each an act as amended to date.
- **BILLSUM** — bill summaries, already here through BILLSTATUS.
- **GOVMAN**, **HMAN**, **CBD**, **PPP**, **SCD**, **PAI** — the Government Manual, the House
  rules manual, Commerce Business Daily to 2001, the Public Papers of the Presidents to 2016,
  the Supreme Court decisions of 1937, and the Privacy Act issuances.

**Bill text before 2013.** The BILLS bulk collection starts at the 113th Congress. Older text
exists on govinfo's search API one document at a time, which is the objection that rules out
NASA NTRS and the UK National Archives in `docs/government-archive-candidates.md`.

## The current congress changes every day

A congress sits for two years and govinfo revises a bill's record whenever anything happens
to it, so the update rebuilds all five tables from every congress rather than trying to work
out which of a hundred thousand bills moved. At 600 MB that is a few minutes.

## See also

- [`fec`](../fec/) — who paid for the campaigns of the people who introduce these
- [`courtlistener`](../courtlistener/) — what the courts did with the results
- [`hansard`](../hansard/) — the same record for the United Kingdom, and spoken rather than
  printed
- [`nara`](../nara/) — the catalogue of what the government kept afterwards
