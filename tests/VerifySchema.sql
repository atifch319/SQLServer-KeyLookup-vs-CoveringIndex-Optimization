/*
    VerifySchema.sql
*/
SET NOCOUNT ON;

IF DB_NAME() <> N'KeyLookupOptimizationDemo'
    THROW 51001, 'VerifySchema.sql must run in KeyLookupOptimizationDemo.', 1;

IF DB_ID(N'KeyLookupOptimizationDemo') IS NULL
    THROW 51002, 'Database KeyLookupOptimizationDemo was not created.', 1;

IF SCHEMA_ID(N'Scheduling') IS NULL
    THROW 51003, 'Schema Scheduling was not created.', 1;

IF OBJECT_ID(N'Scheduling.Appointments', N'U') IS NULL
    THROW 51004, 'Table Scheduling.Appointments was not created.', 1;

DECLARE @Expected TABLE (ColumnName SYSNAME NOT NULL, TypeName SYSNAME NOT NULL, IsNullable BIT NOT NULL);
INSERT INTO @Expected VALUES
 (N'AppointmentId', N'bigint', 0),
 (N'ClinicId', N'int', 0),
 (N'PatientId', N'bigint', 0),
 (N'ProviderId', N'int', 0),
 (N'AppointmentDate', N'datetime2', 0),
 (N'AppointmentStatus', N'tinyint', 0),
 (N'AppointmentTypeId', N'int', 0),
 (N'VisitReason', N'nvarchar', 1),
 (N'AppointmentFee', N'decimal', 0),
 (N'CreatedAt', N'datetime2', 0),
 (N'UpdatedAt', N'datetime2', 1),
 (N'Notes', N'nvarchar', 1),
 (N'IsDeleted', N'bit', 0);

IF EXISTS
(
    SELECT 1
    FROM @Expected AS e
    LEFT JOIN sys.columns AS c
        ON c.object_id = OBJECT_ID(N'Scheduling.Appointments')
       AND c.name = e.ColumnName
    LEFT JOIN sys.types AS t
        ON t.user_type_id = c.user_type_id
    WHERE c.column_id IS NULL
       OR t.name <> e.TypeName
       OR c.is_nullable <> e.IsNullable
)
    THROW 51005, 'Scheduling.Appointments column definition mismatch.', 1;

IF NOT EXISTS
(
    SELECT 1
    FROM sys.indexes
    WHERE object_id = OBJECT_ID(N'Scheduling.Appointments')
      AND is_primary_key = 1
      AND type_desc = N'CLUSTERED'
)
    THROW 51006, 'Clustered primary key is missing.', 1;

IF NOT EXISTS
(
    SELECT 1
    FROM sys.indexes AS i
    INNER JOIN sys.index_columns AS ic
        ON ic.object_id = i.object_id AND ic.index_id = i.index_id
    INNER JOIN sys.columns AS c
        ON c.object_id = ic.object_id AND c.column_id = ic.column_id
    WHERE i.object_id = OBJECT_ID(N'Scheduling.Appointments')
      AND i.is_primary_key = 1
      AND ic.key_ordinal = 1
      AND c.name = N'AppointmentId'
)
    THROW 51007, 'Primary key is not AppointmentId.', 1;

PRINT 'PASS: VerifySchema';
GO
