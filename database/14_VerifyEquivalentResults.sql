/*
    14_VerifyEquivalentResults.sql
    Verifies BEFORE and AFTER logical result equivalence.

    AppointmentId is unique, so it can be used for deterministic verification.
    CHECKSUM alone is not used as proof of complete equivalence.
*/
SET NOCOUNT ON;

IF DB_NAME() <> N'KeyLookupOptimizationDemo'
BEGIN
    THROW 50140, 'Run 14_VerifyEquivalentResults.sql only in KeyLookupOptimizationDemo.', 1;
END;

IF OBJECT_ID(N'dbo.BeforeDashboardResults', N'U') IS NULL
   OR OBJECT_ID(N'dbo.AfterDashboardResults', N'U') IS NULL
BEGIN
    THROW 50141, 'BeforeDashboardResults and AfterDashboardResults must be populated by the benchmark runner.', 1;
END;

DECLARE @BeforeCount INT = (SELECT COUNT(*) FROM dbo.BeforeDashboardResults);
DECLARE @AfterCount INT = (SELECT COUNT(*) FROM dbo.AfterDashboardResults);

PRINT CONCAT('Before row count: ', @BeforeCount);
PRINT CONCAT('After row count:  ', @AfterCount);

IF @BeforeCount <> @AfterCount
    THROW 50142, 'BEFORE and AFTER row counts differ.', 1;

IF EXISTS
(
    SELECT AppointmentId, PatientId, ProviderId, AppointmentDate, AppointmentStatus, AppointmentTypeId, AppointmentFee
    FROM dbo.BeforeDashboardResults
    EXCEPT
    SELECT AppointmentId, PatientId, ProviderId, AppointmentDate, AppointmentStatus, AppointmentTypeId, AppointmentFee
    FROM dbo.AfterDashboardResults
)
    THROW 50143, 'BEFORE EXCEPT AFTER returned rows. Results are not equivalent.', 1;

IF EXISTS
(
    SELECT AppointmentId, PatientId, ProviderId, AppointmentDate, AppointmentStatus, AppointmentTypeId, AppointmentFee
    FROM dbo.AfterDashboardResults
    EXCEPT
    SELECT AppointmentId, PatientId, ProviderId, AppointmentDate, AppointmentStatus, AppointmentTypeId, AppointmentFee
    FROM dbo.BeforeDashboardResults
)
    THROW 50144, 'AFTER EXCEPT BEFORE returned rows. Results are not equivalent.', 1;

IF EXISTS
(
    SELECT AppointmentId
    FROM dbo.BeforeDashboardResults
    GROUP BY AppointmentId
    HAVING COUNT(*) > 1
)
    THROW 50145, 'Duplicate AppointmentId values found in BEFORE results.', 1;

IF EXISTS
(
    SELECT AppointmentId
    FROM dbo.AfterDashboardResults
    GROUP BY AppointmentId
    HAVING COUNT(*) > 1
)
    THROW 50146, 'Duplicate AppointmentId values found in AFTER results.', 1;

PRINT 'Result equivalence verified: matching row counts, EXCEPT in both directions returned no rows, and AppointmentId remained unique.';

SELECT
    @BeforeCount AS BeforeRowCount,
    @AfterCount AS AfterRowCount,
    (SELECT COUNT(*) FROM
        (
            SELECT AppointmentId, PatientId, ProviderId, AppointmentDate, AppointmentStatus, AppointmentTypeId, AppointmentFee
            FROM dbo.BeforeDashboardResults
            EXCEPT
            SELECT AppointmentId, PatientId, ProviderId, AppointmentDate, AppointmentStatus, AppointmentTypeId, AppointmentFee
            FROM dbo.AfterDashboardResults
        ) AS d1) AS BeforeExceptAfter,
    (SELECT COUNT(*) FROM
        (
            SELECT AppointmentId, PatientId, ProviderId, AppointmentDate, AppointmentStatus, AppointmentTypeId, AppointmentFee
            FROM dbo.AfterDashboardResults
            EXCEPT
            SELECT AppointmentId, PatientId, ProviderId, AppointmentDate, AppointmentStatus, AppointmentTypeId, AppointmentFee
            FROM dbo.BeforeDashboardResults
        ) AS d2) AS AfterExceptBefore;
GO
