# Benchmark methodology

## Environment

- Engine: Microsoft SQL Server 2025 (RTM-CU11-GDR) 17.0.5075.4, Enterprise Developer Edition on Linux (Ubuntu 24.04.5 LTS)
- Image: `mcr.microsoft.com/mssql/server:2025-latest`
- Image digest: `sha256:8b39805405ae65bd6342cc9e848ee8fe33f7af819b85899654610c368ebfb901`
- Compatibility level: 170
- Host CPU: Intel Core i7-8550U, 4 cores / 8 logical processors
- Host memory: 24 GB
- Docker Desktop allocation observed: 8 CPUs, about 11.6 GB
- Container memory reported by `sys.dm_os_sys_info`: 4,096 MB
- `MSSQL_MEMORY_LIMIT_MB`: 4096
- MAXDOP: 0
- Cost threshold for parallelism: 5
- Dataset: 1,000,000 synthetic appointment rows
- Client: Windows PowerShell with `System.Data.SqlClient`, plus `sqlcmd`

A local SQL Server 2022 Developer instance was present on the workstation. It was not used for these measurements.

## Primary comparison

The only intended difference is the non-covering index versus the covering index.

Held constant:

- same instance, table, dataset, query, parameters, and result set
- compatibility level 170
- MAXDOP
- warm-cache methodology
- 3 warm-up executions and 10 measured executions

The original index was replaced with `DROP_EXISTING`. Both indexes were not left active during the primary test.

## What was measured

- `SET STATISTICS IO ON`
- `SET STATISTICS TIME ON`
- actual XML plans
- lookup executions from the actual plan
- returned rows

Scan count in STATISTICS IO is not proof of a table scan.

Logical-read reduction is not described as an equivalent elapsed-time improvement.

## Cache policy

Warm-cache measurements were used. `DBCC DROPCLEANBUFFERS` and `DBCC FREEPROCCACHE` were not used as performance fixes. Targeted `sp_recompile` was used between selectivity scenarios so each scenario compiled for its own parameters.

## Variability

CPU and elapsed times are millisecond-resolution and varied across the 10 measured runs. BEFORE CPU ranged from 10 to 21 ms. AFTER CPU ranged from 4 to 6 ms. Medians are reported separately from minima and maxima.
