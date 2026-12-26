/*
    05_Investigate_KeyLookup.sql
    Production-style investigation of a high-logical-read dashboard query.

    DMV counters are cumulative. They reset after restart and can change after plan eviction.
    Use experiment-specific deltas. Do not treat server-wide lookup counts as the lookup
    count of a single query execution.
*/
SET NOCOUNT ON;

IF DB_NAME() <> N'KeyLookupOptimizationDemo'
BEGIN
    THROW 50070, 'Run 05_Investigate_KeyLookup.sql only in KeyLookupOptimizationDemo.', 1;
END;

PRINT '=== 1. High logical-read cached queries ===';
SELECT TOP (20)
    qs.execution_count,
    qs.total_logical_reads,
    qs.total_logical_reads / NULLIF(qs.execution_count, 0) AS avg_logical_reads,
    qs.total_worker_time / 1000 AS total_cpu_ms,
    qs.total_elapsed_time / 1000 AS total_elapsed_ms,
    qs.last_execution_time,
    SUBSTRING(st.text, (qs.statement_start_offset / 2) + 1,
        ((CASE qs.statement_end_offset WHEN -1 THEN DATALENGTH(st.text) ELSE qs.statement_end_offset END
          - qs.statement_start_offset) / 2) + 1) AS statement_text
FROM sys.dm_exec_query_stats AS qs
CROSS APPLY sys.dm_exec_sql_text(qs.sql_handle) AS st
WHERE st.dbid = DB_ID()
ORDER BY qs.total_logical_reads DESC;

PRINT '=== 2. High worker-time cached queries ===';
SELECT TOP (20)
    qs.execution_count,
    qs.total_worker_time / 1000 AS total_cpu_ms,
    qs.total_worker_time / 1000 / NULLIF(qs.execution_count, 0) AS avg_cpu_ms,
    qs.total_logical_reads / NULLIF(qs.execution_count, 0) AS avg_logical_reads,
    qs.last_execution_time,
    SUBSTRING(st.text, (qs.statement_start_offset / 2) + 1,
        ((CASE qs.statement_end_offset WHEN -1 THEN DATALENGTH(st.text) ELSE qs.statement_end_offset END
          - qs.statement_start_offset) / 2) + 1) AS statement_text
FROM sys.dm_exec_query_stats AS qs
CROSS APPLY sys.dm_exec_sql_text(qs.sql_handle) AS st
WHERE st.dbid = DB_ID()
ORDER BY qs.total_worker_time DESC;

PRINT '=== 3. Frequently executed cached queries ===';
SELECT TOP (20)
    qs.execution_count,
    qs.total_logical_reads / NULLIF(qs.execution_count, 0) AS avg_logical_reads,
    qs.total_worker_time / 1000 / NULLIF(qs.execution_count, 0) AS avg_cpu_ms,
    qs.last_execution_time,
    SUBSTRING(st.text, (qs.statement_start_offset / 2) + 1,
        ((CASE qs.statement_end_offset WHEN -1 THEN DATALENGTH(st.text) ELSE qs.statement_end_offset END
          - qs.statement_start_offset) / 2) + 1) AS statement_text
FROM sys.dm_exec_query_stats AS qs
CROSS APPLY sys.dm_exec_sql_text(qs.sql_handle) AS st
WHERE st.dbid = DB_ID()
ORDER BY qs.execution_count DESC;

PRINT '=== 4. Cached plans that contain Key Lookup ===';
SELECT TOP (20)
    qs.execution_count,
    qs.total_logical_reads / NULLIF(qs.execution_count, 0) AS avg_logical_reads,
    qs.last_execution_time,
    CASE WHEN CAST(qp.query_plan AS NVARCHAR(MAX)) LIKE N'%PhysicalOp="Key Lookup"%' THEN 1 ELSE 0 END AS PlanContainsKeyLookup,
    SUBSTRING(st.text, (qs.statement_start_offset / 2) + 1,
        ((CASE qs.statement_end_offset WHEN -1 THEN DATALENGTH(st.text) ELSE qs.statement_end_offset END
          - qs.statement_start_offset) / 2) + 1) AS statement_text
FROM sys.dm_exec_query_stats AS qs
CROSS APPLY sys.dm_exec_sql_text(qs.sql_handle) AS st
CROSS APPLY sys.dm_exec_query_plan(qs.plan_handle) AS qp
WHERE st.dbid = DB_ID()
  AND CAST(qp.query_plan AS NVARCHAR(MAX)) LIKE N'%PhysicalOp="Key Lookup"%'
ORDER BY qs.total_logical_reads DESC;

