#!/usr/bin/env python3
"""convert.py structure|select <table>.sql [<element> <key>...]: how to read openFDA's JSON into a table,
from its definition. With an element, the row is one element of an array in the JSON, and the keys are
columns of the record around it.

The columns of the directly loaded tables have the names and the nesting of the source's JSON, so the
definition is enough. Reading straight into the column types would be shorter but it loses data without
an error: JSONEachRow reads the date "20231341" as 1900-01-01. So `structure` declares every leaf as a
String, and `select` converts them: a date that is not one becomes NULL, and a number or a boolean that is
not one stops the load."""
import re, sys

# In the JSON but not in the table: lists that repeat, for every row, all the numbers registered under its
# product code. They are in openfda_device_classification once.
IGNORED = {
    "openfda_device_510k": {"openfda": ["registration_number", "fei_number"]},
    "openfda_device_pma": {"openfda": ["registration_number", "fei_number"]},
    "openfda_device_recalls": {"openfda": ["registration_number", "fei_number", "k_number", "pma_number"]},
    # The address of FDA's Center for Veterinary Medicine, the same in every report.
    "openfda_animal_events": {"": ["receiver"]},
}

# Columns where a few reports have the same date twice, in a list.
FIRST = {"openfda_animal_events": {"original_receive_date", "onset_date"}}

def tokens(sql):
    body = sql[sql.index("\n(\n") + 3:sql.index("\n)\nENGINE")]
    return re.findall(r"'(?:[^'\\]|''|\\.)*'|`[^`]+`|\w+|[(),]", body)

class Parser:
    def __init__(self, toks):
        self.t, self.i = toks, 0
    def peek(self):
        return self.t[self.i] if self.i < len(self.t) else None
    def next(self):
        self.i += 1
        return self.t[self.i - 1]
    def fields(self):
        out = []
        while self.peek() not in (None, ")"):
            if self.peek() == "INDEX":
                while self.peek() not in (None, ","):  # an index has no comma outside its parentheses
                    if self.next() == "(":
                        depth = 1
                        while depth:
                            depth += {"(": 1, ")": -1}.get(self.next(), 0)
            else:
                name = self.next().strip("`")
                out.append((name, self.type()))
                if self.peek() == "CODEC":
                    while self.next() != ")" or self.peek() == ")":
                        pass
                if self.peek() == "COMMENT":
                    self.next(), self.next()
            if self.peek() == ",":
                self.next()
        return out
    def type(self):
        name = self.next()
        if self.peek() != "(":
            return name
        self.next()
        if name == "Tuple":
            inner = self.fields()
        else:
            inner = self.type()
        assert self.next() == ")"
        return (name, inner)

def structure(t):
    if isinstance(t, tuple) and t[0] == "Tuple":
        return "Tuple(" + ", ".join(f"`{n}` {structure(x)}" for n, x in t[1]) + ")"
    if isinstance(t, tuple) and t[0] == "Array":
        return f"Array({structure(t[1])})"
    return "String"

def text(t):
    if not isinstance(t, tuple):
        return t
    if t[0] == "Tuple":
        return "Tuple(" + ", ".join(f"`{n}` {text(x)}" for n, x in t[1]) + ")"
    return f"{t[0]}({text(t[1])})"

def convert(t, x, depth=0):
    if isinstance(t, tuple) and t[0] == "Tuple":
        return f"CAST(tuple({', '.join(convert(u, f'{x}.`{n}`', depth) for n, u in t[1])}), '{text(t)}')"
    if isinstance(t, tuple) and t[0] == "Array":
        if structure(t[1]) == "String" and t[1] in ("String", ("LowCardinality", "String")):
            return f"CAST({x}, '{text(t)}')"
        v = f"x{depth}"
        return f"arrayMap({v} -> {convert(t[1], v, depth + 1)}, {x})"
    if t == ("Nullable", "Date32"):
        return f"fda_date({x})"
    if t == "Bool":
        return f"CAST(if({x} = '', 'false', {x}), 'Bool')"
    if t in ("String", ("LowCardinality", "String")):
        return x if t == "String" else f"CAST({x}, 'LowCardinality(String)')"
    if isinstance(t, tuple) and t[0] == "Nullable":
        return f"CAST(nullIf({x}, ''), '{text(t)}')"
    return f"CAST(if({x} = '', '0', {x}), '{t}')"

def main():
    mode, path = sys.argv[1], sys.argv[2]
    table = path.split("/")[-1].removesuffix(".sql")
    element, keys = (sys.argv[3] if len(sys.argv) > 3 else None), sys.argv[4:]
    fields = Parser(tokens(open(path).read())).fields()
    source = lambda n: f"{element}.`{n}`" if element and n not in keys else f"`{n}`"
    if mode == "select":
        first = FIRST.get(table, ())
        plain = source
        source = lambda n: f"if(startsWith({plain(n)}, '['), JSONExtractString({plain(n)}, 1), {plain(n)})" if n in first else plain(n)
        print(",\n".join(f"{convert(t, source(n))} AS `{n}`" for n, t in fields))
        return
    ignored = IGNORED.get(table, {})
    out = []
    for n, t in fields:
        if n in keys:
            continue
        if n in ignored:
            t = ("Tuple", t[1] + [(x, "String") for x in ignored[n]])
        out.append(f"`{n}` {structure(t)}")
    out += [f"`{x}` String" for x in ignored.get("", [])]
    print(", ".join(out))

main()
