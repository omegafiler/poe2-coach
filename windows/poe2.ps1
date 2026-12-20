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
    if ($env:POE2_STEAM) {
        $ok = $false; try { $ok = Test-Path -LiteralPath ($env:POE2_STEAM.TrimEnd('\', '/') + '\steamapps') } catch {}
        if ($ok) { return ($env:POE2_STEAM -replace '/', '\') }
        if (-not $script:SteamWarned) { $script:SteamWarned = $true; Say "POE2_STEAM ($env:POE2_STEAM) isn't a Steam folder (no steamapps inside) - ignoring it." 'Yellow' }
    }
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
        # FOLDERID_Downloads. Follows a moved Downloads folder (OneDrive, another drive).
        $v = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders' -ErrorAction Stop).'{374DE290-123F-4565-9164-39C4925E467B}'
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

# Best effort: pre-select the filter in the game config (game must be closed).
function Select-Filter([string]$file) {
    $manual = "In game: Options > Game > Item Filter > '$($file -replace '\.filter$', '')'."
    if (Test-GameRunning) { Say "The game is running, so pick it yourself. $manual" 'Yellow'; return }
    if (-not (Get-IniPath)) { Say "No game settings yet. $manual" 'Yellow'; return }
    if (Set-IniValue 'UI' 'item_filter' $file) {
        Say "Pre-selected it in the game settings (original saved as $IniName.bak-poe2coach)." 'Green'
        Say 'On first launch, check Options > Game > Item Filter shows NeverSink.'
    } else { Say "Couldn't pre-select it automatically. $manual" 'Yellow' }
}

# Names of .build entries in a zip, or $null if the zip can't be read (still downloading / corrupt).
# A real build file in a zip: *.build, but not Mac metadata (__MACOSX folder, ._name files).
function Test-BuildEntry($e) { return ($e.Name -like '*.build' -and $e.Name -notlike '._*' -and $e.FullName -notmatch '(^|[\\/])__MACOSX[\\/]') }
function Get-ZipBuildEntries([string]$path) {
    try {
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $zip = [IO.Compression.ZipFile]::OpenRead($path)
        try { return ,@($zip.Entries | Where-Object { Test-BuildEntry $_ } | ForEach-Object { $_.Name }) }   # comma: don't unroll empty/1-item arrays
        finally { $zip.Dispose() }
    } catch { return $null }
}

# Copy only *.build files out of a zip (or a single .build) into BuildPlanner. Returns $true on success.
function Get-SafeFileName([string]$n) {
    foreach ($c in [IO.Path]::GetInvalidFileNameChars()) { $n = $n.Replace([string]$c, '_') }
    return $n
}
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
                # Same-named files from different folders get "Folder - Sub - " added; any clash left gets " (2)". Names end in .build.
                $entries = @($zip.Entries | Where-Object { Test-BuildEntry $_ } | Sort-Object FullName)
                $cnt = @{}; foreach ($e in $entries) { $cnt[$e.Name] = 1 + [int]$cnt[$e.Name] }   # hashtable keys ignore case
                $used = @{}
                foreach ($e in $entries) {
                    $target = [IO.Path]::GetFileNameWithoutExtension($e.Name) + '.build'
                    $rel = $e.FullName -replace '\\', '/'
                    if ($cnt[$e.Name] -gt 1 -and $rel.Contains('/')) { $target = ($rel.Substring(0, $rel.LastIndexOf('/')) -replace '/', ' - ') + ' - ' + $target }
                    $target = Get-SafeFileName $target
                    $name = $target; $k = 2
                    while ($used.ContainsKey($name)) { $name = $target.Substring(0, $target.Length - 6) + " ($k).build"; $k++ }
                    $used[$name] = $true
                    [IO.Compression.ZipFileExtensions]::ExtractToFile($e, (Join-Path $dest $name), $true)
                    $installed += $name
                }
            } finally { $zip.Dispose() }
            if ($installed.Count -eq 0) { Say "$([IO.Path]::GetFileName($path)) has no build files in it. Is it the Build Planner export?" 'Red'; return $false }
        } elseif ($path -like '*.build') {
            $name = Get-SafeFileName ([IO.Path]::GetFileNameWithoutExtension($path) + '.build')
            Copy-Item -Force -LiteralPath $path -Destination (Join-Path $dest $name); $installed += $name
        } else { Say "That's not a build file (expected .zip or .build): $path" 'Red'; return $false }
    } catch {
        Say "Couldn't install $([IO.Path]::GetFileName($path)): $($_.Exception.Message)" 'Red'; return $false
    }
    Say "Installed $($installed.Count) build file(s):" 'Green'
    foreach ($n in $installed) { Say "  - $n" }
    if ($installed | Where-Object { $_ -cmatch '(^|[^a-zA-Z])SSF([^a-zA-Z]|$)' }) { Say 'Tip: in game pick the one with "SSF" in its name unless you plan to trade.' }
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

# Guide link saved for the chosen build (Save-State), or $null.
function Get-SavedGuideUrl {
    if (-not (Test-Path -LiteralPath $StateFile)) { return $null }
    $g = Get-Content -LiteralPath $StateFile | Where-Object { $_ -like 'Guide: *' } | Select-Object -First 1
    if ($g) { $u = $g.Substring(7).Trim(); if ($u -match '^https?://') { return $u } }
    return $null
}
# No build download yet: open the saved build's guide page (Build Planner Export is there) and wait for the zip.
function Get-BuildFromGuidePage {
    $url = Get-SavedGuideUrl
    if ($url) { Get-BuildFile $url; return }
    Say 'No build chosen yet, so there is no guide page to open. Use "Pick / change my build" or "Use a build link from a friend".' 'Yellow'
}

function Install-BuildFromDownloads {
    $dl = Get-DownloadsDir
    $f = @(Get-ChildItem -LiteralPath $dl -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension -eq '.zip' -or $_.Extension -eq '.build' } |
        Sort-Object LastWriteTime -Descending | Select-Object -First 8)
    if ($f.Count -eq 0) {
        Say "No .zip or .build files in $dl." 'Yellow'
        Get-BuildFromGuidePage
        return
    }
    $labels = @($f | ForEach-Object { "$($_.Name)  ($($_.LastWriteTime))" }) + "Not here - open my build's page to download it"
    $i = Ask-Choice 'Which download is the build file?' $labels
    if ($i -gt $f.Count) { Get-BuildFromGuidePage; return }
    [void](Install-BuildFile $f[$i - 1].FullName)
}

# ---------- settings file helpers ----------
$MetaFile = Join-Path $Root 'data\meta.txt'
$TroubleFile = Join-Path $Root 'data\troubleshoot.txt'
$LogPatFile = Join-Path $Root 'data\logpatterns.tsv'
$OsTag = 'windows'

function Get-Meta([string]$key) {
    if (-not (Test-Path -LiteralPath $MetaFile)) { return $null }
    foreach ($l in Get-Content -LiteralPath $MetaFile) { if ($l -like "$key=*") { return $l.Substring($key.Length + 1).Trim() } }
    return $null
}
function Get-RepoSlug { $r = Get-Meta 'repo'; if ($r) { return $r } else { return 'omegafiler/poe2-coach' } }
function Get-IniPath { $p = Join-Path (Get-GameDocs) $IniName; if (Test-Path -LiteralPath $p) { return $p } else { return $null } }
function Get-IniValue([string]$key) {
    $ini = Get-IniPath
    if (-not $ini) { return $null }
    $m = [regex]::Match([IO.File]::ReadAllText($ini), '(?m)^' + [regex]::Escape($key) + '=([^\r\n]*)')
    if ($m.Success) { return $m.Groups[1].Value.Trim() } else { return $null }
}

# Set KEY=VALUE (replace if present, else insert after [SECTION]). Keeps encoding/line endings; backs up the
# ORIGINAL once. Returns $true only if the change is verified.
function Set-IniValue([string]$section, [string]$key, [string]$value) {
    $ini = Get-IniPath
    if (-not $ini) { Say 'No game settings file yet (launch the game once).' 'Yellow'; return $false }
    if (Test-GameRunning) { Say 'Close the game first, then try again.' 'Yellow'; return $false }
    $bak = "$ini.bak-poe2coach"
    if (-not (Test-Path -LiteralPath $bak)) { Copy-Item -LiteralPath $ini -Destination $bak }
    $bytes = [IO.File]::ReadAllBytes($ini)
    if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) { $enc = New-Object Text.UTF8Encoding($true) }
    elseif ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) { $enc = New-Object Text.UnicodeEncoding($false, $true) }
    elseif ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFE -and $bytes[1] -eq 0xFF) { $enc = New-Object Text.UnicodeEncoding($true, $true) }
    else { $enc = New-Object Text.UTF8Encoding($false) }
    $text = [IO.File]::ReadAllText($ini)
    $nl = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
    $safe = $value.Replace('$', '$$')
    $k = [regex]::Escape($key)
    if ($text -match ('(?m)^' + $k + '=')) {
        $new = ([regex]('(?m)^' + $k + '=[^\r\n]*')).Replace($text, "$key=$safe", 1)
    } elseif ($text -match ('(?m)^\[' + [regex]::Escape($section) + '\]')) {
        $new = ([regex]('(?m)^\[' + [regex]::Escape($section) + '\][^\r\n]*')).Replace($text, '$0' + $nl + "$key=$safe", 1)
    } else { return $false }
    if ($new -notmatch ('(?m)^' + $k + '=' + [regex]::Escape($value) + '\r?$')) { return $false }
    [IO.File]::WriteAllText($ini, $new, $enc)
    return $true
}

