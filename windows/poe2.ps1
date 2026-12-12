# poe2-coach for Windows (Steam). Works in Windows PowerShell 5.1 and PowerShell 7.
# Setup wizard: league, build (picker or a friend's link), Build Planner file, loot filter, launch.
# It never touches gameplay (no bots/macros) - that would break GGG's terms of service.
# Keep this file ASCII-only: PowerShell 5.1 misreads non-ASCII in BOM-less scripts.
param([string]$Command = 'menu', [string]$Arg1 = '')

$ErrorActionPreference = 'Stop'
$AppId = '2694490'
$Root = Split-Path -Parent $PSScriptRoot
$GuidesFile = Join-Path $Root 'data\guides.tsv'
$TipsFile = Join-Path $Root 'data\tips.txt'
$LeagueFile = Join-Path $Root 'data\league.txt'
$FilterRepo = 'NeverSinkDev/NeverSink-Filter-for-PoE2'
$IniName = 'poe2_production_Config.ini'
$StateDir = Join-Path $env:APPDATA 'poe2-coach'
$StateFile = Join-Path $StateDir 'build.txt'
$LeagueState = Join-Path $StateDir 'league.txt'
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
        if ([int]::TryParse($a.Trim(), [ref]$n) -and $n -ge 1 -and $n -le $options.Count) { return $n }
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
            foreach ($v in 'SteamPath', 'InstallPath') { if ($p.$v -and (Test-Path -LiteralPath $p.$v)) { return ($p.$v -replace '/', '\') } }
        } catch {}
    }
    foreach ($p in "${env:ProgramFiles(x86)}\Steam", "$env:ProgramFiles\Steam") { if ($p -and (Test-Path -LiteralPath $p)) { return $p } }
    return $null
}
function Get-LibraryDirs {
    $steam = Get-SteamPath
    if (-not $steam) { return @() }
    $dirs = @($steam)
    $vdf = Join-Path $steam 'steamapps\libraryfolders.vdf'
    if (Test-Path -LiteralPath $vdf) {
        foreach ($m in [regex]::Matches([IO.File]::ReadAllText($vdf), '"path"\s+"([^"]+)"')) { $dirs += ($m.Groups[1].Value -replace '\\\\', '\') }
    }
    return @($dirs | Select-Object -Unique)
}
function Get-Manifest {
    foreach ($l in Get-LibraryDirs) {
        $f = Join-Path $l "steamapps\appmanifest_$AppId.acf"
        if (Test-Path -LiteralPath $f) { return $f }
    }
    return $null
}
function Get-AcfValue($file, $key) {
    $m = [regex]::Match([IO.File]::ReadAllText($file), '"' + $key + '"\s+"([^"]*)"')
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
        if ($v) { $v = [Environment]::ExpandEnvironmentVariables($v); if (Test-Path -LiteralPath $v) { return $v } }
    } catch {}
    return Join-Path $env:USERPROFILE 'Downloads'
}
function Test-GameRunning { return [bool](Get-Process -Name 'PathOfExile*' -ErrorAction SilentlyContinue) }

# ---------- actions ----------
function Show-Status {
    Title 'Status'
    $m = Get-Manifest
    if (-not $m) { Say 'Game:      NOT INSTALLED in Steam (menu: Install / update the game)' 'Yellow' }
    else {
        $flags = Get-AcfValue $m 'StateFlags'; $d = Get-AcfValue $m 'BytesDownloaded'; $t = Get-AcfValue $m 'BytesToDownload'
        if ($flags -eq '4') { Say 'Game:      installed and up to date' 'Green' }
        elseif ($t -and ([int64]$t) -gt 0) { Say ("Game:      downloading {0:N0} / {1:N0} GB ({2}%)" -f ([int64]$d / 1GB), ([int64]$t / 1GB), [math]::Floor(100 * [int64]$d / [int64]$t)) 'Yellow' }
        else { Say 'Game:      updating / queued in Steam' 'Yellow' }
    }
    Say ('Running:   ' + $(if (Test-GameRunning) { 'yes' } else { 'no' }))
    $docs = Get-GameDocs
    if (-not (Test-Path -LiteralPath $docs)) { Say 'Settings:  not created yet (launch the game once)' 'Yellow' }
    else {
        $builds = @(Get-ChildItem -LiteralPath (Join-Path $docs 'BuildPlanner') -Filter *.build -ErrorAction SilentlyContinue)
        Say "Builds:    $($builds.Count) Build Planner file(s)"
        foreach ($b in $builds) { Say "             - $($b.Name)" }
        $ini = Join-Path $docs $IniName
        $sel = $null
        if (Test-Path -LiteralPath $ini) { $mm = [regex]::Match([IO.File]::ReadAllText($ini), '(?m)^item_filter=([^\r\n]*)'); if ($mm.Success) { $sel = $mm.Groups[1].Value.Trim() } }
        if (-not $sel) { $sel = '(none selected yet)' } elseif ($sel -notlike '*.filter') { $sel = "online filter you follow on pathofexile2.com ($sel)" }
        Say "Filter:    $sel"
    }
    if (Test-Path -LiteralPath $StateFile) { $b = Get-Content -LiteralPath $StateFile | Where-Object { $_ -like 'Build: *' } | Select-Object -First 1; Say "My build:  $($b -replace '^Build: ', '')" }
    if (Test-Path -LiteralPath $LeagueState) { Say "League:    $(Get-Content -LiteralPath $LeagueState -TotalCount 1)" }
}

function Open-SteamUrl($url) {
    if (-not (Get-SteamPath)) { Say 'Steam does not seem to be installed. Get it from https://store.steampowered.com/about/ first.' 'Red'; return }
    try { Start-Process $url } catch { Say "Could not talk to Steam: $($_.Exception.Message)" 'Red' }
}
function Open-Link($url) {
    try { Start-Process $url } catch { Say "Open this link in your browser: $url" 'Yellow' }
}
function Install-Game { Say 'Asking Steam to install/update Path of Exile 2 (watch the Steam window)...'; Open-SteamUrl "steam://install/$AppId" }
function Repair-Game  { Say 'Asking Steam to verify the game files...'; Open-SteamUrl "steam://validate/$AppId" }
function Start-Game {
    if (Test-GameRunning) { Say 'The game is already running.'; return }
    Say 'Launching Path of Exile 2 through Steam...' 'Green'; Open-SteamUrl "steam://rungameid/$AppId"
}

function Install-Filter([string]$level = 'regular') {
    $map = @{ soft = '0-SOFT'; regular = '1-REGULAR'; 'semi-strict' = '2-SEMI-STRICT'; strict = '3-STRICT'; 'very-strict' = '4-VERY-STRICT' }
    if (-not $map.ContainsKey($level)) { Say "Unknown level '$level'. Use: soft, regular, semi-strict, strict, very-strict" 'Red'; return }
    $docs = Get-GameDocs
    if (-not (Test-Path -LiteralPath $docs)) { New-Item -ItemType Directory -Force -Path $docs | Out-Null }
    $file = "NeverSink's filter 2 - $($map[$level]).filter"
    $url = "https://raw.githubusercontent.com/$FilterRepo/main/" + [Uri]::EscapeDataString($file)
    $dest = Join-Path $docs $file
    $tmp = "$dest.tmp"
    Say "Downloading $file ..."
    try { Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $tmp -TimeoutSec 60 }
    catch { Remove-Item -LiteralPath $tmp -ErrorAction SilentlyContinue; Say 'Download failed. Check your internet connection and try again.' 'Red'; return }
    if ([IO.File]::ReadAllText($tmp).IndexOf('NeverSink') -lt 0) { Remove-Item -LiteralPath $tmp; Say 'The download does not look like a NeverSink filter; skipped.' 'Red'; return }
    Move-Item -Force -LiteralPath $tmp -Destination $dest
    Say 'Loot filter saved to the game folder.' 'Green'
    Select-Filter $file
}

# Best effort: write item_filter= into the game config so it is pre-selected. Game must be closed.
# Keeps the file's original encoding and line endings; backs up the ORIGINAL only once.
function Select-Filter([string]$file) {
    $ini = Join-Path (Get-GameDocs) $IniName
    $manual = "In game: Options > Game > Item Filter > '$($file -replace '\.filter$', '')'."
    if (Test-GameRunning) { Say "The game is running, so pick it yourself. $manual" 'Yellow'; return }
    if (-not (Test-Path -LiteralPath $ini)) { Say "No game settings yet. $manual" 'Yellow'; return }
    $bak = "$ini.bak-poe2coach"
    if (-not (Test-Path -LiteralPath $bak)) { Copy-Item -LiteralPath $ini -Destination $bak }

    $bytes = [IO.File]::ReadAllBytes($ini)
    if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) { $enc = New-Object Text.UTF8Encoding($true) }
    elseif ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) { $enc = New-Object Text.UnicodeEncoding($false, $true) }
    elseif ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFE -and $bytes[1] -eq 0xFF) { $enc = New-Object Text.UnicodeEncoding($true, $true) }
    else { $enc = New-Object Text.UTF8Encoding($false) }
    $text = [IO.File]::ReadAllText($ini)   # strips any BOM
    $nl = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
    $safe = $file.Replace('$', '$$')
    if ($text -match '(?m)^item_filter=') {
        $new = ([regex]'(?m)^item_filter=[^\r\n]*').Replace($text, "item_filter=$safe", 1)
    } elseif ($text -match '(?m)^\[UI\]') {
        $new = ([regex]'(?m)^\[UI\][^\r\n]*').Replace($text, '$0' + $nl + "item_filter=$safe", 1)
    } else { Say "Could not pre-select it automatically. $manual" 'Yellow'; return }
    if ($new -notmatch ('(?m)^item_filter=' + [regex]::Escape($file) + '\r?$')) { Say "Could not pre-select it automatically. $manual" 'Yellow'; return }
    [IO.File]::WriteAllText($ini, $new, $enc)
    Say "Pre-selected it in the game settings (original saved as $IniName.bak-poe2coach)." 'Green'
    Say 'On first launch, check Options > Game > Item Filter shows NeverSink.'
}

