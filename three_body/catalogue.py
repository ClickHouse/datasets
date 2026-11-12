#!/usr/bin/env python3
"""Turn the six periodic-orbit catalogues of sjtu-liao/three-body into one table.

Every catalogue states its initial conditions as a handful of free parameters plus a convention
in its header - "initial positions (-1,0), (1,0), (0,0), initial velocities (v1,v2), (v1,v2),
(-2v1,-2v2)" - and each catalogue's convention is different. Keeping the free parameters would
mean reading six papers before you could integrate anything, so this resolves every one of them
into the same eighteen numbers: three positions and three velocities in three dimensions.

Reads the repository, writes TSV to stdout. Column order is fixed by three_body_orbits.sql.
"""
import html
import os
import re
import sys

REPO = sys.argv[1]

# Families, in the order they get their ids. The id is dense and starts at 1; it is stable as
# long as the upstream files do not change, which for the supplementary data of published
# papers is a safe assumption.
FAMILIES = ["equal_mass_planar", "unequal_mass_planar", "free_fall",
            "non_hierarchical", "three_d", "piano_trio"]

TAGS = re.compile(r"<[^>]*>")
NUM = r"[-+]?\d+\.?\d*(?:[eE][-+]?\d+)?"


def text(s):
    """Strip tags and entities from an HTML cell and squeeze the whitespace."""
    return " ".join(html.unescape(TAGS.sub(" ", s)).split())


def rows_of(path):
    """Yield the <tr> blocks of one of the .md files as lists of cell texts.

    They are hand-written HTML tables with the closing </tr> missing more often than not, so
    splitting on the opening tag is the only thing that works. The href of the picture link is
    kept alongside, because the file name is the one unambiguous identifier in these files -
    the visible label is five levels of <sup> and <sub> that differ between the word file and
    the picture file for the same orbit.
    """
    body = open(os.path.join(REPO, path), encoding="utf-8").read()
    for block in body.split("<tr>")[1:]:
        cells = [text(c) for c in re.findall(r"<t[hd][^>]*>(.*?)</t[hd]>", block, re.S)]
        hrefs = re.findall(r'href="([^"]+)"', block)
        if cells:
            yield cells, hrefs


def basename(href):
    return href.rsplit("/", 1)[-1].removesuffix(".png")


BROKEN = []


def sphere_of(picture, stated):
    """The shape-sphere plot that goes with a real-space plot.

    Every one of the 2,360 pictures on disk follows the same rule - `sphere_` in front of the
    real-space file name - so the name is derived rather than taken from the link in the page.
    It has to be: the links for the 401 orbits with m3 = 0.75 all point at `sphere_*-0.8-*.png`,
    which does not exist, while the real-space link beside them correctly says 0.75. An upstream
    typo in one block of one table, and following it would have lost a quarter of the
    shape-sphere pictures of that family.
    """
    derived = "sphere_" + picture.rsplit("/", 1)[-1]
    if stated and stated.rsplit("/", 1)[-1] != derived:
        BROKEN.append((stated, derived))
    return derived


def fixed_width(path, skip):
    """Yield whitespace-separated fields of a plain text catalogue, past its header."""
    with open(os.path.join(REPO, path), encoding="utf-8") as f:
        for i, line in enumerate(f):
            if i < skip or not line.strip() or line.startswith("-"):
                continue
            yield line.split()


def planar(m, r, v):
    """Lift a planar state into three dimensions."""
    return m, [(x, y, 0.0) for x, y in r], [(x, y, 0.0) for x, y in v]


# ---------------------------------------------------------------------------- the free group words

def word_index(path, key):
    """<th>label</th><td>word</td> keyed by whatever key() makes of the label."""
    out = {}
    for cells, _ in rows_of(path):
        if len(cells) == 2 and cells[1] and cells[0] != "Class and number":
            k = key(cells[0])
            if k:
                out[k] = cells[1]
    return out


# "I.A i.c. 1" -> ("I.A", 1); "I.A i.c. 1 (0.5)" -> ("I.A", 0.5, 1); "F 1 (1,1,1)" -> "F1(1,1,1)"
def key_equal(label):
    m = re.match(r"^([IVX]+\.[A-Z]+)\D*?(\d+)\s*$", label)
    return f"{m.group(1)}-{m.group(2)}" if m else None


