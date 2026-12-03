"""AMCSD cif.zip -> one JSON object per line, one line per CIF file in the archive.

    python3 -I parse.py <cif.zip> <out.ndjson>

The archive holds two kinds of file, told apart by name:

    <name>__<id>.cif               the AMCSD's own standardised CIF of structure <id>: one data
                                   block, the same small set of tags in every file
    <name>__original__<id>.cif     the CIF as the authors deposited it (since 2023, ~1% of ids):
                                   any number of data blocks, any tags

Every file becomes a row, `kind` telling the two apart. An original is parsed from its first data
block only and is always there verbatim in `cif`. Originals are not folded into the standard row
of the same id because 69 of the 218 in the 2026-10 archive have no standard file with their id.
<name> is the mineral name, or the formula for a synthetic phase, and is not unique per id: four
ids have two standardised files under two names (Microlite and Oxycalciomicrolite), so the key is
the file name.

Every value is written as a string, exactly as it is in the file, uncertainties included -
`7.176(3)` - and the SQL converts it. Nothing is inferred here. Counts go to stderr as
`parse: <rows> rows <n> standard <m> original <k> skipped` for the loader to check against the
zip listing.
"""
import json
import re
import sys
import zipfile

NAME_RE = re.compile(r'^(?P<name>.*?)__(?P<orig>original__)?(?P<id>\d{7})\.cif$')


def tokens(text):
    """CIF 1.1 tokens: (kind, value). kind is 'tag', 'loop', 'data' or 'value'."""
    lines = text.splitlines()
    # Every AMCSD file ends in a bare `END` line, which is not CIF: read as a value it lands in the
    # last loop and shifts every column of the atom table by one.
    while lines and lines[-1].strip() in ('', 'END'):
        lines.pop()
    i = 0
    while i < len(lines):
        line = lines[i]
        if line.startswith(';'):
            # A text field runs from a line starting with ';' to the next such line.
            buf = [line[1:]]
            i += 1
            while i < len(lines) and not lines[i].startswith(';'):
                buf.append(lines[i])
                i += 1
            i += 1
            yield 'value', '\n'.join(buf).strip()
            continue
        j = 0
        n = len(line)
        while j < n:
            c = line[j]
            if c in ' \t':
                j += 1
                continue
            if c == '#':
                break
            if c in '\'"':
                # A quoted value ends at the same quote followed by whitespace or the end of line;
                # a quote inside the value (O'Brien) is allowed when not followed by a blank.
                k = j + 1
                while k < n and not (line[k] == c and (k + 1 == n or line[k + 1] in ' \t')):
                    k += 1
                yield 'value', line[j + 1:k]
                j = k + 1
                continue
            k = j
            while k < n and line[k] not in ' \t':
                k += 1
            w = line[j:k]
            lw = w.lower()
            if w.startswith('_'):
                yield 'tag', w
            elif lw == 'loop_':
                yield 'loop', w
            elif lw.startswith('data_'):
                yield 'data', w
            else:
                yield 'value', w
            j = k
        i += 1


def parse_block(text):
    """The first data block: ({tag: value}, {tag: [values]}) with tags lower-cased."""
    scalars, loops = {}, {}
    toks = list(tokens(text))
    i, seen_data = 0, False
    while i < len(toks):
        kind, v = toks[i]
        if kind == 'data':
            if seen_data:
                break
            seen_data = True
            i += 1
        elif kind == 'loop':
            i += 1
            names = []
            while i < len(toks) and toks[i][0] == 'tag':
                names.append(toks[i][1].lower())
                i += 1
            vals = []
            while i < len(toks) and toks[i][0] == 'value':
                vals.append(toks[i][1])
                i += 1
            if names:
                for k, name in enumerate(names):
                    loops[name] = vals[k::len(names)]
        elif kind == 'tag':
            if i + 1 < len(toks) and toks[i + 1][0] == 'value':
                scalars[v.lower()] = toks[i + 1][1]
                i += 2
            else:
                scalars[v.lower()] = ''
                i += 1
        else:
            i += 1
    return scalars, loops


def main():
    src, out = sys.argv[1], sys.argv[2]
    zf = zipfile.ZipFile(src)
    files, skipped = [], []
    kinds = {'standard': 0, 'original': 0}
    for info in zf.infolist():
        if info.is_dir():
            continue
        m = NAME_RE.match(info.filename.rsplit('/', 1)[-1])
        if not m:
            skipped.append(info.filename)
            continue
        files.append((m, info))
    with open(out, 'w', encoding='utf-8') as fo:
        for m, info in files:
            raw = zf.read(info).decode('utf-8', errors='replace')
            s, lp = parse_block(raw)
            kind = 'original' if m.group('orig') else 'standard'
            kinds[kind] += 1
            row = {
                'amcsd_id': m.group('id'),
                'kind': kind,
                'file_name': info.filename,
                'file_time': '%04d-%02d-%02d %02d:%02d:%02d' % info.date_time,
                'name': m.group('name'),
                'database_code': s.get('_database_code_amcsd', ''),
                'mineral': s.get('_chemical_name_mineral', ''),
                'formula_title': s.get('_amcsd_formula_title', ''),
                'formula_sum': s.get('_chemical_formula_sum', ''),
                'authors': lp.get('_publ_author_name') or ([s['_publ_author_name']] if s.get('_publ_author_name') else []),
                'journal': s.get('_journal_name_full', ''),
                'volume': s.get('_journal_volume', ''),
                'year': s.get('_journal_year', ''),
                'page_first': s.get('_journal_page_first', ''),
                'page_last': s.get('_journal_page_last', ''),
                'title': s.get('_publ_section_title', ''),
                'locality': s.get('_chemical_compound_source', ''),
                'a': s.get('_cell_length_a', ''),
                'b': s.get('_cell_length_b', ''),
                'c': s.get('_cell_length_c', ''),
                'alpha': s.get('_cell_angle_alpha', ''),
                'beta': s.get('_cell_angle_beta', ''),
                'gamma': s.get('_cell_angle_gamma', ''),
                'cell_volume': s.get('_cell_volume', ''),
                'density': s.get('_exptl_crystal_density_diffrn', ''),
                'space_group': s.get('_symmetry_space_group_name_h-m', '') or s.get('_space_group_name_h-m_alt', ''),
                'symops': lp.get('_space_group_symop_operation_xyz') or lp.get('_symmetry_equiv_pos_as_xyz') or [],
                'atom_label': lp.get('_atom_site_label', []),
                'atom_x': lp.get('_atom_site_fract_x', []),
                'atom_y': lp.get('_atom_site_fract_y', []),
                'atom_z': lp.get('_atom_site_fract_z', []),
                'atom_occupancy': lp.get('_atom_site_occupancy', []),
                'atom_u_iso': lp.get('_atom_site_u_iso_or_equiv', []),
                'cif': raw,
            }
            fo.write(json.dumps(row, ensure_ascii=False))
            fo.write('\n')
    print('parse: %d rows %d standard %d original %d skipped' % (
        len(files), kinds['standard'], kinds['original'], len(skipped)), file=sys.stderr)
    for f in skipped[:20]:
        print('parse: skipped %s' % f, file=sys.stderr)


if __name__ == '__main__':
    main()
