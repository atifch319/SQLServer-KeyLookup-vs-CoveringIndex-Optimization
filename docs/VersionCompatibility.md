# Version compatibility

Covering indexes are not a SQL Server 2025-only feature. The Key Lookup optimization applies across multiple SQL Server generations.

| Version | Relevant capability | Support status as of 2026-12-26 |
| --- | --- | --- |
| SQL Server 2005 | INCLUDE columns for nonclustered indexes | Unsupported |
| SQL Server 2008 / 2008 R2 | Traditional covering-index tuning | Unsupported |
| SQL Server 2012 / 2014 | Plan and DMV investigation | Unsupported |
| SQL Server 2016 | Query Store introduced | Extended support ended 2026-07-15; ESU program exists |
| SQL Server 2017 | Query Store wait stats | Extended support ends 2027-10-13 |
| SQL Server 2019 | Broader intelligent query processing | Extended support ends 2030-01-09 |
| SQL Server 2022 | Compatibility level 160; Query Store on by default for new databases | Mainstream support ends 2028-01-12 |
| SQL Server 2025 | Compatibility level 170 | Mainstream support ends 2031-01-07 |

Do not recommend unsupported versions for new production deployments.

## Engine version versus compatibility level

This project executed SQL Server 2025. Compatibility level changes query-processing behavior. Running SQL Server 2025 at compatibility level 150 or 160 is not the same as testing the SQL Server 2019 or 2022 engine.

Legacy engines were not executed in this project.

## Measured compatibility experiment

The covering-index dashboard query was executed on the same SQL Server 2025 engine at compatibility levels 150, 160, and 170.

| Compatibility level | Returned rows | Median logical reads | Plan | Lookup |
| --- | ---: | ---: | --- | --- |
| 150 | 2,053 | 17 | Index Seek | No |
| 160 | 2,053 | 17 | Index Seek | No |
| 170 | 2,053 | 17 | Index Seek | No |

A compatibility-level change is not required to benefit from a covering index. The main comparison remains non-covering versus covering.

## Edition notes

Online and resumable index operations are Enterprise features. SQL Server 2025 Enterprise Developer includes Enterprise capabilities and is licensed for development and test, not production. Standard edition does not support online index create/rebuild.

ONLINE operations still take short-term locks and can affect concurrent workloads.
