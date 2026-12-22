#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
T="\`$DB\`.mifid_trades"
# Four days, for a long weekend; Christmas and Easter are longer and will be reported.
assert_query "trades of the last four days" "SELECT max(date) >= today() - 4 FROM $T"
# A source that stops is a silent hole, because the others keep the table fresh.
for feed in DETR DFRA DXSC DGAT DEUR DEEX DPOW NASDAQ_EQUITY NASDAQ_ETP NASDAQ_DERIVATIVES NASDAQ_APA CBOE_CEUX CBOE_CAPA CBOE_BATE CBOE_CHIX CBOE_BOTC GETTEX_MUNC GETTEX_MUND; do
    assert_query "$feed is still being collected" "SELECT count() > 0 FROM $T WHERE date >= today() - 5 AND feed = '$feed'"
done
# gettex and some venues publish no id, so only the ones that do can be checked for a file loaded twice.
assert_query "no Deutsche Boerse trade of the last week was loaded twice" "
    SELECT count() = uniqExact(feed, transaction_id, time, ifNull(price, 0), ifNull(quantity, 0), flags, ifNull(publication_time, time)) FROM $T
    WHERE date >= today() - 7 AND feed IN ('DETR', 'DFRA', 'DGAT')"
assert_query "ISINs are ISINs" "SELECT countIf(NOT match(isin, '^[A-Z]{2}[A-Z0-9]{9}[0-9]\$')) / count() < 0.001 FROM $T WHERE date >= today() - 7"
assert_query "trades are published after they are made" "
    SELECT countIf(publication_time < time - INTERVAL 1 SECOND) / count() < 0.001 FROM $T WHERE date >= today() - 7"
assert_query "prices on Xetra are money and positive" "
    SELECT min(price) > 0 AND countIf(price_notation != 'MONE') = 0 FROM $T WHERE date >= today() - 7 AND feed = 'DETR'"
monitor_finish
