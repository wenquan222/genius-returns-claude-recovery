<#
.SYNOPSIS
    Re-register local Claude Code transcripts in the current Claude Desktop account on Windows.

.DESCRIPTION
    Scans %USERPROFILE%\.claude\projects for main UUID.jsonl transcript files and
    creates per-session Claude Desktop index JSON files in the currently selected
    account/profile directory.

    Preview is the default. Use -Apply to write index files.

    The script does not modify transcript JSONL files or project source files.

.PARAMETER Apply
    Write Desktop index files after confirmation. Without this switch, only a CSV
    preview report is generated.

.PARAMETER ProjectPathLike
    Optional PowerShell wildcard patterns matched against the transcript's original
    cwd. Example: "*TVLA*", "F:\SCA-GPT\*". Default: all projects.

.PARAMETER ModifiedWithinDays
    Only include sessions whose last activity is within this many days.
    0 means no date filter.

.PARAMETER MinimumSizeKB
    Skip transcript files smaller than this value. Default: 1 KB.

.PARAMETER ForceReindex
    Rebuild an index even when the selected Desktop profile already contains a
    valid entry with the same cliSessionId. By default, already-indexed sessions
    are skipped.

.PARAMETER TemplateIndexFile
    Optional full path to a Desktop-created local_*.json or local_*.json.tmp file.
    When omitted, an interactive picker shows recent valid templates.

.PARAMETER OutputDirectory
    Directory for preview/restore reports. Default: a timestamped folder on Desktop.

.EXAMPLE
    .\restore-claude-desktop-sessions.ps1

.EXAMPLE
    .\restore-claude-desktop-sessions.ps1 -Apply

.EXAMPLE
    .\restore-claude-desktop-sessions.ps1 -ProjectPathLike "*TVLA*", "*DKG*" -Apply
#>

[CmdletBinding()]
param(
    [switch]$Apply,

    [string[]]$ProjectPathLike = @("*"),

    [ValidateRange(0, 36500)]
    [int]$ModifiedWithinDays = 0,

    [ValidateRange(0, 1048576)]
    [int]$MinimumSizeKB = 1,

    [switch]$ForceReindex,

    [string]$TemplateIndexFile,

    [string]$OutputDirectory
)

$ErrorActionPreference = "Stop"

if ($env:OS -ne "Windows_NT") {
    throw "This script currently supports Windows only."
}

if ($PSVersionTable.PSEdition -eq "Core") {
    throw @"
This release uses the .NET Framework JavaScriptSerializer and must be run with
Windows PowerShell 5.1 (powershell.exe), not PowerShell 7 (pwsh.exe).

Use one of the included .cmd launchers, or run:
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\restore-claude-desktop-sessions.ps1
"@
}

Add-Type -AssemblyName System.Web.Extensions
$Serializer = New-Object System.Web.Script.Serialization.JavaScriptSerializer
$Serializer.MaxJsonLength = 67108864
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)

$UuidJsonlPattern = '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\.jsonl$'
$TranscriptRoot = Join-Path $env:USERPROFILE ".claude\projects"

if (-not $OutputDirectory) {
    $OutputDirectory = Join-Path $env:USERPROFILE (
        "Desktop\Claude-Session-Recovery-" + (Get-Date -Format "yyyyMMdd-HHmmss")
    )
}

function Write-Section {
    param([string]$Text)
    Write-Host ""
    Write-Host ("=== " + $Text + " ===") -ForegroundColor Cyan
}

function Get-DictionaryValue {
    param(
        [System.Collections.IDictionary]$Dictionary,
        [string]$Key,
        $Default = $null
    )

    if ($Dictionary -and $Dictionary.Contains($Key)) {
        return $Dictionary[$Key]
    }

    return $Default
}

