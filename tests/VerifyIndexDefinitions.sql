/*
    VerifyIndexDefinitions.sql
    Validates whichever dashboard index is currently present.
*/
SET NOCOUNT ON;

IF DB_NAME() <> N'KeyLookupOptimizationDemo'
    THROW 51020, 'VerifyIndexDefinitions.sql must run in KeyLookupOptimizationDemo.', 1;

IF NOT EXISTS
(
    SELECT 1
    FROM sys.indexes
    WHERE object_id = OBJECT_ID(N'Scheduling.Appointments')
      AND name = N'IX_Appointments_ClinicId_AppointmentDate'
      AND type_desc = N'NONCLUSTERED'
)
    THROW 51021, 'Dashboard index IX_Appointments_ClinicId_AppointmentDate is missing.', 1;

IF NOT EXISTS
(
    SELECT 1
    FROM sys.indexes AS i
    INNER JOIN sys.index_columns AS ic
        ON ic.object_id = i.object_id AND ic.index_id = i.index_id
    INNER JOIN sys.columns AS c
        ON c.object_id = ic.object_id AND c.column_id = ic.column_id
    WHERE i.object_id = OBJECT_ID(N'Scheduling.Appointments')
      AND i.name = N'IX_Appointments_ClinicId_AppointmentDate'
      AND ic.key_ordinal = 1
      AND ic.is_included_column = 0
      AND c.name = N'ClinicId'
)
    THROW 51022, 'First key column must be ClinicId.', 1;

IF NOT EXISTS
(
    SELECT 1
    FROM sys.indexes AS i
    INNER JOIN sys.index_columns AS ic
        ON ic.object_id = i.object_id AND ic.index_id = i.index_id
    INNER JOIN sys.columns AS c
        ON c.object_id = ic.object_id AND c.column_id = ic.column_id
    WHERE i.object_id = OBJECT_ID(N'Scheduling.Appointments')
      AND i.name = N'IX_Appointments_ClinicId_AppointmentDate'
      AND ic.key_ordinal = 2
      AND ic.is_included_column = 0
      AND c.name = N'AppointmentDate'
)
    THROW 51023, 'Second key column must be AppointmentDate.', 1;

DECLARE @IncludeCount INT =
(
    SELECT COUNT(*)
    FROM sys.indexes AS i
    INNER JOIN sys.index_columns AS ic
        ON ic.object_id = i.object_id AND ic.index_id = i.index_id
    WHERE i.object_id = OBJECT_ID(N'Scheduling.Appointments')
      AND i.name = N'IX_Appointments_ClinicId_AppointmentDate'
      AND ic.is_included_column = 1
);

IF @IncludeCount NOT IN (0, 5)
    THROW 51024, 'INCLUDE column count must be 0 (original) or 5 (covering).', 1;

IF @IncludeCount = 5
BEGIN
    IF EXISTS
    (
        SELECT RequiredColumn
        FROM (VALUES (N'PatientId'), (N'ProviderId'), (N'AppointmentStatus'), (N'AppointmentTypeId'), (N'AppointmentFee')) AS r(RequiredColumn)
        WHERE NOT EXISTS
        (
            SELECT 1
            FROM sys.indexes AS i
            INNER JOIN sys.index_columns AS ic
                ON ic.object_id = i.object_id AND ic.index_id = i.index_id
            INNER JOIN sys.columns AS c
                ON c.object_id = ic.object_id AND c.column_id = ic.column_id
            WHERE i.object_id = OBJECT_ID(N'Scheduling.Appointments')
              AND i.name = N'IX_Appointments_ClinicId_AppointmentDate'
              AND ic.is_included_column = 1
              AND c.name = r.RequiredColumn
        )
    )
        THROW 51025, 'Covering index is missing one or more required INCLUDE columns.', 1;
END;

PRINT CONCAT('PASS: VerifyIndexDefinitions; IncludeCount=', @IncludeCount);
GO
