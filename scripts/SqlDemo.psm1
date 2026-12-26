Set-StrictMode -Version Latest

function Get-DemoRoot {
    return (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
}

function Import-DemoEnv {
    $root = Get-DemoRoot
    $envFile = Join-Path $root '.env'
    if (-not (Test-Path $envFile)) {
        throw "Missing .env. Copy .env.example to .env and set MSSQL_SA_PASSWORD."
    }
    Get-Content $envFile | ForEach-Object {
        if ($_ -match '^\s*#' -or $_ -match '^\s*$') { return }
        $parts = $_.Split('=', 2)
        if ($parts.Count -eq 2) {
            [Environment]::SetEnvironmentVariable($parts[0].Trim(), $parts[1].Trim(), 'Process')
        }
    }
}

function Get-DemoConnectionString {
    param([string]$Database = 'KeyLookupOptimizationDemo')
    Import-DemoEnv
    $port = if ($env:SQLSERVER_HOST_PORT) { $env:SQLSERVER_HOST_PORT } else { '14335' }
    $password = $env:MSSQL_SA_PASSWORD
    if ([string]::IsNullOrWhiteSpace($password)) { throw 'MSSQL_SA_PASSWORD is not set.' }
    return "Server=localhost,$port;Database=$Database;User ID=sa;Password=$password;TrustServerCertificate=True;Application Name=KeyLookupOptimizationDemo;"
}

function Assert-DemoDatabase {
    param([System.Data.SqlClient.SqlConnection]$Connection)
    $cmd = $Connection.CreateCommand()
    $cmd.CommandText = "SELECT DB_NAME();"
    $name = [string]$cmd.ExecuteScalar()
    if ($name -ne 'KeyLookupOptimizationDemo') {
        throw "Refusing to run against database '$name'. This demo only runs against KeyLookupOptimizationDemo."
    }
}

function Invoke-SqlNonQuery {
    param(
        [string]$ConnectionString,
        [string]$Sql,
        [int]$Timeout = 300
    )
    $conn = New-Object System.Data.SqlClient.SqlConnection $ConnectionString
    $conn.Open()
    try {
        $cmd = $conn.CreateCommand()
        $cmd.CommandTimeout = $Timeout
        $cmd.CommandText = $Sql
        [void]$cmd.ExecuteNonQuery()
    }
    finally { $conn.Close() }
}

function Invoke-SqlTable {
    param(
        [string]$ConnectionString,
        [string]$Sql,
        [int]$Timeout = 300
    )
    $conn = New-Object System.Data.SqlClient.SqlConnection $ConnectionString
    $conn.Open()
    try {
        $cmd = $conn.CreateCommand()
        $cmd.CommandTimeout = $Timeout
        $cmd.CommandText = $Sql
        $da = New-Object System.Data.SqlClient.SqlDataAdapter $cmd
        $dt = New-Object System.Data.DataTable
        [void]$da.Fill($dt)
        return ,$dt
    }
    finally { $conn.Close() }
}

function Invoke-SqlFile {
    param(
        [string]$Database,
        [string]$Path,
        [string]$OutputPath
    )
    Import-DemoEnv
    $port = if ($env:SQLSERVER_HOST_PORT) { $env:SQLSERVER_HOST_PORT } else { '14335' }
    $args = @(
        '-S', "localhost,$port",
        '-U', 'sa',
        '-P', $env:MSSQL_SA_PASSWORD,
        '-C', '-I', '-b',
        '-d', $Database,
        '-i', $Path
    )
    if ($OutputPath) {
        $args += @('-o', $OutputPath)
    }
    & sqlcmd @args
    if ($LASTEXITCODE -ne 0) {
        throw "sqlcmd failed for $Path with exit code $LASTEXITCODE"
    }
}

function Get-Median {
    param([double[]]$Values)
    if (-not $Values -or $Values.Count -eq 0) { return $null }
    $sorted = $Values | Sort-Object
    $n = $sorted.Count
    if ($n % 2 -eq 1) { return [double]$sorted[[int][math]::Floor($n / 2)] }
    return ([double]$sorted[$n / 2 - 1] + [double]$sorted[$n / 2]) / 2.0
}

function Get-PlanSummary {
    param([string]$PlanXml)
    $summary = [ordered]@{
        PhysicalOps = @()
        HasKeyLookup = $false
        LookupExecutions = 0
        ActualRows = $null
        EstimatedRows = $null
        QueryTimeElapsedMs = $null
        QueryTimeCpuMs = $null
        DegreeOfParallelism = $null
        MemoryGrantKB = $null
    }
    if ([string]::IsNullOrWhiteSpace($PlanXml)) { return [pscustomobject]$summary }

    [xml]$xml = $PlanXml
    $ns = New-Object System.Xml.XmlNamespaceManager $xml.NameTable
    $ns.AddNamespace('sp', 'http://schemas.microsoft.com/sqlserver/2004/07/showplan')

    $ops = $xml.SelectNodes('//sp:RelOp', $ns)
    $phys = @()
    $lookupExec = 0
    $hasLookup = $false
    foreach ($op in $ops) {
        $physOp = $op.GetAttribute('PhysicalOp')
        if ($physOp) { $phys += $physOp }
        $lookupNode = $op.SelectSingleNode('.//sp:IndexScan[@Lookup="1"] | .//sp:IndexScan[@Lookup="true"]', $ns)
        $isLookup = ($physOp -eq 'Key Lookup' -or $physOp -eq 'RID Lookup' -or $null -ne $lookupNode)
        if ($isLookup) {
            $hasLookup = $true
            $counters = $op.SelectNodes('./sp:RunTimeInformation/sp:RunTimeCountersPerThread', $ns)
            foreach ($c in $counters) {
                $thread = $c.GetAttribute('Thread')
                if ($thread -eq '0' -and $counters.Count -gt 1) { continue }
                $exec = $c.GetAttribute('ActualExecutions')
                if ($exec) { $lookupExec += [int]$exec }
            }
        }
    }

    $stmt = $xml.SelectSingleNode('//sp:StmtSimple', $ns)
    if ($stmt) { $summary.EstimatedRows = $stmt.GetAttribute('StatementEstRows') }

    $queryPlan = $xml.SelectSingleNode('//sp:QueryPlan', $ns)
    if ($queryPlan) {
        $summary.DegreeOfParallelism = $queryPlan.GetAttribute('DegreeOfParallelism')
        $summary.MemoryGrantKB = $queryPlan.GetAttribute('MemoryGrant')
    }

    $timeStats = $xml.SelectSingleNode('//sp:QueryTimeStats', $ns)
    if ($timeStats) {
        $summary.QueryTimeElapsedMs = $timeStats.GetAttribute('ElapsedTime')
        $summary.QueryTimeCpuMs = $timeStats.GetAttribute('CpuTime')
    }

    $root = $xml.SelectSingleNode('//sp:QueryPlan/sp:RelOp', $ns)
    if ($root) {
        $rootCounters = $root.SelectNodes('./sp:RunTimeInformation/sp:RunTimeCountersPerThread', $ns)
        $rows = 0
        foreach ($c in $rootCounters) {
            $thread = $c.GetAttribute('Thread')
            if ($thread -eq '0' -and $rootCounters.Count -gt 1) { continue }
            $ar = $c.GetAttribute('ActualRows')
            if ($ar) { $rows += [int]$ar }
        }
        $summary.ActualRows = $rows
    }

    $summary.PhysicalOps = ($phys | Select-Object -Unique)
    $summary.HasKeyLookup = $hasLookup
    $summary.LookupExecutions = $lookupExec
    return [pscustomobject]$summary
}

function Invoke-DashboardQuery {
    param(
        [string]$ConnectionString,
        [int]$ClinicId,
        [datetime]$StartDate,
        [datetime]$EndDate,
        [switch]$CapturePlan,
        [switch]$DiscardResults
    )

    $messages = New-Object System.Collections.Generic.List[string]
    $conn = New-Object System.Data.SqlClient.SqlConnection $ConnectionString
    $handler = [System.Data.SqlClient.SqlInfoMessageEventHandler] {
        param($sender, $event)
        if ($event.Message) { [void]$messages.Add($event.Message) }
    }
    $conn.add_InfoMessage($handler)
    $conn.FireInfoMessageEventOnUserErrors = $true
    $conn.Open()
    try {
        Assert-DemoDatabase -Connection $conn
        $cmd = $conn.CreateCommand()
        $cmd.CommandTimeout = 120
        $sql = @"
SET STATISTICS IO ON;
SET STATISTICS TIME ON;
$(if ($CapturePlan) { 'SET STATISTICS XML ON;' } else { '' })
EXEC Scheduling.GetClinicAppointments @ClinicId=@ClinicId, @StartDate=@StartDate, @EndDate=@EndDate;
$(if ($CapturePlan) { 'SET STATISTICS XML OFF;' } else { '' })
SET STATISTICS TIME OFF;
SET STATISTICS IO OFF;
"@
        $cmd.CommandText = $sql
        [void]$cmd.Parameters.Add('@ClinicId', [System.Data.SqlDbType]::Int)
        $pStart = $cmd.Parameters.Add('@StartDate', [System.Data.SqlDbType]::DateTime2)
        $pEnd = $cmd.Parameters.Add('@EndDate', [System.Data.SqlDbType]::DateTime2)
        $pStart.Scale = 0
        $pEnd.Scale = 0
        $cmd.Parameters['@ClinicId'].Value = $ClinicId
        $pStart.Value = $StartDate
        $pEnd.Value = $EndDate

        $da = New-Object System.Data.SqlClient.SqlDataAdapter $cmd
        $ds = New-Object System.Data.DataSet
        [void]$da.Fill($ds)

        $rowCount = 0
        $planXml = $null
        if ($ds.Tables.Count -gt 0) {
            if ($CapturePlan -and $ds.Tables.Count -gt 1) {
                $rowCount = $ds.Tables[0].Rows.Count
                $planXml = [string]$ds.Tables[$ds.Tables.Count - 1].Rows[0][0]
            }
            else {
                $rowCount = $ds.Tables[0].Rows.Count
            }
        }

        $ioText = ($messages | Where-Object { $_ -match 'logical reads' }) -join [Environment]::NewLine
        $timeText = ($messages | Where-Object { $_ -match 'CPU time' }) -join [Environment]::NewLine

        $logicalReads = 0
        $physicalReads = 0
        $readAhead = 0
        $scanCount = 0
        foreach ($line in ($messages | Where-Object { $_ -match 'logical reads' })) {
            if ($line -match "Scan count (\d+), logical reads (\d+), physical reads (\d+).*read-ahead reads (\d+)") {
                $scanCount += [int]$Matches[1]
                $logicalReads += [int]$Matches[2]
                $physicalReads += [int]$Matches[3]
                $readAhead += [int]$Matches[4]
            }
        }

        $cpuMs = $null
        $elapsedMs = $null
        $inParse = $false
        $allLines = @()
        foreach ($message in $messages) {
            $allLines += ($message -split "`r?`n")
        }
        foreach ($line in $allLines) {
            if ($line -match 'parse and compile time') { $inParse = $true; continue }
            if ($line -match 'Execution Times') { $inParse = $false; continue }
            if (-not $inParse -and $line -match 'CPU time = (\d+) ms,\s+elapsed time = (\d+) ms') {
                $candidateCpu = [int]$Matches[1]
                $candidateElapsed = [int]$Matches[2]
                if ($null -eq $elapsedMs -or $candidateElapsed -gt $elapsedMs -or ($candidateElapsed -eq $elapsedMs -and $candidateCpu -gt [int]$cpuMs)) {
                    $cpuMs = $candidateCpu
                    $elapsedMs = $candidateElapsed
                }
            }
        }

        $planSummary = if ($planXml) { Get-PlanSummary -PlanXml $planXml } else { $null }

        return [pscustomobject]@{
            ReturnedRows = $rowCount
            LogicalReads = $logicalReads
            PhysicalReads = $physicalReads
            ReadAheadReads = $readAhead
            ScanCount = $scanCount
            CpuMs = $cpuMs
            ElapsedMs = $elapsedMs
            IoText = $ioText
            TimeText = $timeText
            PlanXml = $planXml
            PlanSummary = $planSummary
            Messages = $messages
        }
    }
    finally {
        $conn.remove_InfoMessage($handler)
        $conn.Close()
    }
}

Export-ModuleMember -Function *
