"""Converts the MovieLens files that ClickHouse cannot read as they stand into TabSeparated.

    python3 -I convert.py <entity> <release> <release directory>

entity is one of movies, users, ratings, tags. Run with -I: the release directory is
downloaded data, and nothing in it may be imported.

What needs converting, and why:
  - ml-100k is pipe- and tab-separated, its genres are nineteen 0/1 columns, and u.item is
    Latin-1;
  - ml-1m and ml-10m separate fields with '::', which no ClickHouse format takes; ml-1m's
    movies.dat is Latin-1 too;
  - every release's movies need the title split into name and year, and that rule should be
    written once.
The CSV ratings, tags, links and genome files of ml-20m and later go straight into ClickHouse.

A '::' file is split on the first separators and the last one, not on every one: ml-10m has
a user who tagged a film ':-)', which is the line '30210::3977:::-)::1141863662'.
"""
import csv
import io
import re
import sys

entity, release, src = sys.argv[1], sys.argv[2], sys.argv[3]
out = io.TextIOWrapper(sys.stdout.buffer, encoding="utf-8", newline="\n")

# ml-1m's occupation codes, from its README.
ML1M_OCCUPATIONS = [
    "other", "academic/educator", "artist", "clerical/admin", "college/grad student",
    "customer service", "doctor/health care", "executive/managerial", "farmer", "homemaker",
    "K-12 student", "lawyer", "programmer", "retired", "sales/marketing", "scientist",
    "self-employed", "technician/engineer", "tradesman/craftsman", "unemployed", "writer",
]
ML1M_AGES = {1: "Under 18", 18: "18-24", 25: "25-34", 35: "35-44", 45: "45-49", 50: "50-55", 56: "56+"}
MONTHS = {m: i for i, m in enumerate(
    ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"], 1)}

# The year is the last parenthesised group, if it is four digits - optionally a range, which
# MovieLens uses for series: '(2007-2013)', '(2017-)', with a hyphen or an en dash.
YEAR = re.compile(r"^(.*?)\s*\((\d{4})(?:\s*[-\u2013]\s*(?:\d{4})?)?\)\s*$")


def esc(s):
    return s.replace("\\", "\\\\").replace("\t", "\\t").replace("\n", "\\n").replace("\r", "\\r")


def arr(items):
    # An array literal inside a TSV field is escaped once, for the literal - see the
    # TabSeparated array trap in the repository's notes. Tab and newline need the same pass.
    return "[" + ",".join("'" + i.replace("\\", "\\\\").replace("'", "\\'")
                               .replace("\t", "\\t").replace("\n", "\\n") + "'" for i in items) + "]"


def row(*fields):
    out.write("\t".join(fields) + "\n")


def nul(v):
    return "\\N" if v is None else str(v)


def split_title(title):
    m = YEAR.match(title)
    if not m:
        return title.strip(), None
    return m.group(1), int(m.group(2))


def lines(path, encoding):
    with open(path, encoding=encoding, newline="") as f:
        for n, line in enumerate(f, 1):
            yield n, line.rstrip("\r\n")


def dcolon(line, n_fields, path, n):
    p = line.split("::")
    if len(p) < n_fields:
        sys.exit(f"{path}:{n}: {len(p)} fields, expected {n_fields}")
    if len(p) > n_fields:  # the free-text field held a '::' - keep it whole
        p = p[:n_fields - 2] + ["::".join(p[n_fields - 2:-1]), p[-1]]
    return p


def genres_list(s):
    g = [x for x in s.split("|") if x]
    return [] if g == ["(no genres listed)"] else g


def movie(movie_id, title, genres, release_date=None, imdb_url=""):
    name, year = split_title(title)
    row(str(int(movie_id)), esc(title), esc(name), nul(year), arr(genres), nul(release_date), esc(imdb_url))


def movies():
    if release == "ml-100k":
        names = [l.split("|")[0] for _, l in lines(f"{src}/u.genre", "ascii") if l]
        for n, l in lines(f"{src}/u.item", "latin-1"):
            p = l.split("|")
            if len(p) != 5 + len(names):
                sys.exit(f"u.item:{n}: {len(p)} fields")
            rd = None
            if p[2]:
                d, mon, y = p[2].split("-")
                rd = f"{y}-{MONTHS[mon]:02d}-{int(d):02d}"
            if p[3]:
                sys.exit(f"u.item:{n}: a video release date, which the release never has: {p[3]!r}")
            movie(p[0], p[1], [g for g, flag in zip(names, p[5:]) if flag == "1"], rd, p[4])
    elif release in ("ml-1m", "ml-10m"):
        path = f"{src}/movies.dat"
        for n, l in lines(path, "latin-1" if release == "ml-1m" else "utf-8"):
            p = dcolon(l, 3, path, n)
            movie(p[0], p[1], genres_list(p[2]))
    else:
        with open(f"{src}/movies.csv", encoding="utf-8", newline="") as f:
            r = csv.reader(f)
            if next(r) != ["movieId", "title", "genres"]:
                sys.exit("movies.csv: unexpected header")
            for p in r:
                if len(p) != 3:
                    sys.exit(f"movies.csv:{r.line_num}: {len(p)} fields")
                movie(p[0], p[1], genres_list(p[2]))


def users():
    if release == "ml-100k":
        for n, l in lines(f"{src}/u.user", "ascii"):
            uid, age, gender, occ, zipc = l.split("|")
            row(uid, gender, age, "", esc(occ), "\\N", esc(zipc))
    elif release == "ml-1m":
        path = f"{src}/users.dat"
        for n, l in lines(path, "ascii"):
            uid, gender, age, occ, zipc = dcolon(l, 5, path, n)
            row(uid, gender, age, ML1M_AGES[int(age)], ML1M_OCCUPATIONS[int(occ)], occ, esc(zipc))
    else:
        sys.exit(f"{release} has no users")


def ratings():
    if release == "ml-100k":
        # The seven split files are subsets of u.data; list for each rating the ones it is in.
        names = [f"u{i}.{s}" for i in range(1, 6) for s in ("base", "test")] + \
                [f"u{c}.{s}" for c in "ab" for s in ("base", "test")]
        member = {}
        for name in names:
            for n, l in lines(f"{src}/{name}", "ascii"):
                u, m, _, _ = l.split("\t")
                member.setdefault((u, m), []).append(name)
        for n, l in lines(f"{src}/u.data", "ascii"):
            u, m, r, t = l.split("\t")
            row(u, m, r, t, arr(member.get((u, m), [])))
    elif release in ("ml-1m", "ml-10m"):
        path = f"{src}/ratings.dat"
        for n, l in lines(path, "ascii"):
            u, m, r, t = dcolon(l, 4, path, n)
            row(u, m, r, t, "[]")
    else:
        sys.exit(f"{release}: ratings are read as CSV")


def tags():
    if release != "ml-10m":
        sys.exit(f"{release}: tags are read as CSV")
    path = f"{src}/tags.dat"
    for n, l in lines(path, "utf-8"):
        u, m, tag, t = dcolon(l, 4, path, n)
        row(u, m, esc(tag), t)


{"movies": movies, "users": users, "ratings": ratings, "tags": tags}[entity]()
out.flush()