PRINT '=== 5. Index definitions on Scheduling.Appointments ===';
SELECT
    i.name AS IndexName,
    i.type_desc,
    i.is_unique,
    i.is_primary_key,
    ic.key_ordinal,
    ic.is_included_column,
    c.name AS ColumnName,
    t.name AS DataType,
    c.max_length,
    c.is_nullable
FROM sys.indexes AS i
INNER JOIN sys.index_columns AS ic
    ON ic.object_id = i.object_id AND ic.index_id = i.index_id
INNER JOIN sys.columns AS c
    ON c.object_id = ic.object_id AND c.column_id = ic.column_id
INNER JOIN sys.types AS t
    ON t.user_type_id = c.user_type_id
WHERE i.object_id = OBJECT_ID(N'Scheduling.Appointments')
ORDER BY i.index_id, ic.is_included_column, ic.key_ordinal, ic.index_column_id;

PRINT '=== 6. Index usage stats (cumulative since restart or last detach) ===';
SELECT
    OBJECT_SCHEMA_NAME(ius.object_id) AS SchemaName,
    OBJECT_NAME(ius.object_id) AS TableName,
    i.name AS IndexName,
    ius.user_seeks,
    ius.user_scans,
    ius.user_lookups,
    ius.user_updates,
    ius.last_user_seek,
    ius.last_user_lookup
FROM sys.dm_db_index_usage_stats AS ius
INNER JOIN sys.indexes AS i
    ON i.object_id = ius.object_id AND i.index_id = ius.index_id
WHERE ius.database_id = DB_ID()
  AND ius.object_id = OBJECT_ID(N'Scheduling.Appointments')
ORDER BY i.index_id;

PRINT '=== 7. Index operational stats (cumulative; includes range_scan_count and lookup activity) ===';
SELECT
    i.name AS IndexName,
    ios.leaf_insert_count,
    ios.leaf_update_count,
    ios.leaf_delete_count,
    ios.range_scan_count,
    ios.singleton_lookup_count,
    ios.row_lock_wait_count,
    ios.page_lock_wait_count
FROM sys.dm_db_index_operational_stats(DB_ID(), OBJECT_ID(N'Scheduling.Appointments'), NULL, NULL) AS ios
INNER JOIN sys.indexes AS i
    ON i.object_id = ios.object_id AND i.index_id = ios.index_id
ORDER BY i.index_id;

PRINT '=== 8. Index size from partition stats ===';
SELECT
    i.name AS IndexName,
    i.type_desc,
    ps.row_count,
    ps.reserved_page_count,
    ps.used_page_count,
    ps.in_row_data_page_count,
    CAST(ps.reserved_page_count * 8.0 / 1024 AS DECIMAL(12,2)) AS ReservedMB,
    CAST(ps.used_page_count * 8.0 / 1024 AS DECIMAL(12,2)) AS UsedMB
FROM sys.dm_db_partition_stats AS ps
INNER JOIN sys.indexes AS i
    ON i.object_id = ps.object_id AND i.index_id = ps.index_id
WHERE ps.object_id = OBJECT_ID(N'Scheduling.Appointments')
ORDER BY i.index_id;

PRINT '=== 9. Statistics freshness ===';
SELECT
    s.name AS StatisticsName,
    s.auto_created,
    s.user_created,
    sp.last_updated,
    sp.rows,
    sp.rows_sampled,
    sp.modification_counter,
    sp.steps
FROM sys.stats AS s
CROSS APPLY sys.dm_db_stats_properties(s.object_id, s.stats_id) AS sp
WHERE s.object_id = OBJECT_ID(N'Scheduling.Appointments')
ORDER BY s.stats_id;

PRINT '=== 10. Query Store: expensive recent queries ===';
SELECT TOP (20)
    q.query_id,
    p.plan_id,
    rs.count_executions,
    rs.avg_duration / 1000.0 AS avg_duration_ms,
    rs.avg_cpu_time / 1000.0 AS avg_cpu_ms,
    rs.avg_logical_io_reads,
    rs.last_execution_time,
    qt.query_sql_text
FROM sys.query_store_query AS q
INNER JOIN sys.query_store_query_text AS qt
    ON qt.query_text_id = q.query_text_id
INNER JOIN sys.query_store_plan AS p
    ON p.query_id = q.query_id
INNER JOIN sys.query_store_runtime_stats AS rs
    ON rs.plan_id = p.plan_id
ORDER BY rs.avg_logical_io_reads DESC;

PRINT 'Investigation queries completed. Correlate DMV evidence with an actual execution plan.';
GO
