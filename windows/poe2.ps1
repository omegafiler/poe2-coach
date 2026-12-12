# poe2-coach for Windows (Steam). Works in Windows PowerShell 5.1 and PowerShell 7.
# Setup wizard: pick a class, install a Build Planner guide, install a loot filter, launch.
# It never touches gameplay (no bots/macros) - that would break GGG's terms of service.
# Keep this file ASCII-only: PowerShell 5.1 misreads non-ASCII in BOM-less scripts.
param([string]$Command = 'menu', [string]$Arg1 = '')

$ErrorActionPreference = 'Stop'
$AppId = '2694490'
$Root = Split-Path -Parent $PSScriptRoot
$GuidesFile = Join-Path $Root 'data\guides.tsv'
$TipsFile = Join-Path $Root 'data\tips.txt'
$FilterRepo = 'NeverSinkDev/NeverSink-Filter-for-PoE2'
$StateDir = Join-Path $env:APPDATA 'poe2-coach'
$StateFile = Join-Path $StateDir 'build.txt'
try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch {}

function Say($msg, $color = 'Gray') { Write-Host $msg -ForegroundColor $color }
function Title($msg) { Write-Host ''; Write-Host "== $msg ==" -ForegroundColor Cyan }
function Pause-Key { [void](Read-Host 'Press Enter to continue') }

function Ask-Choice([string]$question, [string[]]$options, [int]$default = 1) {
    Write-Host ''
    Write-Host $question -ForegroundColor Yellow
    for ($i = 0; $i -lt $options.Count; $i++) { Write-Host ("  {0}) {1}" -f ($i + 1), $options[$i]) }
    while ($true) {
        $a = Read-Host "Choose 1-$($options.Count) [default $default]"
        if ([string]::IsNullOrWhiteSpace($a)) { return $default }
        $n = 0
        if ([int]::TryParse($a, [ref]$n) -and $n -ge 1 -and $n -le $options.Count) { return $n }
        Say 'Please type one of the numbers.' 'Red'
    }
}
function Ask-YesNo([string]$question, [bool]$default = $true) {
    $hint = if ($default) { '[Y/n]' } else { '[y/N]' }
    $a = Read-Host "$question $hint"
    if ([string]::IsNullOrWhiteSpace($a)) { return $default }
    return $a.Trim().ToLower().StartsWith('y')
}

