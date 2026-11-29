#!/usr/bin/env python3
"""Turns COD CIF files into TabSeparated rows for cod_structures.

    parse_cif.py <root dir> < relative paths, one per line  > rows.tsv

Each path is like 1/00/00/1000000.cif, relative to <root dir>, and becomes one row: the fields
the table has columns for, and the file itself, byte for byte. A file is decoded as Latin-1 for
parsing - every byte maps to one character and back, so nothing is lost or replaced - and every
text field is written back out as the same bytes. CIF 1.1 is ASCII in principle; COD has files
with UTF-8 and with Latin-1 in author names and titles, and both arrive in the table as they are
in the file.

The parser is a CIF 1.1 tokenizer, not a validator: text fields (lines between `;` delimiters),
quoted and bare values, comments, `loop_`. The first value of a tag wins (COD files hold one data
block). Array fields are joined with \\x1e, which the loader splits; the TSV escaping is done once
here, for the TSV layer only.

Prints `parsed <n> files` on stderr at the end; the loader checks it against the listing.
"""
import os
import re
import sys

SEP = "\x1e"

# Tags whose values are wanted (lower case: CIF tags are case-insensitive).
WANT = {
    "_cod_database_code", "_cod_duplicate_entry", "_cod_database_fobs_code",
    "_publ_section_title", "_journal_name_full", "_journal_year", "_journal_volume",
    "_journal_issue", "_journal_page_first", "_journal_page_last", "_journal_paper_doi",
    "_chemical_formula_sum", "_chemical_formula_moiety", "_chemical_formula_weight",
    "_chemical_name_mineral", "_chemical_name_systematic", "_chemical_name_common",
    "_cell_length_a", "_cell_length_b", "_cell_length_c",
    "_cell_angle_alpha", "_cell_angle_beta", "_cell_angle_gamma",
    "_cell_volume", "_cell_formula_units_z",
    "_space_group_name_h-m_alt", "_symmetry_space_group_name_h-m",
    "_space_group_name_hall", "_symmetry_space_group_name_hall",
    "_space_group_it_number", "_symmetry_int_tables_number",
    "_space_group_crystal_system", "_symmetry_cell_setting",
    "_diffrn_ambient_temperature", "_cell_measurement_temperature",
    "_diffrn_ambient_pressure", "_cell_measurement_pressure",
    "_diffrn_radiation_type", "_diffrn_radiation_wavelength",
    "_refine_ls_r_factor_gt", "_refine_ls_r_factor_obs", "_refine_ls_wr_factor_ref",
    "_refine_ls_goodness_of_fit_ref", "_exptl_crystal_density_diffrn",
}
# Loop columns whose values are wanted in full.
WANT_LOOP = {"_publ_author_name"}
# A loop containing any of these is the atom-site loop; its row count is the number of sites.
ATOM_SITE = {"_atom_site_label", "_atom_site_fract_x"}

NUM = re.compile(r"^([-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?)(?:\(\d+\))?$")
ELEMENT = re.compile(r"([A-Z][a-z]?)")
REVISION = re.compile(r"^#\$Revision:\s*(\d+)\s*\$", re.M)
SVNDATE = re.compile(r"^#\$Date:\s*(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d) ([-+]\d{4})", re.M)


def tokens(text):
    """Yields (kind, value): kind is 'tag', 'loop', 'data', 'other' (save_/global_/stop_) or 'val'."""
    n = len(text)
    pos = 0
    while pos < n:
        if text[pos] == ";":
            # A text field: from after the ';' to the next line that starts with ';'.
            end = text.find("\n;", pos)
            if end < 0:
                yield ("val", text[pos + 1:])
                return
            v = text[pos + 1:end]
            if v.endswith("\r"):
                v = v[:-1]
            yield ("val", v[1:] if v.startswith("\n") else v)
            nl = text.find("\n", end + 2)
            # Anything after the closing ';' on the same line is tokenized normally.
            rest_start, pos = end + 2, (n if nl < 0 else nl + 1)
            line = text[rest_start:pos]
        else:
            nl = text.find("\n", pos)
            end = n if nl < 0 else nl
            line = text[pos:end]
            pos = end + 1
        if "'" not in line and '"' not in line and "#" not in line:
            words = [(w, False) for w in line.split()]
        else:
            words = split_line(line)
        for w, quoted in words:
            if quoted:
                yield ("val", w)
            elif w[0] == "_":
                yield ("tag", w.lower())
            else:
                lw = w.lower()
                if lw == "loop_":
                    yield ("loop", w)
                elif lw.startswith("data_"):
                    yield ("data", w)
                elif lw.startswith(("save_", "global_", "stop_")):
                    yield ("other", w)
                else:
                    yield ("val", w)


def split_line(line):
    """Tokens of one line that has quotes or a '#': a list of (text, quoted)."""
    out = []
    i, n = 0, len(line)
    while i < n:
        c = line[i]
        if c in " \t\r":
            i += 1
            continue
        if c == "#":
            break
        if c in "'\"":
            # A quote closes only when followed by whitespace or the end of the line.
            j = i + 1
            while True:
                j = line.find(c, j)
                if j < 0:
                    out.append((line[i + 1:].rstrip("\r"), True))
                    return out
                if j + 1 >= n or line[j + 1] in " \t\r":
                    out.append((line[i + 1:j], True))
                    i = j + 1
                    break
                j += 1
            continue
        j = i
        while j < n and line[j] not in " \t\r":
            j += 1
        out.append((line[i:j], False))
        i = j
    return out


