#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows courtlistener_opinions 9000000
assert_min_rows courtlistener_clusters 9000000
assert_min_rows courtlistener_dockets 1000000
assert_min_rows courtlistener_citations 18000000
assert_min_rows courtlistener_citation_map 50000000
assert_min_rows courtlistener_courts 3000

# Fixed points. If the Judiciary Act moves, something has been read at the wrong offset.
assert_query "the Supreme Court is where it should be" "
    SELECT full_name = 'Supreme Court of the United States' AND start_date = '1789-09-24'
    FROM \`$DB\`.courtlistener_courts WHERE id = 'scotus'"
assert_query "Brown v. Board is at 347 U.S. 483" "
    SELECT count() = 1 FROM \`$DB\`.courtlistener_citations
    WHERE reporter = 'U.S.' AND volume = 347 AND page = '483'"
assert_query "the record runs from the colonial courts to this year" "
    SELECT min(date_filed) < '1700-01-01' AND max(date_filed) >= today() - INTERVAL 180 DAY
    FROM \`$DB\`.courtlistener_clusters
    WHERE date_filed > '1600-01-01' AND date_filed <= today()"
# Two of ten million are dated in the future - a 1909 case typed as 2109 and a 2018 one as
# 2028 - and they are left as they arrive. This holds the count where it is, so that a parsing
# fault that started shifting years would not hide behind them.
assert_query "only the two known upstream date typos are in the future" "
    SELECT countIf(date_filed > today()) < 20 FROM \`$DB\`.courtlistener_clusters"

# The CSV dialect check. pgcsv2tsv exists because a standard CSV reader ends a field early at
# an escaped quote and shifts every later column by one; if that ever happens again the ids
# stop being numbers and the text stops being text, and both show up here.
assert_query "ids parsed as ids" "
    SELECT countIf(id = 0) = 0 AND countIf(cluster_id = 0) / count() < 0.001
    FROM \`$DB\`.courtlistener_opinions"
assert_query "almost every opinion has text" "
    SELECT countIf(text = '') / count() < 0.02 FROM \`$DB\`.courtlistener_opinions"
assert_query "text_format is one of the seven sources" "
    SELECT countIf(text_format NOT IN ('plain', 'html', 'html-lawbox', 'html-columbia',
                                       'html-anon-2020', 'xml-harvard', 'xml-scan', '')) = 0
    FROM \`$DB\`.courtlistener_opinions"

# The joins are the point of loading six tables rather than one.
assert_query "opinions belong to clusters that exist" "
    SELECT countIf(c.id = 0) / count() < 0.001 FROM (
        SELECT cluster_id FROM \`$DB\`.courtlistener_opinions LIMIT 200000) AS o
    LEFT JOIN \`$DB\`.courtlistener_clusters AS c ON c.id = o.cluster_id"
assert_query "dockets name a court that exists" "
    SELECT countIf(c.id = '') / count() < 0.001 FROM (
        SELECT court_id FROM \`$DB\`.courtlistener_dockets LIMIT 200000) AS d
    LEFT JOIN \`$DB\`.courtlistener_courts AS c ON c.id = d.court_id"
assert_query "the citation graph points at real opinions" "
    SELECT countIf(o.id = 0) / count() < 0.01 FROM (
        SELECT cited_opinion_id FROM \`$DB\`.courtlistener_citation_map LIMIT 200000) AS m
    LEFT JOIN \`$DB\`.courtlistener_opinions AS o ON o.id = m.cited_opinion_id"
assert_query "no opinion cites itself" "
    SELECT countIf(citing_opinion_id = cited_opinion_id) = 0
    FROM \`$DB\`.courtlistener_citation_map"

monitor_finish
