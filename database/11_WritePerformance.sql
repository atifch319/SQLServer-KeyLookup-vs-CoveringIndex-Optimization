/*
    11_WritePerformance.sql
    Controlled write workload template.

    The PowerShell benchmark runner restores equivalent initial data between
    non-covering and covering experiments, then records actual timings.

    This script can also be executed manually for a single current index design.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;

IF DB_NAME() <> N'KeyLookupOptimizationDemo'
BEGIN
    THROW 50110, 'Run 11_WritePerformance.sql only in KeyLookupOptimizationDemo.', 1;
END;

IF OBJECT_ID(N'dbo.WriteBenchmarkLog', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.WriteBenchmarkLog
    (
        BenchmarkId INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
        CapturedAt DATETIME2(0) NOT NULL DEFAULT (SYSDATETIME()),
        IndexDesign NVARCHAR(40) NOT NULL,
        OperationName NVARCHAR(60) NOT NULL,
        BatchSize INT NOT NULL,
        AffectedRows INT NOT NULL,
        CpuMs INT NULL,
        ElapsedMs INT NULL,
        Notes NVARCHAR(400) NULL
    );
END;

DECLARE @IndexDesign NVARCHAR(40) =
(
    SELECT CASE
        WHEN EXISTS
        (
            SELECT 1
            FROM sys.indexes AS i
            INNER JOIN sys.index_columns AS ic
                ON ic.object_id = i.object_id AND ic.index_id = i.index_id
            WHERE i.object_id = OBJECT_ID(N'Scheduling.Appointments')
              AND i.name = N'IX_Appointments_ClinicId_AppointmentDate'
              AND ic.is_included_column = 1
        ) THEN N'Covering'
        ELSE N'NonCovering'
    END
);

PRINT CONCAT('Current index design: ', @IndexDesign);

DECLARE @Start DATETIME2(3);
DECLARE @End DATETIME2(3);
DECLARE @Affected INT;
DECLARE @BatchSize INT = 1000;

/* INSERT 1,000 rows */
SET @Start = SYSDATETIME();
BEGIN TRAN;
INSERT INTO Scheduling.Appointments
(
    ClinicId, PatientId, ProviderId, AppointmentDate, AppointmentStatus,
    AppointmentTypeId, VisitReason, AppointmentFee, CreatedAt, UpdatedAt, Notes, IsDeleted
)
SELECT TOP (@BatchSize)
    10,
    900000 + ROW_NUMBER() OVER (ORDER BY AppointmentId),
    1,
    DATEADD(MINUTE, ROW_NUMBER() OVER (ORDER BY AppointmentId), CAST('2026-12-01T08:00:00' AS DATETIME2(0))),
    0,
    1,
    N'Write benchmark insert',
    85.00,
    '2026-11-01T08:00:00',
    NULL,
    NULL,
    0
FROM Scheduling.Appointments
ORDER BY AppointmentId;
SET @Affected = @@ROWCOUNT;
COMMIT;
SET @End = SYSDATETIME();

INSERT INTO dbo.WriteBenchmarkLog (IndexDesign, OperationName, BatchSize, AffectedRows, ElapsedMs, Notes)
VALUES (@IndexDesign, N'INSERT', @BatchSize, @Affected, DATEDIFF(MILLISECOND, @Start, @End), N'Manual template run; CPU captured by benchmark runner.');

/* UPDATE included column AppointmentFee */
SET @Start = SYSDATETIME();
BEGIN TRAN;
UPDATE TOP (@BatchSize) Scheduling.Appointments
SET AppointmentFee = AppointmentFee + 1.00,
    UpdatedAt = '2027-01-15T09:00:00'
WHERE ClinicId = 10
  AND AppointmentDate >= '2026-06-01'
  AND AppointmentDate <  '2026-07-01';
SET @Affected = @@ROWCOUNT;
COMMIT;
SET @End = SYSDATETIME();

INSERT INTO dbo.WriteBenchmarkLog (IndexDesign, OperationName, BatchSize, AffectedRows, ElapsedMs, Notes)
VALUES (@IndexDesign, N'UPDATE_INCLUDED_COLUMN', @BatchSize, @Affected, DATEDIFF(MILLISECOND, @Start, @End), N'Updated AppointmentFee, an INCLUDE column of the covering index.');

/* UPDATE non-indexed column Notes */
SET @Start = SYSDATETIME();
BEGIN TRAN;
UPDATE TOP (@BatchSize) Scheduling.Appointments
SET Notes = N'Write benchmark non-indexed update',
    UpdatedAt = '2027-01-15T10:00:00'
WHERE ClinicId = 10
  AND AppointmentDate >= '2026-06-01'
  AND AppointmentDate <  '2026-07-01';
SET @Affected = @@ROWCOUNT;
COMMIT;
SET @End = SYSDATETIME();

INSERT INTO dbo.WriteBenchmarkLog (IndexDesign, OperationName, BatchSize, AffectedRows, ElapsedMs, Notes)
VALUES (@IndexDesign, N'UPDATE_NONINDEXED_COLUMN', @BatchSize, @Affected, DATEDIFF(MILLISECOND, @Start, @End), N'Updated Notes, which is not part of either dashboard index.');

/* DELETE the inserted benchmark rows */
SET @Start = SYSDATETIME();
BEGIN TRAN;
DELETE FROM Scheduling.Appointments
WHERE VisitReason = N'Write benchmark insert'
  AND PatientId >= 900001;
SET @Affected = @@ROWCOUNT;
COMMIT;
SET @End = SYSDATETIME();

INSERT INTO dbo.WriteBenchmarkLog (IndexDesign, OperationName, BatchSize, AffectedRows, ElapsedMs, Notes)
VALUES (@IndexDesign, N'DELETE', @BatchSize, @Affected, DATEDIFF(MILLISECOND, @Start, @End), N'Deleted rows inserted by this template.');

SELECT *
FROM dbo.WriteBenchmarkLog
ORDER BY BenchmarkId;

PRINT 'Write template completed. Restore the seeded database before comparing index designs.';
GO