# Names of .build entries in a zip, or $null if the zip can't be read (still downloading / corrupt).
function Get-ZipBuildEntries([string]$path) {
    try {
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $zip = [IO.Compression.ZipFile]::OpenRead($path)
        try { return ,@($zip.Entries | Where-Object { $_.Name -like '*.build' } | ForEach-Object { $_.Name }) }   # comma: don't unroll empty/1-item arrays
        finally { $zip.Dispose() }
    } catch { return $null }
}

# Copy only *.build files out of a zip (or a single .build) into BuildPlanner. Returns $true on success.
function Install-BuildFile([string]$path) {
    if (-not (Test-Path -LiteralPath $path)) { Say "File not found: $path" 'Red'; return $false }
    $dest = Join-Path (Get-GameDocs) 'BuildPlanner'
    try {
        New-Item -ItemType Directory -Force -Path $dest | Out-Null
        $installed = @()
        if ($path -like '*.zip') {
            Add-Type -AssemblyName System.IO.Compression.FileSystem
            $zip = [IO.Compression.ZipFile]::OpenRead($path)
            try {
                foreach ($e in $zip.Entries) {
                    if ($e.Name -like '*.build') {
                        [IO.Compression.ZipFileExtensions]::ExtractToFile($e, (Join-Path $dest ([IO.Path]::GetFileName($e.Name))), $true)
                        $installed += $e.Name
                    }
                }
            } finally { $zip.Dispose() }
            if ($installed.Count -eq 0) { Say "$([IO.Path]::GetFileName($path)) has no build files in it. Is it the Build Planner export?" 'Red'; return $false }
        } elseif ($path -like '*.build') {
            Copy-Item -Force -LiteralPath $path -Destination $dest; $installed += [IO.Path]::GetFileName($path)
        } else { Say "That's not a build file (expected .zip or .build): $path" 'Red'; return $false }
    } catch {
        Say "Couldn't install $([IO.Path]::GetFileName($path)): $($_.Exception.Message)" 'Red'; return $false
    }
    Say "Installed $($installed.Count) build file(s):" 'Green'
    foreach ($n in $installed) { Say "  - $n" }
    if ($installed | Where-Object { $_ -like 'SSF*' }) { Say 'Tip: in game pick the one starting with "SSF" unless you plan to trade.' }
    Say 'In game: open the Passive Skill Tree > Build Planner (top-left) > pick the build.'
    return $true
}