function Convert-ToUnixMilliseconds {
    param(
        [AllowNull()]$Value,
        [datetime]$Fallback
    )

    if ($null -ne $Value -and -not [string]::IsNullOrWhiteSpace([string]$Value)) {
        try {
            return ([datetimeoffset]::Parse([string]$Value)).ToUnixTimeMilliseconds()
        }
        catch {
        }
    }

    return ([datetimeoffset]$Fallback).ToUnixTimeMilliseconds()
}

function Convert-ToLocalDateTime {
    param([AllowNull()]$Value)

    if ($null -eq $Value -or [string]::IsNullOrWhiteSpace([string]$Value)) {
        return $null
    }

    try {
        return ([datetimeoffset]::Parse([string]$Value)).LocalDateTime
    }
    catch {
        return $null
    }
}

function Get-CleanText {
    param(
        [AllowNull()]$Text,
        [int]$MaximumLength = 160
    )

    if ($null -eq $Text) {
        return $null
    }

    $Value = ([string]$Text -replace '\s+', ' ').Trim()

    if ([string]::IsNullOrWhiteSpace($Value)) {
        return $null
    }

    if (
        $Value -match '^\s*<system-reminder>' -or
        $Value -match '^\s*<command-name>' -or
        $Value -match '^\s*<local-command-' -or
        $Value -match '^\s*\[Request interrupted'
    ) {
        return $null
    }

    if ($Value.Length -gt $MaximumLength) {
        return $Value.Substring(0, $MaximumLength) + "…"
    }

    return $Value
}

function Get-MessageText {
    param([AllowNull()]$Content)

    if ($null -eq $Content) {
        return $null
    }

    if ($Content -is [string]) {
        return [string]$Content
    }

    $Parts = New-Object System.Collections.Generic.List[string]

    foreach ($Block in @($Content)) {
        if ($null -eq $Block) {
            continue
        }

        if ($Block -is [string]) {
            $Parts.Add([string]$Block)
            continue
        }

        $Names = @($Block.PSObject.Properties.Name)

        if (($Names -contains "type") -and [string]$Block.type -eq "tool_result") {
            continue
        }

        if (
            ($Names -contains "text") -and
            -not [string]::IsNullOrWhiteSpace([string]$Block.text)
        ) {
            $Parts.Add([string]$Block.text)
        }
    }

    if ($Parts.Count -eq 0) {
        return $null
    }

    return ($Parts -join " ")
}

function Test-ProjectMatch {
    param(
        [string]$Cwd,
        [string]$EncodedDirectory
    )

    foreach ($Pattern in $ProjectPathLike) {
        if ($Cwd -and $Cwd -like $Pattern) {
            return $true
        }

        if ($EncodedDirectory -and $EncodedDirectory -like $Pattern) {
            return $true
        }
    }

    return $false
}

function Get-ClaudeDesktopRoots {
    $Roots = New-Object System.Collections.Generic.List[object]

    $Win32 = Join-Path $env:APPDATA "Claude\claude-code-sessions"
    if (Test-Path -LiteralPath $Win32) {
        $Roots.Add([pscustomobject]@{
            Type = "Win32"
            Path = $Win32
        })
    }

    $Msix = Join-Path $env:LOCALAPPDATA (
        "Packages\Claude_pzs8sxrjxfjjc\LocalCache\Roaming\Claude\claude-code-sessions"
    )
    if (Test-Path -LiteralPath $Msix) {
        $Roots.Add([pscustomobject]@{
            Type = "MSIX"
            Path = $Msix
        })
    }

    return $Roots
}

function Read-IndexDictionary {
    param([string]$Path)

    $Text = [System.IO.File]::ReadAllText($Path, [System.Text.Encoding]::UTF8)
    $Value = $Serializer.DeserializeObject($Text)

    if (-not ($Value -is [System.Collections.IDictionary])) {
        throw "Index JSON is not an object: $Path"
    }

    return $Value
}

