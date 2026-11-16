-- The Enron email corpus: half a million real corporate emails.
--
-- The mailboxes of 150 Enron employees, mostly senior management, seized and made public by the
-- Federal Energy Regulatory Commission during its investigation of the company's collapse, and
-- distributed since 2004 by Carnegie Mellon. It is the only large corpus of real workplace email
-- that is public at all, which is why twenty years of spam filtering, social-network analysis,
-- entity resolution and, latterly, language-model evaluation has been built on it.
--
--     -- The traffic spike as the company collapsed.
--     SELECT toStartOfMonth(date) AS month, count() FROM datasets.enron_emails
--     WHERE date >= '2000-06-01' AND date < '2002-06-01' GROUP BY month ORDER BY month
--
-- One row is one file, not one message, and half the corpus is duplicates. A message sent to
-- eight colleagues appears in the sender's `_sent_mail`, in each recipient's inbox, and again in
-- the `all_documents` folder most mailboxes carry. 517,394 files hold 255,163 distinct messages -
-- 2.03 copies each. That is not noise to be cleaned away, because which mailbox a copy sat in
-- and which folder its owner filed it under is what makes the corpus worth having. But COUNTING
-- Emails by counting rows overstates the traffic twofold.
--
-- Do not deduplicate on message_id. Every one is unique, and that is an artefact: the ids all
-- look like `<29805840.1075855692795.JavaMail.evans@thyme>` because they were minted by the
-- JavaMail-based tool that extracted the mailboxes from Enron's PST files, not by the mail
-- system that delivered them. Two copies of one message carry two different ids. The content is
-- the only key that works:
--
--     SELECT count() AS files,
--            uniqExact((date, `from`, subject, cityHash64(body))) AS distinct_messages
--     FROM datasets.enron_emails          -- 517,394 and 255,163
--
-- A thousand messages are dated outside enron's lifetime. 961 fall before 1998 and 81 after
-- 2003 - including some in 1980 and one in 2044 - because the Date header is whatever the
-- sending client's clock said. They are 0.2% of the corpus and are kept as sent; a time series
-- wants a sanity bound on the date, not a trust in it.
--
-- The address lists are arrays because the source is a comma-separated header that routinely
-- wraps across lines. `to`, `cc` and `bcc` are parsed into arrays of addresses; `x_to`, `x_cc`
-- and `x_bcc` keep Enron's own display-name forms, which carry the internal routing
-- ("Tim Belden/Enron@EnronXGate") that the plain address does not.
--
-- These are real people's emails, including personal ones. The corpus was made public by a US
-- regulator and has been a standard research dataset for two decades; Carnegie Mellon removed a
-- number of messages at the request of individuals named in them. It is kept here as CMU
-- distributes it, with no further redaction and none added - what is here is what the public
-- record contains.
ATTACH TABLE datasets.enron_emails UUID '33f1630c-a8c1-59d9-a772-beaf6cfa176a'
(
    -- The mailbox this copy was found in: 'allen-p', 'skilling-j'. 150 of them, surname-initial.
    employee LowCardinality(String),
    -- The folder inside that mailbox, as the owner filed it: 'inbox', '_sent_mail',
    -- 'all_documents', 'deleted_items', or any of hundreds of hand-made ones.
    folder String,
    path String,                                -- the file's path inside the archive
    message_id String,                          -- the mail system's id; deduplicate on this
    date DateTime,                              -- from the Date header, in UTC
    `from` String,                              -- a single address
    to Array(String),                           -- parsed from the header; often empty
    cc Array(String),
    bcc Array(String),
    subject String,
    body String,                                -- everything after the headers, verbatim
    -- Enron's own display forms. x_from is a human name, x_to carries internal routing.
    x_from String,
    x_to String,
    x_cc String,
    x_bcc String,
    x_folder String,                            -- the original PST folder path
    x_origin String,
    x_filename String,                          -- the PST the mailbox was extracted from

    -- Full-text search over `body`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(body, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX body_text(body) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(body)) GRANULARITY 1
)
ENGINE = MergeTree
-- No PARTITION BY. Every partition is a separate set of objects to create, merge and delete on a
-- disk that manages a few object operations a second, and parts never merge across a partition
-- boundary - so the column that would have been the partition key goes at the front of the sort
-- key instead, where it prunes just as well and costs nothing.
-- By mailbox and folder, because "what did this person have" is the question the corpus is
-- organised around and the one it answers best; date orders within a folder.
ORDER BY (employee, folder, date, path)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
