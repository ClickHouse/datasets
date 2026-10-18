# Enron — half a million real corporate emails

The mailboxes of 150 Enron employees, mostly senior management, seized and made public by the
Federal Energy Regulatory Commission during its investigation into the company's collapse. It is
the only large corpus of genuine workplace email that is public at all, which is why twenty
years of spam filtering, social-network analysis, entity resolution and language-model
evaluation has been built on it.

- Source: [cs.cmu.edu/~enron](https://www.cs.cmu.edu/~enron/) — one 423 MB tarball, frozen since
  2015, no credentials
- Coverage: 517,394 messages, 150 mailboxes, 1,939 folders, substantially 1998–2002
- Updates: none. The corpus cannot change — see [`update/`](update/)
- License: public domain, by way of a US federal regulator's public record. CMU removed a number
  of messages at the request of individuals named in them.

## Tables

| Table | Rows | Description |
|---|---|---|
| `enron_emails` | 517,394 | one row per **file**: headers, parsed addresses, body |
| `enron_files` | 1 | the load ledger |

## Half the corpus is duplicates — and `message_id` will not find them

A message sent to eight colleagues appears in the sender's `_sent_mail`, in each recipient's
inbox, and again in the `all_documents` folder most mailboxes carry. **517,394 files hold
255,163 distinct messages** — 2.03 copies each. Counting rows overstates the traffic twofold.

The trap is the obvious fix. Every `message_id` in the corpus is unique, so deduplicating on it
silently does nothing:

```sql
SELECT count()                                                    AS files,              -- 517,394
       uniqExact(message_id)                                      AS by_message_id,      -- 517,394  (!)
       uniqExact((date, `from`, subject, cityHash64(body)))        AS by_content          -- 255,163
FROM datasets.enron_emails;
```

They are all of the form `<29805840.1075855692795.JavaMail.evans@thyme>` — minted by the
JavaMail-based tool that extracted the mailboxes from Enron's PST files, **not** by the mail
system that delivered them. Two copies of one message carry two different ids. The content is
the only key that works, and the monitor asserts both halves of this so neither the corpus nor
the understanding of it can drift.

The duplication is worth keeping rather than cleaning away: which mailbox a copy sat in, and
which folder its owner filed it under, is what makes the corpus useful for studying an
organisation rather than just a pile of text.

## A thousand messages are dated outside Enron's lifetime

961 fall before 1998 and 81 after 2003 — some in 1980, one in 2044 — because the `Date` header
is whatever the sending client's clock said. That is 0.2% of the corpus. They are kept as sent;
a time series wants a sanity bound on the date rather than trust in it.

## Addresses are arrays

`to`, `cc` and `bcc` are parsed into `Array(String)`. The source is a comma-separated header
that routinely wraps across lines — a list of eight people is four physical lines — and
`Smith, John <j@x>` is one address containing a comma, not two. The loader uses Python's
`email` module rather than splitting on commas, and the monitor checks no array element still
contains one.

`x_from`, `x_to`, `x_cc` and `x_bcc` keep Enron's own display forms, which carry internal
routing (`Tim Belden/Enron@EnronXGate`) that the plain address does not.

## Loading

```
enron/populate/run.sh      # ~3 minutes
```

The tarball is streamed in one pass — 517,394 members, never extracted to disk — and the table
is replaced whole. The loader refuses to swap unless message files minus parse failures equals
rows inserted. Today that is 517,394 files and zero failures.

## See also

- [`hackernews`](../hackernews/), [`stackoverflow`](../stackoverflow/) — the other large corpora
  of real human writing here
- [`edgar_logs`](../edgar_logs/), [`sec_financials`](../sec_financials/) — the filings side of
  corporate disclosure, where this is the correspondence side