# ---------- discovery ----------
function Get-SteamPath {
    foreach ($k in 'HKCU:\Software\Valve\Steam', 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam', 'HKLM:\SOFTWARE\Valve\Steam') {
        try {
            $p = Get-ItemProperty -Path $k -ErrorAction Stop
            foreach ($v in 'SteamPath', 'InstallPath') { if ($p.$v -and (Test-Path $p.$v)) { return ($p.$v -replace '/', '\') } }
        } catch {}
    }
    foreach ($p in "${env:ProgramFiles(x86)}\Steam", "$env:ProgramFiles\Steam") { if ($p -and (Test-Path $p)) { return $p } }
    return $null
}
function Get-LibraryDirs {
    $steam = Get-SteamPath
    if (-not $steam) { return @() }
    $dirs = @($steam)
    $vdf = Join-Path $steam 'steamapps\libraryfolders.vdf'
    if (Test-Path $vdf) {
        foreach ($m in [regex]::Matches((Get-Content -Raw $vdf), '"path"\s+"([^"]+)"')) { $dirs += ($m.Groups[1].Value -replace '\\\\', '\') }
    }
    return $dirs | Select-Object -Unique
}
function Get-Manifest {
    foreach ($l in Get-LibraryDirs) {
        $f = Join-Path $l "steamapps\appmanifest_$AppId.acf"
        if (Test-Path $f) { return $f }
    }
    return $null
}
function Get-AcfValue($file, $key) {
    $m = [regex]::Match((Get-Content -Raw $file), '"' + $key + '"\s+"([^"]*)"')
    if ($m.Success) { return $m.Groups[1].Value } else { return $null }
}
function Get-GameDocs {
    if ($env:POE2_DOCS) { return $env:POE2_DOCS }
    return Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'My Games\Path of Exile 2'
}
function Get-DownloadsDir {
    if ($env:POE2_DOWNLOADS) { return $env:POE2_DOWNLOADS }
    try {
        $v = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders' -ErrorAction Stop).'{374DE290-123F-4565-9164-0EC925A6F7E2}'
        if ($v) { $v = [Environment]::ExpandEnvironmentVariables($v); if (Test-Path $v) { return $v } }
    } catch {}
    return Join-Path $env:USERPROFILE 'Downloads'
}
function Test-GameRunning { return [bool](Get-Process -Name 'PathOfExile*' -ErrorAction SilentlyContinue) }

# ---------- actions ----------
function Show-Status {
    Title 'Status'
    $m = Get-Manifest
    if (-not $m) { Say 'Game:     NOT INSTALLED in Steam (choose "Install / update game")' 'Red' }
    else {
        $flags = Get-AcfValue $m 'StateFlags'; $d = Get-AcfValue $m 'BytesDownloaded'; $t = Get-AcfValue $m 'BytesToDownload'
        if ($flags -eq '4') { Say 'Game:     installed and up to date' 'Green' }
        elseif ($t -and [int64]$t -gt 0) { Say ("Game:     downloading {0:N0} / {1:N0} GB ({2}%)" -f ([int64]$d / 1GB), ([int64]$t / 1GB), [math]::Floor(100 * [int64]$d / [int64]$t)) 'Yellow' }
        else { Say "Game:     updating / queued in Steam (state $flags)" 'Yellow' }
    }
    Say ("Running:  " + $(if (Test-GameRunning) { 'yes' } else { 'no' }))
    $docs = Get-GameDocs
    if (-not (Test-Path $docs)) { Say 'Game folder: not created yet (launch the game once)' 'Yellow'; return }
    $builds = @(Get-ChildItem -Path (Join-Path $docs 'BuildPlanner') -Filter *.build -ErrorAction SilentlyContinue)
    $filters = @(Get-ChildItem -Path $docs -Filter *.filter -ErrorAction SilentlyContinue)
    Say "Builds:   $($builds.Count) Build Planner file(s)"
    foreach ($b in $builds) { Say "            - $($b.Name)" }
    $ini = Join-Path $docs 'poe2_production_Config.ini'
    $sel = $null
    if (Test-Path $ini) { $mm = [regex]::Match([IO.File]::ReadAllText($ini), '(?m)^item_filter=(.*)$'); if ($mm.Success) { $sel = $mm.Groups[1].Value.Trim() } }
    Say "Filters:  $($filters.Count) local; selected: $(if ($sel) { $sel } else { '(none)' })"
    if (Test-Path $StateFile) { $b = Get-Content $StateFile | Where-Object { $_ -like 'Build: *' } | Select-Object -First 1; Say "My build: $($b -replace '^Build: ', '')" }
}

function Start-SteamUrl($url) { Start-Process $url }
function Install-Game { Say 'Asking Steam to install/update Path of Exile 2...'; Start-SteamUrl "steam://install/$AppId" }
function Repair-Game  { Say 'Asking Steam to verify game files...'; Start-SteamUrl "steam://validate/$AppId" }
function Start-Game {
    if (Test-GameRunning) { Say 'The game is already running.'; return }
    Say 'Launching Path of Exile 2 through Steam...' 'Green'; Start-SteamUrl "steam://rungameid/$AppId"
}

function Install-Filter([string]$level = 'regular') {
    $map = @{ soft = '0-SOFT'; regular = '1-REGULAR'; 'semi-strict' = '2-SEMI-STRICT'; strict = '3-STRICT'; 'very-strict' = '4-VERY-STRICT' }
    if (-not $map.ContainsKey($level)) { Say "Unknown level '$level'. Use: soft, regular, semi-strict, strict, very-strict" 'Red'; return }
    $docs = Get-GameDocs
    if (-not (Test-Path $docs)) { New-Item -ItemType Directory -Force -Path $docs | Out-Null }
    $file = "NeverSink's filter 2 - $($map[$level]).filter"
    $url = "https://raw.githubusercontent.com/$FilterRepo/main/" + [Uri]::EscapeDataString($file)
    $dest = Join-Path $docs $file
    Say "Downloading $file ..."
    Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile "$dest.tmp"
    $head = [IO.File]::ReadAllText("$dest.tmp")
    if ($head.IndexOf('NeverSink') -lt 0) { Remove-Item "$dest.tmp"; Say 'Download does not look like a NeverSink filter; skipped.' 'Red'; return }
    Move-Item -Force "$dest.tmp" $dest
    Say 'Loot filter saved to the game folder.' 'Green'
    Select-Filter $file
}

# Best effort: write item_filter= into the game config so it is pre-selected. Game must be closed.
function Select-Filter([string]$file) {
    $docs = Get-GameDocs
    $ini = Join-Path $docs 'poe2_production_Config.ini'
    if (Test-GameRunning) { Say "Game is running: pick it in Esc > Options > Game > Item Filter > '$($file -replace '\.filter$', '')'." 'Yellow'; return }
    if (-not (Test-Path $ini)) { Say 'No game config yet: pick the filter in game under Options > Game > Item Filter.' 'Yellow'; return }
    Copy-Item -Force $ini "$ini.bak-poe2coach"
    $text = [IO.File]::ReadAllText($ini)
    $nl = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
    $safe = $file.Replace('$', '$$')
    if ($text -match '(?m)^item_filter=') {
        $text = ([regex]'(?m)^item_filter=[^\r\n]*').Replace($text, "item_filter=$safe", 1)
    } elseif ($text -match '(?m)^\[UI\]') {
        $text = ([regex]'(?m)^\[UI\][^\r\n]*').Replace($text, '$0' + $nl + "item_filter=$safe", 1)
    } else { Say 'Could not find the [UI] section; pick the filter in game.' 'Yellow'; return }
    [IO.File]::WriteAllText($ini, $text, (New-Object Text.UTF8Encoding($true)))
    Say "Pre-selected it in the game settings (backup saved as poe2_production_Config.ini.bak-poe2coach)." 'Green'
    Say 'On first launch, check Esc > Options > Game > Item Filter shows NeverSink.'
}

# Copy only *.build files out of a zip (or a single .build) into BuildPlanner.
function Install-BuildFile([string]$path) {
    $docs = Get-GameDocs
    $dest = Join-Path $docs 'BuildPlanner'
    New-Item -ItemType Directory -Force -Path $dest | Out-Null
    $installed = @()
    if ($path -like '*.zip') {
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $zip = [IO.Compression.ZipFile]::OpenRead($path)
        try {
            foreach ($e in $zip.Entries) {
                if ($e.Name -like '*.build') {
                    $target = Join-Path $dest ([IO.Path]::GetFileName($e.Name))
                    [IO.Compression.ZipFileExtensions]::ExtractToFile($e, $target, $true)
                    $installed += $e.Name
                }
            }
        } finally { $zip.Dispose() }
        if ($installed.Count -eq 0) { Say "$([IO.Path]::GetFileName($path)) has no .build files. Is it a Build Planner export?" 'Red'; return $false }
    } elseif ($path -like '*.build') {
        Copy-Item -Force $path $dest; $installed += [IO.Path]::GetFileName($path)
    } else { Say "Unsupported file: $path" 'Red'; return $false }
    Say "Installed $($installed.Count) build file(s):" 'Green'
    foreach ($n in $installed) { Say "  - $n" }
    if ($installed | Where-Object { $_ -like 'SSF*' }) { Say 'Tip: pick the "SSF" one in game unless you plan to trade.' }
    return $true
}

function Test-FileReady($f) {
    if ((Test-Path "$f.crdownload") -or (Test-Path "$f.part")) { return $false }
    try { $s = [IO.File]::Open($f, 'Open', 'Read', 'None'); $s.Close(); return $true } catch { return $false }
}

# Wait for a new Build Planner zip/.build to appear in Downloads, then install it.
function Wait-ForBuildDownload([int]$timeoutSec = 900) {
    $dl = Get-DownloadsDir
    $start = Get-Date
    Say "Waiting for the download to land in $dl (up to $([int]($timeoutSec / 60)) minutes; Ctrl+C to stop)..." 'Yellow'
    while (((Get-Date) - $start).TotalSeconds -lt $timeoutSec) {
        $new = Get-ChildItem -Path $dl -File -ErrorAction SilentlyContinue |
            Where-Object { ($_.Extension -eq '.zip' -or $_.Extension -eq '.build') -and $_.LastWriteTime -ge $start.AddSeconds(-2) } |
            Sort-Object LastWriteTime -Descending
        foreach ($f in $new) {
            if (-not (Test-FileReady $f.FullName)) { continue }
            if (Install-BuildFile $f.FullName) { return $true }
        }
        Start-Sleep -Seconds 2
    }
    Say 'No build download seen. You can install it later from the menu ("Install a downloaded build file").' 'Red'
    return $false
}

function Install-BuildFromDownloads {
    $dl = Get-DownloadsDir
    $f = Get-ChildItem -Path $dl -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension -in '.zip', '.build' } |
        Sort-Object LastWriteTime -Descending | Select-Object -First 8
    if (-not $f) { Say "No .zip or .build files in $dl." 'Red'; return }
    $i = Ask-Choice 'Which download is the build file?' ($f | ForEach-Object { "$($_.Name)  ($($_.LastWriteTime))" })
    [void](Install-BuildFile $f[$i - 1].FullName)
}

function Get-Guides { return @(Import-Csv -Path $GuidesFile -Delimiter "`t") }

function Choose-Build {
    Title 'Pick your class'
    Say 'Three quick questions. Defaults are the easiest options.'
    $style = @('melee', 'ranged', 'caster', 'minion')[(Ask-Choice 'How do you want to fight?' @('Up close (melee weapons)', 'From range (bow / crossbow)', 'Spells (caster)', 'Pets fight for me (minions)') 1) - 1]
    $focus = @('tanky', 'fast')[(Ask-Choice 'What matters more?' @('Hard to kill (recommended)', 'Kills things fast') 1) - 1]
    $btns = @('few', 'some')[(Ask-Choice 'How many skill buttons are OK?' @('1-2, keep it simple (recommended)', '3-4 is fine') 1) - 1]
    $guides = Get-Guides
    # Highest score wins; ties go to the earlier row (rows are ordered easiest-first).
    $pick = $null; $best = -1
    foreach ($g in $guides) {
        $s = 0
        if ($g.style -eq $style) { $s += 10 }
        if ($g.focus -eq $focus) { $s += 2 }
        if ($g.buttons -eq $btns) { $s += 2 }
        if ($g.ease -eq 'Easy') { $s += 1 }
        if ($s -gt $best) { $best = $s; $pick = $g }
    }
    while ($true) {
        Write-Host ''
        Say "Recommended: $($pick.class) -> $($pick.ascendancy)" 'Green'
        Say "  Build: $($pick.build)   (difficulty: $($pick.ease))"
        Say "  Why:   $($pick.why)"
        $c = Ask-Choice 'Use this build?' @('Yes', 'Show me all builds', 'Back') 1
        if ($c -eq 1) { return $pick }
        if ($c -eq 3) { return $null }
        $labels = $guides | ForEach-Object { "{0,-9} {1,-14} {2} [{3}]" -f $_.class, $_.ascendancy, $_.build, $_.ease }
        $pick = $guides[(Ask-Choice 'All builds:' $labels 1) - 1]
    }
}

function Save-State($g) {
    New-Item -ItemType Directory -Force -Path $StateDir | Out-Null
    @(
        "Build: $($g.build)",
        "Class: $($g.class) -> ascendancy $($g.ascendancy)",
        "Guide: $($g.url)",
        "Chosen: $(Get-Date -Format 'yyyy-MM-dd')"
    ) | Set-Content -Path $StateFile
}

function Get-Build {
    $g = Choose-Build
    if (-not $g) { return }
    Save-State $g
    Title 'Get the build guide into the game'
    Say '1. Your browser will open the guide.'
    Say '2. On the page, find "Build Planner Export" (right side) and click the download button.'
    Say '3. Come back here - it installs automatically.'
    Pause-Key
    Start-Process $g.url
    [void](Wait-ForBuildDownload)
    Say "(If the guide page is gone, browse https://mobalytics.gg/poe-2/builds for a '1.0' $($g.ascendancy) build.)" 'DarkGray'
}

function Show-Tips { Title 'Cheat sheet'; Get-Content $TipsFile | ForEach-Object { Write-Host $_ } }

function Run-Wizard {
    Title 'Path of Exile 2 - easy setup'
    Say 'This sets up everything so you can just play. About 5 minutes.'
    $m = Get-Manifest
    if (-not $m) {
        Say 'Path of Exile 2 is not installed in Steam yet.' 'Yellow'
        if (Ask-YesNo 'Open Steam to install it now? (setup can continue while it downloads)') { Install-Game }
    } else { Show-Status }

    if ((Test-Path $StateFile) -and -not (Ask-YesNo "`nYou already picked a build. Pick a different one?" $false)) {
        Say 'Keeping your current build.'
    } else { Get-Build }

    Title 'Loot filter'
    Say 'Makes good drops stand out and hides junk.'
    if (Ask-YesNo 'Install the NeverSink loot filter (regular strictness)?') { Install-Filter 'regular' }

    Show-Tips
    if ((Get-Manifest) -and (Ask-YesNo "`nLaunch the game now?")) { Start-Game }
    Say "`nAll set. Run this tool again any time for status, a new build, or the cheat sheet." 'Green'
}

function Show-Menu {
    while ($true) {
        Title 'Path of Exile 2 helper'
        $c = Ask-Choice 'What do you want to do?' @(
            'Full setup (start here)',
            'Check status',
            'Pick / change my build',
            'Install a downloaded build file',
            'Install / update loot filter',
            'Launch the game',
            'Install / update the game (Steam)',
            'Repair game files (Steam verify)',
            'In-game cheat sheet',
            'Exit') 1
        try {
            switch ($c) {
                1 { Run-Wizard } 2 { Show-Status } 3 { Get-Build } 4 { Install-BuildFromDownloads }
                5 { $l = @('soft', 'regular', 'semi-strict', 'strict')[(Ask-Choice 'How strict? (stricter = hides more)' @('Soft (shows almost everything)', 'Regular (recommended)', 'Semi-strict', 'Strict (later in the game)') 2) - 1]; Install-Filter $l }
                6 { Start-Game } 7 { Install-Game } 8 { Repair-Game } 9 { Show-Tips }
                10 { return }
            }
        } catch { Say "Something went wrong: $($_.Exception.Message)" 'Red' }
        Pause-Key
    }
}

switch ($Command.ToLower()) {
    'menu'    { Show-Menu }
    'setup'   { Run-Wizard }
    'status'  { Show-Status }
    'build'   { if ($Arg1) { [void](Install-BuildFile $Arg1) } else { Get-Build } }
    'filter'  { Install-Filter $(if ($Arg1) { $Arg1 } else { 'regular' }) }
    'launch'  { Start-Game }
    'install' { Install-Game }
    'verify'  { Repair-Game }
    'tips'    { Show-Tips }
    default   { Say 'Commands: menu | setup | status | build [file] | filter [level] | launch | install | verify | tips' }
}