function Get-IndexCandidates {
    param($Roots)

    $Candidates = New-Object System.Collections.Generic.List[object]

    foreach ($Root in $Roots) {
        $Files = Get-ChildItem -LiteralPath $Root.Path -Recurse -File -ErrorAction SilentlyContinue |
            Where-Object {
                $_.Name -like "local_*.json" -or
                $_.Name -like "local_*.json.tmp"
            }

        foreach ($File in $Files) {
            try {
                $Index = Read-IndexDictionary -Path $File.FullName
                $CliSessionId = [string](Get-DictionaryValue $Index "cliSessionId" "")
                $SessionId = [string](Get-DictionaryValue $Index "sessionId" "")
                $Cwd = [string](Get-DictionaryValue $Index "cwd" "")
                $Title = [string](Get-DictionaryValue $Index "title" "")

                if (
                    [string]::IsNullOrWhiteSpace($CliSessionId) -or
                    [string]::IsNullOrWhiteSpace($SessionId) -or
                    [string]::IsNullOrWhiteSpace($Cwd)
                ) {
                    continue
                }

                $Candidates.Add([pscustomobject]@{
                    RootType = $Root.Type
                    LastWriteTime = $File.LastWriteTime
                    Title = $Title
                    Cwd = $Cwd
                    AccountProfileDirectory = $File.Directory.FullName
                    File = $File.FullName
                    IsTemporary = $File.Name.EndsWith(".tmp")
                    Index = $Index
                })
            }
            catch {
            }
        }
    }

    return @(
        $Candidates |
        Sort-Object LastWriteTime -Descending
    )
}

function Select-TemplateCandidate {
    param($Candidates)

    if ($TemplateIndexFile) {
        if (-not (Test-Path -LiteralPath $TemplateIndexFile)) {
            throw "Template index file not found: $TemplateIndexFile"
        }

        $Index = Read-IndexDictionary -Path $TemplateIndexFile
        return [pscustomobject]@{
            RootType = "Specified"
            LastWriteTime = (Get-Item -LiteralPath $TemplateIndexFile).LastWriteTime
            Title = [string](Get-DictionaryValue $Index "title" "")
            Cwd = [string](Get-DictionaryValue $Index "cwd" "")
            AccountProfileDirectory = (Get-Item -LiteralPath $TemplateIndexFile).Directory.FullName
            File = $TemplateIndexFile
            IsTemporary = $TemplateIndexFile.EndsWith(".tmp")
            Index = $Index
        }
    }

    if (-not $Candidates -or $Candidates.Count -eq 0) {
        throw @"
No valid Claude Desktop session template was found.

Create one local Code session in the destination Desktop account, send one message,
wait for a reply, fully quit Claude Desktop, and run this script again.
"@
    }

    $Visible = @($Candidates | Select-Object -First 20)

    Write-Section "选择当前账号的 Desktop 模板"
    Write-Host "请选择刚刚使用当前账号创建的测试会话。"
    Write-Host "重点核对：修改时间、标题、cwd 和 account/profile 目录。"
    Write-Host ""

    for ($i = 0; $i -lt $Visible.Count; $i++) {
        $Candidate = $Visible[$i]
        $Label = "[{0}] {1:yyyy-MM-dd HH:mm:ss}  {2}" -f (
            $i + 1
        ), $Candidate.LastWriteTime, $Candidate.Title

        $Suffix = " (.json)"
        if ($Candidate.IsTemporary) {
            $Suffix = " (.json.tmp)"
        }

        Write-Host $Label -ForegroundColor Yellow
        Write-Host ("    cwd:  " + $Candidate.Cwd)
        Write-Host ("    type: " + $Candidate.RootType + $Suffix)
        Write-Host ("    dir:  " + $Candidate.AccountProfileDirectory)
        Write-Host ""
    }

    while ($true) {
        $Answer = Read-Host "输入模板编号，或输入 Q 取消"

        if ($Answer -match '^[Qq]$') {
            throw "Cancelled by user."
        }

        $Number = 0
        if (
            [int]::TryParse($Answer, [ref]$Number) -and
            $Number -ge 1 -and
            $Number -le $Visible.Count
        ) {
            return $Visible[$Number - 1]
        }

        Write-Host "输入无效，请重试。" -ForegroundColor Red
    }
}

