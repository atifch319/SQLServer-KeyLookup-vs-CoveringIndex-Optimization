/*
    VerifySeedData.sql
*/
SET NOCOUNT ON;

IF DB_NAME() <> N'KeyLookupOptimizationDemo'
    THROW 51010, 'VerifySeedData.sql must run in KeyLookupOptimizationDemo.', 1;

DECLARE @Rows BIGINT = (SELECT COUNT_BIG(*) FROM Scheduling.Appointments);
IF @Rows <> 1000000
    THROW 51011, 'Expected 1,000,000 appointment rows.', 1;

IF EXISTS (SELECT 1 FROM Scheduling.Appointments WHERE ClinicId NOT BETWEEN 1 AND 20)
    THROW 51012, 'ClinicId outside expected range.', 1;

IF (SELECT COUNT(DISTINCT ClinicId) FROM Scheduling.Appointments) <> 20
    THROW 51013, 'Expected 20 clinics.', 1;

IF EXISTS (SELECT 1 FROM Scheduling.Appointments WHERE AppointmentFee < 0)
    THROW 51014, 'Negative appointment fee found.', 1;

IF NOT EXISTS (SELECT 1 FROM Scheduling.Appointments WHERE VisitReason IS NULL)
    THROW 51015, 'Expected some NULL VisitReason values.', 1;

IF NOT EXISTS (SELECT 1 FROM Scheduling.Appointments WHERE Notes IS NULL)
    THROW 51016, 'Expected some NULL Notes values.', 1;

IF NOT EXISTS (SELECT 1 FROM Scheduling.Appointments WHERE UpdatedAt IS NULL)
    THROW 51017, 'Expected some NULL UpdatedAt values.', 1;

DECLARE @Clinic10June INT =
(
    SELECT COUNT(*)
    FROM Scheduling.Appointments
    WHERE ClinicId = 10
      AND AppointmentDate >= '2026-06-01'
      AND AppointmentDate <  '2026-07-01'
);

IF @Clinic10June < 100
    THROW 51018, 'Medium scenario window returned unexpectedly few rows.', 1;

PRINT CONCAT('PASS: VerifySeedData; rows=', @Rows, '; clinic10June=', @Clinic10June);
GO
