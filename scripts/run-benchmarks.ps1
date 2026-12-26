[CmdletBinding()]
param(
    [switch]$SkipInitialize
)

$ErrorActionPreference = 'Stop'
$root = Resolve-Path (Join-Path $PSScriptRoot '..')
Import-Module (Join-Path $PSScriptRoot 'SqlDemo.psm1') -Force
Import-DemoEnv
Add-Type -AssemblyName System.Data

$csMaster = Get-DemoConnectionString -Database 'master'
$cs = Get-DemoConnectionString -Database 'KeyLookupOptimizationDemo'

function Save-Text($RelativePath, $Content) {
    $path = Join-Path $root $RelativePath
    $dir = Split-Path $path -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    Set-Content -Path $path -Value $Content -Encoding UTF8
}

function Invoke-MeasuredRound {
    param(
        [string]$Label,
        [int]$ClinicId,
        [datetime]$StartDate,
        [datetime]$EndDate,
        [int]$Warmup = 3,
        [int]$Measured = 10,
        [string]$PlanPath
    )

    Write-Host "Warm-up $Label ($Warmup executions)..."
    1..$Warmup | ForEach-Object {
        [void](Invoke-DashboardQuery -ConnectionString $cs -ClinicId $ClinicId -StartDate $StartDate -EndDate $EndDate)
    }

    $rows = @()
    Write-Host "Measured $Label ($Measured executions)..."
    1..$Measured | ForEach-Object {
        $result = Invoke-DashboardQuery -ConnectionString $cs -ClinicId $ClinicId -StartDate $StartDate -EndDate $EndDate
        $planOps = $null
        $lookupExec = $null
        $hasLookup = $null
        $rows += [pscustomobject]@{
            Label = $Label
            Iteration = $_
            ReturnedRows = $result.ReturnedRows
            LogicalReads = $result.LogicalReads
            PhysicalReads = $result.PhysicalReads
            ReadAheadReads = $result.ReadAheadReads
            ScanCount = $result.ScanCount
            CpuMs = $result.CpuMs
            ElapsedMs = $result.ElapsedMs
            PlanOperators = $planOps
            HasKeyLookup = $hasLookup
            LookupExecutions = $lookupExec
            IoText = $result.IoText
            TimeText = $result.TimeText
        }
        Write-Host ("  iter {0}: rows={1} logicalReads={2} cpuMs={3} elapsedMs={4}" -f $_, $result.ReturnedRows, $result.LogicalReads, $result.CpuMs, $result.ElapsedMs)
    }

    $planResult = Invoke-DashboardQuery -ConnectionString $cs -ClinicId $ClinicId -StartDate $StartDate -EndDate $EndDate -CapturePlan
    if ($planResult.PlanXml) {
        if ($PlanPath) { Save-Text $PlanPath $planResult.PlanXml }
        $rows[-1].PlanOperators = ($planResult.PlanSummary.PhysicalOps -join ', ')
        $rows[-1].HasKeyLookup = $planResult.PlanSummary.HasKeyLookup
        $rows[-1].LookupExecutions = $planResult.PlanSummary.LookupExecutions
    }
    return $rows
}

function Get-RoundSummary($Rows) {
    $cpu = @($Rows | ForEach-Object { [double]$_.CpuMs })
    $elapsed = @($Rows | ForEach-Object { [double]$_.ElapsedMs })
    $reads = @($Rows | ForEach-Object { [double]$_.LogicalReads })
    $last = $Rows[-1]
    return [pscustomobject]@{
        ReturnedRows = $last.ReturnedRows
        LogicalReadsMedian = Get-Median $reads
        LogicalReadsMin = ($reads | Measure-Object -Minimum).Minimum
        LogicalReadsMax = ($reads | Measure-Object -Maximum).Maximum
        CpuMedian = Get-Median $cpu
        CpuMin = ($cpu | Measure-Object -Minimum).Minimum
        CpuMax = ($cpu | Measure-Object -Maximum).Maximum
        CpuMean = [math]::Round((($cpu | Measure-Object -Average).Average), 2)
        ElapsedMedian = Get-Median $elapsed
        ElapsedMin = ($elapsed | Measure-Object -Minimum).Minimum
        ElapsedMax = ($elapsed | Measure-Object -Maximum).Maximum
        ElapsedMean = [math]::Round((($elapsed | Measure-Object -Average).Average), 2)
        PhysicalReadsLast = $last.PhysicalReads
        PlanOperators = $last.PlanOperators
        HasKeyLookup = $last.HasKeyLookup
        LookupExecutions = $last.LookupExecutions
    }
}

