/*
    15_CompatibilityExperiments.sql
    Optional compatibility-level experiment on the same SQL Server 2025 engine.

    Changing compatibility level is not required to benefit from a covering index.
    Running SQL Server 2025 at an older compatibility level is not equivalent to
    testing an older SQL Server engine.
*/
SET NOCOUNT ON;

IF DB_NAME() <> N'KeyLookupOptimizationDemo'
BEGIN
    THROW 50150, 'Run 15_CompatibilityExperiments.sql only in KeyLookupOptimizationDemo.', 1;
END;

DECLARE @OriginalCompatibility TINYINT =
(
    SELECT compatibility_level
    FROM sys.databases
    WHERE name = N'KeyLookupOptimizationDemo'
);

PRINT CONCAT('Original compatibility level: ', @OriginalCompatibility);

DECLARE @Levels TABLE (CompatibilityLevel TINYINT NOT NULL);
INSERT INTO @Levels (CompatibilityLevel) VALUES (150), (160), (170);

DECLARE @Level TINYINT;
DECLARE @Sql NVARCHAR(200);
DECLARE @ClinicId INT = 10;
DECLARE @StartDate DATETIME2(0) = '2026-06-01';
DECLARE @EndDate DATETIME2(0) = '2026-07-01';

DECLARE level_cursor CURSOR LOCAL FAST_FORWARD FOR
    SELECT CompatibilityLevel FROM @Levels ORDER BY CompatibilityLevel;

OPEN level_cursor;
FETCH NEXT FROM level_cursor INTO @Level;

WHILE @@FETCH_STATUS = 0
BEGIN
    SET @Sql = N'ALTER DATABASE KeyLookupOptimizationDemo SET COMPATIBILITY_LEVEL = ' + CAST(@Level AS NVARCHAR(3)) + N';';
    EXEC (@Sql);

    PRINT CONCAT('=== Compatibility level ', @Level, ' ===');
    SELECT compatibility_level
    FROM sys.databases
    WHERE name = N'KeyLookupOptimizationDemo';

    SET STATISTICS IO ON;
    SET STATISTICS TIME ON;
    SET STATISTICS XML ON;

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

    SET STATISTICS XML OFF;
    SET STATISTICS TIME OFF;
    SET STATISTICS IO OFF;

    FETCH NEXT FROM level_cursor INTO @Level;
END;

CLOSE level_cursor;
DEALLOCATE level_cursor;

SET @Sql = N'ALTER DATABASE KeyLookupOptimizationDemo SET COMPATIBILITY_LEVEL = ' + CAST(@OriginalCompatibility AS NVARCHAR(3)) + N';';
EXEC (@Sql);

PRINT CONCAT('Restored compatibility level: ', @OriginalCompatibility);
GO
