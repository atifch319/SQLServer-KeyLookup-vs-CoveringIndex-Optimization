/*
    13_MissingIndexAnalysis.sql
    Inspects missing-index suggestions after the dashboard query has been compiled.

    Missing-index recommendations are investigation inputs, not complete production designs.
*/
SET NOCOUNT ON;

IF DB_NAME() <> N'KeyLookupOptimizationDemo'
BEGIN
    THROW 50130, 'Run 13_MissingIndexAnalysis.sql only in KeyLookupOptimizationDemo.', 1;
END;

/* Compile the dashboard query so the optimizer can record a suggestion if it chooses to. */
DECLARE @ClinicId INT = 10;
DECLARE @StartDate DATETIME2(0) = '2026-06-01';
DECLARE @EndDate DATETIME2(0) = '2026-07-01';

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

PRINT '=== Missing index DMVs ===';
SELECT
    mid.statement,
    mid.equality_columns,
    mid.inequality_columns,
    mid.included_columns,
    migs.user_seeks,
    migs.user_scans,
    migs.avg_total_user_cost,
    migs.avg_user_impact,
    migs.last_user_seek
FROM sys.dm_db_missing_index_details AS mid
INNER JOIN sys.dm_db_missing_index_groups AS mig
    ON mig.index_handle = mid.index_handle
INNER JOIN sys.dm_db_missing_index_group_stats AS migs
    ON migs.group_handle = mig.index_group_handle
WHERE mid.database_id = DB_ID()
  AND mid.object_id = OBJECT_ID(N'Scheduling.Appointments')
ORDER BY migs.avg_user_impact DESC;

PRINT '=== Existing indexes for overlap review ===';
SELECT
    i.name AS IndexName,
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

PRINT 'Limitations: suggestions are estimate-based, key order is not specified, included-column size is not costed,';
PRINT 'and overlapping or write-heavy indexes are not evaluated as a complete workload design.';
GO