function Get-GameDir {
    $m = Get-Manifest
    if (-not $m) { return $null }
    $inst = Get-AcfValue $m 'installdir'
    if (-not $inst) { return $null }
    $d = Join-Path (Join-Path (Split-Path -Parent $m) 'common') $inst
    if (Test-Path -LiteralPath $d) { return $d } else { return $null }
}
# The game keeps caches under AppData\Local and/or AppData\Roaming, so check both.
function Get-AppDataDirs {
    if ($env:POE2_APPDATA) { return @($env:POE2_APPDATA) }
    return @((Join-Path $env:LOCALAPPDATA 'Path of Exile 2'), (Join-Path $env:APPDATA 'Path of Exile 2'))
}
function Format-Size([double]$bytes) {
    if ($bytes -ge 1GB) { return '{0:N1} GB' -f ($bytes / 1GB) }
    if ($bytes -ge 1MB) { return '{0:N0} MB' -f ($bytes / 1MB) }
    return '{0:N0} KB' -f ($bytes / 1KB)
}

# ---------- one-click fixes ----------
function Clear-ShaderCache {
    if (Test-GameRunning) { Say 'Close the game first, then try again.' 'Yellow'; return }
    $dirs = @()
    $size = 0
    foreach ($a in Get-AppDataDirs) {
        foreach ($n in 'ShaderCacheVulkan', 'ShaderCacheD3D12', 'ShaderCacheD3D11', 'ShaderCache', 'Shaders', 'Pipelines') {
            $d = Join-Path $a $n
            if (Test-Path -LiteralPath $d) {
                $dirs += $d
                $s = (Get-ChildItem -LiteralPath $d -Recurse -File -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum
                if ($s) { $size += $s }
            }
        }
    }
    if ($dirs.Count -eq 0) { Say 'The shader cache is already empty.' 'Green'; return }
    Say "This deletes the game's shader cache ($(Format-Size $size)). The game rebuilds it; the first load will be slower."
    if (-not (Ask-YesNo 'Clear it now?')) { return }
    $failed = $false
    foreach ($d in $dirs) { try { Remove-Item -LiteralPath $d -Recurse -Force } catch { $failed = $true } }
    if ($failed) { Say 'Some files were in use and could not be deleted. Restart the PC and try again.' 'Yellow' } else { Say 'Shader cache cleared.' 'Green' }
}

function Switch-Renderer {
    if (-not (Get-IniPath)) { Say 'No game settings yet - launch the game once first.' 'Yellow'; return }
    $cur = Get-IniValue 'renderer_type'
    if (-not $cur) { $cur = '(game default)' }
    Say "Current graphics mode: $cur"
    $def = if ($cur -eq 'Vulkan') { 2 } else { 1 }
    $c = Ask-Choice 'Switch to which graphics mode?' @('Vulkan', 'DirectX 12', 'DirectX 11 (oldest, most compatible)', 'Cancel') $def
    if ($c -gt 3) { return }
    $val = @('Vulkan', 'DirectX12', 'DirectX11')[$c - 1]
    if (Set-IniValue 'DISPLAY' 'renderer_type' $val) { Say "Graphics mode set to $val. Start the game to try it (original settings saved as $IniName.bak-poe2coach)." 'Green' }
    else { Say "Couldn't change it automatically. In game: Options > Graphics > Renderer." 'Yellow' }
}

function Reset-GameSettings {
    $ini = Get-IniPath
    if (-not $ini) { Say 'There are no saved settings to reset.' 'Green'; return }
    if (Test-GameRunning) { Say 'Close the game first, then try again.' 'Yellow'; return }
    Say 'This resets ALL game settings - graphics, sound, AND keybinds - to defaults.' 'Yellow'
    if (-not (Ask-YesNo 'Are you sure?' $false)) { return }
    $keep = "$ini.reset-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
    Move-Item -LiteralPath $ini -Destination $keep
    Say "Settings reset. Your old settings are saved as $([IO.Path]::GetFileName($keep)) - rename it back to undo." 'Green'
}

function Test-Network {
    $bad = $false; $srv = $false
    foreach ($u in 'https://www.pathofexile.com/', 'https://pathofexile2.com/', 'https://store.steampowered.com/') {
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $code = 0
        try { $r = Invoke-WebRequest -UseBasicParsing -Uri $u -Method Head -TimeoutSec 10; $code = [int]$r.StatusCode }
        catch {
            # Some sites refuse HEAD (4xx); any HTTP answer still means we reached them.
            if ($_.Exception.Response) { try { $code = [int]$_.Exception.Response.StatusCode } catch { $code = -1 } }
        }
        if ($code -eq 0) { Say "  $u - no response" 'Red'; $bad = $true }
        elseif ($code -ge 500) { Say "  $u - reached, but the server has a problem (HTTP $code) - maybe maintenance" 'Yellow'; $srv = $true }
        elseif ($code -lt 0) { Say ("  {0} - OK (reached, {1} ms)" -f $u, $sw.ElapsedMilliseconds) }
        else { Say ("  {0} - OK (HTTP {1}, {2} ms)" -f $u, $code, $sw.ElapsedMilliseconds) }
    }
    if ($srv) { Say "A server answered with an error: check the game's status/news page for maintenance." 'Yellow' }
    if ($bad) { Say "Some sites didn't answer: check your internet connection, router, or VPN." 'Yellow' }
    elseif ($srv) { Say "Your connection works; the problem is on the game's side." 'Green' }
    else { Say 'Internet looks fine. If the game still lags, try a different Gateway at the login screen.' 'Green' }
}

function Invoke-FixAction([string]$action) {
    switch ($action) {
        'verify' { Repair-Game }
        'clear-shaders' { Clear-ShaderCache }
        'renderer' { Switch-Renderer }
        'reset-settings' { Reset-GameSettings }
        'filter' { Install-Filter 'regular' }
        'build-install' { Install-BuildFromDownloads }
        'league' { Choose-League }
        'network' { Test-Network }
        'status' { Show-Status }
        'diagnose' { Invoke-Doctor }
        default { Say "(unknown fix: $action)" 'DarkGray' }
    }
}

function Get-TroubleIssues {
    $list = @()
    if (-not (Test-Path -LiteralPath $TroubleFile)) { return $list }
    foreach ($l in Get-Content -LiteralPath $TroubleFile) {
        $m = [regex]::Match($l, '^== ([a-z0-9-]+) \| (.*)$')
        if ($m.Success) { $list += [pscustomobject]@{ Id = $m.Groups[1].Value; Title = $m.Groups[2].Value } }
    }
    return $list
}

function Show-Fix([string]$id) {
    $in = $false
    $fixes = @()
    foreach ($l in Get-Content -LiteralPath $TroubleFile) {
        $m = [regex]::Match($l, '^== ([a-z0-9-]+) \| (.*)$')
        if ($m.Success) {
            if ($m.Groups[1].Value -eq $id) { $in = $true; Title $m.Groups[2].Value; continue }
            if ($in) { break }
            continue
        }
        if (-not $in -or $l -eq '' -or $l.StartsWith('#')) { continue }
        if ($l.StartsWith('!fix ')) { $fixes += $l.Substring(5); continue }
        if ($l.StartsWith('[windows] ')) { Say $l.Substring(10); continue }
        if ($l.StartsWith('[linux] ')) { continue }
        Say $l
    }
    foreach ($f in $fixes) {
        $parts = $f -split '\|', 2
        Write-Host ''
        if (Ask-YesNo $parts[1].Trim()) { Invoke-FixAction $parts[0].Trim() }
    }
}

function Invoke-FixMenu {
    $issues = @(Get-TroubleIssues)
    if ($issues.Count -eq 0) { Say 'Troubleshooting guide is missing (data\troubleshoot.txt).' 'Red'; return }
    Title 'Fix a problem'
    $labels = @($issues | ForEach-Object { $_.Title }) + @('Something else - run diagnostics')
    $c = Ask-Choice "What's going wrong?" $labels 1
    if ($c -gt $issues.Count) { Invoke-Doctor; return }
    Show-Fix $issues[$c - 1].Id
}

# ---------- diagnostics ----------
$script:Report = New-Object System.Collections.Generic.List[string]
function Rep([string]$level, [string]$text) {
    switch ($level) {
        'ok' { $tag = '[ OK ]'; $color = 'Green' }
        'warn' { $tag = '[WARN]'; $color = 'Yellow' }
        'bad' { $tag = '[FAIL]'; $color = 'Red' }
        default { $tag = '[INFO]'; $color = 'Gray' }
    }
    Write-Host "$tag $text" -ForegroundColor $color
    $script:Report.Add("$tag $text")
}

# Last ~30 MB of Client.txt, trimmed to the most recent 3 game sessions.
function Get-RecentLog {
    $g = Get-GameDir
    if (-not $g) { return $null }
    $log = Join-Path $g 'logs\Client.txt'
    if (-not (Test-Path -LiteralPath $log)) { return $null }
    $fs = [IO.File]::Open($log, 'Open', 'Read', 'ReadWrite')
    try {
        $max = 30MB
        if ($fs.Length -gt $max) { [void]$fs.Seek(-$max, 'End') }
        $sr = New-Object IO.StreamReader($fs)
        $text = $sr.ReadToEnd()
    } finally { $fs.Dispose() }
    $marks = [regex]::Matches($text, '\*\*\*\*\* LOG FILE OPENING \*\*\*\*\*')
    if ($marks.Count -gt 3) { $text = $text.Substring($marks[$marks.Count - 3].Index) }
    return $text
}

function Get-IssueTitle([string]$id) {
    foreach ($i in Get-TroubleIssues) { if ($i.Id -eq $id) { return $i.Title } }
    return $id
}

function Invoke-LogScan {
    $text = $null
    try { $text = Get-RecentLog } catch { Rep 'info' "Couldn't read the game log: $($_.Exception.Message)"; return }
    if ($null -eq $text) { Rep 'info' "No game log yet (the game hasn't run)."; return }
    try { $patterns = @(Import-Csv -LiteralPath $LogPatFile -Delimiter "`t") }
    catch { Rep 'info' 'Log check skipped (data\logpatterns.tsv is missing - re-download the tool).'; return }
    $lines = $text -split "`n"
    $found = $false
    foreach ($p in $patterns) {
        # Count matching LINES, same as the Linux tool.
        try { $n = @($lines -cmatch $p.pattern).Count } catch { continue }   # case-sensitive, like grep
        if ($n -eq 0) { continue }
        $found = $true
        $where = "-> menu: Fix a problem > $(Get-IssueTitle $p.issue)"
        switch ($p.level) {
            'error' { Rep 'bad' "Game log: $($p.message) (seen $n time(s) in recent sessions) $where" }
            'warn' { Rep 'warn' "Game log: $($p.message) (seen $n time(s)) $where" }
            default { Rep 'info' "Game log: $($p.message)" }
        }
    }
    if (-not $found) { Rep 'ok' 'Game log: no known problems in the last few sessions.' }
}

function Invoke-Doctor {
    $script:Report.Clear()
    Title 'Diagnostics'
    $ver = Get-Meta 'version'; $verified = Get-Meta 'data_verified'
    Rep 'info' "poe2-coach $ver - build list checked for patch $(Get-Meta 'game_patch') on $verified"
    try { $age = ((Get-Date) - [datetime]::ParseExact($verified, 'yyyy-MM-dd', $null)).Days; if ($age -gt 45) { Rep 'warn' "The build list is $age days old - use 'Update this tool' to get the newest." } } catch {}
    try {
        $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
        Rep 'info' "System: $($os.Caption) ($($os.Version)), PowerShell $($PSVersionTable.PSVersion)"
    } catch { Rep 'info' "System: Windows, PowerShell $($PSVersionTable.PSVersion)" }

    $steam = Get-SteamPath
    if ($steam) { Rep 'ok' "Steam: found ($steam)" } else { Rep 'bad' 'Steam: not found. Install Steam first.' }
    $m = Get-Manifest
    if ($m) {
        if ((Get-AcfValue $m 'StateFlags') -eq '4') { Rep 'ok' "Game: installed and up to date (Steam build $(Get-AcfValue $m 'buildid'))" }
        else { Rep 'warn' 'Game: update in progress or queued - let Steam finish.' }
        try {
            $drive = New-Object IO.DriveInfo ([IO.Path]::GetPathRoot($m))
            if ($drive.AvailableFreeSpace -lt 30GB) { Rep 'warn' "Disk: only $(Format-Size $drive.AvailableFreeSpace) free on $($drive.Name) (patches need ~30 GB)." }
            else { Rep 'ok' "Disk: $(Format-Size $drive.AvailableFreeSpace) free on $($drive.Name)" }
        } catch {}
    } else { Rep 'bad' 'Game: not installed in Steam (menu: Install, update or repair the game).' }

    try {
        $cs = Get-CimInstance Win32_ComputerSystem -ErrorAction Stop
        if ($cs.TotalPhysicalMemory -lt 15GB) { Rep 'warn' "RAM: $(Format-Size $cs.TotalPhysicalMemory) - the game wants 16 GB; close browsers/Discord while playing." }
        else { Rep 'ok' "RAM: $(Format-Size $cs.TotalPhysicalMemory)" }
    } catch {}
    try {
        foreach ($g in Get-CimInstance Win32_VideoController -ErrorAction Stop) {
            if ($g.Name -match 'Basic Display|Remote|Virtual') { continue }
            $line = "GPU: $($g.Name), driver $($g.DriverVersion)"
            if ($g.DriverDate) {
                $days = ((Get-Date) - $g.DriverDate).Days
                if ($days -gt 180) { Rep 'warn' "$line - driver is $days days old; updating it fixes many crashes." } else { Rep 'ok' "$line ($days days old)" }
            } else { Rep 'info' $line }
        }
    } catch {}

    $docs = Get-GameDocs
    if (Test-Path -LiteralPath $docs) {
        $r = Get-IniValue 'renderer_type'; $im = Get-IniValue 'user_input_mode'
        Rep 'info' "Graphics mode: $(if ($r) { $r } else { 'default' })   Input mode: $(if ($im) { $im } else { 'default' })"
        $builds = @(Get-ChildItem -LiteralPath (Join-Path $docs 'BuildPlanner') -Filter *.build -ErrorAction SilentlyContinue)
        $badB = $false
        foreach ($b in $builds) {
            try { [void](Get-Content -LiteralPath $b.FullName -Raw -Encoding UTF8 | ConvertFrom-Json) } catch { $badB = $true; Rep 'bad' "Build file is damaged: $($b.Name) - re-download it." }
        }
        if ($builds.Count -eq 0) { Rep 'warn' 'Builds: none installed (menu: Pick / change my build).' } elseif (-not $badB) { Rep 'ok' "Builds: $($builds.Count) Build Planner file(s), all readable" }
        $sel = Get-IniValue 'item_filter'
        if (-not $sel) { Rep 'warn' 'Loot filter: none selected (menu: Install / update loot filter).' }
        elseif ($sel -like '*.filter') { if (Test-Path -LiteralPath (Join-Path $docs $sel)) { Rep 'ok' "Loot filter: $sel" } else { Rep 'bad' "Loot filter '$sel' is selected but the file is missing - reinstall it." } }
        else { Rep 'ok' "Loot filter: online filter you follow ($sel)" }
    } else { Rep 'warn' 'Game settings folder not created yet - launch the game once.' }
    if (Test-Path -LiteralPath $LeagueState) { Rep 'info' "League: $(Get-Content -LiteralPath $LeagueState -TotalCount 1)" }
    if (Test-GameRunning) { Rep 'info' 'The game is running right now.' }

    Invoke-LogScan

    try { [void](Invoke-WebRequest -UseBasicParsing -Uri 'https://www.pathofexile.com/' -Method Head -TimeoutSec 8); Rep 'ok' 'Internet: can reach pathofexile.com' }
    catch { if ($_.Exception.Response) { Rep 'ok' 'Internet: can reach pathofexile.com' } else { Rep 'warn' "Internet: couldn't reach pathofexile.com (offline, blocked, or the site is down)." } }

    $desk = [Environment]::GetFolderPath('Desktop')
    if (-not $desk -or -not (Test-Path -LiteralPath $desk)) { $desk = $env:USERPROFILE }
    $out = Join-Path $desk 'poe2-diagnostics.txt'
    $lines = @("PoE2 diagnostics - $(Get-Date -Format 'yyyy-MM-dd HH:mm')") + $script:Report
    # Remove the profile folder in any case and with either slash style. Never replace the bare username:
    # it can be a short, common string.
    $prof = ([regex]::Escape($env:USERPROFILE) -replace '\\\\', '[\\/]') + '(?=[\\/]|$|\s|\))'
    $scrubbed = $lines | ForEach-Object { [regex]::Replace($_, $prof, '%USERPROFILE%', 'IgnoreCase') }
    try {
        $scrubbed | Set-Content -LiteralPath $out -Encoding UTF8
        Write-Host ''
        Say "Report saved: $out" 'Green'
        Say 'Send that file to a friend (or paste it to Claude) if you need help. Personal folder names are removed.'
    } catch { Say "Couldn't save the report: $($_.Exception.Message)" 'Yellow' }
}

# ---------- updates for this tool ----------
function Get-RemoteVersion([int]$timeout = 8) {
    try {
        $t = (Invoke-WebRequest -UseBasicParsing -Uri "https://raw.githubusercontent.com/$(Get-RepoSlug)/main/data/meta.txt" -TimeoutSec $timeout).Content
        $m = [regex]::Match($t, '(?m)^version=([^\r\n]+)')
        if ($m.Success) { return $m.Groups[1].Value.Trim() }
    } catch {}
    return $null
}
function Test-VersionNewer([string]$a, [string]$b) {
    try { return ([version]$a) -gt ([version]$b) } catch { return $false }
}

function Update-Tool {
    Title 'Update this tool'
    $rv = Get-RemoteVersion
    if (-not $rv) { Say "Couldn't reach GitHub to check for updates. Try again later." 'Yellow'; return }
    $lv = Get-Meta 'version'
    if (-not $lv) { Say "Can't tell which version you have (data\meta.txt is missing) - re-download from https://github.com/$(Get-RepoSlug)" 'Yellow'; return }
    if (-not (Test-VersionNewer $rv $lv)) { Say "You have the latest version ($lv)." 'Green'; return }
    Say "A newer version is available: $rv (you have $lv)."
    if ($rv -notmatch '^\d+(\.\d+)+$') { Say 'Unexpected version string from GitHub; not updating.' 'Red'; return }
    if (-not (Ask-YesNo 'Download and install it now?')) { return }
    $tmp = Join-Path $env:TEMP ('poe2-coach-update-' + [guid]::NewGuid().ToString('N'))
    try {
        New-Item -ItemType Directory -Force -Path $tmp | Out-Null
        $zip = Join-Path $tmp 'update.zip'
        try { Invoke-WebRequest -UseBasicParsing -Uri "https://github.com/$(Get-RepoSlug)/archive/refs/tags/v$rv.zip" -OutFile $zip -TimeoutSec 120 }
        catch {
            if ($_.Exception.Response -and [int]$_.Exception.Response.StatusCode -eq 404) { throw "version $rv isn't published as a release yet - try again later" }
            throw
        }
        Expand-Archive -LiteralPath $zip -DestinationPath (Join-Path $tmp 'new') -Force
        $src = Get-ChildItem -LiteralPath (Join-Path $tmp 'new') -Directory | Select-Object -First 1
        if (-not $src -or -not (Test-Path -LiteralPath (Join-Path $src.FullName 'windows\poe2.ps1')) -or -not (Test-Path -LiteralPath (Join-Path $src.FullName 'data\meta.txt'))) { throw 'the download did not look right' }
        if (-not (Select-String -LiteralPath (Join-Path $src.FullName 'data\meta.txt') -Pattern "^version=$([regex]::Escape($rv))\s*$" -Quiet)) { throw "the download is not version $rv" }
        # Back up what we're about to replace, then copy; the script folder goes last. Roll back on any error.
        $bak = Join-Path $tmp 'backup'
        New-Item -ItemType Directory -Force -Path $bak | Out-Null
        $items = @(Get-ChildItem -LiteralPath $src.FullName | Sort-Object { $_.Name -eq 'windows' })
        foreach ($i in $items) { $cur = Join-Path $Root $i.Name; if (Test-Path -LiteralPath $cur) { Copy-Item -LiteralPath $cur -Destination $bak -Recurse -Force } }
        try {
            foreach ($i in $items) { Copy-Item -LiteralPath $i.FullName -Destination $Root -Recurse -Force }
        } catch {
            $why = $_.Exception.Message
            $restored = $true
            foreach ($b in Get-ChildItem -LiteralPath $bak) {
                try { Copy-Item -LiteralPath $b.FullName -Destination $Root -Recurse -Force } catch { $restored = $false }
            }
            if ($restored) { throw "could not replace files ($why); your old version was restored" }
            throw "could not replace files ($why) and the old version could not be fully restored - please re-download the tool"
        }
        Say "Updated to $rv. Close this window and start the tool again." 'Green'
    } catch {
        Say "Update failed: $($_.Exception.Message). You can download it manually from https://github.com/$(Get-RepoSlug)" 'Red'
    } finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}

# Quietly check at most once a day; print a one-line hint.
function Show-UpdateHint {
    try {
        $stamp = Join-Path $StateDir 'last-update-check.txt'
        if ((Test-Path -LiteralPath $stamp) -and ((Get-Date) - (Get-Item -LiteralPath $stamp).LastWriteTime).TotalHours -lt 24) { return }
        $rv = Get-RemoteVersion 3
        if (-not $rv) { return }   # offline: try again next time
        New-Item -ItemType Directory -Force -Path $StateDir | Out-Null
        Set-Content -LiteralPath $stamp (Get-Date -Format 'o')
        $lv = Get-Meta 'version'
        if ($lv -and $rv -and (Test-VersionNewer $rv $lv)) { Say "A newer version of this tool is available ($rv) - choose 'Update this tool'." 'Yellow' }
    } catch {}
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
    Show-UpdateHint
    while ($true) {
        Title 'Path of Exile 2 helper'
        $c = Ask-Choice 'What do you want to do?' @(
            'Full setup (start here)',
            'Check status',
            "Something's wrong - fix a problem",
            'Run diagnostics (report to share)',
            'Pick / change my build',
            'Use a build link from a friend',
            'Install a downloaded build file',
            'Install / update loot filter',
            'Which league should I play?',
            'Launch the game',
            'Install, update or repair the game (Steam)',
            'In-game cheat sheet',
            'Update this tool',
            'Exit') 1
        if ($c -eq 14) { return }
        try {
            switch ($c) {
                1 { Run-Wizard }
                2 { Show-Status }
                3 { Invoke-FixMenu }
                4 { Invoke-Doctor }
                5 { Get-Build }
                6 { Get-FriendBuild }
                7 { Install-BuildFromDownloads }
                8 {
                    $l = @('soft', 'regular', 'semi-strict', 'strict')[(Ask-Choice 'How strict? (stricter = hides more)' @('Soft (shows almost everything)', 'Regular (recommended)', 'Semi-strict', 'Strict (later in the game)') 2) - 1]
                    Install-Filter $l
                }
                9 { Choose-League }
                10 { Start-Game }
                11 {
                    $s = Ask-Choice 'Steam:' @('Install / update the game', 'Repair (verify) game files', 'Back') 1
                    if ($s -eq 1) { Install-Game } elseif ($s -eq 2) { Repair-Game }
                }
                12 { Show-Tips }
                13 { Update-Tool }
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
        'fix'     { Invoke-FixMenu }
        'doctor'  { Invoke-Doctor }
        'shaders' { Clear-ShaderCache }
        'renderer' { Switch-Renderer }
        'reset-settings' { Reset-GameSettings }
        'network' { Test-Network }
        'update-tool' { Update-Tool }
        'version' { Say "poe2-coach $(Get-Meta 'version')" }
        default   { Say 'Commands: menu | setup | status | fix | doctor | league | build [file] | friend | filter [level] | launch | install | verify | tips | shaders | renderer | reset-settings | network | update-tool | version' }
    }
} catch {
    Say "Something went wrong: $($_.Exception.Message)" 'Red'
    exit 1
}