Write-Host '=== Safety and engine verification ==='
$engine = Invoke-SqlTable -ConnectionString $csMaster -Sql @"
SELECT
    @@VERSION AS SqlServerVersion,
    CAST(SERVERPROPERTY('ProductVersion') AS nvarchar(128)) AS ProductVersion,
    CAST(SERVERPROPERTY('ProductLevel') AS nvarchar(128)) AS ProductLevel,
    CAST(SERVERPROPERTY('Edition') AS nvarchar(128)) AS Edition,
    CAST(SERVERPROPERTY('EngineEdition') AS int) AS EngineEdition,
    CAST(SERVERPROPERTY('ProductMajorVersion') AS int) AS ProductMajorVersion;
"@
if ([int]$engine.Rows[0].ProductMajorVersion -lt 17) {
    throw 'SQL Server 2025 (major version 17) is required. Refusing to substitute another engine.'
}
$engine | ConvertTo-Json | Out-Null
Save-Text 'artifacts\environment\engine.json' (($engine | Select-Object * -ExcludeProperty ItemArray, Table, RowError, RowState, HasErrors | ConvertTo-Json -Depth 4))

if (-not $SkipInitialize) {
    Write-Host '=== Initialize database, schema, seed, original index ==='
    Invoke-SqlFile -Database 'master' -Path (Join-Path $root 'database\01_CreateDatabase.sql') -OutputPath (Join-Path $root 'artifacts\environment\01_CreateDatabase.out.txt')
    Invoke-SqlFile -Database 'KeyLookupOptimizationDemo' -Path (Join-Path $root 'database\02_CreateSchemaAndSeedData.sql') -OutputPath (Join-Path $root 'artifacts\environment\02_Seed.out.txt')
    Invoke-SqlFile -Database 'KeyLookupOptimizationDemo' -Path (Join-Path $root 'database\03_CreateOriginalIndex.sql') -OutputPath (Join-Path $root 'artifacts\environment\03_OriginalIndex.out.txt')
}

$compat = Invoke-SqlTable -ConnectionString $cs -Sql "SELECT compatibility_level FROM sys.databases WHERE name = DB_NAME();"
if ([int]$compat.Rows[0].compatibility_level -ne 170) {
    throw "Expected compatibility level 170, found $($compat.Rows[0].compatibility_level)."
}

Write-Host '=== Capture environment configuration ==='
$envSql = @"
SELECT
    @@VERSION AS SqlServerVersion,
    CAST(SERVERPROPERTY('ProductVersion') AS nvarchar(128)) AS ProductVersion,
    CAST(SERVERPROPERTY('Edition') AS nvarchar(128)) AS Edition,
    CAST(SERVERPROPERTY('ProductMajorVersion') AS int) AS ProductMajorVersion,
    d.compatibility_level,
    d.recovery_model_desc,
    d.is_query_store_on,
    (SELECT COUNT_BIG(*) FROM Scheduling.Appointments) AS AppointmentRows,
    (SELECT value_in_use FROM sys.configurations WHERE name = 'max degree of parallelism') AS MaxDOP,
    (SELECT value_in_use FROM sys.configurations WHERE name = 'cost threshold for parallelism') AS CostThreshold,
    (SELECT value_in_use FROM sys.configurations WHERE name = 'max server memory (MB)') AS MaxServerMemoryMB,
    (SELECT cpu_count FROM sys.dm_os_sys_info) AS CpuCount,
    (SELECT physical_memory_kb / 1024 FROM sys.dm_os_sys_info) AS PhysicalMemoryMB,
    (SELECT sqlserver_start_time FROM sys.dm_os_sys_info) AS SqlServerStartTime
FROM sys.databases AS d
WHERE d.name = DB_NAME();
"@
$envInfo = Invoke-SqlTable -ConnectionString $cs -Sql $envSql
Save-Text 'artifacts\environment\configuration.json' (($envInfo | Select-Object * -ExcludeProperty ItemArray, Table, RowError, RowState, HasErrors | ConvertTo-Json -Depth 4))

$dist = Invoke-SqlTable -ConnectionString $cs -Sql @"
SELECT ClinicId, COUNT_BIG(*) AS AppointmentCount
FROM Scheduling.Appointments
GROUP BY ClinicId
ORDER BY ClinicId;
"@
$dist | Export-Csv (Join-Path $root 'artifacts\environment\clinic-distribution.csv') -NoTypeInformation

