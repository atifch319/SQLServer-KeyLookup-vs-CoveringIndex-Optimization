/*
    07_After_CoveringIndex.sql
    Executes the identical dashboard procedure after the covering index is in place.

    The query text, parameters, selected columns, and predicates are unchanged.
*/
SET NOCOUNT ON;

IF DB_NAME() <> N'KeyLookupOptimizationDemo'
BEGIN
    THROW 50060, 'Run 07_After_CoveringIndex.sql only in KeyLookupOptimizationDemo.', 1;
END;

SET STATISTICS IO ON;
SET STATISTICS TIME ON;
SET STATISTICS XML ON;

EXEC Scheduling.GetClinicAppointments
    @ClinicId = 10,
    @StartDate = '2026-06-01',
    @EndDate = '2026-07-01';

SET STATISTICS XML OFF;
SET STATISTICS TIME OFF;
SET STATISTICS IO OFF;
GO
