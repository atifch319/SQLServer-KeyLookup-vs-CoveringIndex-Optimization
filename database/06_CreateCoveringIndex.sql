/*
    06_CreateCoveringIndex.sql
    Replaces the original non-covering index with a covering index for the dashboard query.

    Key columns remain ClinicId, AppointmentDate.
    INCLUDE columns are only the remaining selected dashboard columns.
    AppointmentId is already available as the clustered-index row locator.
    VisitReason and Notes are intentionally omitted because the target query does not return them.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;

IF DB_NAME() <> N'KeyLookupOptimizationDemo'
BEGIN
    THROW 50020, 'Run 06_CreateCoveringIndex.sql only in KeyLookupOptimizationDemo.', 1;
END;

IF NOT EXISTS
(
    SELECT 1
    FROM sys.indexes
    WHERE object_id = OBJECT_ID(N'Scheduling.Appointments')
      AND name = N'IX_Appointments_ClinicId_AppointmentDate'
)
BEGIN
    THROW 50021, 'Original index IX_Appointments_ClinicId_AppointmentDate was not found.', 1;
END;

CREATE NONCLUSTERED INDEX IX_Appointments_ClinicId_AppointmentDate
ON Scheduling.Appointments
(
    ClinicId,
    AppointmentDate
)
INCLUDE
(
    PatientId,
    ProviderId,
    AppointmentStatus,
    AppointmentTypeId,
    AppointmentFee
)
WITH (DROP_EXISTING = ON);

UPDATE STATISTICS Scheduling.Appointments WITH FULLSCAN;

PRINT 'Covering index created with DROP_EXISTING = ON.';

SELECT
    i.name AS IndexName,
    i.type_desc AS IndexType,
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
GO