$windows = Invoke-SqlTable -ConnectionString $cs -Sql @"
SELECT 'A' AS Scenario, COUNT(*) AS ReturnedRows
FROM Scheduling.Appointments
WHERE ClinicId = 10 AND AppointmentDate >= '2026-06-03' AND AppointmentDate < '2026-06-04'
UNION ALL
SELECT 'B', COUNT(*)
FROM Scheduling.Appointments
WHERE ClinicId = 10 AND AppointmentDate >= '2026-06-01' AND AppointmentDate < '2026-07-01'
UNION ALL
SELECT 'C', COUNT(*)
FROM Scheduling.Appointments
WHERE ClinicId = 1 AND AppointmentDate >= '2026-01-01' AND AppointmentDate < '2026-07-01';
"@
$windows | Export-Csv (Join-Path $root 'artifacts\environment\scenario-rowcounts.csv') -NoTypeInformation

Write-Host '=== Backup seeded database for write-test restore ==='
Invoke-SqlNonQuery -ConnectionString $csMaster -Sql @"
EXEC xp_create_subdir N'/var/opt/mssql/backup';
BACKUP DATABASE KeyLookupOptimizationDemo
TO DISK = N'/var/opt/mssql/backup/KeyLookupOptimizationDemo_seed.bak'
WITH INIT, COPY_ONLY, STATS = 10;
"@ -Timeout 600

Write-Host '=== BEFORE primary benchmark ==='
Invoke-SqlNonQuery -ConnectionString $cs -Sql "EXEC sys.sp_recompile N'Scheduling.GetClinicAppointments'; EXEC sys.sp_query_store_flush_db;"
$beforeRows = Invoke-MeasuredRound -Label 'BEFORE' -ClinicId 10 -StartDate '2026-06-01' -EndDate '2026-07-01' -PlanPath 'execution-plans\before\scenario-b-actual.sqlplan'
$beforeRows | Export-Csv (Join-Path $root 'artifacts\benchmark-results\before-primary.csv') -NoTypeInformation
$beforeRows | ForEach-Object { $_.IoText } | Set-Content (Join-Path $root 'artifacts\statistics-io\before-primary.txt')
$beforeRows | ForEach-Object { $_.TimeText } | Set-Content (Join-Path $root 'artifacts\statistics-time\before-primary.txt')
$beforeSummary = Get-RoundSummary $beforeRows

Write-Host '=== Persist BEFORE results for equivalence ==='
Invoke-SqlNonQuery -ConnectionString $cs -Sql @"
IF OBJECT_ID(N'dbo.BeforeDashboardResults', N'U') IS NOT NULL DROP TABLE dbo.BeforeDashboardResults;
SELECT AppointmentId, PatientId, ProviderId, AppointmentDate, AppointmentStatus, AppointmentTypeId, AppointmentFee
INTO dbo.BeforeDashboardResults
FROM Scheduling.Appointments
WHERE ClinicId = 10 AND AppointmentDate >= '2026-06-01' AND AppointmentDate < '2026-07-01';
"@

Write-Host '=== Investigate Key Lookup ==='
Invoke-SqlFile -Database 'KeyLookupOptimizationDemo' -Path (Join-Path $root 'database\05_Investigate_KeyLookup.sql') -OutputPath (Join-Path $root 'artifacts\benchmark-results\05_Investigate.out.txt')
Invoke-SqlFile -Database 'KeyLookupOptimizationDemo' -Path (Join-Path $root 'database\13_MissingIndexAnalysis.sql') -OutputPath (Join-Path $root 'artifacts\benchmark-results\13_MissingIndex.out.txt')

Write-Host '=== BEFORE storage ==='
Invoke-SqlFile -Database 'KeyLookupOptimizationDemo' -Path (Join-Path $root 'database\10_IndexStorageAnalysis.sql') -OutputPath (Join-Path $root 'artifacts\index-storage\before-storage.txt')
$beforeStorage = Invoke-SqlTable -ConnectionString $cs -Sql @"
SELECT i.name AS IndexName, i.type_desc, ps.row_count, ps.reserved_page_count, ps.used_page_count,
       CAST(ps.reserved_page_count * 8.0 / 1024 AS DECIMAL(12,2)) AS ReservedMB,
       CAST(ps.used_page_count * 8.0 / 1024 AS DECIMAL(12,2)) AS UsedMB
FROM sys.dm_db_partition_stats ps
JOIN sys.indexes i ON i.object_id = ps.object_id AND i.index_id = ps.index_id
WHERE ps.object_id = OBJECT_ID(N'Scheduling.Appointments')
ORDER BY i.index_id;
"@
$beforeStorage | Export-Csv (Join-Path $root 'artifacts\index-storage\before-storage.csv') -NoTypeInformation
$beforePhys = Invoke-SqlTable -ConnectionString $cs -Sql @"
SELECT i.name AS IndexName, ips.index_depth, ips.page_count, ips.avg_page_space_used_in_percent, ips.avg_record_size_in_bytes
FROM sys.dm_db_index_physical_stats(DB_ID(), OBJECT_ID(N'Scheduling.Appointments'), NULL, NULL, 'SAMPLED') ips
JOIN sys.indexes i ON i.object_id = ips.object_id AND i.index_id = ips.index_id
WHERE ips.index_level = 0;
"@
$beforePhys | Export-Csv (Join-Path $root 'artifacts\index-storage\before-physical.csv') -NoTypeInformation

