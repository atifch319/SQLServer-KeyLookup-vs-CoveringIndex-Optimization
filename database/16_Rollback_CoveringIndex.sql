/*
    16_Rollback_CoveringIndex.sql
    Restores the original non-covering index definition.

    Rollback is an index replacement, not an instantaneous metadata-only change.
    It can consume CPU, I/O, transaction log, and temporary disk, and can block concurrent work.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;

IF DB_NAME() <> N'KeyLookupOptimizationDemo'
BEGIN
    THROW 50030, 'Run 16_Rollback_CoveringIndex.sql only in KeyLookupOptimizationDemo.', 1;
END;

PRINT '=== Current index definition before rollback ===';
SELECT
    i.name AS IndexName,
    ic.key_ordinal AS KeyOrdinal,
    ic.is_included_column AS IsIncludedColumn,
    c.name AS ColumnName
FROM sys.indexes AS i
INNER JOIN sys.index_columns AS ic
    ON ic.object_id = i.object_id
   AND ic.index_id = i.index_id
INNER JOIN sys.columns AS c
    ON c.object_id = ic.object_id
   AND c.column_id = ic.column_id
WHERE i.object_id = OBJECT_ID(N'Scheduling.Appointments')
  AND i.name = N'IX_Appointments_ClinicId_AppointmentDate'
ORDER BY ic.is_included_column, ic.key_ordinal, ic.index_column_id;

CREATE NONCLUSTERED INDEX IX_Appointments_ClinicId_AppointmentDate
ON Scheduling.Appointments
(
    ClinicId,
    AppointmentDate
)
WITH (DROP_EXISTING = ON);

UPDATE STATISTICS Scheduling.Appointments WITH FULLSCAN;

PRINT '=== Index definition after rollback ===';
SELECT
    i.name AS IndexName,
    ic.key_ordinal AS KeyOrdinal,
    ic.is_included_column AS IsIncludedColumn,
    c.name AS ColumnName
FROM sys.indexes AS i
INNER JOIN sys.index_columns AS ic
    ON ic.object_id = i.object_id
   AND ic.index_id = i.index_id
INNER JOIN sys.columns AS c
    ON c.object_id = ic.object_id
   AND c.column_id = ic.column_id
WHERE i.object_id = OBJECT_ID(N'Scheduling.Appointments')
  AND i.name = N'IX_Appointments_ClinicId_AppointmentDate'
ORDER BY ic.is_included_column, ic.key_ordinal, ic.index_column_id;

IF EXISTS
(
    SELECT 1
    FROM sys.indexes AS i
    INNER JOIN sys.index_columns AS ic
        ON ic.object_id = i.object_id
       AND ic.index_id = i.index_id
    WHERE i.object_id = OBJECT_ID(N'Scheduling.Appointments')
      AND i.name = N'IX_Appointments_ClinicId_AppointmentDate'
      AND ic.is_included_column = 1
)
BEGIN
    THROW 50031, 'Rollback failed: INCLUDE columns are still present.', 1;
END;

PRINT 'Rollback completed. Original non-covering index restored.';
GO
