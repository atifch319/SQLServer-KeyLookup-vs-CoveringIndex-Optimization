# Execution plan analysis

Actual plans are stored as XML under `execution-plans/`. No SSMS screenshots were generated.

## BEFORE representative plan

File: `execution-plans/before/scenario-b-actual.sqlplan`

Observed operators:

- Nested Loops
- Index Seek on `IX_Appointments_ClinicId_AppointmentDate`
- Clustered Index Seek with `Lookup="1"`

Measured counters from the captured plan:

- Returned rows: 2,053
- Estimated rows: 2,036.54
- Lookup executions: 2,054
- Median logical reads: 6,297
- Median CPU: 14 ms
- Median elapsed: 14.5 ms

The Index Seek is real. The repeated lookups are also real.

## AFTER representative plan

File: `execution-plans/after/scenario-b-actual.sqlplan`

Observed operators:

- Index Seek on the covering `IX_Appointments_ClinicId_AppointmentDate`

Measured counters:

- Returned rows: 2,053
- Lookup executions: 0
- Median logical reads: 17
- Median CPU: 5 ms
- Median elapsed: 5 ms

## Local variables versus parameters

The production dashboard is executed as a parameterized procedure, `Scheduling.GetClinicAppointments`. That is how the application calls SQL Server.

An ad-hoc batch that assigns local variables was also tested during investigation. In this environment that batch estimated 4,500 rows from density information and chose a parallel clustered index scan, with 15,046 logical reads. That is a different compilation problem. The primary BEFORE/AFTER comparison uses the parameterized procedure and does not force a plan.

## Estimated cost is not runtime

BEFORE estimated subtree cost was 6.2811. AFTER estimated subtree cost was 0.0144531. Those optimizer estimates are not elapsed time.

## Conceptual plans

```mermaid
flowchart LR
  Seek["Index Seek<br/>ClinicId + AppointmentDate"] --> NL["Nested Loops"]
  NL --> Lookup["Clustered Index Seek<br/>Lookup = 1"]
  Lookup --> Result["Dashboard rows"]
```

```mermaid
flowchart LR
  CoverSeek["Covering Index Seek<br/>keys + INCLUDE columns"] --> Result["Dashboard rows"]
```