Write-Host '=== BEFORE selectivity ==='
$selectivityBefore = @()
foreach ($scenario in @(
    @{ Name = 'A'; ClinicId = 10; Start = [datetime]'2026-06-03'; End = [datetime]'2026-06-04' },
    @{ Name = 'B'; ClinicId = 10; Start = [datetime]'2026-06-01'; End = [datetime]'2026-07-01' },
    @{ Name = 'C'; ClinicId = 1; Start = [datetime]'2026-01-01'; End = [datetime]'2026-07-01' }
)) {
    Invoke-SqlNonQuery -ConnectionString $cs -Sql "EXEC sys.sp_recompile N'Scheduling.GetClinicAppointments';"
    1..3 | ForEach-Object { [void](Invoke-DashboardQuery -ConnectionString $cs -ClinicId $scenario.ClinicId -StartDate $scenario.Start -EndDate $scenario.End) }
    $measured = @()
    1..5 | ForEach-Object {
        $r = Invoke-DashboardQuery -ConnectionString $cs -ClinicId $scenario.ClinicId -StartDate $scenario.Start -EndDate $scenario.End
        $measured += $r
    }
    $planCapture = Invoke-DashboardQuery -ConnectionString $cs -ClinicId $scenario.ClinicId -StartDate $scenario.Start -EndDate $scenario.End -CapturePlan
    if ($planCapture.PlanXml) { Save-Text "execution-plans\selectivity\before-scenario-$($scenario.Name).sqlplan" $planCapture.PlanXml }
    $selectivityBefore += [pscustomobject]@{
        Scenario = $scenario.Name
        ReturnedRows = $measured[-1].ReturnedRows
        LogicalReadsMedian = Get-Median @($measured | ForEach-Object { [double]$_.LogicalReads })
        CpuMedian = Get-Median @($measured | ForEach-Object { [double]$_.CpuMs })
        ElapsedMedian = Get-Median @($measured | ForEach-Object { [double]$_.ElapsedMs })
        PlanOperators = ($planCapture.PlanSummary.PhysicalOps -join ', ')
        HasKeyLookup = $planCapture.PlanSummary.HasKeyLookup
        LookupExecutions = $planCapture.PlanSummary.LookupExecutions
    }
}
$selectivityBefore | Export-Csv (Join-Path $root 'artifacts\benchmark-results\selectivity-before.csv') -NoTypeInformation

Write-Host '=== Create covering index ==='
Invoke-SqlFile -Database 'KeyLookupOptimizationDemo' -Path (Join-Path $root 'database\06_CreateCoveringIndex.sql') -OutputPath (Join-Path $root 'artifacts\environment\06_CoveringIndex.out.txt')
Invoke-SqlNonQuery -ConnectionString $cs -Sql "EXEC sys.sp_recompile N'Scheduling.GetClinicAppointments'; EXEC sys.sp_query_store_flush_db;"

Write-Host '=== AFTER primary benchmark ==='
$afterRows = Invoke-MeasuredRound -Label 'AFTER' -ClinicId 10 -StartDate '2026-06-01' -EndDate '2026-07-01' -PlanPath 'execution-plans\after\scenario-b-actual.sqlplan'
$afterRows | Export-Csv (Join-Path $root 'artifacts\benchmark-results\after-primary.csv') -NoTypeInformation
$afterRows | ForEach-Object { $_.IoText } | Set-Content (Join-Path $root 'artifacts\statistics-io\after-primary.txt')
$afterRows | ForEach-Object { $_.TimeText } | Set-Content (Join-Path $root 'artifacts\statistics-time\after-primary.txt')
$afterSummary = Get-RoundSummary $afterRows

Invoke-SqlNonQuery -ConnectionString $cs -Sql @"
IF OBJECT_ID(N'dbo.AfterDashboardResults', N'U') IS NOT NULL DROP TABLE dbo.AfterDashboardResults;
SELECT AppointmentId, PatientId, ProviderId, AppointmentDate, AppointmentStatus, AppointmentTypeId, AppointmentFee
INTO dbo.AfterDashboardResults
FROM Scheduling.Appointments
WHERE ClinicId = 10 AND AppointmentDate >= '2026-06-01' AND AppointmentDate < '2026-07-01';
"@
Invoke-SqlFile -Database 'KeyLookupOptimizationDemo' -Path (Join-Path $root 'database\14_VerifyEquivalentResults.sql') -OutputPath (Join-Path $root 'artifacts\verification-results\14_VerifyEquivalentResults.out.txt')

