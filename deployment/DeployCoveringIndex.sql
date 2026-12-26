/*
    DeployCoveringIndex.sql
    Captures the current index definition, then replaces it with the covering index.

    Default demonstration path uses DROP_EXISTING.
    ONLINE / RESUMABLE options are included as comments and used only when
    the actual edition supports them.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;

IF DB_NAME() <> N'KeyLookupOptimizationDemo'
BEGIN
    THROW 50210, 'Run DeployCoveringIndex.sql only in KeyLookupOptimizationDemo.', 1;
END;

IF OBJECT_ID(N'dbo.IndexDefinitionCapture', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.IndexDefinitionCapture
    (
        CaptureId INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
        CapturedAt DATETIME2(0) NOT NULL DEFAULT (SYSDATETIME()),
        IndexName SYSNAME NOT NULL,
        KeyOrdinal TINYINT NOT NULL,
        IsIncludedColumn BIT NOT NULL,
        ColumnName SYSNAME NOT NULL
    );
END;

INSERT INTO dbo.IndexDefinitionCapture (IndexName, KeyOrdinal, IsIncludedColumn, ColumnName)
SELECT
    i.name,
    ic.key_ordinal,
    ic.is_included_column,
    c.name
FROM sys.indexes AS i
INNER JOIN sys.index_columns AS ic
    ON ic.object_id = i.object_id AND ic.index_id = i.index_id
INNER JOIN sys.columns AS c
    ON c.object_id = ic.object_id AND c.column_id = ic.column_id
WHERE i.object_id = OBJECT_ID(N'Scheduling.Appointments')
  AND i.name = N'IX_Appointments_ClinicId_AppointmentDate';

DECLARE @Edition NVARCHAR(128) = CAST(SERVERPROPERTY('Edition') AS NVARCHAR(128));
DECLARE @EngineEdition INT = CAST(SERVERPROPERTY('EngineEdition') AS INT);
DECLARE @SupportsOnline BIT = CASE WHEN @EngineEdition IN (3, 5) OR @Edition LIKE N'%Enterprise%' OR @Edition LIKE N'%Developer%' THEN 1 ELSE 0 END;

PRINT CONCAT('Edition: ', @Edition, '; EngineEdition: ', @EngineEdition, '; OnlineSupportedGuess: ', @SupportsOnline);

/*
    Demonstration default: offline DROP_EXISTING replacement.
    Production Enterprise example:
    CREATE NONCLUSTERED INDEX IX_Appointments_ClinicId_AppointmentDate
    ON Scheduling.Appointments (ClinicId, AppointmentDate)
    INCLUDE (PatientId, ProviderId, AppointmentStatus, AppointmentTypeId, AppointmentFee)
    WITH (DROP_EXISTING = ON, ONLINE = ON, RESUMABLE = ON, MAX_DURATION = 60 MINUTES);
*/
CREATE NONCLUSTERED INDEX IX_Appointments_ClinicId_AppointmentDate
ON Scheduling.Appointments
(
    ClinicId,
    AppointmentDate
)
INCLUDE
(
    PatientId,
    ProviderId,
    AppointmentStatus,
    AppointmentTypeId,
    AppointmentFee
)
WITH (DROP_EXISTING = ON);

UPDATE STATISTICS Scheduling.Appointments WITH FULLSCAN;
PRINT 'Covering index deployment completed.';
GO
