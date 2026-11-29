#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

T="\`$DB\`.cod_structures"

# Against the source: the rsync listing of the tree (one connection, ~2 minutes). The table is
# refreshed weekly and COD adds a few hundred files a week, so it may trail by that much.
# In a subshell: cod_listing dies on a short listing, which must fail the check, not the monitor.
if (cod_listing "$WORK_DIR/listing.tsv") 2>/dev/null; then
    listed="$(wc -l < "$WORK_DIR/listing.tsv")"
    assert_query "cod_structures holds the $listed CIF files of the COD tree (within 2,000)" "
        SELECT abs(toInt64(count()) - $listed) <= 2000 FROM $T"
    rm -f "$WORK_DIR/listing.tsv"
else
    monitor_fail "could not list the COD tree over rsync"
fi
# 535,257 on 2026-11-29.
assert_min_rows cod_structures 520000
assert_unique cod_structures cod_id
assert_query "the file name, the data block and _cod_database_code agree on the id" "
    SELECT countIf(file NOT LIKE concat('%/', toString(cod_id), '.cif')
                   OR cod_database_code NOT IN ('', toString(cod_id))) = 0 FROM $T"
# The CIF is kept whole: its length is the file's size on the server.
assert_query "every cif is exactly as long as its file" "
    SELECT countIf(length(cif) != file_size) = 0 FROM $T"
# Parser sanity. Nearly every COD entry has a cell, a formula and a space group; a tokenizer
# fault shows up as these going missing.
assert_query "at most 1% of entries lack a cell, formula or space group" "
    SELECT countIf(a IS NULL OR formula_sum = '' OR space_group_number IS NULL AND space_group_hm = '') <= 0.01 * count() FROM $T"
assert_query "cell volumes are consistent with the cell parameters (median ratio within 1%)" "
    SELECT abs(median(cell_volume / (a * b * c * sqrt(1 - pow(cos(radians(alpha)), 2) - pow(cos(radians(beta)), 2)
               - pow(cos(radians(gamma)), 2) + 2 * cos(radians(alpha)) * cos(radians(beta)) * cos(radians(gamma))))) - 1) < 0.01
    FROM $T WHERE cell_volume > 0 AND a > 0 AND b > 0 AND c > 0"
# COD takes new depositions every week.
assert_query "the newest file is less than 30 days old" "
    SELECT max(file_mtime) >= now() - INTERVAL 30 DAY FROM $T"
# 1000000: [H3N(CH2)5NH3].AlP2O8H, Acta Cryst. C 56 (2000) 1073, P 1 21/n 1, a = 7.8783.
assert_query "1000000 is the aluminophosphate of Acta Cryst. C 56, 1073" "
    SELECT count() = 1 AND any(space_group_number) = 14 AND any(a) = 7.8783 AND any(year) = 2000
       AND any(doi) = '10.1107/S0108270100008532' AND any(n_atom_sites) = 35
    FROM $T WHERE cod_id = 1000000"
monitor_finish
