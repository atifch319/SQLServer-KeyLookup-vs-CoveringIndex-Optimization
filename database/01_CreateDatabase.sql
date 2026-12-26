/*
    01_CreateDatabase.sql
    Creates the isolated demonstration database KeyLookupOptimizationDemo.

    Safety:
    - This script creates or recreates only KeyLookupOptimizationDemo.
    - It refuses to run if the current database context is a production-looking name
      other than master / tempdb / model / msdb / KeyLookupOptimizationDemo.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @CurrentDb sysname = DB_NAME();
IF @CurrentDb NOT IN (N'master', N'tempdb', N'model', N'msdb', N'KeyLookupOptimizationDemo')
BEGIN
    THROW 50001, 'Refusing to run 01_CreateDatabase.sql outside master or KeyLookupOptimizationDemo. This is a demonstration database script.', 1;
END;

IF CONVERT(int, SERVERPROPERTY('ProductMajorVersion')) < 17
BEGIN
    THROW 50002, 'This project requires SQL Server 2025 (major version 17). Do not substitute another engine.', 1;
END;

PRINT '=== Environment verification ===';
SELECT
    @@VERSION AS SqlServerVersion,
    SERVERPROPERTY('ProductVersion') AS ProductVersion,
    SERVERPROPERTY('ProductLevel') AS ProductLevel,
    SERVERPROPERTY('Edition') AS Edition,
    SERVERPROPERTY('EngineEdition') AS EngineEdition,
    SERVERPROPERTY('ProductMajorVersion') AS ProductMajorVersion,
    SERVERPROPERTY('Collation') AS ServerCollation;

IF DB_ID(N'KeyLookupOptimizationDemo') IS NOT NULL
BEGIN
    PRINT 'Dropping existing KeyLookupOptimizationDemo...';
    ALTER DATABASE KeyLookupOptimizationDemo SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE KeyLookupOptimizationDemo;
END;

PRINT 'Creating KeyLookupOptimizationDemo...';
CREATE DATABASE KeyLookupOptimizationDemo;
GO

ALTER DATABASE KeyLookupOptimizationDemo SET COMPATIBILITY_LEVEL = 170;
ALTER DATABASE KeyLookupOptimizationDemo SET RECOVERY SIMPLE;
ALTER DATABASE KeyLookupOptimizationDemo SET AUTO_CREATE_STATISTICS ON;
ALTER DATABASE KeyLookupOptimizationDemo SET AUTO_UPDATE_STATISTICS ON;
ALTER DATABASE KeyLookupOptimizationDemo SET AUTO_UPDATE_STATISTICS_ASYNC OFF;
ALTER DATABASE KeyLookupOptimizationDemo SET QUERY_STORE = ON;
GO

ALTER DATABASE KeyLookupOptimizationDemo SET QUERY_STORE
(
    OPERATION_MODE = READ_WRITE,
    CLEANUP_POLICY = (STALE_QUERY_THRESHOLD_DAYS = 30),
    DATA_FLUSH_INTERVAL_SECONDS = 60,
    INTERVAL_LENGTH_MINUTES = 5,
    MAX_STORAGE_SIZE_MB = 512,
    QUERY_CAPTURE_MODE = ALL,
    SIZE_BASED_CLEANUP_MODE = AUTO,
    MAX_PLANS_PER_QUERY = 200,
    WAIT_STATS_CAPTURE_MODE = ON
);
GO

USE KeyLookupOptimizationDemo;
GO

SELECT
    d.name AS DatabaseName,
    d.compatibility_level AS CompatibilityLevel,
    d.recovery_model_desc AS RecoveryModel,
    d.collation_name AS CollationName,
    d.is_query_store_on AS IsQueryStoreOn
FROM sys.databases AS d
WHERE d.name = N'KeyLookupOptimizationDemo';

SELECT
    actual_state_desc,
    readonly_reason,
    desired_state_desc,
    current_storage_size_mb,
    max_storage_size_mb,
    query_capture_mode_desc,
    interval_length_minutes
FROM sys.database_query_store_options;

PRINT 'Database KeyLookupOptimizationDemo created with compatibility level 170 and Query Store enabled.';
GO
