#!/usr/bin/env python3
"""Generates a table definition, its load SELECT and its field list from a VCF header.

    python3 -I lib/bio/vcf-schema.py <table> <uuid> <header.txt> <out dir> [genotypes]

Written for gnomAD (gnomad/gen-schema.py calls the same rules) and used for any sites or genotype
VCF: with "genotypes", the table also gets the sparse genotype columns lib/bio/vcf2tsv emits in its
genotype mode - the sample indexes carrying the alternate allele on each haplotype, and those with
a missing call.

gnomAD's sites VCFs carry 242 (genomes), 415 (exomes) and 664 (joint) INFO fields, and every one
becomes a typed column, named exactly as gnomAD names it so that its documentation applies. Writing
that by hand would be the error; this reads the ##INFO lines and maps Number/Type to ClickHouse:

    Flag                         Bool
    Integer, Number 1 or A       Nullable(Int32)
    Integer, Number R            Array(Int64)
    Float,   Number 1 or A       Nullable(Float64) for frequencies (AF*, faf*), else Nullable(Float32)
    String   *_bin_freq          Array(Float64)   histogram bins, |-separated
    String   AS_SB_TABLE         Array(Array(UInt32))  ref|alt read counts, each fwd,rev
    String   Number R or .       Array(String)     comma lists (VRS ids/states, *_filters, ...)
    String   vep                 Array(Tuple(...)) one tuple per transcript, fields from the header's
                                                   "Format:" line, named in lower case
    String   other               LowCardinality(String) for categories, String otherwise

Fields in EXCLUDED are listed for the parser (so it can still count fields it has never seen) but
not loaded: spliceai_ds_max is CC BY-NC 4.0 in a CC0 release, per gnomAD's own terms.

The outputs are committed; the loader compares each file's header with the committed field list
and refuses a file that differs, so a new gnomAD release regenerates rather than misreads.
"""
import re
import sys

EXCLUDED = {"spliceai_ds_max"}
CATEGORICAL = re.compile(r"(grpmax|gen_anc|^allele_type$|^variant_type$|^AS_culprit|test_name)")

table, uuid, header_path, out = sys.argv[1:5]
genotypes = len(sys.argv) > 5 and sys.argv[5] == "genotypes"
source = table
info = []
vep_format = None
for line in open(header_path):
    if not line.startswith("##INFO=<"):
        continue
    # Attributes in any order: the spec allows it, and 1000 Genomes writes Type before Number.
    attr = lambda k: (re.search(k + r'=([^,>]+)', line) or [None, ""])[1]
    fid, number, typ = attr("ID"), attr("Number"), attr("Type")
    d = re.search(r'Description="(.*?)"(,|>)', line)
    desc = d.group(1) if d else ""
    info.append((fid, number, typ, desc))
    if fid == "vep":
        vep_format = re.search(r"Format: ([A-Za-z0-9_|]+)", desc).group(1).split("|")

def q(s):
    return s.replace("\\", "\\\\").replace("'", "''")

cols, exprs = [], []
for i, (fid, number, typ, desc) in enumerate(info, start=1):
    if fid in EXCLUDED:
        continue
    v = f"f{i}"
    comment = f" COMMENT '{q(desc[:300])}'" if desc else ""
    if typ == "Flag":
        t, e = "Bool", f"{v} = '1'"
    elif typ == "Integer" and number in ("1", "A"):
        t, e = "Nullable(Int32)", f"toInt32OrNull({v})"
    elif typ == "Integer":
        t, e = "Array(Int64)", f"arrayMap(x -> toInt64OrZero(x), arrayFilter(x -> x NOT IN ('', '.'), splitByChar(',', {v})))"
    elif typ == "Float":
        t = "Nullable(Float64)" if re.match(r"(AF|faf)", fid) else "Nullable(Float32)"
        e = f"to{t[9:-1]}OrNull({v})"
    elif fid == "vep":
        tuple_type = "Array(Tuple(" + ", ".join(f"{n.lower()} String" for n in vep_format) + "))"
        t = tuple_type
        elems = ", ".join(f"x[{k}]" for k in range(1, len(vep_format) + 1))
        e = (f"CAST(arrayMap(x -> tuple({elems}), arrayMap(s -> splitByChar('|', s), "
             f"arrayFilter(s -> s != '', splitByChar(',', {v})))), '{tuple_type}')")
    elif fid.endswith("bin_freq") or "_bin_freq_" in fid:
        t, e = "Array(Float64)", f"arrayMap(x -> toFloat64OrZero(x), arrayFilter(x -> x != '', splitByChar('|', {v})))"
    elif fid == "AS_SB_TABLE":
        t = "Array(Array(UInt32))"
        e = f"arrayMap(p -> arrayMap(x -> toUInt32OrZero(x), splitByChar(',', p)), arrayFilter(p -> p != '', splitByChar('|', {v})))"
    elif number in ("R", "."):
        t, e = "Array(String)", f"arrayFilter(x -> x NOT IN ('', '.'), splitByChar(',', {v}))"
    elif CATEGORICAL.search(fid):
        t, e = "LowCardinality(String)", v
    else:
        t, e = "String", v
    cols.append(f"    `{fid}` {t}{comment}")
    exprs.append(f"    {e} AS `{fid}`")

