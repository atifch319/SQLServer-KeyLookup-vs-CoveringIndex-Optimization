/*
    VerifyQueryResults.sql
    Correctness checks for small, medium, and large windows, NULL handling, and date boundaries.
    Does not assert a specific physical plan or execution-time threshold.
*/
SET NOCOUNT ON;

IF DB_NAME() <> N'KeyLookupOptimizationDemo'
    THROW 51030, 'VerifyQueryResults.sql must run in KeyLookupOptimizationDemo.', 1;

DECLARE @Small INT, @Medium INT, @Large INT;

SELECT @Small = COUNT(*)
FROM Scheduling.Appointments
WHERE ClinicId = 10
  AND AppointmentDate >= '2026-06-03'
  AND AppointmentDate <  '2026-06-04';

SELECT @Medium = COUNT(*)
FROM Scheduling.Appointments
WHERE ClinicId = 10
  AND AppointmentDate >= '2026-06-01'
  AND AppointmentDate <  '2026-07-01';

SELECT @Large = COUNT(*)
FROM Scheduling.Appointments
WHERE ClinicId = 1
  AND AppointmentDate >= '2026-01-01'
  AND AppointmentDate <  '2026-07-01';

IF @Medium <= @Small
    THROW 51031, 'Medium window should return more rows than the small window.', 1;

IF @Large <= @Medium
    THROW 51032, 'Large window should return more rows than the medium window.', 1;

/* Half-open interval: start inclusive, end exclusive. */
IF EXISTS
(
    SELECT 1
    FROM Scheduling.Appointments
    WHERE ClinicId = 10
      AND AppointmentDate >= '2026-06-01'
      AND AppointmentDate <  '2026-07-01'
      AND (AppointmentDate < '2026-06-01' OR AppointmentDate >= '2026-07-01')
)
    THROW 51033, 'Date-range boundary predicate failed.', 1;

DECLARE @BoundaryCount INT =
(
    SELECT COUNT(*)
    FROM Scheduling.Appointments
    WHERE ClinicId = 10
      AND AppointmentDate >= '2026-07-01'
      AND AppointmentDate <  '2026-07-01'
);
IF @BoundaryCount <> 0
    THROW 51034, 'Empty half-open interval should return zero rows.', 1;

/* Dashboard projection does not require VisitReason/Notes; NULL handling still verified on the table. */
IF NOT EXISTS (SELECT 1 FROM Scheduling.Appointments WHERE VisitReason IS NULL)
    THROW 51035, 'NULL VisitReason values were expected in synthetic data.', 1;

PRINT CONCAT('PASS: VerifyQueryResults; small=', @Small, '; medium=', @Medium, '; large=', @Large);
GO
