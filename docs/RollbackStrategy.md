# Rollback strategy

Rollback restores the original non-covering index:

```sql
CREATE NONCLUSTERED INDEX IX_Appointments_ClinicId_AppointmentDate
ON Scheduling.Appointments (ClinicId, AppointmentDate)
WITH (DROP_EXISTING = ON);
```

Scripts:

- `database/16_Rollback_CoveringIndex.sql`
- `deployment/Rollback.sql`
- `tests/VerifyRollback.sql`

Rollback is an index replacement. It can consume CPU, I/O, transaction log, and disk, and it can block concurrent work. It is not instantaneous or risk-free.

After rollback, verify that the dashboard index has key columns `ClinicId`, `AppointmentDate` and no INCLUDE columns.

This project executed rollback successfully. `tests/VerifyRollback.sql` passed.
