#!/usr/bin/env python3
"""Parse MAWI's per-trace analysis pages into JSONL.

Each trace in the WIDE archive has an HTML page of fixed-format text: the trace's own metadata,
a protocol breakdown, and - on the older pages, which carry more than the recent ones - a packet
size histogram, a flow count and an address count.

    parse.py <samplepoint> <outdir> <page.html>...

Writes traces.jsonl, protocols.jsonl and packet_sizes.jsonl into <outdir>. A page that cannot be
parsed is skipped with a line on stderr rather than taking the whole month down: these pages span
twenty-seven years and the format has drifted, and one odd day should not cost a month.
"""
import json, os, re, sys, html, datetime

TAG = re.compile(r"<[^>]*>")
NUM = r"([0-9][0-9,]*(?:\.[0-9]+)?)"

def text_of(path):
    with open(path, "rb") as f:
        raw = f.read().decode("utf-8", "replace")
    return html.unescape(TAG.sub("", raw))

def f(m, g=1):
    return float(m.group(g).replace(",", "")) if m else None

SCALE = {"": 1e-6, "K": 1e-3, "M": 1.0, "G": 1e3}

def scale(value, unit):
    """Normalise a rate to Mbit/s. A bare 'bps' is bits per second, hence 1e-6."""
    return None if value is None else round(value * SCALE.get(unit, 1.0), 6)

BYTE_SCALE = {"": 1 / 1048576, "K": 1 / 1024, "M": 1.0, "G": 1024.0}

def scale_bytes(value, unit):
    """Normalise a captured volume to MB."""
    return None if value is None else round(value * BYTE_SCALE.get(unit, 1.0), 6)

def parse_time(s):
    # 'Thu Jan  1 14:00:00 2026' - C asctime, which strptime wants with a single space.
    try:
        return datetime.datetime.strptime(" ".join(s.split()), "%a %b %d %H:%M:%S %Y") \
                       .strftime("%Y-%m-%d %H:%M:%S")
    except ValueError:
        return None

