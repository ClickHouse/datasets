# MgBench — an analytical benchmark over machine-generated log data

[MgBench](https://github.com/crottyan/mgbench) is an analytical benchmark for machine-generated log data
by Andrew Crotty (Brown University). Three real-world log datasets: machine metrics from a department's
servers and workstations (`logs1`), web server access logs (`logs2`) and building IoT sensor events (`logs3`),
with 22 benchmark queries.

- Source: https://datasets.clickhouse.com/mgbench{1..3}.csv.xz
- Updates: none (benchmark data)

## Tables

| Table | Rows | Description |
|---|---|---|
| `mgbench_logs1` | 22 M | Machine metrics (CPU, memory, disk, network) per minute |
| `mgbench_logs2` | 75 M | Web server request log |
| `mgbench_logs3` | 108 M | IoT events: temperature, doors, power meters |

## Example queries

The benchmark queries are in [`queries/`](queries/) (numbered as in the benchmark: Q1.x for logs1, Q2.x for logs2, Q3.x for logs3).
