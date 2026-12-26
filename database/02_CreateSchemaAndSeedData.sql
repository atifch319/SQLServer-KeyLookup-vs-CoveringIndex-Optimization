/*
    02_CreateSchemaAndSeedData.sql
    Creates Scheduling.Appointments and generates 1,000,000 deterministic synthetic rows.

    Synthetic healthcare data only. No real patient information.
    Set-based generation. No row-by-row insert loop.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;

IF DB_NAME() <> N'KeyLookupOptimizationDemo'
BEGIN
    THROW 50040, 'Run 02_CreateSchemaAndSeedData.sql only in KeyLookupOptimizationDemo.', 1;
END;

IF SCHEMA_ID(N'Scheduling') IS NULL
    EXEC (N'CREATE SCHEMA Scheduling AUTHORIZATION dbo;');

IF OBJECT_ID(N'Scheduling.Appointments', N'U') IS NOT NULL
    DROP TABLE Scheduling.Appointments;

CREATE TABLE Scheduling.Appointments
(
    AppointmentId     BIGINT         IDENTITY(1,1) NOT NULL,
    ClinicId          INT            NOT NULL,
    PatientId         BIGINT         NOT NULL,
    ProviderId        INT            NOT NULL,
    AppointmentDate   DATETIME2(0)   NOT NULL,
    AppointmentStatus TINYINT        NOT NULL,
    AppointmentTypeId INT            NOT NULL,
    VisitReason       NVARCHAR(250)  NULL,
    AppointmentFee    DECIMAL(12,2)  NOT NULL,
    CreatedAt         DATETIME2(0)   NOT NULL,
    UpdatedAt         DATETIME2(0)   NULL,
    Notes             NVARCHAR(1000) NULL,
    IsDeleted         BIT            NOT NULL
        CONSTRAINT DF_Appointments_IsDeleted DEFAULT (0),
    CONSTRAINT PK_Appointments PRIMARY KEY CLUSTERED (AppointmentId),
    CONSTRAINT CK_Appointments_ClinicId CHECK (ClinicId BETWEEN 1 AND 20),
    CONSTRAINT CK_Appointments_PatientId CHECK (PatientId >= 1),
    CONSTRAINT CK_Appointments_ProviderId CHECK (ProviderId BETWEEN 1 AND 80),
    CONSTRAINT CK_Appointments_Status CHECK (AppointmentStatus BETWEEN 0 AND 5),
    CONSTRAINT CK_Appointments_Type CHECK (AppointmentTypeId BETWEEN 1 AND 12),
    CONSTRAINT CK_Appointments_Fee CHECK (AppointmentFee >= 0),
    CONSTRAINT CK_Appointments_Dates CHECK (UpdatedAt IS NULL OR UpdatedAt >= CreatedAt)
);

/*
    Clustered primary key rationale:
    AppointmentId is a narrow, unique, ever-increasing key.
    The clustered index stores the full row at the leaf level and is the row locator
    used by nonclustered indexes. Key Lookup applies to clustered-index-backed tables.
    A heap would use a RID Lookup instead; that comparison is educational and optional.
*/

PRINT 'Generating 1,000,000 deterministic appointment rows...';

DECLARE @RowCountTarget INT = 1000000;
DECLARE @StartDate DATE = '2025-01-01';

