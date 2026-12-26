/*
    PreDeploymentChecks.sql
    Review environment, existing indexes, storage, and edition capabilities
    before replacing the dashboard index.
*/
SET NOCOUNT ON;

IF DB_NAME() <> N'KeyLookupOptimizationDemo'
BEGIN
    THROW 50200, 'Run PreDeploymentChecks.sql only in KeyLookupOptimizationDemo.', 1;
END;

PRINT '=== Engine and database ===';
SELECT
    @@VERSION AS SqlServerVersion,
    SERVERPROPERTY('ProductVersion') AS ProductVersion,
    SERVERPROPERTY('Edition') AS Edition,
    SERVERPROPERTY('EngineEdition') AS EngineEdition,
    DB_NAME() AS DatabaseName,
    d.compatibility_level
FROM sys.databases AS d
WHERE d.name = DB_NAME();

PRINT '=== Current indexes ===';
SELECT
    i.name AS IndexName,
    i.type_desc,
    i.is_unique,
    ic.key_ordinal,
    ic.is_included_column,
    c.name AS ColumnName
FROM sys.indexes AS i
INNER JOIN sys.index_columns AS ic
    ON ic.object_id = i.object_id AND ic.index_id = i.index_id
INNER JOIN sys.columns AS c
    ON c.object_id = ic.object_id AND c.column_id = ic.column_id
WHERE i.object_id = OBJECT_ID(N'Scheduling.Appointments')
ORDER BY i.index_id, ic.is_included_column, ic.key_ordinal;

PRINT '=== Overlapping nonclustered indexes on ClinicId ===';
SELECT DISTINCT i.name
FROM sys.indexes AS i
INNER JOIN sys.index_columns AS ic
    ON ic.object_id = i.object_id AND ic.index_id = i.index_id
INNER JOIN sys.columns AS c
    ON c.object_id = ic.object_id AND c.column_id = ic.column_id
WHERE i.object_id = OBJECT_ID(N'Scheduling.Appointments')
  AND i.type_desc = N'NONCLUSTERED'
  AND c.name = N'ClinicId';

PRINT '=== Current index size ===';
SELECT
    i.name AS IndexName,
    ps.reserved_page_count,
    CAST(ps.reserved_page_count * 8.0 / 1024 AS DECIMAL(12,2)) AS ReservedMB
FROM sys.dm_db_partition_stats AS ps
INNER JOIN sys.indexes AS i
    ON i.object_id = ps.object_id AND i.index_id = ps.index_id
WHERE ps.object_id = OBJECT_ID(N'Scheduling.Appointments');

PRINT '=== Database files and free space ===';
SELECT
    name,
    type_desc,
    size * 8 / 1024 AS SizeMB,
    FILEPROPERTY(name, 'SpaceUsed') * 8 / 1024 AS UsedMB
FROM sys.database_files;

PRINT '=== Transaction log usage ===';
SELECT
    total_log_size_in_bytes / 1024 / 1024 AS TotalLogMB,
    used_log_space_in_bytes / 1024 / 1024 AS UsedLogMB,
    used_log_space_in_percent
FROM sys.dm_db_log_space_usage;

PRINT '=== Active requests that might be blocked by index DDL ===';
SELECT
    r.session_id,
    r.status,
    r.command,
    r.wait_type,
    r.blocking_session_id,
    DB_NAME(r.database_id) AS DatabaseName
FROM sys.dm_exec_requests AS r
WHERE r.database_id = DB_ID()
  AND r.session_id <> @@SPID;

PRINT 'ONLINE and RESUMABLE index operations require a supporting edition.';
PRINT 'Enterprise / Enterprise Developer / Evaluation support ONLINE index create and rebuild.';
PRINT 'ONLINE operations still take short-term locks and can affect concurrent workloads.';
GO