def parse(text):
    tags, loops = {}, {k: [] for k in WANT_LOOP}
    n_sites = 0
    blocks = 0
    mode, pending = "normal", None
    loop_tags, idx, loop_is_sites = [], 0, False

    def close_loop():
        nonlocal n_sites
        if mode == "body" and loop_is_sites and loop_tags and not n_sites:
            n_sites = idx // len(loop_tags)

    for kind, v in tokens(text):
        if kind == "val":
            if mode == "head":
                mode, idx = "body", 0
            if mode == "body":
                if loop_tags:
                    col = loop_tags[idx % len(loop_tags)]
                    if col in loops:
                        loops[col].append(v)
                idx += 1
            elif pending is not None:
                if pending in WANT and pending not in tags:
                    tags[pending] = v
                pending = None
            continue
        if kind == "tag":
            if mode == "head":
                loop_tags.append(v)
                if v in ATOM_SITE:
                    loop_is_sites = True
                continue
            close_loop()
            mode, pending = "normal", v
            continue
        close_loop()
        pending = None
        if kind == "loop":
            mode, loop_tags, idx, loop_is_sites = "head", [], 0, False
        else:
            mode = "normal"
            if kind == "data":
                blocks += 1
    close_loop()
    return tags, loops, n_sites, blocks


def clean(v):
    return "" if v is None or v in ("?", ".") else v


def num(v):
    v = clean(v)
    m = NUM.match(v.strip()) if v else None
    return m.group(1) if m else ""


def esc(s):
    return s.replace("\\", "\\\\").replace("\t", "\\t").replace("\n", "\\n").replace("\r", "\\r")


def first(tags, *names):
    for k in names:
        if k in tags and clean(tags[k]) != "":
            return tags[k]
    return ""


def row(rel, path):
    with open(path, "rb") as f:
        data = f.read()
    st = os.stat(path)
    text = data.decode("latin-1")
    tags, loops, n_sites, blocks = parse(text)
    head = text[:2000]
    m = REVISION.search(head)
    revision = m.group(1) if m else ""
    m = SVNDATE.search(head)
    svn_date = (m.group(1) + " " + m.group(2)) if m else ""
    cod_id = os.path.basename(rel)[:-4]
    formula = clean(first(tags, "_chemical_formula_sum")).strip()
    elements = sorted(set(ELEMENT.findall(formula)))
    fields = [
        cod_id, rel, str(st.st_size), str(int(st.st_mtime)), revision, svn_date, str(blocks),
        clean(tags.get("_cod_database_code", "")),
        num(tags.get("_cod_duplicate_entry")),
        num(tags.get("_cod_database_fobs_code")),
        SEP.join(clean(a) for a in loops["_publ_author_name"] if clean(a)),
        clean(first(tags, "_publ_section_title")).strip(),
        clean(first(tags, "_journal_name_full")).strip(),
        num(tags.get("_journal_year")),
        clean(first(tags, "_journal_volume")),
        clean(first(tags, "_journal_issue")),
        clean(first(tags, "_journal_page_first")),
        clean(first(tags, "_journal_page_last")),
        clean(first(tags, "_journal_paper_doi")).strip(),
        formula,
        clean(first(tags, "_chemical_formula_moiety")).strip(),
        num(tags.get("_chemical_formula_weight")),
        SEP.join(elements),
        clean(first(tags, "_chemical_name_mineral")).strip(),
        clean(first(tags, "_chemical_name_systematic")).strip(),
        clean(first(tags, "_chemical_name_common")).strip(),
        num(tags.get("_cell_length_a")), num(tags.get("_cell_length_b")), num(tags.get("_cell_length_c")),
        num(tags.get("_cell_angle_alpha")), num(tags.get("_cell_angle_beta")), num(tags.get("_cell_angle_gamma")),
        num(tags.get("_cell_volume")), num(tags.get("_cell_formula_units_z")),
        clean(first(tags, "_space_group_name_h-m_alt", "_symmetry_space_group_name_h-m")).strip(),
        clean(first(tags, "_space_group_name_hall", "_symmetry_space_group_name_hall")).strip(),
        num(first(tags, "_space_group_it_number", "_symmetry_int_tables_number")),
        clean(first(tags, "_space_group_crystal_system", "_symmetry_cell_setting")).strip(),
        num(first(tags, "_diffrn_ambient_temperature", "_cell_measurement_temperature")),
        num(first(tags, "_diffrn_ambient_pressure", "_cell_measurement_pressure")),
        clean(first(tags, "_diffrn_radiation_type")).strip(),
        num(tags.get("_diffrn_radiation_wavelength")),
        num(first(tags, "_refine_ls_r_factor_gt", "_refine_ls_r_factor_obs")),
        num(tags.get("_refine_ls_wr_factor_ref")),
        num(tags.get("_refine_ls_goodness_of_fit_ref")),
        num(tags.get("_exptl_crystal_density_diffrn")),
        str(n_sites),
        text,
    ]
    return "\t".join(esc(x) for x in fields) + "\n"


def main():
    root = sys.argv[1]
    out = sys.stdout.buffer
    n = 0
    for line in sys.stdin:
        rel = line.strip()
        if not rel:
            continue
        out.write(row(rel, os.path.join(root, rel)).encode("latin-1"))
        n += 1
    out.flush()
    print(f"parsed {n} files", file=sys.stderr, flush=True)


if __name__ == "__main__":
    main()
