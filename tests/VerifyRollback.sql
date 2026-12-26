/*
    VerifyRollback.sql
*/
SET NOCOUNT ON;

IF DB_NAME() <> N'KeyLookupOptimizationDemo'
    THROW 51040, 'VerifyRollback.sql must run in KeyLookupOptimizationDemo.', 1;

IF NOT EXISTS
(
    SELECT 1
    FROM sys.indexes
    WHERE object_id = OBJECT_ID(N'Scheduling.Appointments')
      AND name = N'IX_Appointments_ClinicId_AppointmentDate'
)
    THROW 51041, 'Dashboard index missing after rollback.', 1;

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
    THROW 51042, 'Rollback left INCLUDE columns on the dashboard index.', 1;

PRINT 'PASS: VerifyRollback';
GO