function Get-ExistingTitleMap {
    param($Candidates)

    $Map = @{}

    foreach ($Candidate in $Candidates) {
        try {
            $Id = [string](Get-DictionaryValue $Candidate.Index "cliSessionId" "")
            $Title = Get-CleanText (
                Get-DictionaryValue $Candidate.Index "title" ""
            ) 160

            if ([string]::IsNullOrWhiteSpace($Id) -or -not $Title) {
                continue
            }

            if (
                -not $Map.ContainsKey($Id) -or
                $Candidate.LastWriteTime -gt $Map[$Id].LastWriteTime
            ) {
                $Map[$Id] = [pscustomobject]@{
                    Title = $Title
                    LastWriteTime = $Candidate.LastWriteTime
                }
            }
        }
        catch {
        }
    }

    return $Map
}

function Read-TranscriptMetadata {
    param(
        [System.IO.FileInfo]$File,
        $ExistingTitleMap
    )

    $SessionId = $File.BaseName
    $Cwd = $null
    $CustomTitle = $null
    $AiTitle = $null
    $Summary = $null
    $FirstUserPrompt = $null
    $LastUserPrompt = $null
    $FirstTimestamp = $null
    $LastTimestamp = $null
    $UserTurns = 0
    $AssistantTurns = 0
    $Model = $null
    $GitBranch = $null
    $Entrypoint = $null

    $Reader = [System.IO.File]::OpenText($File.FullName)

    try {
        while (($Line = $Reader.ReadLine()) -ne $null) {
            if ([string]::IsNullOrWhiteSpace($Line)) {
                continue
            }

            try {
                $J = $Line | ConvertFrom-Json -ErrorAction Stop
            }
            catch {
                continue
            }

            if (-not $Cwd -and $J.cwd) {
                $Cwd = [string]$J.cwd
            }

            if (-not $GitBranch -and $J.gitBranch) {
                $GitBranch = [string]$J.gitBranch
            }

            if (-not $Entrypoint -and $J.entrypoint) {
                $Entrypoint = [string]$J.entrypoint
            }

            if (-not $Model -and $J.message -and $J.message.model) {
                $Model = [string]$J.message.model
            }

            if ($J.sessionId) {
                $SessionId = [string]$J.sessionId
            }

            $Timestamp = Convert-ToLocalDateTime $J.timestamp
            if ($Timestamp) {
                if (-not $FirstTimestamp -or $Timestamp -lt $FirstTimestamp) {
                    $FirstTimestamp = $Timestamp
                }

                if (-not $LastTimestamp -or $Timestamp -gt $LastTimestamp) {
                    $LastTimestamp = $Timestamp
                }
            }

            if ($J.customTitle) {
                $CandidateTitle = Get-CleanText $J.customTitle 160
                if ($CandidateTitle) {
                    $CustomTitle = $CandidateTitle
                }
            }

            if ($J.aiTitle) {
                $CandidateTitle = Get-CleanText $J.aiTitle 160
                if ($CandidateTitle) {
                    $AiTitle = $CandidateTitle
                }
            }

            if ([string]$J.type -eq "summary" -and $J.summary) {
                $CandidateSummary = Get-CleanText $J.summary 180
                if ($CandidateSummary) {
                    $Summary = $CandidateSummary
                }
            }

            $Role = $null
            if ($J.message -and $J.message.role) {
                $Role = [string]$J.message.role
            }
            elseif ([string]$J.type -eq "user" -or [string]$J.type -eq "assistant") {
                $Role = [string]$J.type
            }

            if ($Role -eq "user" -and -not $J.isMeta) {
                $Text = Get-CleanText (Get-MessageText $J.message.content) 240

                if ($Text) {
                    $UserTurns++

                    if (-not $FirstUserPrompt) {
                        $FirstUserPrompt = $Text
                    }

                    $LastUserPrompt = $Text
                }
            }
            elseif ($Role -eq "assistant") {
                $AssistantTurns++
            }
        }
    }
    finally {
        $Reader.Dispose()
    }

    $OldTitle = $null
    if ($ExistingTitleMap.ContainsKey($SessionId)) {
        $OldTitle = $ExistingTitleMap[$SessionId].Title
    }
    elseif ($ExistingTitleMap.ContainsKey($File.BaseName)) {
        $OldTitle = $ExistingTitleMap[$File.BaseName].Title
    }

    $ProjectName = $null
    if ($Cwd) {
        try {
            $ProjectName = Split-Path -Leaf $Cwd
        }
        catch {
        }
    }

    if (-not $ProjectName) {
        $ProjectName = $File.Directory.Name
    }

    $BaseTitle = $null
    $TitleSource = $null

    if ($OldTitle) {
        $BaseTitle = $OldTitle
        $TitleSource = "old-desktop-index"
    }
    elseif ($CustomTitle) {
        $BaseTitle = $CustomTitle
        $TitleSource = "customTitle"
    }
    elseif ($AiTitle) {
        $BaseTitle = $AiTitle
        $TitleSource = "aiTitle"
    }
    elseif ($Summary) {
        $BaseTitle = $Summary
        $TitleSource = "summary"
    }
    elseif ($FirstUserPrompt) {
        if ($FirstUserPrompt -like "This session is being continued from a previous conversation*") {
            $BaseTitle = $ProjectName + "｜续接会话"
            $TitleSource = "continued-session"
        }
        else {
            $BaseTitle = $FirstUserPrompt
            $TitleSource = "first-user-prompt"
        }
    }
    else {
        $BaseTitle = $ProjectName + "｜" + $SessionId.Substring(0, 8)
        $TitleSource = "fallback"
    }

    $BaseTitle = Get-CleanText $BaseTitle 100

    $Created = if ($FirstTimestamp) {
        $FirstTimestamp
    }
    else {
        $File.CreationTime
    }

    $LastActivity = if ($LastTimestamp) {
        $LastTimestamp
    }
    else {
        $File.LastWriteTime
    }

    $DisplayTitle = "{0} · {1:yyyy-MM-dd} · {2:N3}MB" -f (
        $BaseTitle,
        $LastActivity,
        ($File.Length / 1MB)
    )

    return [pscustomobject]@{
        SessionId = $SessionId
        Cwd = $Cwd
        EncodedProjectDirectory = $File.Directory.Name
        ProjectName = $ProjectName
        Created = $Created
        LastActivity = $LastActivity
        SizeKB = [math]::Round($File.Length / 1KB, 1)
        SizeMB = [math]::Round($File.Length / 1MB, 3)
        UserTurns = $UserTurns
        AssistantTurns = $AssistantTurns
        DisplayTitle = $DisplayTitle
        TitleSource = $TitleSource
        FirstUserPrompt = $FirstUserPrompt
        LastUserPrompt = $LastUserPrompt
        Model = $Model
        GitBranch = $GitBranch
        Entrypoint = $Entrypoint
        JsonlPath = $File.FullName
    }
}