Write-Host '=== AFTER storage ==='
Invoke-SqlFile -Database 'KeyLookupOptimizationDemo' -Path (Join-Path $root 'database\10_IndexStorageAnalysis.sql') -OutputPath (Join-Path $root 'artifacts\index-storage\after-storage.txt')
$afterStorage = Invoke-SqlTable -ConnectionString $cs -Sql @"
SELECT i.name AS IndexName, i.type_desc, ps.row_count, ps.reserved_page_count, ps.used_page_count,
       CAST(ps.reserved_page_count * 8.0 / 1024 AS DECIMAL(12,2)) AS ReservedMB,
       CAST(ps.used_page_count * 8.0 / 1024 AS DECIMAL(12,2)) AS UsedMB
FROM sys.dm_db_partition_stats ps
JOIN sys.indexes i ON i.object_id = ps.object_id AND i.index_id = ps.index_id
WHERE ps.object_id = OBJECT_ID(N'Scheduling.Appointments')
ORDER BY i.index_id;
"@
$afterStorage | Export-Csv (Join-Path $root 'artifacts\index-storage\after-storage.csv') -NoTypeInformation
$afterPhys = Invoke-SqlTable -ConnectionString $cs -Sql @"
SELECT i.name AS IndexName, ips.index_depth, ips.page_count, ips.avg_page_space_used_in_percent, ips.avg_record_size_in_bytes
FROM sys.dm_db_index_physical_stats(DB_ID(), OBJECT_ID(N'Scheduling.Appointments'), NULL, NULL, 'SAMPLED') ips
JOIN sys.indexes i ON i.object_id = ips.object_id AND i.index_id = ips.index_id
WHERE ips.index_level = 0;
"@
$afterPhys | Export-Csv (Join-Path $root 'artifacts\index-storage\after-physical.csv') -NoTypeInformation

Write-Host '=== AFTER selectivity ==='
$selectivityAfter = @()
foreach ($scenario in @(
    @{ Name = 'A'; ClinicId = 10; Start = [datetime]'2026-06-03'; End = [datetime]'2026-06-04' },
    @{ Name = 'B'; ClinicId = 10; Start = [datetime]'2026-06-01'; End = [datetime]'2026-07-01' },
    @{ Name = 'C'; ClinicId = 1; Start = [datetime]'2026-01-01'; End = [datetime]'2026-07-01' }
)) {
    Invoke-SqlNonQuery -ConnectionString $cs -Sql "EXEC sys.sp_recompile N'Scheduling.GetClinicAppointments';"
    1..3 | ForEach-Object { [void](Invoke-DashboardQuery -ConnectionString $cs -ClinicId $scenario.ClinicId -StartDate $scenario.Start -EndDate $scenario.End) }
    $measured = @()
    1..5 | ForEach-Object {
        $r = Invoke-DashboardQuery -ConnectionString $cs -ClinicId $scenario.ClinicId -StartDate $scenario.Start -EndDate $scenario.End
        $measured += $r
    }
    $planCapture = Invoke-DashboardQuery -ConnectionString $cs -ClinicId $scenario.ClinicId -StartDate $scenario.Start -EndDate $scenario.End -CapturePlan
    if ($planCapture.PlanXml) { Save-Text "execution-plans\selectivity\after-scenario-$($scenario.Name).sqlplan" $planCapture.PlanXml }
    $selectivityAfter += [pscustomobject]@{
        Scenario = $scenario.Name
        ReturnedRows = $measured[-1].ReturnedRows
        LogicalReadsMedian = Get-Median @($measured | ForEach-Object { [double]$_.LogicalReads })
        CpuMedian = Get-Median @($measured | ForEach-Object { [double]$_.CpuMs })
        ElapsedMedian = Get-Median @($measured | ForEach-Object { [double]$_.ElapsedMs })
        PlanOperators = ($planCapture.PlanSummary.PhysicalOps -join ', ')
        HasKeyLookup = $planCapture.PlanSummary.HasKeyLookup
        LookupExecutions = $planCapture.PlanSummary.LookupExecutions
    }
}
$selectivityAfter | Export-Csv (Join-Path $root 'artifacts\benchmark-results\selectivity-after.csv') -NoTypeInformation

