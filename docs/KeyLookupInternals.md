# Key Lookup internals

## Clustered index row locator

`Scheduling.Appointments` has a clustered primary key on `AppointmentId`. The clustered index leaf level stores the full row.

A nonclustered index leaf row stores:

- the nonclustered key columns
- the clustered index key, used as the row locator
- any `INCLUDE` columns

Because `AppointmentId` is the clustered key, it is already available from the nonclustered index. It does not need to be added as an `INCLUDE` column for this table design.

## Key Lookup

When a query needs columns that are not in the nonclustered index, SQL Server looks up the base row. On a clustered table this operator is a Key Lookup. In SQL Server 2025 showplans captured here, the lookup appeared as a Nested Loops join with a Clustered Index Seek whose `Lookup` attribute was `1`.

Microsoft documentation notes that a Key Lookup with a high number of executions relative to table size might benefit from a covering index, and that a low number of executions is typically not a performance concern.

Do not assume every returned row always causes exactly one lookup. Use the actual execution plan counters. In the representative BEFORE plan, 2,053 rows were returned and the lookup operator reported 2,054 executions.

## RID Lookup

A heap has no clustered index key. The nonclustered row locator is a RID, and the corresponding operator is RID Lookup. This project includes an optional heap comparison in `database/08_IndexKeys_vs_Include.sql`. For clinic 10 on 2026-06-03, the heap plan used Index Seek plus RID Lookup and 141 logical reads. The captured plan is `execution-plans/selectivity/heap-rid-lookup.sqlplan`.

## Tipping point

SQL Server may abandon seek-plus-lookup and scan when estimated lookup cost exceeds scan cost. There is no universal fixed percentage. The decision depends on estimated cardinality, row width, page counts, statistics, and query requirements.

Measured BEFORE plans on this dataset:

- Scenario A, 137 rows: Index Seek + lookup
- Scenario B, 2,053 rows: Index Seek + lookup
- Scenario C, 44,660 rows: parallel Clustered Index Scan