def parse(path, samplepoint):
    t = text_of(path)
    tid = re.search(r"^Id:\s*(\d{12})", t, re.M)
    if not tid:
        return None, [], []
    trace_id = tid.group(1)

    start = re.search(r"^StartTime:\s*(.+)$", t, re.M)
    end = re.search(r"^EndTime:\s*(.+)$", t, re.M)
    # The captured volume is not always in MB - a near-empty trace is written in KB, and a regex
    # that insists on "MB" leaves both the packet count and the volume at zero for those. Same
    # class of bug as AvgRate's Kbps.
    pkts = re.search(r"# of packets:\s*" + NUM + r"\s*\(" + NUM + r"\s*([KMG]?)B\)", t)
    cap = re.search(r"TotalCapSize:\s*" + NUM + r"MB\s+CapLen:\s*" + NUM + r"\s*bytes", t)
    # AvgRate is not always in Mbps. The early traces - the slow ones, which are most of the
    # archive's first decade - are written in Kbps, and a regex that only matches "Mbps" leaves
    # 35% of the series reading as a rate of exactly zero. The unit is captured and normalised.
    rate = re.search(r"AvgRate:\s*" + NUM + r"\s*([KMG]?)bps\s+stddev:\s*" + NUM + r"\s*([KMG]?)", t)
    flows = re.search(r"# of flows:\s*" + NUM + r"\s*\(avg\.\s*" + NUM + r"\s*pkts/flow\)", t)

    trace = {
        "samplepoint": samplepoint,
        "trace_id": trace_id,
        "dump_file": (re.search(r"^DumpFile:\s*(\S+)", t, re.M) or [None, ""])[1]
                     if re.search(r"^DumpFile:\s*(\S+)", t, re.M) else "",
        "start_time": parse_time(start.group(1)) if start else None,
        "end_time": parse_time(end.group(1)) if end else None,
        "total_seconds": f(re.search(r"TotalTime:\s*" + NUM + r"\s*seconds", t)),
        "file_size_mb": f(re.search(r"FileSize:\s*" + NUM + r"MB", t)),
        "cap_size_mb": f(cap, 1),
        "cap_len": f(cap, 2),
        "packets": f(pkts, 1),
        "captured_mb": scale_bytes(f(pkts, 2), pkts.group(3) if pkts else ""),
        "avg_rate_mbps": scale(f(rate, 1), rate.group(2) if rate else ""),
        "stddev_mbps": scale(f(rate, 3), rate.group(4) if rate else ""),
        "flows": f(flows, 1),
        "avg_packets_per_flow": f(flows, 2),
        "ipv4_addresses": f(re.search(r"# of IPv4 addresses:\s*" + NUM, t)),
        "ipv6_addresses": f(re.search(r"# of IPv6 addresses:\s*" + NUM, t)),
    }

    # Protocol breakdown. Indentation is the tree: 'total' at one space, 'ip' at one, 'tcp' at two,
    # 'http' at three. Depth is kept rather than a parent id because the names repeat - 'dns' and
    # 'https' appear under both tcp and udp - so a name alone does not identify a row, and the
    # pair (depth, order) is what the report actually encodes.
    protocols = []
    block = re.search(r"Protocol Breakdown.*?\n-{10,}\n(.*?)(?:\n\s*\n|\Z)", t, re.S)
    if block:
        # The indentation is a tree, and the names repeat across branches: 'dns' and 'https' each
        # appear under both tcp and udp, at the same depth. Depth alone therefore does not identify
        # a row, so the enclosing branch is carried down as 'parent' - without it those two rows
        # are indistinguishable and anyone grouping by protocol silently adds them together.
        stack = {}
        for line in block.group(1).splitlines():
            m = re.match(r"^( +)(\S+)\s+" + NUM + r"\s*\(\s*" + NUM + r"%\)\s+" + NUM
                         + r"\s*\(\s*" + NUM + r"%\)\s+" + NUM + r"\s*$", line)
            if not m:
                continue
            depth = len(m.group(1))
            name = m.group(2)
            parent = stack.get(depth - 1, "")
            stack[depth] = name
            for d in [k for k in stack if k > depth]:
                del stack[d]
            protocols.append({
                "samplepoint": samplepoint, "trace_id": trace_id,
                "protocol": name, "parent": parent, "depth": depth,
                "packets": float(m.group(3).replace(",", "")),
                "packets_pct": float(m.group(4)),
                "bytes": float(m.group(5).replace(",", "")),
                "bytes_pct": float(m.group(6)),
                "bytes_per_packet": float(m.group(7)),
            })

    sizes = []
    for m in re.finditer(r"\[\s*(\d+)-\s*(\d+)\]:\s*(\d+)", t):
        sizes.append({"samplepoint": samplepoint, "trace_id": trace_id,
                      "size_min": int(m.group(1)), "size_max": int(m.group(2)),
                      "packets": int(m.group(3))})
    return trace, protocols, sizes

def main():
    samplepoint, outdir, pages = sys.argv[1], sys.argv[2], sys.argv[3:]
    os.makedirs(outdir, exist_ok=True)
    out = {k: open(os.path.join(outdir, k + ".jsonl.part"), "w")
           for k in ("traces", "protocols", "packet_sizes")}
    n = 0
    for page in pages:
        try:
            trace, protocols, sizes = parse(page, samplepoint)
        except Exception as e:                       # one odd page must not cost the month
            print(f"{page}: {e}", file=sys.stderr)
            continue
        if not trace:
            print(f"{page}: no trace id", file=sys.stderr)
            continue
        n += 1
        out["traces"].write(json.dumps(trace) + "\n")
        for r in protocols:
            out["protocols"].write(json.dumps(r) + "\n")
        for r in sizes:
            out["packet_sizes"].write(json.dumps(r) + "\n")
    for k, fh in out.items():
        fh.close()
        os.replace(os.path.join(outdir, k + ".jsonl.part"), os.path.join(outdir, k + ".jsonl"))
    print(n)

if __name__ == "__main__":
    main()