function Copy-DirectoryBackup {
    param(
        [string]$Source,
        [string]$Destination
    )

    New-Item -ItemType Directory -Path $Destination -Force | Out-Null

    $Robocopy = Get-Command robocopy.exe -ErrorAction SilentlyContinue
    if ($Robocopy) {
        & $Robocopy.Source $Source $Destination /E /COPY:DAT /R:1 /W:1 /NFL /NDL /NJH /NJS | Out-Null
        $Code = $LASTEXITCODE

        if ($Code -gt 7) {
            throw "robocopy backup failed with exit code $Code"
        }
    }
    else {
        Get-ChildItem -LiteralPath $Source -Force -ErrorAction Stop |
            Copy-Item -Destination $Destination -Recurse -Force
    }
}

function New-IndexDictionary {
    param(
        [System.Collections.IDictionary]$Template,
        $Session
    )

    $CloneText = $Serializer.Serialize($Template)
    $Index = $Serializer.DeserializeObject($CloneText)

    if (-not ($Index -is [System.Collections.IDictionary])) {
        throw "Could not clone Desktop index template."
    }

    $DesktopSessionId = "local_" + [string]$Session.SessionId
    $CreatedAt = ([datetimeoffset]$Session.Created).ToUnixTimeMilliseconds()
    $LastActivityAt = ([datetimeoffset]$Session.LastActivity).ToUnixTimeMilliseconds()

    $Index["sessionId"] = $DesktopSessionId
    $Index["cliSessionId"] = [string]$Session.SessionId
    $Index["cwd"] = [string]$Session.Cwd
    $Index["originCwd"] = [string]$Session.Cwd
    $Index["createdAt"] = [int64]$CreatedAt
    $Index["lastActivityAt"] = [int64]$LastActivityAt
    $Index["lastFocusedAt"] = [int64]$LastActivityAt
    $Index["title"] = [string]$Session.DisplayTitle
    $Index["titleSource"] = "auto"
    $Index["isArchived"] = $false

    $Index["bridgeSessionIds"] = @()
    $Index["alwaysAllowedReasons"] = @()
    $Index["sessionPermissionUpdates"] = @()
    $Index["spawnSeed"] = @{}

    if ($Index.Contains("transcriptUnavailable")) {
        $Index.Remove("transcriptUnavailable")
    }

    return $Index
}