function Test-FileReady($f) {
    if ((Test-Path -LiteralPath "$f.crdownload") -or (Test-Path -LiteralPath "$f.part")) { return $false }
    try { $s = [IO.File]::Open($f, 'Open', 'Read', 'None'); $s.Close(); return $true } catch { return $false }
}
function Test-KeyPressed {
    try { if ([Console]::KeyAvailable) { [void][Console]::ReadKey($true); return $true } } catch {}
    return $false
}

# Wait for a new Build Planner zip/.build in Downloads, then install it. Any key stops waiting.
function Wait-ForBuildDownload([int]$timeoutSec = 900) {
    $dl = Get-DownloadsDir
    $start = Get-Date
    $seen = @{}
    Say "Waiting for the download in $dl (up to $([int]($timeoutSec / 60)) minutes). Press any key to stop waiting." 'Yellow'
    while (((Get-Date) - $start).TotalSeconds -lt $timeoutSec) {
        $new = Get-ChildItem -LiteralPath $dl -File -ErrorAction SilentlyContinue |
            Where-Object { ($_.Extension -eq '.zip' -or $_.Extension -eq '.build') -and $_.LastWriteTime -ge $start.AddSeconds(-2) } |
            Sort-Object LastWriteTime -Descending
        foreach ($f in $new) {
            $key = "$($f.FullName)|$($f.LastWriteTime.Ticks)|$($f.Length)"
            if ($seen.ContainsKey($key)) { continue }
            if (-not (Test-FileReady $f.FullName)) { continue }        # browser still writing; retry next pass
            if ($f.Extension -eq '.zip') {
                $entries = Get-ZipBuildEntries $f.FullName
                if ($null -eq $entries) { continue }                    # unreadable for now; retry next pass
                if ($entries.Count -eq 0) { $seen[$key] = $true; continue }   # some other zip; ignore quietly
            }
            if (Install-BuildFile $f.FullName) { return $true }
            $seen[$key] = $true
        }
        for ($i = 0; $i -lt 8; $i++) { if (Test-KeyPressed) { Say 'Stopped waiting.' 'Yellow'; $i = 99; break }; Start-Sleep -Milliseconds 250 }
        if ($i -ge 99) { break }
    }
    Say 'No build download seen. When you have it, use menu option "Install a downloaded build file".' 'Yellow'
    return $false
}

