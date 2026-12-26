/*
    PostDeploymentVerification.sql
*/
SET NOCOUNT ON;

IF DB_NAME() <> N'KeyLookupOptimizationDemo'
BEGIN
    THROW 50220, 'Run PostDeploymentVerification.sql only in KeyLookupOptimizationDemo.', 1;
END;

DECLARE @IncludeCount INT =
(
    SELECT COUNT(*)
    FROM sys.indexes AS i
    INNER JOIN sys.index_columns AS ic
        ON ic.object_id = i.object_id AND ic.index_id = i.index_id
    WHERE i.object_id = OBJECT_ID(N'Scheduling.Appointments')
      AND i.name = N'IX_Appointments_ClinicId_AppointmentDate'
      AND ic.is_included_column = 1
);

IF @IncludeCount <> 5
    THROW 50221, 'Covering index INCLUDE column count is not 5.', 1;

DECLARE @ClinicId INT = 10;
DECLARE @StartDate DATETIME2(0) = '2026-06-01';
DECLARE @EndDate DATETIME2(0) = '2026-07-01';

SELECT COUNT(*) AS DashboardRowCount
FROM Scheduling.Appointments
WHERE ClinicId = @ClinicId
  AND AppointmentDate >= @StartDate
  AND AppointmentDate < @EndDate;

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
  AND i.name = N'IX_Appointments_ClinicId_AppointmentDate'
ORDER BY ic.is_included_column, ic.key_ordinal, ic.index_column_id;

PRINT 'Post-deployment verification completed.';
GO