Write-Section "检查 transcript"

if (-not (Test-Path -LiteralPath $TranscriptRoot)) {
    throw "Claude Code transcript root not found: $TranscriptRoot"
}

$DesktopRoots = @(Get-ClaudeDesktopRoots)
if ($DesktopRoots.Count -eq 0) {
    throw @"
No Claude Desktop session-index directory was found.

Open Claude Desktop with the destination account, create one local Code session,
send a message, fully quit Desktop, and run this script again.
"@
}

$IndexCandidates = @(Get-IndexCandidates -Roots $DesktopRoots)
$TemplateCandidate = Select-TemplateCandidate -Candidates $IndexCandidates
$TargetDirectory = $TemplateCandidate.AccountProfileDirectory
$TemplateIndex = $TemplateCandidate.Index
$ExistingTitleMap = Get-ExistingTitleMap -Candidates $IndexCandidates
$TemplateCliSessionId = [string](Get-DictionaryValue $TemplateIndex "cliSessionId" "")

$TargetExistingIds = @{}
foreach ($Candidate in $IndexCandidates) {
    if ($Candidate.AccountProfileDirectory -ne $TargetDirectory) {
        continue
    }

    $ExistingId = [string](Get-DictionaryValue $Candidate.Index "cliSessionId" "")
    if (-not [string]::IsNullOrWhiteSpace($ExistingId)) {
        $TargetExistingIds[$ExistingId] = $Candidate.File
    }
}

Write-Section "当前目标"
Write-Host ("Template: " + $TemplateCandidate.File)
Write-Host ("Target:   " + $TargetDirectory)
Write-Host ("Title:    " + $TemplateCandidate.Title)
Write-Host ("Cwd:      " + $TemplateCandidate.Cwd)

$MainFiles = New-Object System.Collections.Generic.List[System.IO.FileInfo]

foreach ($ProjectDirectory in Get-ChildItem -LiteralPath $TranscriptRoot -Directory -ErrorAction Stop) {
    foreach (
        $File in Get-ChildItem -LiteralPath $ProjectDirectory.FullName -File -Filter "*.jsonl" -ErrorAction SilentlyContinue
    ) {
        if ($File.Name -notmatch $UuidJsonlPattern) {
            continue
        }

        if (($File.Length / 1KB) -lt $MinimumSizeKB) {
            continue
        }

        if (
            $ModifiedWithinDays -gt 0 -and
            $File.LastWriteTime -lt (Get-Date).AddDays(-$ModifiedWithinDays)
        ) {
            continue
        }

        $MainFiles.Add($File)
    }
}

