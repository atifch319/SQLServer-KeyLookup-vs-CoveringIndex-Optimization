/*
    08_IndexKeys_vs_Include.sql
    Educational comparison of index key columns versus INCLUDE columns.

    This script creates additional demonstration indexes, then drops them.
    It is not the primary BEFORE/AFTER benchmark.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;

IF DB_NAME() <> N'KeyLookupOptimizationDemo'
BEGIN
    THROW 50080, 'Run 08_IndexKeys_vs_Include.sql only in KeyLookupOptimizationDemo.', 1;
END;

PRINT 'Index key columns participate in the index sort order.';
PRINT 'Included columns are stored at the leaf level of a nonclustered index.';
PRINT 'Included columns can satisfy projection without becoming search keys.';
PRINT 'A predicate on an included column may still require residual filtering.';
PRINT 'INCLUDE columns still consume storage and must be maintained during writes.';

/* Clean up any leftover educational indexes. */
IF EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'Scheduling.Appointments') AND name = N'IX_Edu_A_ClinicDate')
    DROP INDEX IX_Edu_A_ClinicDate ON Scheduling.Appointments;
IF EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'Scheduling.Appointments') AND name = N'IX_Edu_B_ClinicDate_Include')
    DROP INDEX IX_Edu_B_ClinicDate_Include ON Scheduling.Appointments;
IF EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'Scheduling.Appointments') AND name = N'IX_Edu_C_ClinicDateStatus')
    DROP INDEX IX_Edu_C_ClinicDateStatus ON Scheduling.Appointments;

CREATE NONCLUSTERED INDEX IX_Edu_A_ClinicDate
ON Scheduling.Appointments (ClinicId, AppointmentDate);

CREATE NONCLUSTERED INDEX IX_Edu_B_ClinicDate_Include
ON Scheduling.Appointments (ClinicId, AppointmentDate)
INCLUDE (PatientId, ProviderId, AppointmentStatus, AppointmentTypeId, AppointmentFee);

/*
    Index C adds AppointmentStatus as a key column.
    This is useful only when queries frequently filter or order by status after clinic/date.
    It is not required for the dashboard query, which filters only ClinicId and AppointmentDate.
*/
CREATE NONCLUSTERED INDEX IX_Edu_C_ClinicDateStatus
ON Scheduling.Appointments (ClinicId, AppointmentDate, AppointmentStatus)
INCLUDE (PatientId, ProviderId, AppointmentTypeId, AppointmentFee);
GO

PRINT '=== Educational index metadata ===';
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
  AND i.name LIKE N'IX_Edu_%'
ORDER BY i.name, ic.is_included_column, ic.key_ordinal, ic.index_column_id;

PRINT '=== Storage of educational indexes ===';
SELECT
    i.name AS IndexName,
    ps.reserved_page_count,
    ps.used_page_count,
    CAST(ps.reserved_page_count * 8.0 / 1024 AS DECIMAL(12,2)) AS ReservedMB
FROM sys.dm_db_partition_stats AS ps
INNER JOIN sys.indexes AS i
    ON i.object_id = ps.object_id AND i.index_id = ps.index_id
WHERE ps.object_id = OBJECT_ID(N'Scheduling.Appointments')
  AND i.name LIKE N'IX_Edu_%'
ORDER BY i.name;

PRINT '=== Predicate on INCLUDE column: residual filter example ===';
SET STATISTICS IO ON;
SET STATISTICS XML ON;

DECLARE @ClinicId INT = 10;
DECLARE @StartDate DATETIME2(0) = '2026-06-01';
DECLARE @EndDate DATETIME2(0) = '2026-07-01';

SELECT
    AppointmentId,
    PatientId,
    AppointmentDate,
    AppointmentStatus
FROM Scheduling.Appointments WITH (INDEX (IX_Edu_B_ClinicDate_Include))
WHERE ClinicId = @ClinicId
  AND AppointmentDate >= @StartDate
  AND AppointmentDate < @EndDate
  AND AppointmentStatus = 1
ORDER BY AppointmentDate;

SET STATISTICS XML OFF;
SET STATISTICS IO OFF;

PRINT 'The INDEX hint above is an educational demonstration only.';
PRINT 'The primary benchmark does not force an index or a plan.';

PRINT '=== Optional projection alternative: request only columns already in the original index ===';
PRINT 'This returns different columns and is not an equivalent BEFORE/AFTER benchmark.';

SET STATISTICS IO ON;
SELECT
    AppointmentId,
    ClinicId,
    AppointmentDate
FROM Scheduling.Appointments
WHERE ClinicId = @ClinicId
  AND AppointmentDate >= @StartDate
  AND AppointmentDate < @EndDate
ORDER BY AppointmentDate;
SET STATISTICS IO OFF;

PRINT '=== Optional RID Lookup comparison on a heap copy ===';
IF OBJECT_ID(N'Scheduling.AppointmentsHeap', N'U') IS NOT NULL
    DROP TABLE Scheduling.AppointmentsHeap;

SELECT
    AppointmentId,
    ClinicId,
    PatientId,
    ProviderId,
    AppointmentDate,
    AppointmentStatus,
    AppointmentTypeId,
    AppointmentFee
INTO Scheduling.AppointmentsHeap
FROM Scheduling.Appointments;

CREATE NONCLUSTERED INDEX IX_AppointmentsHeap_ClinicId_AppointmentDate
ON Scheduling.AppointmentsHeap (ClinicId, AppointmentDate);

SET STATISTICS IO ON;
SET STATISTICS XML ON;
SELECT
    AppointmentId,
    PatientId,
    ProviderId,
    AppointmentDate,
    AppointmentStatus,
    AppointmentTypeId,
    AppointmentFee
FROM Scheduling.AppointmentsHeap
WHERE ClinicId = 10
  AND AppointmentDate >= '2026-06-03'
  AND AppointmentDate <  '2026-06-04'
ORDER BY AppointmentDate;
SET STATISTICS XML OFF;
SET STATISTICS IO OFF;

PRINT 'A heap uses RID Lookup rather than Key Lookup when the nonclustered index is not covering.';

DROP TABLE Scheduling.AppointmentsHeap;
DROP INDEX IX_Edu_A_ClinicDate ON Scheduling.Appointments;
DROP INDEX IX_Edu_B_ClinicDate_Include ON Scheduling.Appointments;
DROP INDEX IX_Edu_C_ClinicDateStatus ON Scheduling.Appointments;

PRINT 'Educational indexes removed. Production covering/non-covering index was left unchanged.';
GO