function Install-BuildFromDownloads {
    $dl = Get-DownloadsDir
    $f = @(Get-ChildItem -LiteralPath $dl -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension -eq '.zip' -or $_.Extension -eq '.build' } |
        Sort-Object LastWriteTime -Descending | Select-Object -First 8)
    if ($f.Count -eq 0) { Say "No .zip or .build files in $dl." 'Red'; return }
    $i = Ask-Choice 'Which download is the build file?' ($f | ForEach-Object { "$($_.Name)  ($($_.LastWriteTime))" })
    [void](Install-BuildFile $f[$i - 1].FullName)
}

function Get-Guides { return @(Import-Csv -LiteralPath $GuidesFile -Delimiter "`t") }

function Choose-Build {
    Title 'Pick your class'
    Say 'Three quick questions. Just press Enter for the easiest options.'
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
        $labels = @($guides | ForEach-Object { "{0} / {1} - {2} [{3}]" -f $_.class, $_.ascendancy, $_.build, $_.ease })
        $pick = $guides[(Ask-Choice 'All builds:' $labels 1) - 1]
    }
}

function Save-State($build, $class, $asc, $url) {
    New-Item -ItemType Directory -Force -Path $StateDir | Out-Null
    @("Build: $build", "Class: $class -> ascendancy $asc", "Guide: $url", "Chosen: $(Get-Date -Format 'yyyy-MM-dd')") | Set-Content -LiteralPath $StateFile
}

function Get-BuildFile([string]$url, [string]$hint = '') {
    Title 'Get the build guide into the game'
    Say '1. Your browser will open the guide.'
    Say '2. On the page, find "Build Planner Export" (usually on the right) and click download.'
    Say '3. Come back here - it installs automatically.'
    Pause-Key
    Open-Link $url
    if (-not (Wait-ForBuildDownload)) { Say "(If the page is gone, browse https://mobalytics.gg/poe-2/builds for a '1.0' $hint build.)" 'DarkGray' }
}

function Get-Build {
    $g = Choose-Build
    if (-not $g) { return }
    Save-State $g.build $g.class $g.ascendancy $g.url
    Get-BuildFile $g.url $g.ascendancy
}

