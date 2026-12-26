# Production deployment

## Before deploying

1. Review existing indexes and overlapping definitions.
2. Confirm the dashboard query, parameters, and execution frequency.
3. Estimate additional storage from a test build. In this demo the covering index used 49.38 MB reserved versus 23.95 MB for the original index.
4. Check transaction log capacity and disk space.
5. Review blocking risk and the maintenance window.
6. Confirm edition support for `ONLINE` and `RESUMABLE`.

## Deployment scripts

- `deployment/PreDeploymentChecks.sql`
- `deployment/DeployCoveringIndex.sql`
- `deployment/PostDeploymentVerification.sql`
- `deployment/Rollback.sql`

The demonstration deployment uses:

```sql
CREATE NONCLUSTERED INDEX IX_Appointments_ClinicId_AppointmentDate
ON Scheduling.Appointments (ClinicId, AppointmentDate)
INCLUDE (PatientId, ProviderId, AppointmentStatus, AppointmentTypeId, AppointmentFee)
WITH (DROP_EXISTING = ON);
```

Enterprise production example, only after verifying edition and syntax:

```sql
CREATE NONCLUSTERED INDEX IX_Appointments_ClinicId_AppointmentDate
ON Scheduling.Appointments (ClinicId, AppointmentDate)
INCLUDE (PatientId, ProviderId, AppointmentStatus, AppointmentTypeId, AppointmentFee)
WITH (DROP_EXISTING = ON, ONLINE = ON, RESUMABLE = ON, MAX_DURATION = 60 MINUTES);
```

`RESUMABLE = ON` requires `ONLINE = ON`. Resumable create cannot run inside an explicit transaction.

ONLINE does not eliminate all locking. Index changes can affect concurrent workloads.

Do not automatically drop other production indexes. Do not blindly execute missing-index recommendations.

## Missing-index suggestion captured in this demo

During the BEFORE investigation, SQL Server suggested:

- equality: `ClinicId`
- inequality: `AppointmentDate`
- include: `PatientId`, `ProviderId`, `AppointmentStatus`, `AppointmentTypeId`, `AppointmentFee`
- average user impact: 95.62

That suggestion matched the manually designed covering index. Missing-index recommendations remain investigation inputs. They do not evaluate write overhead, storage, or the full workload.