def key_unequal(label):
    m = re.match(r"^([IVX]+\.[A-Z]+)\D*?(\d+)\s*\(([\d.]+)\)\s*$", label)
    return f"{m.group(1)}-{m.group(3)}-{m.group(2)}" if m else None


def key_freefall(label):
    m = re.match(r"^F\s*(\d+)\s*\(([^)]*)\)\s*$", label)
    return f"F{m.group(1)}({m.group(2).replace(' ', '')})" if m else None


# ---------------------------------------------------------------------------- the six catalogues

def equal_mass_planar():
    words = word_index("three-body-free-group-word.md", key_equal)
    for cells, hrefs in rows_of("three-body-pictures.md"):
        if len(cells) < 6 or not re.match(rf"^{NUM}$", cells[1]):
            continue
        name = basename(hrefs[0])                      # data/I.A-1.png -> I.A-1
        cls, number = name.rsplit("-", 1)
        v1, v2, T, Tstar, Lf = (float(cells[i]) for i in range(1, 6))
        m, r, v = planar([1.0, 1.0, 1.0],
                         [(-1, 0), (1, 0), (0, 0)],
                         [(v1, v2), (v1, v2), (-2 * v1, -2 * v2)])
        yield dict(orbit=name, cls=cls, number=int(number), m=m, r=r, v=v, period=T,
                   scaled_period=Tstar, word_length=int(Lf),
                   word=words.get(name, ""), picture=hrefs[0],
                   sphere=sphere_of(hrefs[0], hrefs[1] if len(hrefs) > 1 else ""))


def unequal_mass_planar():
    words = word_index("three-body-unequal-mass-free-group-word.md", key_unequal)
    for cells, hrefs in rows_of("three-body-unequal-mass-pictures.md"):
        if len(cells) < 6 or not re.match(rf"^{NUM}$", cells[1]):
            continue
        name = basename(hrefs[0])                      # I.A-0.5-1
        cls, m3, number = name.rsplit("-", 2)
        v1, v2, T, Tstar, Lf = (float(cells[i]) for i in range(1, 6))
        m3 = float(m3)
        m, r, v = planar([1.0, 1.0, m3],
                         [(-1, 0), (1, 0), (0, 0)],
                         [(v1, v2), (v1, v2), (-2 * v1 / m3, -2 * v2 / m3)])
        yield dict(orbit=name, cls=cls, number=int(number), m=m, r=r, v=v, period=T,
                   scaled_period=Tstar, word_length=int(Lf),
                   word=words.get(name, ""), picture=hrefs[0],
                   sphere=sphere_of(hrefs[0], hrefs[1] if len(hrefs) > 1 else ""))


def free_fall():
    words = word_index("free-fall-3b-free-group-word.md", key_freefall)
    for cells, hrefs in rows_of("free-fall-3b-pictures.md"):
        if len(cells) < 4 or not re.match(rf"^{NUM}$", cells[1]):
            continue
        name = basename(hrefs[0])                      # Fa_1
        label = key_freefall(cells[0])
        masses = [float(s) for s in label[label.index("(") + 1:-1].split(",")]
        x, y, T = (float(cells[i]) for i in range(1, 4))
        # Every body starts at rest. This is the free-fall problem: the orbit is periodic
        # because the three bodies come back to the same resting triangle.
        m, r, v = planar(masses, [(-0.5, 0), (0.5, 0), (x, y)], [(0, 0), (0, 0), (0, 0)])
        letter, number = name.split("_")
        yield dict(orbit=name, cls=letter, number=int(number), m=m, r=r, v=v, period=T,
                   scaled_period=None, word_length=None,
                   word=words.get(label, ""), picture=hrefs[0],
                   sphere=sphere_of(hrefs[0], hrefs[1] if len(hrefs) > 1 else ""))


def non_hierarchical():
    # m1 m2 m3 x_1 v_1 v_2 T stability
    for n, f in enumerate(fixed_width("non-hierarchical-3b-supplementary_data.txt", 6), 1):
        if len(f) != 8:
            continue
        m1, m2, m3, x1, v1, v2, T = (float(x) for x in f[:7])
        m, r, v = planar([m1, m2, m3],
                         [(x1, 0), (1, 0), (0, 0)],
                         [(0, v1), (0, v2), (0, -(m1 * v1 + m2 * v2) / m3)])
        yield dict(orbit=f"N-{n}", cls="", number=n, m=m, r=r, v=v, period=T,
                   scaled_period=None, word_length=None, word="", stability=f[7],
                   picture="", sphere="")