function Get-FriendBuild {
    Title 'Use a build from a friend'
    Say 'Paste the guide link they sent (Mobalytics, Maxroll, poe.ninja...), or the path to a downloaded .zip/.build file.'
    $x = Read-Host '>'
    if ($null -eq $x) { return }
    $x = $x.Trim().Trim('"')
    if ($x -like 'file:///*') { $x = [Uri]::UnescapeDataString($x.Substring(8)) -replace '/', '\' }
    if (-not $x) { Say 'Nothing entered.' 'Yellow'; return }
    if (Test-Path -LiteralPath $x -PathType Leaf) { [void](Install-BuildFile $x); return }
    if ($x -notmatch '^https?://') { Say "That's neither a web link nor a file I can find." 'Red'; return }
    Save-State "Friend's build" '(see guide)' '(see guide)' $x
    Get-BuildFile $x
}

function Choose-League {
    $league = 'the current league'
    if (Test-Path -LiteralPath $LeagueFile) { $l = Get-Content -LiteralPath $LeagueFile -TotalCount 1; if ($l) { $league = $l.Trim() } }
    Title 'Which league?'
    Say "Path of Exile 2 has several 'leagues' (game modes). For playing with friends:"
    Say "  - Pick: $league  (the normal one)"
    Say "  - NOT Hardcore: if your character dies, it's gone for good."
    Say "  - NOT Solo Self-Found (SSF): those characters can't join a party."
    Say 'Everyone in the group must be in the same league.'
    $c = Ask-Choice "Is your group playing $league?" @('Yes / I will use that', "Not sure - I'll ask them first", "They're in a different league") 1
    New-Item -ItemType Directory -Force -Path $StateDir | Out-Null
    switch ($c) {
        1 { Set-Content -LiteralPath $LeagueState $league; Say "Make your character in: $league" 'Green' }
        2 { Set-Content -LiteralPath $LeagueState "$league (ask your group to confirm)"; Say "Ask your group before making a character - you can't move it to another league later." 'Yellow' }
        3 { $l = Read-Host "Type the league name they're using"; if ($l) { Set-Content -LiteralPath $LeagueState $l.Trim(); Say "Make your character in: $($l.Trim())" 'Green' } }
    }
}

function Show-Tips {
    Title 'Cheat sheet'
    Get-Content -LiteralPath $TipsFile | ForEach-Object { Write-Host $_ }
    if (Test-Path -LiteralPath $LeagueState) { Say "Your league: $(Get-Content -LiteralPath $LeagueState -TotalCount 1)" 'Green' }
}

function Run-Wizard {
    Title 'Path of Exile 2 - easy setup'
    Say 'This sets up everything so you can just play. About 5 minutes.'
    if (-not (Get-Manifest)) {
        Say "Path of Exile 2 isn't installed in Steam yet." 'Yellow'
        if (Ask-YesNo 'Open Steam to install it now? (setup continues while it downloads)') { Install-Game }
    } else { Show-Status }

    Choose-League

    if ((Test-Path -LiteralPath $StateFile) -and -not (Ask-YesNo "`nYou already picked a build. Pick a different one?" $false)) {
        Say 'Keeping your current build.'
    } else {
        $src = Ask-Choice "Where's your build coming from?" @('Help me pick one (recommended)', 'A friend sent me a link') 1
        if ($src -eq 1) { Get-Build } else { Get-FriendBuild }
    }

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
            'Use a build link from a friend',
            'Install a downloaded build file',
            'Install / update loot filter',
            'Which league should I play?',
            'Launch the game',
            'Install / update the game (Steam)',
            'Repair game files (Steam verify)',
            'In-game cheat sheet',
            'Exit') 1
        if ($c -eq 12) { return }
        try {
            switch ($c) {
                1 { Run-Wizard }
                2 { Show-Status }
                3 { Get-Build }
                4 { Get-FriendBuild }
                5 { Install-BuildFromDownloads }
                6 {
                    $l = @('soft', 'regular', 'semi-strict', 'strict')[(Ask-Choice 'How strict? (stricter = hides more)' @('Soft (shows almost everything)', 'Regular (recommended)', 'Semi-strict', 'Strict (later in the game)') 2) - 1]
                    Install-Filter $l
                }
                7 { Choose-League }
                8 { Start-Game }
                9 { Install-Game }
                10 { Repair-Game }
                11 { Show-Tips }
            }
        } catch { Say "Something went wrong: $($_.Exception.Message)" 'Red' }
        Pause-Key
    }
}

try {
    switch ($Command.ToLower()) {
        'menu'    { Show-Menu }
        'setup'   { Run-Wizard }
        'status'  { Show-Status }
        'league'  { Choose-League }
        'build'   { if ($Arg1) { [void](Install-BuildFile $Arg1) } else { Get-Build } }
        'friend'  { Get-FriendBuild }
        'filter'  { Install-Filter $(if ($Arg1) { $Arg1 } else { 'regular' }) }
        'launch'  { Start-Game }
        'install' { Install-Game }
        'verify'  { Repair-Game }
        'tips'    { Show-Tips }
        default   { Say 'Commands: menu | setup | status | league | build [file] | friend | filter [level] | launch | install | verify | tips' }
    }
} catch {
    Say "Something went wrong: $($_.Exception.Message)" 'Red'
    exit 1
}
