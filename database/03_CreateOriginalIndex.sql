/*
    03_CreateOriginalIndex.sql
    Creates the existing production nonclustered index used by the dashboard query
    and the parameterized dashboard procedure.

    The index supports ClinicId + AppointmentDate predicates.
    It does not INCLUDE the remaining dashboard output columns.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;

IF DB_NAME() <> N'KeyLookupOptimizationDemo'
BEGIN
    THROW 50010, 'Run 03_CreateOriginalIndex.sql only in KeyLookupOptimizationDemo.', 1;
END;

IF OBJECT_ID(N'Scheduling.Appointments', N'U') IS NULL
BEGIN
    THROW 50011, 'Scheduling.Appointments does not exist. Run 02_CreateSchemaAndSeedData.sql first.', 1;
END;

IF EXISTS
(
    SELECT 1
    FROM sys.indexes
    WHERE object_id = OBJECT_ID(N'Scheduling.Appointments')
      AND name = N'IX_Appointments_ClinicId_AppointmentDate'
)
BEGIN
    DROP INDEX IX_Appointments_ClinicId_AppointmentDate ON Scheduling.Appointments;
END;

CREATE NONCLUSTERED INDEX IX_Appointments_ClinicId_AppointmentDate
ON Scheduling.Appointments
(
    ClinicId,
    AppointmentDate
);

GO

CREATE OR ALTER PROCEDURE Scheduling.GetClinicAppointments
    @ClinicId INT,
    @StartDate DATETIME2(0),
    @EndDate DATETIME2(0)
AS
BEGIN
    SET NOCOUNT ON;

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
END;
GO

UPDATE STATISTICS Scheduling.Appointments WITH FULLSCAN;

PRINT 'Original non-covering index and dashboard procedure created.';

SELECT
    i.name AS IndexName,
    i.type_desc AS IndexType,
    i.is_unique AS IsUnique,
    ic.key_ordinal AS KeyOrdinal,
    ic.is_included_column AS IsIncludedColumn,
    c.name AS ColumnName,
    ic.is_descending_key AS IsDescending
FROM sys.indexes AS i
INNER JOIN sys.index_columns AS ic
    ON ic.object_id = i.object_id
   AND ic.index_id = i.index_id
INNER JOIN sys.columns AS c
    ON c.object_id = ic.object_id
   AND c.column_id = ic.column_id
WHERE i.object_id = OBJECT_ID(N'Scheduling.Appointments')
ORDER BY i.index_id, ic.is_included_column, ic.key_ordinal, ic.index_column_id;
GO