def three_dimensional(path, family):
    topo = {}
    if family == "three_d":
        for f in fixed_width("topological-sequences-of-3D-periodic-orbits.txt", 3):
            if len(f) >= 3:
                topo[f[0]] = (f[1], f[2])
    # O_{1}(0.1) z_0 v_x v_y v_z T stability
    for f in fixed_width(path, 5):
        if len(f) != 7:
            continue
        label = f[0]
        number, m3 = re.match(r"O_\{(\d+)\}\(([\d.]+)\)", label).groups()
        m3 = float(m3)
        z0, vx, vy, vz, T = (float(x) for x in f[1:6])
        seq, red = topo.get(label, ("", ""))
        yield dict(orbit=f"O{number}({m3})", cls="", number=int(number),
                   m=[1.0, 1.0, m3],
                   r=[(-1.0, 0.0, 0.0), (1.0, 0.0, 0.0), (0.0, 0.0, z0)],
                   v=[(vx, vy, vz), (vx, vy, -vz), (-2 * vx / m3, -2 * vy / m3, 0.0)],
                   period=T, scaled_period=None, word_length=None, word="",
                   stability=f[6], topo=seq, reduced=red, picture="", sphere="")


SOURCES = {
    "equal_mass_planar":   (equal_mass_planar, "three-body-pictures.md"),
    "unequal_mass_planar": (unequal_mass_planar, "three-body-unequal-mass-pictures.md"),
    "free_fall":           (free_fall, "free-fall-3b-pictures.md"),
    "non_hierarchical":    (non_hierarchical, "non-hierarchical-3b-supplementary_data.txt"),
    "three_d":             (lambda: three_dimensional("initial-condition-of-3D-periodic-orbits.txt", "three_d"),
                            "initial-condition-of-3D-periodic-orbits.txt"),
    "piano_trio":          (lambda: three_dimensional("initial-condition-of-piano-trio-orbits-of-3D-three-body-problem.txt", "piano_trio"),
                            "initial-condition-of-piano-trio-orbits-of-3D-three-body-problem.txt"),
}


def energy(m, r, v):
    """Total energy, G = 1. Also the scale that makes T* = T|E|^(3/2) comparable across orbits."""
    e = sum(0.5 * m[i] * sum(c * c for c in v[i]) for i in range(3))
    for i in range(3):
        for j in range(i + 1, 3):
            d = sum((r[i][k] - r[j][k]) ** 2 for k in range(3)) ** 0.5
            e -= m[i] * m[j] / d
    return e


def angular_momentum(m, r, v):
    """The z component in the planar families, the magnitude in general."""
    L = [0.0, 0.0, 0.0]
    for i in range(3):
        x, y, z = r[i]
        vx, vy, vz = v[i]
        L[0] += m[i] * (y * vz - z * vy)
        L[1] += m[i] * (z * vx - x * vz)
        L[2] += m[i] * (x * vy - y * vx)
    return L


def g(x):
    return "\\N" if x is None else (repr(x) if isinstance(x, float) else str(x))


def main():
    oid = 0
    out = sys.stdout
    for family in FAMILIES:
        fn, source = SOURCES[family]
        for o in fn():
            oid += 1
            m, r, v = o["m"], o["r"], o["v"]
            L = angular_momentum(m, r, v)
            fields = [oid, family, o["orbit"], o["cls"], o["number"],
                      3 if family in ("three_d", "piano_trio") else 2]
            fields += m
            fields += [c for p in r for c in p]
            fields += [c for p in v for c in p]
            fields += [o["period"], o["scaled_period"],
                       energy(m, r, v), L[0], L[1], L[2],
                       o["word"], o["word_length"],
                       o.get("topo", ""), o.get("reduced", ""), o.get("stability", ""),
                       o["picture"].rsplit("/", 1)[-1] if o["picture"] else "",
                       o["sphere"].rsplit("/", 1)[-1] if o["sphere"] else "",
                       source]
            out.write("\t".join(g(x) for x in fields) + "\n")
    if BROKEN:
        print(f"{len(BROKEN)} shape-sphere links in the source point at a file that is not "
              f"there (e.g. {BROKEN[0][0]} -> {BROKEN[0][1]}); derived instead", file=sys.stderr)


main()