gt_sql = (",\n    hap1_alt Array(UInt16) COMMENT 'Sample indexes (see the samples table) whose first haplotype carries the alternate allele'"
          ",\n    hap2_alt Array(UInt16) COMMENT 'Sample indexes whose second haplotype carries it'"
          ",\n    missing Array(UInt16) COMMENT 'Sample indexes with no call'") if genotypes else ""
with open(f"{out}/{table}.sql", "w") as f:
    f.write(f"""-- {table}: every variant of the VCF with its INFO fields as typed columns{" and its genotypes" if genotypes else ""}.
--
-- GENERATED by lib/bio/vcf-schema.py from the VCF header - {len(cols)} INFO fields, named as the VCF
-- names them. Do not edit by hand; regenerate.
--
-- One row per (chrom, pos, ref, alt); multi-allelic sites are split, as in the VCF. Positions are
-- GRCh38, 1-based. `filters` is empty for a PASS variant.
ATTACH TABLE datasets.{table} UUID '{uuid}'
(
    chrom LowCardinality(String) COMMENT 'chr1 .. chr22, chrX, chrY',
    pos UInt32,
    ref String,
    alt String,
    rsids Array(String) COMMENT 'dbSNP rs ids (the VCF ID column)',
    qual Nullable(Float32),
    filters Array(LowCardinality(String)) COMMENT 'Failed filters: AC0, AS_VQSR, InbreedingCoeff; empty means PASS',
{",\n".join(cols)}{gt_sql}
)
ENGINE = MergeTree
ORDER BY (chrom, pos, ref, alt)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
""")

with open(f"{out}/select_{table}.sql", "w") as f:
    f.write(f"-- GENERATED by lib/bio/vcf-schema.py: vcf2tsv output -> {table}. Do not edit.\nSELECT\n")
    f.write("    chrom,\n    toUInt32(pos) AS pos,\n    ref,\n    alt,\n")
    f.write("    arrayFilter(x -> x NOT IN ('', '.'), splitByChar(';', id)) AS rsids,\n")
    f.write("    toFloat32OrNull(qual) AS qual,\n")
    f.write("    arrayFilter(x -> x NOT IN ('', '.', 'PASS'), splitByChar(';', filter)) AS filters,\n")
    f.write(",\n".join(exprs))
    if genotypes:
        f.write(",\n    arrayMap(x -> toUInt16(x), arrayFilter(x -> x != '', splitByChar(',', gt_hap1))) AS hap1_alt"
                ",\n    arrayMap(x -> toUInt16(x), arrayFilter(x -> x != '', splitByChar(',', gt_hap2))) AS hap2_alt"
                ",\n    arrayMap(x -> toUInt16(x), arrayFilter(x -> x != '', splitByChar(',', gt_missing))) AS missing")
    f.write("\nFROM table\n")

with open(f"{out}/fields_{table}.txt", "w") as f:
    for fid, *_ in info:
        f.write(fid + "\n")

structure = ", ".join(["chrom String", "pos String", "id String", "ref String", "alt String", "qual String", "filter String"]
                      + [f"f{i} String" for i in range(1, len(info) + 1)]
                      + (["gt_hap1 String", "gt_hap2 String", "gt_missing String"] if genotypes else []))
with open(f"{out}/structure_{table}.txt", "w") as f:
    f.write(structure + "\n")
print(f"{table}: {len(cols)} columns from {len(info)} INFO fields", file=sys.stderr)