;WITH
E1(n) AS
(
    SELECT 1 FROM (VALUES (1),(1),(1),(1),(1),(1),(1),(1),(1),(1)) AS v(n)
),
E2(n) AS (SELECT 1 FROM E1 AS a CROSS JOIN E1 AS b),
E4(n) AS (SELECT 1 FROM E2 AS a CROSS JOIN E2 AS b),
Nums AS
(
    SELECT TOP (@RowCountTarget)
        ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS n
    FROM E4 AS a
    CROSS JOIN E2 AS b
),
Prepared AS
(
    SELECT
        n,
        ClinicId =
            CASE
                WHEN n % 100 BETWEEN 0 AND 17 THEN 1
                WHEN n % 100 BETWEEN 18 AND 31 THEN 2
                WHEN n % 100 BETWEEN 32 AND 43 THEN 3
                WHEN n % 100 BETWEEN 44 AND 52 THEN 4
                WHEN n % 100 BETWEEN 53 AND 60 THEN 5
                WHEN n % 100 BETWEEN 61 AND 67 THEN 6
                WHEN n % 100 BETWEEN 68 AND 73 THEN 7
                WHEN n % 100 BETWEEN 74 AND 78 THEN 8
                WHEN n % 100 BETWEEN 79 AND 82 THEN 9
                WHEN n % 100 BETWEEN 83 AND 87 THEN 10
                WHEN n % 100 BETWEEN 88 AND 90 THEN 11
                WHEN n % 100 BETWEEN 91 AND 92 THEN 12
                WHEN n % 100 = 93 THEN 13
                WHEN n % 100 = 94 THEN 14
                WHEN n % 100 = 95 THEN 15
                WHEN n % 100 = 96 THEN 16
                WHEN n % 100 = 97 THEN 17
                WHEN n % 100 = 98 THEN 18
                WHEN n % 100 = 99 AND ((n / 100) % 2) = 0 THEN 19
                ELSE 20
            END,
        PatientId = CAST(((n * 17) % 200000) + 1 AS BIGINT),
        ProviderId = ((n * 13) % 80) + 1,
        AppointmentDate =
            DATEADD
            (
                MINUTE,
                (7 * 60) + (n % 600),
                DATEADD(DAY, (n * 13) % 730, CAST(@StartDate AS DATETIME2(0)))
            ),
        AppointmentStatus =
            CASE
                WHEN n % 20 = 0 THEN 0  -- Scheduled
                WHEN n % 20 BETWEEN 1 AND 10 THEN 1 -- Completed
                WHEN n % 20 BETWEEN 11 AND 13 THEN 2 -- Cancelled
                WHEN n % 20 BETWEEN 14 AND 16 THEN 3 -- NoShow
                WHEN n % 20 BETWEEN 17 AND 18 THEN 4 -- CheckedIn
                ELSE 5 -- Rescheduled
            END,
        AppointmentTypeId = (n % 12) + 1,
        VisitReason =
            CASE n % 8
                WHEN 0 THEN N'Annual wellness visit'
                WHEN 1 THEN N'Follow-up consultation'
                WHEN 2 THEN N'Acute illness evaluation'
                WHEN 3 THEN N'Medication review'
                WHEN 4 THEN N'Preventive screening'
                WHEN 5 THEN N'Chronic condition management'
                WHEN 6 THEN N'Post-procedure check'
                ELSE NULL
            END,
        AppointmentFee =
            CAST
            (
                CASE (n % 12) + 1
                    WHEN 1 THEN 85.00
                    WHEN 2 THEN 120.00
                    WHEN 3 THEN 95.00
                    WHEN 4 THEN 150.00
                    WHEN 5 THEN 75.00
                    WHEN 6 THEN 200.00
                    WHEN 7 THEN 110.00
                    WHEN 8 THEN 65.00
                    WHEN 9 THEN 175.00
                    WHEN 10 THEN 90.00
                    WHEN 11 THEN 140.00
                    ELSE 130.00
                END
                + ((n % 7) * 2.50)
                AS DECIMAL(12,2)
            ),
        CreatedAt =
            DATEADD
            (
                DAY,
                -((n % 21) + 1),
                DATEADD
                (
                    MINUTE,
                    (7 * 60) + (n % 600),
                    DATEADD(DAY, (n * 13) % 730, CAST(@StartDate AS DATETIME2(0)))
                )
            ),
        UpdatedAt =
            CASE
                WHEN n % 5 = 0 THEN
                    DATEADD
                    (
                        HOUR,
                        2,
                        DATEADD
                        (
                            DAY,
                            -((n % 21) + 1),
                            DATEADD
                            (
                                MINUTE,
                                (7 * 60) + (n % 600),
                                DATEADD(DAY, (n * 13) % 730, CAST(@StartDate AS DATETIME2(0)))
                            )
                        )
                    )
                ELSE NULL
            END,
        Notes =
            CASE
                WHEN n % 10 = 0 THEN N'Synthetic scheduling note for demonstration only.'
                ELSE NULL
            END,
        IsDeleted = CASE WHEN n % 50 = 0 THEN 1 ELSE 0 END
    FROM Nums
)
INSERT INTO Scheduling.Appointments
(
    ClinicId,
    PatientId,
    ProviderId,
    AppointmentDate,
    AppointmentStatus,
    AppointmentTypeId,
    VisitReason,
    AppointmentFee,
    CreatedAt,
    UpdatedAt,
    Notes,
    IsDeleted
)
SELECT
    ClinicId,
    PatientId,
    ProviderId,
    AppointmentDate,
    AppointmentStatus,
    AppointmentTypeId,
    VisitReason,
    AppointmentFee,
    CreatedAt,
    UpdatedAt,
    Notes,
    IsDeleted
FROM Prepared
ORDER BY n;

UPDATE STATISTICS Scheduling.Appointments WITH FULLSCAN;

DECLARE @ActualRows BIGINT = (SELECT COUNT_BIG(*) FROM Scheduling.Appointments);
PRINT CONCAT('Actual seeded row count: ', @ActualRows);

IF @ActualRows <> 1000000
    THROW 50041, 'Seed failed: expected 1,000,000 appointment rows.', 1;

PRINT '=== Appointments per clinic ===';
SELECT
    ClinicId,
    COUNT_BIG(*) AS AppointmentCount,
    MIN(AppointmentDate) AS MinAppointmentDate,
    MAX(AppointmentDate) AS MaxAppointmentDate
FROM Scheduling.Appointments
GROUP BY ClinicId
ORDER BY ClinicId;

PRINT '=== Representative dashboard windows ===';
SELECT
    N'ScenarioA_Small' AS Scenario,
    COUNT_BIG(*) AS ReturnedRows
FROM Scheduling.Appointments
WHERE ClinicId = 10
  AND AppointmentDate >= '2026-06-03'
  AND AppointmentDate <  '2026-06-04'
UNION ALL
SELECT
    N'ScenarioB_Medium',
    COUNT_BIG(*)
FROM Scheduling.Appointments
WHERE ClinicId = 10
  AND AppointmentDate >= '2026-06-01'
  AND AppointmentDate <  '2026-07-01'
UNION ALL
SELECT
    N'ScenarioC_Large',
    COUNT_BIG(*)
FROM Scheduling.Appointments
WHERE ClinicId = 1
  AND AppointmentDate >= '2026-01-01'
  AND AppointmentDate <  '2026-07-01';

PRINT '=== Monthly volume for clinic 10 in 2026 ===';
SELECT
    DATEFROMPARTS(YEAR(AppointmentDate), MONTH(AppointmentDate), 1) AS MonthStart,
    COUNT_BIG(*) AS AppointmentCount
FROM Scheduling.Appointments
WHERE ClinicId = 10
  AND AppointmentDate >= '2026-01-01'
  AND AppointmentDate <  '2027-01-01'
GROUP BY DATEFROMPARTS(YEAR(AppointmentDate), MONTH(AppointmentDate), 1)
ORDER BY MonthStart;

PRINT 'Schema and seed completed.';
GO
