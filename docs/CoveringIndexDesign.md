# Covering index design

## Original index

```sql
CREATE NONCLUSTERED INDEX IX_Appointments_ClinicId_AppointmentDate
ON Scheduling.Appointments (ClinicId, AppointmentDate);
```

Key columns support the equality predicate on `ClinicId` and the range predicate on `AppointmentDate`. The index can be seeked. It does not cover the dashboard projection.

## Covering index

```sql
CREATE NONCLUSTERED INDEX IX_Appointments_ClinicId_AppointmentDate
ON Scheduling.Appointments (ClinicId, AppointmentDate)
INCLUDE (PatientId, ProviderId, AppointmentStatus, AppointmentTypeId, AppointmentFee)
WITH (DROP_EXISTING = ON);
```

Design choices:

- `ClinicId` and `AppointmentDate` remain key columns because they support searching and the requested date order.
- The remaining selected columns are included at the leaf level.
- `AppointmentId` is omitted from `INCLUDE` because it is already the clustered row locator.
- `VisitReason` and `Notes` are omitted because the dashboard query does not return them.
- The index is query-specific. It is not a general-purpose copy of the table.

## Key columns versus INCLUDE columns

Key columns participate in index ordering. Included columns do not become additional search keys. A predicate on an included column can still be a residual predicate.

Measured educational index sizes on the 1,000,000-row table:

| Index | Reserved MB |
| --- | ---: |
| `IX_Edu_A_ClinicDate` | 23.95 |
| `IX_Edu_B_ClinicDate_Include` | 49.32 |
| `IX_Edu_C_ClinicDateStatus` | 49.38 |

INCLUDE columns have storage and maintenance cost.

## When not to use a covering index

- The query returns a very small number of rows and lookups are already cheap.
- The extra columns are wide, rarely needed, or frequently updated.
- Another existing index already covers the query.
- The workload is write-heavy and the read benefit does not pay for maintenance.
- The optimizer already chooses a scan because the query is not selective.

Do not add every selected column to every index.