if ($MainFiles.Count -eq 0) {
    throw "No main UUID.jsonl transcripts matched the requested filters."
}

Write-Section "解析会话"

$Sessions = New-Object System.Collections.Generic.List[object]
$Counter = 0

foreach ($File in $MainFiles) {
    $Counter++
    Write-Progress -Activity "Reading Claude Code transcripts" `
        -Status "$Counter / $($MainFiles.Count): $($File.Name)" `
        -PercentComplete (($Counter / [math]::Max($MainFiles.Count, 1)) * 100)

    try {
        $Session = Read-TranscriptMetadata -File $File -ExistingTitleMap $ExistingTitleMap

        if (-not $Session.Cwd) {
            Write-Warning "Skipped session with no cwd: $($File.FullName)"
            continue
        }

        if (-not (Test-ProjectMatch -Cwd $Session.Cwd -EncodedDirectory $Session.EncodedProjectDirectory)) {
            continue
        }

        if ($Session.SessionId -eq $TemplateCliSessionId) {
            continue
        }

        $AlreadyIndexed = $TargetExistingIds.ContainsKey([string]$Session.SessionId)
        $ExistingIndexFile = $null
        if ($AlreadyIndexed) {
            $ExistingIndexFile = $TargetExistingIds[[string]$Session.SessionId]
        }

        $Session | Add-Member -NotePropertyName AlreadyIndexed -NotePropertyValue $AlreadyIndexed
        $Session | Add-Member -NotePropertyName ExistingIndexFile -NotePropertyValue $ExistingIndexFile

        $Sessions.Add($Session)
    }
    catch {
        Write-Warning ("Failed to parse " + $File.FullName + ": " + $_.Exception.Message)
    }
}

Write-Progress -Activity "Reading Claude Code transcripts" -Completed

if ($Sessions.Count -eq 0) {
    throw "Transcripts were found, but no sessions matched the project filters."
}

New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null

$PreviewPath = Join-Path $OutputDirectory "session-preview.csv"
$Sessions |
    Sort-Object ProjectName, LastActivity -Descending |
    Select-Object ProjectName, LastActivity, SizeMB, UserTurns, AssistantTurns,
        AlreadyIndexed, DisplayTitle, TitleSource, Cwd, SessionId, GitBranch,
        ExistingIndexFile, JsonlPath |
    Export-Csv -LiteralPath $PreviewPath -NoTypeInformation -Encoding UTF8

Write-Section "预览"
$AlreadyIndexedCount = @($Sessions | Where-Object { $_.AlreadyIndexed }).Count
$PendingCount = @(
    $Sessions |
    Where-Object { $ForceReindex -or -not $_.AlreadyIndexed }
).Count

Write-Host ("Matched sessions: " + $Sessions.Count) -ForegroundColor Green
Write-Host ("Already indexed:  " + $AlreadyIndexedCount)
Write-Host ("Pending write:    " + $PendingCount)
Write-Host ("Preview CSV:      " + $PreviewPath)
Write-Host ""

$Sessions |
    Group-Object ProjectName |
    Sort-Object Name |
    ForEach-Object {
        $Total = ($_.Group | Measure-Object SizeMB -Sum).Sum
        [pscustomobject]@{
            Project = $_.Name
            Sessions = $_.Count
            TotalMB = [math]::Round($Total, 2)
            Latest = ($_.Group | Measure-Object LastActivity -Maximum).Maximum
        }
    } |
    Format-Table Project, Sessions, TotalMB, Latest -AutoSize

if (-not $Apply) {
    Write-Host ""
    Write-Host "Preview only. No Desktop index files were written." -ForegroundColor Yellow
    Write-Host "Run again with -Apply after reviewing the CSV."
    exit 0
}

$SessionsToWrite = @(
    $Sessions |
    Where-Object { $ForceReindex -or -not $_.AlreadyIndexed }
)

