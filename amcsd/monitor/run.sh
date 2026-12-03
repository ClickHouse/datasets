#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

T=amcsd_structures
# 21,720 files (21,502 standard, 218 original) in the 2026-10 archive; the database only grows.
assert_min_rows $T 21000
assert_unique $T file_name
assert_query "about 99% of the files are the standardised CIFs" "
    SELECT countIf(kind = 'standard') >= 21000 AND countIf(kind NOT IN ('standard', 'original')) = 0 FROM \`$DB\`.$T"
assert_query "one load: every row came from the same archive" "
    SELECT uniqExact(source_url) = 1 FROM \`$DB\`.$T"
# The parser's own sanity: a standard file always has a cell and a formula, and nearly always atoms
# with as many coordinates as labels. Four source files list atoms without coordinates.
assert_query "every standard file has a cell and a formula" "
    SELECT countIf(a IS NULL OR b IS NULL OR c IS NULL OR alpha IS NULL OR formula_sum = '') = 0
    FROM \`$DB\`.$T WHERE kind = 'standard'"
assert_query "atom arrays are parallel in all but a handful of standard files" "
    SELECT countIf(length(atom_x) != length(atom_label) OR length(atom_z) != length(atom_label)) <= 10
       AND countIf(length(atom_label) = 0) <= 400
    FROM \`$DB\`.$T WHERE kind = 'standard'"
assert_query "nearly every standard file has a space group and a crystal system" "
    SELECT countIf(crystal_system = '') <= 300 FROM \`$DB\`.$T WHERE kind = 'standard'"
assert_query "publication years are plausible" "
    SELECT min(year) >= 1900 AND max(year) <= toYear(today()) FROM \`$DB\`.$T"
# AMCSD 0000130: abernathyite, Ross and Evans, American Mineralogist 49 (1964), P 4/n c c, a = 7.176.
assert_query "0000130 is abernathyite as published in 1964" "
    SELECT count() = 1 AND any(mineral) = 'Abernathyite' AND any(year) = 1964
       AND any(space_group) = 'P 4/n c c' AND any(crystal_system) = 'tetragonal' AND any(a) = 7.176
    FROM \`$DB\`.$T WHERE amcsd_id = 130 AND kind = 'standard'"
# Diamond: F d 3 m (F d -3 m in newer files), a = 3.567 angstrom, carbon only - 29 such files,
# most of them one 1990s temperature series on Congo diamonds. (Files named Diamond also hold a few
# computed carbon polymorphs in other groups, so the check is on the cubic ones being right.)
assert_query "diamond is cubic carbon with a = 3.567" "
    SELECT count() >= 20 AND countIf(elements != ['C'] OR abs(a - 3.567) > 0.002) = 0
    FROM \`$DB\`.$T WHERE kind = 'standard' AND mineral = 'Diamond' AND space_group IN ('F d 3 m', 'F d -3 m')"

P=amcsd_powder_patterns
# 21,611 patterns in the 2026-12 archive: one per standard structure, near enough (21,612 CIFs).
assert_min_rows $P 21000
assert_unique $P file_name
assert_query "nearly every pattern belongs to a loaded standard structure" "
    SELECT countIf(amcsd_id NOT IN (SELECT amcsd_id FROM \`$DB\`.$T WHERE kind = 'standard')) <= 20 FROM \`$DB\`.$P"
# Intensities are relative, at most 100 - but 1,713 patterns have no reflection at 100 (the scale is
# XPOW's, e.g. gudmundite 0000020 tops out at 92.6), so the bound is all that is checked.
assert_query "peak arrays are parallel and non-empty, intensities within 0-100" "
    SELECT countIf(length(two_theta) = 0 OR length(intensity) != length(two_theta) OR length(d_spacing) != length(two_theta)
                   OR length(h) != length(two_theta) OR length(l) != length(two_theta)
                   OR (length(multiplicity) != 0 AND length(multiplicity) != length(two_theta))
                   OR arrayMax(intensity) > 100 OR arrayMin(intensity) < 0) = 0
    FROM \`$DB\`.$P"
# 2-theta recomputed from d and the wavelength; the file rounds 2-theta to 0.01 and d to 0.0001,
# which moves it by up to 0.0101 degrees (measured on the 2026-12 archive).
assert_query "Bragg's law holds on every peak: 2-theta = 2 asin(lambda / 2d) within rounding" "
    SELECT countIf(arrayExists((t, d) -> abs(degrees(2 * asin(wavelength / (2 * d))) - t) > 0.015, two_theta, d_spacing)) = 0
    FROM \`$DB\`.$P"
assert_query "only the older layout lacks RIR, and there are few of them" "
    SELECT countIf(rir IS NULL) <= 600 AND countIf(rir IS NULL AND length(multiplicity) != 0) = 0 FROM \`$DB\`.$P"
# Abernathyite 0000130: strongest line 9.76 degrees 2-theta, d = 9.063, (0 0 2); RIR 8.812.
assert_query "0000130 abernathyite's strongest peak is (0 0 2) at d = 9.063" "
    SELECT count() = 1 AND any(d_spacing[indexOf(intensity, 100.)]) = 9.063 AND any(l[indexOf(intensity, 100.)]) = 2
       AND any(rir) = 8.812
    FROM \`$DB\`.$P WHERE amcsd_id = 130"
monitor_finish
