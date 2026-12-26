/*
    10_IndexStorageAnalysis.sql
    Measures actual index storage. Do not invent size numbers.
*/
SET NOCOUNT ON;

IF DB_NAME() <> N'KeyLookupOptimizationDemo'
BEGIN
    THROW 50100, 'Run 10_IndexStorageAnalysis.sql only in KeyLookupOptimizationDemo.', 1;
END;

PRINT '=== Partition stats ===';
SELECT
    i.name AS IndexName,
    i.type_desc,
    ps.row_count,
    ps.reserved_page_count,
    ps.used_page_count,
    ps.in_row_data_page_count,
    ps.lob_used_page_count,
    CAST(ps.reserved_page_count * 8.0 / 1024 AS DECIMAL(12,2)) AS ReservedMB,
    CAST(ps.used_page_count * 8.0 / 1024 AS DECIMAL(12,2)) AS UsedMB
FROM sys.dm_db_partition_stats AS ps
INNER JOIN sys.indexes AS i
    ON i.object_id = ps.object_id AND i.index_id = ps.index_id
WHERE ps.object_id = OBJECT_ID(N'Scheduling.Appointments')
ORDER BY i.index_id;

PRINT '=== Physical stats (SAMPLED for speed; LIMITED also available) ===';
SELECT
    i.name AS IndexName,
    ips.index_type_desc,
    ips.index_depth,
    ips.index_level,
    ips.page_count,
    ips.record_count,
    ips.avg_page_space_used_in_percent,
    ips.avg_record_size_in_bytes,
    ips.fragment_count
FROM sys.dm_db_index_physical_stats(DB_ID(), OBJECT_ID(N'Scheduling.Appointments'), NULL, NULL, 'SAMPLED') AS ips
INNER JOIN sys.indexes AS i
    ON i.object_id = ips.object_id AND i.index_id = ips.index_id
WHERE ips.index_level = 0
ORDER BY i.index_id;

PRINT 'A covering index usually increases leaf-row width and storage. Use the measured values above.';
GO