Write-Host '=== Query Store analysis ==='
Invoke-SqlNonQuery -ConnectionString $cs -Sql "EXEC sys.sp_query_store_flush_db;"
Invoke-SqlFile -Database 'KeyLookupOptimizationDemo' -Path (Join-Path $root 'database\12_QueryStoreAnalysis.sql') -OutputPath (Join-Path $root 'artifacts\query-store\12_QueryStoreAnalysis.out.txt')
$qs = Invoke-SqlTable -ConnectionString $cs -Sql @"
SELECT q.query_id, p.plan_id, rs.count_executions,
       CAST(rs.avg_duration / 1000.0 AS decimal(12,2)) AS avg_duration_ms,
       CAST(rs.avg_cpu_time / 1000.0 AS decimal(12,2)) AS avg_cpu_ms,
       CAST(rs.avg_logical_io_reads AS decimal(12,2)) AS avg_logical_io_reads,
       rs.last_execution_time,
       CASE WHEN CAST(p.query_plan AS nvarchar(max)) LIKE N'%Lookup=\"1\"%' OR CAST(p.query_plan AS nvarchar(max)) LIKE N'%PhysicalOp=\"Key Lookup\"%' THEN 1 ELSE 0 END AS PlanContainsLookup
FROM sys.query_store_query q
JOIN sys.query_store_query_text qt ON qt.query_text_id = q.query_text_id
JOIN sys.query_store_plan p ON p.query_id = q.query_id
JOIN sys.query_store_runtime_stats rs ON rs.plan_id = p.plan_id
WHERE qt.query_sql_text LIKE N'%GetClinicAppointments%'
   OR (qt.query_sql_text LIKE N'%Scheduling.Appointments%' AND qt.query_sql_text LIKE N'%AppointmentFee%')
ORDER BY q.query_id, p.plan_id;
"@
$qs | Export-Csv (Join-Path $root 'artifacts\query-store\dashboard-plans.csv') -NoTypeInformation

Write-Host '=== Compatibility experiments on covering index ==='
$compatResults = @()
foreach ($level in 150, 160, 170) {
    Invoke-SqlNonQuery -ConnectionString $csMaster -Sql "ALTER DATABASE KeyLookupOptimizationDemo SET COMPATIBILITY_LEVEL = $level;"
    Invoke-SqlNonQuery -ConnectionString $cs -Sql "EXEC sys.sp_recompile N'Scheduling.GetClinicAppointments';"
    1..3 | ForEach-Object { [void](Invoke-DashboardQuery -ConnectionString $cs -ClinicId 10 -StartDate '2026-06-01' -EndDate '2026-07-01') }
    $measured = @()
    1..5 | ForEach-Object {
        $r = Invoke-DashboardQuery -ConnectionString $cs -ClinicId 10 -StartDate '2026-06-01' -EndDate '2026-07-01'
        $measured += $r
    }
    $planCapture = Invoke-DashboardQuery -ConnectionString $cs -ClinicId 10 -StartDate '2026-06-01' -EndDate '2026-07-01' -CapturePlan
    if ($planCapture.PlanXml) { Save-Text "execution-plans\compatibility\covering-compat-$level.sqlplan" $planCapture.PlanXml }
    $compatResults += [pscustomobject]@{
        CompatibilityLevel = $level
        ReturnedRows = $measured[-1].ReturnedRows
        LogicalReadsMedian = Get-Median @($measured | ForEach-Object { [double]$_.LogicalReads })
        CpuMedian = Get-Median @($measured | ForEach-Object { [double]$_.CpuMs })
        ElapsedMedian = Get-Median @($measured | ForEach-Object { [double]$_.ElapsedMs })
        PlanOperators = ($planCapture.PlanSummary.PhysicalOps -join ', ')
        HasKeyLookup = $planCapture.PlanSummary.HasKeyLookup
        Status = 'Executed'
    }
}
Invoke-SqlNonQuery -ConnectionString $csMaster -Sql "ALTER DATABASE KeyLookupOptimizationDemo SET COMPATIBILITY_LEVEL = 170;"
$compatResults | Export-Csv (Join-Path $root 'artifacts\benchmark-results\compatibility.csv') -NoTypeInformation

Write-Host '=== Write performance experiments ==='
function Restore-SeedDatabase {
    Invoke-SqlNonQuery -ConnectionString $csMaster -Sql @"
    ALTER DATABASE KeyLookupOptimizationDemo SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    RESTORE DATABASE KeyLookupOptimizationDemo
    FROM DISK = N'/var/opt/mssql/backup/KeyLookupOptimizationDemo_seed.bak'
    WITH REPLACE, STATS = 10;
    ALTER DATABASE KeyLookupOptimizationDemo SET MULTI_USER;
"@ -Timeout 600
}

