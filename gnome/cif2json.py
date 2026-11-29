"""Turns GNoME's by_id.zip (one pymatgen-written CIF per material) into JSON lines.

    python3 -I cif2json.py by_id.zip > structures.jsonl

One object per CIF: material_id (the file name), the six cell parameters, the lattice matrix,
species and fractional positions of every site, the occupancy of every site, and the CIF text.

Every GNoME CIF is written in P1 with the single symmetry operation 'x, y, z', so the atom_site
loop is the whole cell. That is checked, not assumed: a CIF with any other operation, a missing
cell parameter, or an atom count different from _chemical_formula_sum is an error, because the
positions would then describe only part of the cell.

The lattice matrix is rebuilt from a, b, c, alpha, beta, gamma with pymatgen's convention
(Lattice.from_parameters, vesta=False): c along z, a in the xz plane. A CIF does not carry the
orientation, so this is the orientation pymatgen itself would read it back in.
"""
import json
import math
import re
import sys
import zipfile

CELL = ('_cell_length_a', '_cell_length_b', '_cell_length_c',
        '_cell_angle_alpha', '_cell_angle_beta', '_cell_angle_gamma')


def lattice_from_parameters(a, b, c, alpha, beta, gamma):
    ar, br, gr = math.radians(alpha), math.radians(beta), math.radians(gamma)
    val = (math.cos(ar) * math.cos(br) - math.cos(gr)) / (math.sin(ar) * math.sin(br))
    val = max(-1.0, min(1.0, val))
    gamma_star = math.acos(val)
    va = [a * math.sin(br), 0.0, a * math.cos(br)]
    vb = [-b * math.sin(ar) * math.cos(gamma_star), b * math.sin(ar) * math.sin(gamma_star), b * math.cos(ar)]
    vc = [0.0, 0.0, float(c)]
    return [va, vb, vc]


def parse(text, name):
    lines = text.splitlines()
    tags = {}
    loops = []
    i = 0
    while i < len(lines):
        ln = lines[i].strip()
        if ln == 'loop_':
            cols = []
            i += 1
            while i < len(lines) and lines[i].strip().startswith('_'):
                cols.append(lines[i].strip())
                i += 1
            rows = []
            while i < len(lines):
                s = lines[i].strip()
                if not s or s.startswith('_') or s == 'loop_' or s.startswith('data_') or s.startswith('#'):
                    break
                rows.append(s)
                i += 1
            loops.append((cols, rows))
            continue
        if ln.startswith('_'):
            parts = ln.split(None, 1)
            tags[parts[0]] = parts[1].strip() if len(parts) > 1 else ''
        i += 1
    cell = []
    for t in CELL:
        if t not in tags:
            raise ValueError(f'{name}: no {t}')
        cell.append(float(tags[t]))
    ops = sites = None
    for cols, rows in loops:
        if '_symmetry_equiv_pos_as_xyz' in cols:
            ops = rows
        if '_atom_site_fract_x' in cols:
            sites = (cols, rows)
    if ops is None or len(ops) != 1 or not re.fullmatch(r"1\s+'x, y, z'", ops[0]):
        raise ValueError(f'{name}: not a P1 cell with the identity as its only operation: {ops!r}')
    if sites is None:
        raise ValueError(f'{name}: no atom_site loop')
    cols, rows = sites
    ix = {c: k for k, c in enumerate(cols)}
    species, positions, occupancies = [], [], []
    for r in rows:
        f = r.split()
        if len(f) != len(cols):
            raise ValueError(f'{name}: atom_site row with {len(f)} fields, expected {len(cols)}: {r!r}')
        species.append(f[ix['_atom_site_type_symbol']])
        positions.append([float(f[ix['_atom_site_fract_x']]), float(f[ix['_atom_site_fract_y']]),
                          float(f[ix['_atom_site_fract_z']])])
        occupancies.append(float(f[ix['_atom_site_occupancy']]) if '_atom_site_occupancy' in ix else 1.0)
    # _chemical_formula_sum 'Hf12 Al8 Au4 N4' - the atom count the site loop must add up to.
    fs = tags.get('_chemical_formula_sum', '').strip("'")
    total = sum(float(m.group(2) or 1) for m in re.finditer(r'([A-Z][a-z]?)([0-9.]*)', fs))
    if fs and abs(total - len(species)) > 1e-6:
        raise ValueError(f'{name}: {len(species)} sites but formula sum {fs!r}')
    return cell, species, positions, occupancies


def main():
    n = 0
    out = sys.stdout
    with zipfile.ZipFile(sys.argv[1]) as z:
        for info in z.infolist():
            if info.is_dir() or not info.filename.upper().endswith('.CIF'):
                continue
            mid = info.filename.rsplit('/', 1)[-1].rsplit('.', 1)[0]
            text = z.read(info).decode('utf-8')
            cell, species, positions, occ = parse(text, info.filename)
            out.write(json.dumps({
                'material_id': mid,
                'a': cell[0], 'b': cell[1], 'c': cell[2],
                'alpha': cell[3], 'beta': cell[4], 'gamma': cell[5],
                'lattice': lattice_from_parameters(*cell),
                'species': species, 'positions': positions, 'occupancies': occ,
                'cif': text,
            }, separators=(',', ':')) + '\n')
            n += 1
    print(f'cif2json: {n} structures', file=sys.stderr)


if __name__ == '__main__':
    main()
