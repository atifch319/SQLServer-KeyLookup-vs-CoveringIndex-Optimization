/*
    12_QueryStoreAnalysis.sql
    Query Store investigation for the dashboard query.

    Query Store is available starting with SQL Server 2016.
    Keep benchmark windows identifiable. Do not mix unrelated historical executions.
*/
SET NOCOUNT ON;

IF DB_NAME() <> N'KeyLookupOptimizationDemo'
BEGIN
    THROW 50120, 'Run 12_QueryStoreAnalysis.sql only in KeyLookupOptimizationDemo.', 1;
END;

PRINT '=== Query Store options ===';
SELECT *
FROM sys.database_query_store_options;

PRINT '=== Dashboard query text, query_id, plan_id ===';
SELECT
    q.query_id,
    p.plan_id,
    q.initial_compile_start_time,
    p.last_execution_time,
    p.is_forced_plan,
    qt.query_sql_text
FROM sys.query_store_query AS q
INNER JOIN sys.query_store_query_text AS qt
    ON qt.query_text_id = q.query_text_id
INNER JOIN sys.query_store_plan AS p
    ON p.query_id = q.query_id
WHERE qt.query_sql_text LIKE N'%FROM Scheduling.Appointments%'
  AND qt.query_sql_text LIKE N'%AppointmentFee%'
  AND qt.query_sql_text LIKE N'%ClinicId%'
ORDER BY q.query_id, p.plan_id;

PRINT '=== Runtime stats by plan ===';
SELECT
    q.query_id,
    p.plan_id,
    rsi.start_time,
    rsi.end_time,
    rs.count_executions,
    rs.avg_duration / 1000.0 AS avg_duration_ms,
    rs.avg_cpu_time / 1000.0 AS avg_cpu_ms,
    rs.avg_logical_io_reads,
    rs.avg_rowcount,
    CASE WHEN CAST(p.query_plan AS NVARCHAR(MAX)) LIKE N'%PhysicalOp="Key Lookup"%' THEN 1 ELSE 0 END AS PlanContainsKeyLookup
FROM sys.query_store_query AS q
INNER JOIN sys.query_store_query_text AS qt
    ON qt.query_text_id = q.query_text_id
INNER JOIN sys.query_store_plan AS p
    ON p.query_id = q.query_id
INNER JOIN sys.query_store_runtime_stats AS rs
    ON rs.plan_id = p.plan_id
INNER JOIN sys.query_store_runtime_stats_interval AS rsi
    ON rsi.runtime_stats_interval_id = rs.runtime_stats_interval_id
WHERE qt.query_sql_text LIKE N'%FROM Scheduling.Appointments%'
  AND qt.query_sql_text LIKE N'%AppointmentFee%'
ORDER BY rsi.start_time, q.query_id, p.plan_id;

PRINT 'Query Store helps investigate production regressions by retaining plans and runtime intervals.';
PRINT 'Do not force a plan as the primary covering-index optimization.';
GO