function Invoke-WriteBatch {
    param([string]$Design, [string]$Operation, [int]$BatchSize, [string]$Sql)
    $messages = New-Object System.Collections.Generic.List[string]
    $conn = New-Object System.Data.SqlClient.SqlConnection $cs
        $handler = [System.Data.SqlClient.SqlInfoMessageEventHandler] {
            param($sender, $event)
            if ($event.Message) { [void]$messages.Add($event.Message) }
        }
    $conn.add_InfoMessage($handler)
    $conn.Open()
    try {
        Assert-DemoDatabase -Connection $conn
        $cmd = $conn.CreateCommand()
        $cmd.CommandTimeout = 180
        $cmd.CommandText = "SET STATISTICS IO ON; SET STATISTICS TIME ON; $Sql SET STATISTICS TIME OFF; SET STATISTICS IO OFF;"
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        $affected = $cmd.ExecuteNonQuery()
        $sw.Stop()
        $cpu = $null; $elapsed = $null; $reads = 0
        $inParse = $false
        $allLines = @()
        foreach ($message in $messages) { $allLines += ($message -split "`r?`n") }
        foreach ($line in $allLines) {
            if ($line -match 'parse and compile time') { $inParse = $true; continue }
            if ($line -match 'Execution Times') { $inParse = $false; continue }
            if (-not $inParse -and $line -match 'CPU time = (\d+) ms,\s+elapsed time = (\d+) ms') {
                $candidateCpu = [int]$Matches[1]
                $candidateElapsed = [int]$Matches[2]
                if ($null -eq $elapsed -or $candidateElapsed -gt $elapsed) {
                    $cpu = $candidateCpu
                    $elapsed = $candidateElapsed
                }
            }
            if ($line -match 'logical reads (\d+)') { $reads += [int]$Matches[1] }
        }
        return [pscustomobject]@{
            IndexDesign = $Design
            Operation = $Operation
            BatchSize = $BatchSize
            AffectedRows = $affected
            CpuMs = $cpu
            ElapsedMs = $elapsed
            ClientElapsedMs = [int]$sw.ElapsedMilliseconds
            LogicalReads = $reads
        }
    }
    finally {
        $conn.remove_InfoMessage($handler)
        $conn.Close()
    }
}

$writeResults = @()
foreach ($design in @('NonCovering', 'Covering')) {
    Write-Host "Restoring seed database for $design write tests..."
    Restore-SeedDatabase
    if ($design -eq 'Covering') {
        Invoke-SqlFile -Database 'KeyLookupOptimizationDemo' -Path (Join-Path $root 'database\06_CreateCoveringIndex.sql')
    }
    foreach ($batch in 1000, 10000) {
        $writeResults += Invoke-WriteBatch -Design $design -Operation 'INSERT' -BatchSize $batch -Sql @"
INSERT INTO Scheduling.Appointments
(ClinicId, PatientId, ProviderId, AppointmentDate, AppointmentStatus, AppointmentTypeId, VisitReason, AppointmentFee, CreatedAt, UpdatedAt, Notes, IsDeleted)
SELECT TOP ($batch)
    10, 900000 + ROW_NUMBER() OVER (ORDER BY AppointmentId), 1,
    DATEADD(MINUTE, ROW_NUMBER() OVER (ORDER BY AppointmentId), CAST('2026-12-01T08:00:00' AS datetime2(0))),
    0, 1, N'Write benchmark insert', 85.00, '2026-11-01T08:00:00', NULL, NULL, 0
FROM Scheduling.Appointments
ORDER BY AppointmentId;
"@
        $writeResults += Invoke-WriteBatch -Design $design -Operation 'UPDATE_INCLUDED_COLUMN' -BatchSize $batch -Sql @"
UPDATE TOP ($batch) Scheduling.Appointments
SET AppointmentFee = AppointmentFee + 1.00, UpdatedAt = '2027-01-15T09:00:00'
WHERE AppointmentId <= $batch;
"@
        $writeResults += Invoke-WriteBatch -Design $design -Operation 'UPDATE_NONINDEXED_COLUMN' -BatchSize $batch -Sql @"
UPDATE TOP ($batch) Scheduling.Appointments
SET Notes = N'Write benchmark non-indexed update', UpdatedAt = '2027-01-15T10:00:00'
WHERE AppointmentId <= $batch;
"@
        $writeResults += Invoke-WriteBatch -Design $design -Operation 'DELETE' -BatchSize $batch -Sql @"
DELETE FROM Scheduling.Appointments
WHERE AppointmentId IN (
    SELECT TOP ($batch) AppointmentId
    FROM Scheduling.Appointments
    WHERE VisitReason = N'Write benchmark insert'
    ORDER BY AppointmentId
);
"@
        # Restore between batch sizes so each design starts from equivalent data.
        Restore-SeedDatabase
        if ($design -eq 'Covering') {
            Invoke-SqlFile -Database 'KeyLookupOptimizationDemo' -Path (Join-Path $root 'database\06_CreateCoveringIndex.sql')
        }
    }
}
$writeResults | Export-Csv (Join-Path $root 'artifacts\write-performance\write-results.csv') -NoTypeInformation

