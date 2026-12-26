# SQL Server Key Lookup vs Covering Index Optimization

Thursday performance lab: the dashboard query already has an index and can show an Index Seek, yet SQL Server still performs thousands of Key Lookups.

**Having an index is not enough. The index must fit the query.**

An Index Seek can still be expensive when repeated Key Lookups are required.

This repository is a runnable SQL Server 2025 demonstration. All measurements below were captured on the engine described in [Measured environment](#measured-environment). No SSMS screenshots were fabricated. Actual XML plans are in `execution-plans/`.

## 1. Project overview

The project reproduces a production troubleshooting lifecycle:

1. Reproduce the performance problem.
2. Identify the expensive query.
3. Inspect the actual execution plan.
4. Investigate the root cause.
5. Design a targeted covering index.
6. Measure BEFORE and AFTER performance.
7. Evaluate storage and write overhead.
8. Document deployment and rollback.
9. Explain when not to use a covering index.

## 2. Real production performance issue

A fictional multi-clinic healthcare organization runs an appointment dashboard throughout the day. The query filters by clinic and date range and returns appointment details.

The table already has:

```sql
CREATE NONCLUSTERED INDEX IX_Appointments_ClinicId_AppointmentDate
ON Scheduling.Appointments (ClinicId, AppointmentDate);
```

That index supports the predicates. It does not contain every column the dashboard returns.

## 3. Why an Index Seek can still be expensive

The BEFORE plan used an Index Seek, then a Nested Loops lookup into the clustered index for each qualifying row. The seek found the keys. The lookups fetched the missing columns.

In the representative BEFORE plan:

- 2,053 rows returned
- 2,054 lookup executions
- median 6,297 logical reads

A small number of lookups can be efficient. Thousands of lookups are a different cost.

## 4. Synthetic healthcare scenario

Database: `KeyLookupOptimizationDemo`  
Schema: `Scheduling`  
Table: `Scheduling.Appointments`

The data is deterministic and synthetic. It contains no real patient information.

## 5. Database schema and data distribution

Clustered primary key: `AppointmentId`.

The clustered index stores the full row and is the row locator used by nonclustered indexes. Key Lookup applies to clustered tables. A heap would use RID Lookup instead.

Actual seeded row count: **1,000,000**.

| ClinicId | Appointments |
| ---: | ---: |
| 1 | 180,000 |
| 2 | 140,000 |
| 3 | 120,000 |
| 4 | 90,000 |
| 5 | 80,000 |
| 6 | 70,000 |
| 7 | 60,000 |
| 8 | 50,000 |
| 9 | 40,000 |
| 10 | 50,000 |
| 11 | 30,000 |
| 12 | 20,000 |
| 13-18 | 10,000 each |
| 19-20 | 5,000 each |

Appointment dates span 2025-01-01 through 2026-12-31.

Measured dashboard windows:

| Scenario | Predicate | Returned rows |
| --- | --- | ---: |
| A small | Clinic 10, 2026-06-03 inclusive to 2026-06-04 exclusive | 137 |
| B medium | Clinic 10, June 2026 | 2,053 |
| C large | Clinic 1, 2026-01-01 to 2026-07-01 | 44,660 |

## 6. BEFORE SQL query

The application calls a parameterized procedure. The statement inside it is:

```sql
SELECT
    AppointmentId,
    PatientId,
    ProviderId,
    AppointmentDate,
    AppointmentStatus,
    AppointmentTypeId,
    AppointmentFee
FROM Scheduling.Appointments
WHERE ClinicId = @ClinicId
  AND AppointmentDate >= @StartDate
  AND AppointmentDate < @EndDate
ORDER BY AppointmentDate;
```

Primary parameters: `@ClinicId = 10`, `@StartDate = '2026-06-01'`, `@EndDate = '2026-07-01'`.

The query is SARGable, uses no `SELECT *`, and does not wrap indexed columns in functions.

An ad-hoc batch that uses local variables was also investigated. In this environment that compilation estimated 4,500 rows and chose a clustered index scan. The primary benchmark uses the parameterized procedure, which is the production call pattern.

## 7. Existing non-covering index

Key columns: `ClinicId`, `AppointmentDate`.  
INCLUDE columns: none.  
`AppointmentId` is already available as the clustered row locator.

## 8. Actual BEFORE execution plan

File: `execution-plans/before/scenario-b-actual.sqlplan`

```mermaid
flowchart LR
  Seek["Index Seek<br/>IX_Appointments_ClinicId_AppointmentDate"] --> NL["Nested Loops"]
  NL --> Lookup["Clustered Index Seek<br/>Lookup = 1"]
  Lookup --> Rows["2,053 dashboard rows"]
```

Observed physical operators: Nested Loops, Index Seek, Clustered Index Seek with lookup.

## 9. Key Lookup root-cause investigation

Use `database/05_Investigate_KeyLookup.sql`.

The investigation uses Query Store, plan cache DMVs, index metadata, usage stats, operational stats, partition stats, and statistics properties. DMV counters are cumulative. They can reset after restart or change after plan eviction. Server-wide lookup counts are not the lookup count of one query execution.

## 10. AFTER covering index

```sql
CREATE NONCLUSTERED INDEX IX_Appointments_ClinicId_AppointmentDate
ON Scheduling.Appointments (ClinicId, AppointmentDate)
INCLUDE (PatientId, ProviderId, AppointmentStatus, AppointmentTypeId, AppointmentFee)
WITH (DROP_EXISTING = ON);
```

The AFTER query is identical to the BEFORE query. The improvement comes from index design.

## 11. Actual AFTER execution plan

File: `execution-plans/after/scenario-b-actual.sqlplan`

```mermaid
flowchart LR
  CoverSeek["Covering Index Seek"] --> Rows["2,053 dashboard rows"]
```

Observed physical operator: Index Seek. Lookup executions: 0.

## 12. Actual logical-read comparison

Warm cache, 3 warm-ups, 10 measured executions.

| Metric | Non-covering index | Covering index |
| --- | ---: | ---: |
| Returned rows | 2,053 | 2,053 |
| Actual lookup executions | 2,054 | 0 |
| Median logical reads | 6,297 | 17 |
| Logical reads min / max | 6,297 / 6,298 | 17 / 17 |
| Physical reads, last measured run | 0 | 0 |
| Plan operators | Nested Loops, Index Seek, Clustered Index Seek | Index Seek |

Logical-read reduction:

`(6297 - 17) / 6297 * 100 = 99.73%`

A logical-read reduction is not the same thing as an equivalent elapsed-time improvement.

## 13. Actual CPU and elapsed-time comparison

| Metric | Non-covering index | Covering index |
| --- | ---: | ---: |
| Median CPU ms | 14 | 5 |
| CPU min / max ms | 10 / 21 | 4 / 6 |
| Median elapsed ms | 14.5 | 5 |
| Elapsed min / max ms | 11 / 21 | 4 / 7 |

CPU reduction: `(14 - 5) / 14 * 100 = 64.29%`  
Elapsed reduction: `(14.5 - 5) / 14.5 * 100 = 65.52%`  
Elapsed speed ratio: `14.5 / 5 = 2.9`

Times are milliseconds from `SET STATISTICS TIME ON`. They varied across runs.

## 14. Actual lookup execution counts

The BEFORE representative plan reported 2,054 lookup executions for 2,053 returned rows. The project does not claim that every returned row always causes exactly one lookup. The AFTER plan reported no lookup.

## 15. Small versus large result-set behavior

| Scenario | Rows | BEFORE plan | AFTER plan | BEFORE median logical reads | AFTER median logical reads |
| --- | ---: | --- | --- | ---: | ---: |
| A small | 137 | Index Seek + lookup, 138 lookup executions | Index Seek | 424 | 4 |
| B medium | 2,053 | Index Seek + lookup, 2,054 lookup executions | Index Seek | 6,297 | 17 |
| C large | 44,660 | Parallel clustered index scan | Index Seek | 15,046 | 283 |

Scenario A shows that a small lookup count can still complete quickly: BEFORE median elapsed time was 1 ms.

Scenario C shows the lookup tipping point on this dataset: SQL Server chose a scan instead of tens of thousands of lookups. There is no universal tipping-point percentage.

Plans: `execution-plans/selectivity/`.

## 16. Index key versus INCLUDE

See `database/08_IndexKeys_vs_Include.sql` and `docs/CoveringIndexDesign.md`.

Measured educational sizes:

| Index | Reserved MB |
| --- | ---: |
| Keys only | 23.95 |
| Keys + INCLUDE | 49.32 |
| Wider key including AppointmentStatus | 49.38 |

A predicate on an included column can still be residual. INCLUDE columns have storage and maintenance cost.

Optional projection alternative: selecting only `AppointmentId`, `ClinicId`, and `AppointmentDate` used 10 logical reads. That query returns different columns and is not an equivalent BEFORE/AFTER benchmark.

Optional heap comparison: clinic 10 on 2026-06-03 used Index Seek plus RID Lookup and 141 logical reads. Plan: `execution-plans/selectivity/heap-rid-lookup.sqlplan`.

## 17. Actual index storage overhead

| Index | Reserved MB | Used MB | Leaf pages | Depth | Avg record bytes |
| --- | ---: | ---: | ---: | ---: | ---: |
| Original | 23.95 | 23.41 | 2,973 | 3 | 22 |
| Covering | 49.38 | 48.83 | 6,215 | 3 | 48 |

Storage increase: `(49.38 - 23.95) / 23.95 * 100 = 106.18%`

## 18. Actual write-performance tradeoffs

See `docs/IndexMaintenanceTradeoffs.md` and `artifacts/write-performance/write-results.csv`.

The clearest measured write cost was updating `AppointmentFee`, an INCLUDE column:

| Batch | Non-covering CPU / elapsed ms | Covering CPU / elapsed ms |
| --- | --- | --- |
| 1,000 rows | 5 / 7 | 30 / 34 |
| 10,000 rows | 45 / 50 | 409 / 421 |

INSERT and DELETE results were mixed. These are single controlled runs after restoring the same seed backup.

## 19. Query Store investigation

Query Store is available starting with SQL Server 2016. It was enabled for this database.

A labeled recapture after restoring the seed backup:

| Window | Query ID | Plan ID | Executions | Avg duration ms | Avg CPU ms | Avg logical reads | Lookup in plan |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| BEFORE | 1 | 1 | 10 | 25.57 | 24.96 | 6,995.90 | Yes |
| AFTER | 1 | 11 | 10 | 4.27 | 4.26 | 17.00 | No |

These Query Store averages include the first executions after restore, so they are not identical to the warm-cache medians. Query Store is useful for seeing the plan change and the runtime interval change. Plan forcing was not used as the optimization.

## 20. Missing-index recommendation limitations

The BEFORE investigation captured this suggestion:

- equality: `ClinicId`
- inequality: `AppointmentDate`
- include: `PatientId`, `ProviderId`, `AppointmentStatus`, `AppointmentTypeId`, `AppointmentFee`
- average user impact: 95.62

That matched the manual design. Missing-index suggestions are still incomplete production designs. They do not cost INCLUDE width, write overhead, or overlapping indexes, and they do not specify key order.

## 21. Old versus latest SQL Server versions

See `docs/VersionCompatibility.md`.

Covering indexes have existed since SQL Server 2005. SQL Server 2025 uses compatibility level 170. The covering-index benefit was observed on this SQL Server 2025 engine at compatibility levels 150, 160, and 170. Older engines were not executed.

SQL Server 2016 extended support ended on 2026-07-15. Do not recommend unsupported versions for new production deployments.

## 22. Docker and local execution

Requirements:

- Docker Desktop
- `sqlcmd`
- PowerShell

```powershell
copy .env.example .env
# edit MSSQL_SA_PASSWORD if desired
.\scripts\start-demo.ps1
.\scripts\run-benchmarks.ps1
.\scripts\verify-results.ps1
```

The container listens on host port **14335** by default so it does not collide with a local default instance.

The scripts refuse to run the demonstration workload against any database other than `KeyLookupOptimizationDemo`.

Do not commit `.env`. Do not run `DBCC DROPCLEANBUFFERS` or `DBCC FREEPROCCACHE` as a production fix.

## 23. Production deployment checklist

See `docs/ProductionDeployment.md`.

Review overlapping indexes, storage, log space, blocking, edition support, and the full workload. Use ONLINE/RESUMABLE only when the edition supports them. ONLINE does not remove all locking.

## 24. Rollback strategy

See `docs/RollbackStrategy.md`.

Rollback replaces the covering index with the original key-only index. It is not instantaneous. This project executed rollback and `tests/VerifyRollback.sql` passed.

## 25. Actual verification results

| Check | Result |
| --- | --- |
| Schema, clustered PK, column types | PASS |
| Seed row count 1,000,000 | PASS |
| Index key order and INCLUDE columns | PASS |
| Small / medium / large correctness and date boundaries | PASS |
| BEFORE/AFTER result equivalence, EXCEPT both directions | PASS, 2,053 = 2,053, 0 differences |
| Rollback restored the original index | PASS |

Result equivalence did not rely on CHECKSUM alone.

## 26. Official documentation

- [Create indexes with included columns](https://learn.microsoft.com/en-us/sql/relational-databases/indexes/create-indexes-with-included-columns)
- [SQL Server index design guide](https://learn.microsoft.com/en-us/sql/relational-databases/sql-server-index-design-guide)
- [Showplan logical and physical operators](https://learn.microsoft.com/en-us/sql/relational-databases/showplan-logical-and-physical-operators-reference)
- [SET STATISTICS IO](https://learn.microsoft.com/en-us/sql/t-sql/statements/set-statistics-io-transact-sql)
- [SET STATISTICS TIME](https://learn.microsoft.com/en-us/sql/t-sql/statements/set-statistics-time-transact-sql)
- [Query Store](https://learn.microsoft.com/en-us/sql/relational-databases/performance/monitoring-performance-by-using-the-query-store)
- [CREATE INDEX](https://learn.microsoft.com/en-us/sql/t-sql/statements/create-index-transact-sql)
- [Missing index suggestions](https://learn.microsoft.com/en-us/sql/relational-databases/indexes/tune-nonclustered-missing-index-suggestions)

## Measured environment

```text
SELECT @@VERSION
Microsoft SQL Server 2025 (RTM-CU11-GDR) (KB5133577) - 17.0.5075.4 (X64)
Enterprise Developer Edition (64-bit) on Linux (Ubuntu 24.04.5 LTS)

SERVERPROPERTY('ProductVersion') = 17.0.5075.4
SERVERPROPERTY('Edition') = Enterprise Developer Edition (64-bit)
Database compatibility level = 170
```

Image digest: `sha256:8b39805405ae65bd6342cc9e848ee8fe33f7af819b85899654610c368ebfb901`

## Production best practices

- Key Lookups are not inherently bad.
- An Index Seek does not automatically mean the query is efficient.
- A covering index is query-specific.
- Review the complete workload, write cost, and storage.
- Measure logical reads and inspect actual plans.
- Use Query Store for regressions.
- Do not use NOLOCK, plan-cache clearing, or blanket index rebuilds as a Key Lookup solution.
- Do not force indexes without investigation.

## Repository layout

```text
database/          lifecycle SQL scripts
deployment/        production deploy and rollback
tests/             T-SQL verification
execution-plans/   actual XML plans
artifacts/         measured IO, time, storage, writes, Query Store
docs/              investigation and operations notes
scripts/           Docker startup and benchmark automation
```

## License

MIT. See `LICENSE`.
