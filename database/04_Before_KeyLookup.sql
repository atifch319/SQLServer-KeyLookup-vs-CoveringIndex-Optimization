/*
    04_Before_KeyLookup.sql
    Executes the production dashboard query against the original non-covering index.

    The application calls a parameterized procedure. Local variables in an ad-hoc batch
    can cause density estimates and a different plan; that behavior is documented in
    docs/ExecutionPlanAnalysis.md.

    Capture actual STATISTICS IO / TIME and the actual execution plan in SSMS
    or through scripts/run-benchmarks.ps1.
*/
SET NOCOUNT ON;

IF DB_NAME() <> N'KeyLookupOptimizationDemo'
BEGIN
    THROW 50050, 'Run 04_Before_KeyLookup.sql only in KeyLookupOptimizationDemo.', 1;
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

/*
    Equivalent parameterized statement used by the benchmark client:

    SELECT
        AppointmentId,
        PatientId,
        ProviderId,
        AppointmentDate,
        AppointmentStatus,
        AppointmentTypeId,
        AppointmentFee
    FROM Scheduling.Appointments
    WHERE ClinicId = @ClinicId
      AND AppointmentDate >= @StartDate
      AND AppointmentDate < @EndDate
    ORDER BY AppointmentDate;
*/
