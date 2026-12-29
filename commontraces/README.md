# Common Traces — real sessions of coding agents

13,890 sessions that people had with Claude Code, Codex, OpenCode, Pi and other coding agents, and then gave
to the public domain on [commontraces.org](https://commontraces.org): every request, every answer, the
reasoning, all tool calls with their results, and the screenshots. The project collects them so that open
models have real sessions to learn from.

- Source: the [export of commontraces.org](https://commontraces.org/download-data)
- Coverage: everything published since the site began, on 2026-12-20
- Updates: every six hours, including removals
- License: [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) — see [License](#license)

## Tables

| Table | Rows | Size | Description |
|---|---|---|---|
| `commontraces` | 13.9 K | 2 MiB | one per trace: title, notes, outcome, agent, model, feedback |
| `commontraces_messages` | 2.46 M | 1.6 GiB | one per message, in order: text, reasoning, tool calls, tool results |
| `commontraces_images` | 15.0 K | 4.0 GiB | the images attached to messages, byte for byte |

Row counts are of 2026-12-29. `commontraces_messages.trace_id` and `commontraces_images.trace_id` are
`commontraces.id`; an image belongs to the message with the same `trace_id` and `step`.

## Reading it

- **It is what people chose to share**, not a sample of how agents are used. A few contributors gave
  thousands of traces, some of them from unattended batches: all 1,770 of `gek` are the agents of swarms,
  and 2,072 have a model that begins with `magpie`.
- **`outcome` is the contributor's own judgement**, and 10,653 traces are `unsure`, which often means that
  nobody assessed them.
- **Private details were replaced** before the upload with placeholders like `[EMAIL_1]` or `[USER_1]`. This is
  automatic and not perfect. If you find something private, report it on the page of the trace (`url`); once it
  is removed there, it is removed here too.
- **Some traces are not complete.** Contributors may leave out tool results or images; the notes often say so.
- **Messages have no time.** The only time is `published`, when the trace was made public.
- **`reasoning` is not always the reasoning.** 86 thousand of the 630 thousand are only `[redacted thinking]`,
  where the provider hid it.
- **Model names are as the agent wrote them**, so one model has several spellings. `<synthetic>` is what Claude
  Code writes for messages it makes up itself, and 743 traces have no model.
- **Tool arguments are JSON for 84% of the calls.** Most of the others are the `exec` of Codex, which takes
  JavaScript, and `apply_patch`, which takes a patch. JSON is also broken where a placeholder replaced part of it.
- **72 traces are exact copies** of the messages of another one.
- One upload is an `artifact` in a format of its own. Its lines are in `content` as they are, with an empty role.

## Queries

| # | Query |
|---|---|
| 01 | [What is loaded, by agent](queries/01_what_is_loaded.sql) |
| 02 | [How the sessions went, by model](queries/02_outcomes.sql) |
| 03 | [The tools that agents call most](queries/03_tools.sql) |
| 04 | [The programs that agents start from the shell](queries/04_shell_commands.sql) |
| 05 | [One session from beginning to end](queries/05_read_a_trace.sql) |
| 06 | [Full-text search](queries/06_search.sql) |
| 07 | [The length of the first request, and of the session](queries/07_first_requests.sql) |
| 08 | [The images](queries/08_images.sql) |

## How it is loaded

`populate/run.sh` and `update/run.sh` do the same: fetch the index, compare it with `commontraces`
([`plan.py`](plan.py)), delete what is gone, download the new traces ([`fetch.py`](fetch.py)) and turn them into
rows ([`convert.py`](convert.py)). The first load takes a few minutes. The number of messages and images of every
trace is checked against the index.

**Removals are followed**, as the site asks of everyone who keeps a copy: a trace is usually taken down because
something private was in it. Its rows are deleted from all three tables at the next update. For the same reason
the original files are not mirrored in this bucket; `file` has their address. If you make a copy of your own, please
follow the removals too.

## License

Contributors dedicate their traces to the public domain under
[CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/), by the
[terms](https://commontraces.org/terms) of the site. That covers what is theirs to give: source code, web pages
and other material of third parties that a session quotes stays under its own license. The terms also ask not to
try to identify the people who published without their name.
