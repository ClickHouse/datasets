-- Which hardware the free software world still builds for.
--
-- Gentoo builds everything from source, and marks every package version per-architecture as
-- stable (tested), testing (`~arch`, builds but unstabilised), or neither. Sixteen
-- architectures are tracked, which makes this the clearest available answer to a question
-- binary distributions cannot answer: how much software still compiles on a DEC Alpha?
--
-- The result splits cleanly in two, and the split is policy rather than decay. Six
-- architectures carry stable keywords - amd64, x86, arm64, arm, ppc, ppc64 - and the rest
-- carry NONE AT ALL: alpha, hppa, m68k, mips, riscv, s390, sparc and loong are maintained as
-- testing-only, because there is not the hardware or the manpower to run stabilisation on
-- them. Their `testing_packages` is the real measure of how much of the tree still builds
-- there, and it is a far bigger number than most people would guess: 12,030 ebuilds are
-- keyworded for riscv and 2,613 for the Motorola 68000.
--
-- So `pct_stabilised` of 0 does not mean broken. It means nobody is promising.
SELECT arch,
       countIf(stable) AS stable_packages,
       countIf(testing) AS testing_packages,
       round(100 * countIf(stable) / (countIf(stable) + countIf(testing)), 1) AS pct_stabilised
FROM
(
    SELECT arrayJoin(arrayDistinct(arrayConcat(stable_arches, testing_arches))) AS arch,
           has(stable_arches, arch) AS stable,
           has(testing_arches, arch) AND NOT has(stable_arches, arch) AS testing
    FROM gentoo_ebuilds
)
WHERE arch NOT LIKE '%-%'            -- drop the prefix keywords like x64-macos, arm64-linux
GROUP BY arch
ORDER BY stable_packages + testing_packages DESC;