Write-Host '=== Restore covering state for remaining verification ==='
Restore-SeedDatabase
Invoke-SqlFile -Database 'KeyLookupOptimizationDemo' -Path (Join-Path $root 'database\06_CreateCoveringIndex.sql')

Write-Host '=== Verification tests ==='
& (Join-Path $root 'scripts\verify-results.ps1')

Write-Host '=== Rollback test ==='
Invoke-SqlFile -Database 'KeyLookupOptimizationDemo' -Path (Join-Path $root 'database\16_Rollback_CoveringIndex.sql') -OutputPath (Join-Path $root 'artifacts\verification-results\16_Rollback.out.txt')
Invoke-SqlFile -Database 'KeyLookupOptimizationDemo' -Path (Join-Path $root 'tests\VerifyRollback.sql') -OutputPath (Join-Path $root 'artifacts\verification-results\VerifyRollback.out.txt')

# Recreate covering index so the demo database ends in the optimized state.
Invoke-SqlFile -Database 'KeyLookupOptimizationDemo' -Path (Join-Path $root 'database\06_CreateCoveringIndex.sql')

function Get-Pct($before, $after) {
    if ($null -eq $before -or [double]$before -eq 0) { return $null }
    return [math]::Round((([double]$before - [double]$after) / [double]$before) * 100.0, 2)
}

$beforeIndex = $beforeStorage | Where-Object { $_.IndexName -eq 'IX_Appointments_ClinicId_AppointmentDate' }
$afterIndex = $afterStorage | Where-Object { $_.IndexName -eq 'IX_Appointments_ClinicId_AppointmentDate' }
$storageIncrease = $null
if ($beforeIndex -and [double]$beforeIndex.ReservedMB -ne 0) {
    $storageIncrease = [math]::Round((([double]$afterIndex.ReservedMB - [double]$beforeIndex.ReservedMB) / [double]$beforeIndex.ReservedMB) * 100.0, 2)
}

$summary = [ordered]@{
    GeneratedAt = (Get-Date).ToString('s')
    Engine = @{
        ProductVersion = [string]$engine.Rows[0].ProductVersion
        Edition = [string]$engine.Rows[0].Edition
        ProductMajorVersion = [int]$engine.Rows[0].ProductMajorVersion
        CompatibilityLevel = 170
    }
    Before = $beforeSummary
    After = $afterSummary
    LogicalReadReductionPct = Get-Pct $beforeSummary.LogicalReadsMedian $afterSummary.LogicalReadsMedian
    CpuReductionPct = Get-Pct $beforeSummary.CpuMedian $afterSummary.CpuMedian
    ElapsedReductionPct = Get-Pct $beforeSummary.ElapsedMedian $afterSummary.ElapsedMedian
    ElapsedSpeedRatio = if ($afterSummary.ElapsedMedian -and [double]$afterSummary.ElapsedMedian -ne 0) { [math]::Round(([double]$beforeSummary.ElapsedMedian / [double]$afterSummary.ElapsedMedian), 2) } else { $null }
    IndexStorage = @{
        BeforeReservedMB = [string]$beforeIndex.ReservedMB
        AfterReservedMB = [string]$afterIndex.ReservedMB
        StorageIncreasePct = $storageIncrease
    }
    SelectivityBefore = $selectivityBefore
    SelectivityAfter = $selectivityAfter
    Compatibility = $compatResults
    WriteResults = $writeResults
}
$summary | ConvertTo-Json -Depth 6 | Set-Content (Join-Path $root 'artifacts\benchmark-results\summary.json') -Encoding UTF8

Write-Host '=== Summary ==='
Write-Host ("BEFORE logical reads median: {0}; AFTER: {1}; reduction: {2}%" -f $beforeSummary.LogicalReadsMedian, $afterSummary.LogicalReadsMedian, $summary.LogicalReadReductionPct)
Write-Host ("BEFORE CPU median: {0} ms; AFTER: {1} ms" -f $beforeSummary.CpuMedian, $afterSummary.CpuMedian)
Write-Host ("BEFORE elapsed median: {0} ms; AFTER: {1} ms" -f $beforeSummary.ElapsedMedian, $afterSummary.ElapsedMedian)
Write-Host ("BEFORE lookup executions: {0}; AFTER lookup: {1}" -f $beforeSummary.LookupExecutions, $afterSummary.HasKeyLookup)
Write-Host 'Benchmark run completed. Review artifacts/benchmark-results/summary.json.'
