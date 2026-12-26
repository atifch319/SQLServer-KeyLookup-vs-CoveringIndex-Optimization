# Production problem

A multi-clinic healthcare scheduling dashboard retrieves appointment rows for one clinic and a date range. The query runs throughout the working day.

The table already has a nonclustered index on `(ClinicId, AppointmentDate)`. The execution plan can show an Index Seek. That does not mean the query is cheap.

The dashboard also returns `PatientId`, `ProviderId`, `AppointmentStatus`, `AppointmentTypeId`, and `AppointmentFee`. Those columns are not stored in the original nonclustered index. SQL Server uses the clustered index key as a row locator and performs a Key Lookup for each qualifying row.

For a small result set, a few lookups can be efficient. For the representative dashboard window measured in this project, 2,053 rows produced 2,054 lookup executions and a median of 6,297 logical reads.

The covering index keeps the same key columns and adds only the missing output columns as `INCLUDE` columns. The query text does not change.

Main takeaway: having an index is not enough. The index must fit the query.

Supporting message: an Index Seek can still be expensive when repeated Key Lookups are required.

All data in this project is synthetic. No real patient information is used.
