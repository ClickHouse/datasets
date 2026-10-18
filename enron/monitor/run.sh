#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows enron_emails 500000
assert_min_rows enron_files 1

# Two counters: message files counted in the archive and rows in the table. The loader refuses
# to swap unless files minus parse failures equals rows, so these should be exact.
assert_query "the table holds what the ledger says was inserted" "
    SELECT (SELECT count() FROM \`$DB\`.enron_emails)
         = (SELECT sum(rows_loaded) FROM \`$DB\`.enron_files FINAL)"
assert_query "every message file in the archive became a row" "
    SELECT countIf(source_files - parse_failures != rows_loaded) = 0 FROM \`$DB\`.enron_files FINAL"
# The corpus parses cleanly today. A release that suddenly did not would mean the tarball
# changed or the parser broke, and either is worth a failed monitor rather than a quiet gap.
assert_query "the corpus still parses without failures" "
    SELECT max(parse_failures) = 0 FROM \`$DB\`.enron_files FINAL"

# THE DUPLICATION, asserted in both directions so that neither the shape of the corpus nor the
# understanding of it can drift. There must be substantially more files than distinct messages -
# about two copies each - and message_id must NOT be the key people reach for, because every one
# of them is unique and deduplicating on it would silently do nothing.
assert_query "there are about two copies of every message" "
    SELECT count() / uniqExact((date, \`from\`, subject, cityHash64(body))) BETWEEN 1.5 AND 3.0
    FROM \`$DB\`.enron_emails"
assert_query "message_id is unique per file, so it cannot deduplicate anything" "
    SELECT count() = uniqExact(message_id) FROM \`$DB\`.enron_emails"
assert_query "message ids are the extraction tool's, not the mail system's" "
    SELECT countIf(NOT endsWith(message_id, 'JavaMail.evans@thyme>')) / count() < 0.01
    FROM \`$DB\`.enron_emails"

# Shape of the corpus. 150 mailboxes is the documented size of the release.
assert_query "there are about 150 mailboxes" "
    SELECT uniqExact(employee) BETWEEN 140 AND 160 FROM \`$DB\`.enron_emails"
assert_query "the standard folders are all present" "
    SELECT countIf(f IN ('inbox', '_sent_mail', 'all_documents', 'sent_items', 'deleted_items')) = 5
    FROM (SELECT DISTINCT folder AS f FROM \`$DB\`.enron_emails
          WHERE folder IN ('inbox', '_sent_mail', 'all_documents', 'sent_items', 'deleted_items'))"
assert_query "every message has a sender and a file path" "
    SELECT countIf(\`from\` = '') = 0 AND countIf(path = '') = 0 FROM \`$DB\`.enron_emails"
assert_query "most messages have at least one recipient" "
    SELECT countIf(length(to) > 0) / count() > 0.9 FROM \`$DB\`.enron_emails"
assert_query "addresses parsed into arrays, not left as one comma-joined string" "
    SELECT countIf(arrayExists(a -> position(a, ',') > 0, to)) = 0 FROM \`$DB\`.enron_emails"
assert_query "enron.com is the dominant sender domain" "
    SELECT countIf(endsWith(\`from\`, '@enron.com')) / count() > 0.5 FROM \`$DB\`.enron_emails"

# DATES. The bulk must sit in Enron's actual lifetime; the handful outside it are clock errors
# in the original messages and are kept, so the assertion bounds the tail rather than the range.
assert_query "almost every message is dated within Enron's lifetime" "
    SELECT countIf(date < toDateTime('1998-01-01 00:00:00') OR date > toDateTime('2003-12-31 23:59:59')) / count() < 0.01
    FROM \`$DB\`.enron_emails"
assert_query "the traffic peaks in 2001, the year it collapsed" "
    SELECT (SELECT count() FROM \`$DB\`.enron_emails WHERE toYear(date) = 2001)
         > (SELECT count() FROM \`$DB\`.enron_emails WHERE toYear(date) = 1999)"

# Known people, as an anchor on the parse: the chief executives' mailboxes are in the release.
assert_query "Skilling's and Lay's mailboxes are in the corpus" "
    SELECT countIf(employee IN ('skilling-j', 'lay-k')) = 2
    FROM (SELECT DISTINCT employee FROM \`$DB\`.enron_emails WHERE employee IN ('skilling-j', 'lay-k'))"
assert_query "bodies are not empty" "
    SELECT countIf(body = '') / count() < 0.05 FROM \`$DB\`.enron_emails"

monitor_finish