if ($SessionsToWrite.Count -eq 0) {
    Write-Host ""
    Write-Host "All matched sessions are already indexed in the selected Desktop profile." -ForegroundColor Green
    Write-Host "Use -ForceReindex only when you intentionally want to rebuild them."
    exit 0
}

$RunningClaude = Get-Process -Name "Claude" -ErrorAction SilentlyContinue
if ($RunningClaude) {
    throw @"
Claude Desktop is still running.

Fully quit it from the Windows system tray, then run the script again with -Apply.
"@
}

Write-Section "确认写入"
Write-Host ("Target directory: " + $TargetDirectory) -ForegroundColor Yellow
Write-Host ("Sessions to write: " + $SessionsToWrite.Count) -ForegroundColor Yellow
Write-Host ""
$Confirmation = Read-Host "输入 RESTORE 继续"

if ($Confirmation -cne "RESTORE") {
    throw "Cancelled. Nothing was written."
}

$BackupDirectory = Join-Path $OutputDirectory "desktop-index-backup"
Copy-DirectoryBackup -Source $TargetDirectory -Destination $BackupDirectory

Write-Host ("Backup: " + $BackupDirectory) -ForegroundColor Green

$Created = New-Object System.Collections.Generic.List[object]
$Failed = New-Object System.Collections.Generic.List[object]

foreach ($Session in $SessionsToWrite) {
    try {
        if (-not (Test-Path -LiteralPath $Session.JsonlPath)) {
            throw "Transcript no longer exists: $($Session.JsonlPath)"
        }

        $Index = New-IndexDictionary -Template $TemplateIndex -Session $Session
        $OutputPath = Join-Path $TargetDirectory (
            "local_" + $Session.SessionId + ".json"
        )

        $Json = $Serializer.Serialize($Index)
        [System.IO.File]::WriteAllText($OutputPath, $Json, $Utf8NoBom)

        $Validated = Read-IndexDictionary -Path $OutputPath
        $ValidatedId = [string](Get-DictionaryValue $Validated "cliSessionId" "")

        if ($ValidatedId -ne [string]$Session.SessionId) {
            throw "Post-write validation failed."
        }

        $Created.Add([pscustomobject]@{
            Project = $Session.ProjectName
            Title = $Session.DisplayTitle
            LastActivity = $Session.LastActivity
            SizeMB = $Session.SizeMB
            SessionId = $Session.SessionId
            IndexFile = $OutputPath
        })
    }
    catch {
        $Failed.Add([pscustomobject]@{
            Project = $Session.ProjectName
            SessionId = $Session.SessionId
            JsonlPath = $Session.JsonlPath
            Error = $_.Exception.Message
        })
    }
}

$CreatedPath = Join-Path $OutputDirectory "restored-sessions.csv"
$FailedPath = Join-Path $OutputDirectory "failed-sessions.csv"

$Created |
    Sort-Object Project, LastActivity -Descending |
    Export-Csv -LiteralPath $CreatedPath -NoTypeInformation -Encoding UTF8

$Failed |
    Export-Csv -LiteralPath $FailedPath -NoTypeInformation -Encoding UTF8

Write-Section "恢复结果"
Write-Host ("Successfully written: " + $Created.Count) -ForegroundColor Green
$FailureColor = "Green"
if ($Failed.Count -gt 0) {
    $FailureColor = "Red"
}

Write-Host ("Failed:               " + $Failed.Count) -ForegroundColor $FailureColor
Write-Host ("Result CSV:            " + $CreatedPath)
Write-Host ("Failure CSV:           " + $FailedPath)
Write-Host ("Backup:                " + $BackupDirectory)

if ($Failed.Count -gt 0) {
    Write-Host ""
    $Failed | Format-Table Project, SessionId, Error -AutoSize
    exit 1
}

Write-Host ""
Write-Host "Reopen Claude Desktop → Code → Show all sessions." -ForegroundColor Cyan
Write-Host "Recommended: Group by → Project; Sort by → Recency." -ForegroundColor Cyan
