/*
    09_SelectivityExperiments.sql
    Runs the dashboard procedure at three selectivity levels.

    Scenario A: small result set
    Scenario B: medium / representative dashboard
    Scenario C: large result set

    Recompile between scenarios so each plan is compiled for that scenario's parameters.
    Capture actual plans. Do not assume a universal lookup tipping-point percentage.
*/
SET NOCOUNT ON;

IF DB_NAME() <> N'KeyLookupOptimizationDemo'
BEGIN
    THROW 50090, 'Run 09_SelectivityExperiments.sql only in KeyLookupOptimizationDemo.', 1;
END;

SET STATISTICS IO ON;
SET STATISTICS TIME ON;
SET STATISTICS XML ON;

PRINT '=== SCENARIO A: small result set ===';
EXEC sys.sp_recompile N'Scheduling.GetClinicAppointments';
EXEC Scheduling.GetClinicAppointments
    @ClinicId = 10,
    @StartDate = '2026-06-03',
    @EndDate = '2026-06-04';

PRINT '=== SCENARIO B: medium result set ===';
EXEC sys.sp_recompile N'Scheduling.GetClinicAppointments';
EXEC Scheduling.GetClinicAppointments
    @ClinicId = 10,
    @StartDate = '2026-06-01',
    @EndDate = '2026-07-01';

PRINT '=== SCENARIO C: large result set ===';
EXEC sys.sp_recompile N'Scheduling.GetClinicAppointments';
EXEC Scheduling.GetClinicAppointments
    @ClinicId = 1,
    @StartDate = '2026-01-01',
    @EndDate = '2026-07-01';

SET STATISTICS XML OFF;
SET STATISTICS TIME OFF;
SET STATISTICS IO OFF;
GO
