/*
    deployment/Rollback.sql
    Restores the original non-covering index.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;

IF DB_NAME() <> N'KeyLookupOptimizationDemo'
BEGIN
    THROW 50230, 'Run deployment/Rollback.sql only in KeyLookupOptimizationDemo.', 1;
END;

CREATE NONCLUSTERED INDEX IX_Appointments_ClinicId_AppointmentDate
ON Scheduling.Appointments
(
    ClinicId,
    AppointmentDate
)
WITH (DROP_EXISTING = ON);

UPDATE STATISTICS Scheduling.Appointments WITH FULLSCAN;

IF EXISTS
(
    SELECT 1
    FROM sys.indexes AS i
    INNER JOIN sys.index_columns AS ic
        ON ic.object_id = i.object_id AND ic.index_id = i.index_id
    WHERE i.object_id = OBJECT_ID(N'Scheduling.Appointments')
      AND i.name = N'IX_Appointments_ClinicId_AppointmentDate'
      AND ic.is_included_column = 1
)
    THROW 50231, 'Rollback verification failed: INCLUDE columns remain.', 1;

PRINT 'Rollback completed.';
GO
