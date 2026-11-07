#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows govinfo_bills 100000
assert_min_rows govinfo_bill_actions 500000
assert_min_rows govinfo_bill_sponsors 1000000
assert_min_rows govinfo_bill_subjects 500000
assert_min_rows govinfo_bill_summaries 100000

assert_query "every bill type is present for the modern congresses" "
    SELECT uniqExact(bill_type) = 8 FROM \`$DB\`.govinfo_bills WHERE congress >= 113"
assert_query "the record starts at the 108th Congress" "
    SELECT min(congress) = 108 AND max(congress) >= 118 FROM \`$DB\`.govinfo_bills"
assert_query "a bill appears once" "
    SELECT count() = uniqExact((congress, bill_type, number)) FROM \`$DB\`.govinfo_bills"

# A congress runs two years and the House introduces several thousand bills in each; a count
# far outside that means a zip was truncated or a bill type was missed.
assert_query "a completed congress has a plausible number of House bills" "
    SELECT countIf(n < 3000 OR n > 20000) = 0 FROM (
        SELECT congress, count() AS n FROM \`$DB\`.govinfo_bills
        WHERE bill_type = 'hr' AND congress BETWEEN 108 AND 118 GROUP BY congress)"

# Every bill is introduced and referred somewhere, so it has at least one action and exactly
# one sponsor. A bill with none means the parse walked past the elements.
assert_query "bills have actions" "
    SELECT countIf(action_count = 0) / count() < 0.01 FROM \`$DB\`.govinfo_bills"
assert_query "bills have exactly one sponsor" "
    SELECT countIf(n != 1) / count() < 0.02 FROM (
        SELECT congress, bill_type, number, count() AS n FROM \`$DB\`.govinfo_bill_sponsors
        WHERE role = 'sponsor' GROUP BY congress, bill_type, number)"
assert_query "the child tables point at bills that exist" "
    SELECT countIf(b.number = 0) / count() < 0.001 FROM (
        SELECT congress, bill_type, number FROM \`$DB\`.govinfo_bill_actions LIMIT 100000) AS a
    LEFT JOIN \`$DB\`.govinfo_bills AS b
    ON b.congress = a.congress AND b.bill_type = a.bill_type AND b.number = a.number"

# Very few bills become law - about 3% - and that number being far off means became_law is
# reading the wrong element.
assert_query "a few per cent of bills become law" "
    SELECT countIf(became_law) / count() BETWEEN 0.005 AND 0.08
    FROM \`$DB\`.govinfo_bills WHERE congress BETWEEN 108 AND 117"
assert_query "dates are inside the congresses they belong to" "
    SELECT countIf(toYear(introduced_date) < 2003 OR introduced_date > today()) / count() < 0.001
    FROM \`$DB\`.govinfo_bills WHERE introduced_date > '1900-01-01'"

################################################################################
# BILLS - the full text of every version of every measure
################################################################################

assert_min_rows govinfo_bill_text 130000

# Coverage against the source, not against itself. Everything else here is satisfied by one
# congress, and a backfill that stopped in the middle would pass all of it. The ledger is the
# honest measure: seven congresses, eight bill types each, both sessions in one unit.
assert_query "every BILLS unit is loaded" "
    SELECT count() >= 56 FROM \`$DB\`.govinfo_units FINAL WHERE collection = 'BILLS'"
assert_query "the bill text starts at the 113th Congress" "
    SELECT min(congress) = 113 AND max(congress) >= 119 FROM \`$DB\`.govinfo_bill_text"
assert_query "every bill type has text" "
    SELECT uniqExact(bill_type) = 8 FROM \`$DB\`.govinfo_bill_text"
assert_query "a version appears once" "
    SELECT count() = uniqExact(package_id) FROM \`$DB\`.govinfo_bill_text"

# Most measures are introduced and never seen again, so the introduced versions - ih and is -
# have to be the bulk of the table. If they were not, the loader would be missing them.
assert_query "introduced texts are the bulk of it" "
    SELECT countIf(version IN ('ih', 'is')) / count() > 0.6 FROM \`$DB\`.govinfo_bill_text"
# A handful of appropriations tables carry literal <bold> in a text node - markup the GPO
# escaped into the content rather than markup the parse failed to strip. 31 versions of
# 136,300, all of them Defense authorisation bills of the 113th Congress.
assert_query "bill texts carry text, not markup" "
    SELECT countIf(empty(text)) = 0 AND countIf(position(text, '</') > 0) < 100
    FROM \`$DB\`.govinfo_bill_text"
assert_query "a bill text is about a bill's worth of words" "
    SELECT quantile(0.5)(length(text)) BETWEEN 2000 AND 100000 FROM \`$DB\`.govinfo_bill_text"
# About a tenth of versions carry an empty date at the source; see the column comment. Nine
# more carry a date that cannot be right - a 2018 bill dated 2012 - which is the source's
# typo and not the parse's, so the check is for a handful rather than for none.
assert_query "most versions are dated, and inside the congress" "
    SELECT countIf(date IS NULL) / count() < 0.12
       AND countIf(date IS NOT NULL AND (toYear(date) < 2013 OR date > today())) < 50
    FROM \`$DB\`.govinfo_bill_text"
assert_query "a bill's text belongs to a bill the metadata knows" "
    SELECT countIf(b.number = 0) / count() < 0.001 FROM (
        SELECT congress, bill_type, number FROM \`$DB\`.govinfo_bill_text LIMIT 100000) AS t
    LEFT JOIN \`$DB\`.govinfo_bills AS b
    ON b.congress = t.congress AND b.bill_type = t.bill_type AND b.number = t.number"

################################################################################
# FR - the Federal Register
################################################################################

assert_min_rows govinfo_fr_documents 700000

assert_query "the Register runs from 2000 to the present" "
    SELECT min(date) < '2000-02-01' AND max(date) >= today() - INTERVAL 45 DAY
    FROM \`$DB\`.govinfo_fr_documents"
# 2000 to the current year inclusive; every month of a finished year, and the months of this
# one that have happened. The ledger counts units, not rows, so a month that loaded nothing
# would still show.
assert_query "every month of the Register is loaded" "
    SELECT count() >= 12 * (toYear(today()) - 2000) FROM \`$DB\`.govinfo_units FINAL
    WHERE collection = 'FR'"
# One volume a year since 1936, so volume 65 is 2000 and the arithmetic has to hold.
assert_query "the volume number tracks the year" "
    SELECT countIf(volume != toYear(date) - 1935) / count() < 0.01
    FROM \`$DB\`.govinfo_fr_documents"
# Notices are the overwhelming majority of what the Register prints; rules are a small part
# of it. A shift here means the document walk is picking up the wrong elements.
assert_query "notices outnumber rules several times over" "
    SELECT countIf(doc_type = 'notice') / countIf(doc_type = 'rule') > 3
    FROM \`$DB\`.govinfo_fr_documents"
assert_query "documents name an agency and a document number" "
    SELECT countIf(empty(agency)) / count() < 0.02
       AND countIf(empty(fr_doc_number)) / count() < 0.05
    FROM \`$DB\`.govinfo_fr_documents"
assert_query "presidential documents are typed" "
    SELECT countIf(empty(doc_subtype)) = 0
    FROM \`$DB\`.govinfo_fr_documents WHERE doc_type = 'presidential'"
# Pagination is continuous within a volume and no volume has run past about 110,000 pages,
# so anything beyond that is a typo in the source and the converter drops it.
assert_query "pagination runs forward and stays inside a volume" "
    SELECT countIf(page_end < page_start) = 0 AND max(page_end) < 200000
    FROM \`$DB\`.govinfo_fr_documents"
assert_query "documents carry text, not markup" "
    SELECT countIf(empty(text)) = 0 AND countIf(position(text, '<PREAMB>') > 0) = 0
    FROM \`$DB\`.govinfo_fr_documents"

################################################################################
# STATUTE and PLAW - every enacted law
################################################################################

assert_min_rows govinfo_statutes 30000

assert_query "every Statutes volume is loaded" "
    SELECT count() >= 138 FROM \`$DB\`.govinfo_units FINAL WHERE collection = 'STATUTE'"
assert_query "every congress of slip laws is loaded" "
    SELECT count() >= 7 FROM \`$DB\`.govinfo_units FINAL WHERE collection = 'PLAW'"
# congress is 0 for the treaties and the proclamations, which belong to no congress at all,
# so this asks that the First Congress is present rather than that it is the minimum.
assert_query "the record starts with the First Congress" "
    SELECT countIf(congress = 1) > 100 AND max(congress) >= 119 FROM \`$DB\`.govinfo_statutes"
# PLAW exists to cover the laws no bound volume has reached. If one arrived from both sources
# the skip list did not work and the table double-counts the last decade. This is the check
# for it; "no PLAW row below the newest STATUTE volume" would be wrong, because volume 138 is
# only part of the 118th Congress and the rest of that congress does come from PLAW.
# This is the check the skip list exists for, and it is about provenance rather than about
# uniqueness. A law number is not a key: Chapter numbering restarts every session, so the
# 1st Congress has two Chapter Is, and proclamation numbers recur across volumes. What must
# never happen is one law arriving from both collections, which is what a broken skip list
# would do to the whole of the last decade. There are 45 public and private laws that the
# Statutes at Large itself numbers twice - PL 84-274 is in volumes 69 and 70 - and those are
# the source's own and not ours.
assert_query "no law arrives from both collections" "
    SELECT countIf(sources > 1) = 0 FROM (
        SELECT uniqExact(source) AS sources FROM \`$DB\`.govinfo_statutes
        WHERE number != '' AND law_type IN ('Public Law', 'Private Law')
        GROUP BY congress, law_type, number)"
assert_query "public and private laws are nearly unique within a congress" "
    SELECT (count() - uniqExact((congress, law_type, number))) / count() < 0.005
    FROM \`$DB\`.govinfo_statutes WHERE law_type IN ('Public Law', 'Private Law')"
assert_query "the treaty volumes are loaded" "
    SELECT countIf(volume = 7) > 200 AND countIf(volume = 8) > 50
    FROM \`$DB\`.govinfo_statutes"
assert_query "proclamations come with the volumes" "
    SELECT countIf(law_type = 'Proclamation') > 5000 FROM \`$DB\`.govinfo_statutes"
assert_query "laws carry text and a citation" "
    SELECT countIf(empty(text)) = 0 AND countIf(empty(citation)) / count() < 0.01
    FROM \`$DB\`.govinfo_statutes"
assert_query "approval dates run from 1789 to now" "
    SELECT min(approved_date) < '1790-01-01' AND max(approved_date) <= today()
    FROM \`$DB\`.govinfo_statutes WHERE approved_date IS NOT NULL"
monitor_finish
