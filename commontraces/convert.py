#!/usr/bin/env python3
"""Turns downloaded traces into rows.

    convert.py <fetch.jsonl> <dir of the traces> <messages.jsonl> <images.jsonl> <loaded.txt>

The format is https://huggingface.co/docs/hub/en/session-traces-format: a line about the session, then
one per message. A trace whose file is not there (taken down meanwhile) is left out of loaded.txt, the
ids of the traces converted. Stops at a field it does not know, or a count that is not the index's.
"""
import json
import os
import sys
from concurrent.futures import ProcessPoolExecutor

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from plan import clean  # noqa: E402

MESSAGE = {"role", "content", "reasoningContent", "model", "toolCalls", "toolCallId", "attachments"}


def check(trace, known, found):
    if not set(found) <= known:
        sys.exit(f"{trace['id']}: unknown fields {sorted(set(found) - known)}")


def convert(args):
    trace, folder = args
    path = os.path.join(folder, os.path.basename(trace["file"]).removesuffix(".gz"))
    if not os.path.exists(path):
        return trace["id"], None, None
    with open(path, "rb") as f:
        lines = [line for line in f.read().split(b"\n") if line.strip()]
    messages, images, tools = [], [], {}

    if trace["kind"] == "artifact":  # any format at all, so the lines as they are
        for step, line in enumerate(lines, 1):
            messages.append({"trace_id": trace["id"], "step": step, "content": line.decode("utf-8", "replace")})
        lines = []
    else:
        session = json.loads(lines.pop(0))
        check(trace, {"type", "harness", "id", "name", "model"}, session)
        if session["type"] != "session":
            sys.exit(f"{trace['id']}: does not begin with the session")
        if len(lines) != trace["steps"]:
            sys.exit(f"{trace['id']}: {len(lines)} messages, and the index says {trace['steps']}")

    for step, line in enumerate(lines, 1):
        line = json.loads(line)
        check(trace, {"type", "message"}, line)
        if line["type"] != "message":
            sys.exit(f"{trace['id']}: unknown line {line['type']!r}")
        m = line["message"]
        check(trace, MESSAGE, m)
        calls = []
        for c in m.get("toolCalls") or []:
            check(trace, {"id", "type", "function", "name", "arguments"}, c)
            f = c.get("function") or c  # some harnesses do without the wrapper
            check(trace, {"id", "type", "name", "arguments"}, f)
            calls.append({"id": clean(c.get("id")), "name": clean(f["name"]), "arguments": clean(f["arguments"])})
            tools[calls[-1]["id"]] = calls[-1]["name"]
        attachments = m.get("attachments") or []
        for number, a in enumerate(attachments, 1):
            check(trace, {"type", "data"}, a)
            images.append({"trace_id": trace["id"], "step": step, "number": number, "type": a["type"], "data": a["data"]})
        call = clean(m.get("toolCallId"))
        messages.append({
            "trace_id": trace["id"], "step": step, "role": m["role"], "model": clean(m.get("model")),
            "content": clean(m["content"]), "reasoning": clean(m.get("reasoningContent")), "tool_calls": calls,
            "tool_call_id": call, "tool_name": tools.get(call, "") if call else "", "images": len(attachments)})
    if len(images) != trace["pictures"]:
        sys.exit(f"{trace['id']}: {len(images)} images, and the index says {trace['pictures']}")

    def dump(rows):
        return "".join(json.dumps(r, ensure_ascii=False) + "\n" for r in rows).encode("utf-8")
    return trace["id"], dump(messages), dump(images)


def main(index, folder, messages, images, loaded):
    with open(index, encoding="utf-8") as f:
        traces = [json.loads(line) for line in f]
    with ProcessPoolExecutor(min(8, os.cpu_count())) as pool, open(messages, "wb") as m, \
            open(images, "wb") as i, open(loaded, "w") as l:
        for trace, trace_messages, trace_images in pool.map(convert, ((t, folder) for t in traces), chunksize=4):
            if trace_messages is None:
                print(f"{trace}: no file, left out", file=sys.stderr)
                continue
            m.write(trace_messages)
            i.write(trace_images)
            l.write(trace + "\n")


if __name__ == "__main__":
    main(*sys.argv[1:])
