# PET's Windows kit (D115, 2; Corrections 3.61, 3.62): the one script the
# PC's user runs, through PET.cmd (".\PET <command>" in a Terminal opened in
# the kit's folder) or the four double-click files. Windows PowerShell 5.1,
# built into Windows. It needs no administrator rights. It changes nothing
# outside the kit's folder but the kit's own WSL distribution (PET, in
# %LOCALAPPDATA%\PET\wsl) and, only when asked, BlueStacks' camera setting
# (bluestacks-camera). Each command writes its PASS, FAIL, INFO, WARN and ASK
# lines to state\report-<command>-<time>.txt, safe to send if something goes
# wrong: no password, key, position or serial number; the profile folder
# shown as %USERPROFILE%. Every step is safe to run again, and running it
# again is the way to recover.
# Built from pet-mac.sh (its commands and checks) and PET's earlier Windows
# demonstration scripts (the order on the device, the windows that stay
# open). Nothing in it names this PC, its user or its
# devices: paths come from Windows (the profile, the Downloads known
# folder, %LOCALAPPDATA%), the device is whichever adb lists, and the
# distribution's only Linux user is root. Every Windows path is quoted and
# passed as one argument; none is ever given to a Linux command (files go
# into the distribution through \\wsl.localhost\PET), so a user name with
# spaces is safe.
param(
    [Parameter(Position = 0)][string]$Command = 'help',
    [Parameter(Position = 1)][string]$Arg1 = '',
    [switch]$Hold
)
$ErrorActionPreference = 'Continue'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}
$OutputEncoding = [System.Text.Encoding]::UTF8
$env:WSL_UTF8 = '1'   # wsl.exe's own messages in UTF-8, not UTF-16

# --- where things are --------------------------------------------------------
$Kit = $PSScriptRoot
$St = Join-Path $Kit 'state'
$UserHome = if ($env:PET_WIN_HOME) { $env:PET_WIN_HOME } else { $env:USERPROFILE }
function Get-Downloads {
    if ($env:PET_WIN_HOME) { return (Join-Path $env:PET_WIN_HOME 'Downloads') }
    try {
        $p = (New-Object -ComObject Shell.Application).NameSpace('shell:Downloads').Self.Path
        if ($p -and (Test-Path -LiteralPath $p)) { return $p }
    } catch {}
    return (Join-Path $env:USERPROFILE 'Downloads')
}
$Downloads = Get-Downloads
$PkgName = 'Windows+Android_Bluestack'
$PkgDir = if ($env:PET_PACKAGE_DIR) { $env:PET_PACKAGE_DIR } else { Join-Path $Downloads $PkgName }
$KeySet = 'key-set-1'
$Adb = if ($env:PET_ADB) { $env:PET_ADB } else { Join-Path $Downloads 'platform-tools\adb.exe' }
$AdbPinned = '37.0.1'
$Wsl = if ($env:PET_WSL_EXE) { $env:PET_WSL_EXE } else { 'wsl.exe' }
$Distro = 'PET'
$DistroDir = if ($env:PET_WSL_DIR) { $env:PET_WSL_DIR } else { Join-Path $env:LOCALAPPDATA 'PET\wsl' }
$WslMin = [version]'2.4.10'
$UbuntuImage = 'ubuntu-24.04.5-wsl-amd64.wsl'
$UbuntuSha = 'bb415d824822c4b878125729af451a5d18fb13d1cf5cbed9a7393ad64ac6039e'
$LinuxScript = '/opt/pet/kit/pet-wsl.sh'
$DeviceName = 'pet-device'
$AtakPkg = 'com.atakmap.app.civ'
$AtakLaunch = 'com.atakmap.app.civ/com.atakmap.app.ATAKActivityCiv'
$Atak5806 = if ($env:PET_TEST_ATAK_SHA256) { $env:PET_TEST_ATAK_SHA256 } else { 'd1117ebc8dab068fbf6c1ec497877f6586e97bac7d9b3b336f3c7773055d1149' }
$Atak5805 = '48dbd9d80ea25119597b7590e617ff748ebec99e7e7d8e6b672cf9ed6a753221'
# D119: tak.gov's files travel in the package, for the PET team only: ATAK's
# atak.apk in atak\, TAK Server's four files in tak-server\.
$AtakApk = if ($env:PET_ATAK_APK) { $env:PET_ATAK_APK } else { Join-Path $PkgDir 'atak\atak.apk' }
$TakDir = Join-Path $PkgDir 'tak-server'
$PluginPkg = 'com.atakmap.android.lingualinkledger.plugin'
$PluginBuild = 'bebad572'
$MapSources = @('USGS-Imagery.xml', 'USGS-Topo.xml')
$Ports = @(8089, 8443, 5443, 5480)
$PhoneWait = if ($env:PET_PHONE_WAIT) { [int]$env:PET_PHONE_WAIT } else { 120 }
$NoSleep = [bool]$env:PET_TEST_NOSLEEP
$TakFiles = @(
    @{ Name = 'takserver-core_5.8-RELEASE92_all.deb'; Size = 592898938; Sha = '5792ed1180869ad5a6a6a02a0d7130db25368947952c058bd637eb43a62241dd' },
    @{ Name = 'takserver-database_5.8-RELEASE92_all.deb'; Size = 71652708; Sha = 'e6445dd30936112ac40e907f1397f7f4b3de1182e50cb9f797906ef21d60f0c8' },
    @{ Name = 'takserver-public-gpg.key'; Size = 1331; Sha = 'e003a51017a4f461fb9667e81e86c8b95c62209435271020d212bbe69a9a14de' },
    @{ Name = 'deb_policy.pol'; Size = 473; Sha = 'e1f1eb759d605b67ceb6e340c9c8e60a278b2a223d390b82aa65c71704b1523a' }
)
# PET_TEST_TAK_FILES: only the kit's tests set it ("<name>|<size>|<sha256>"
# lines), for stand-in files (none has the real SHA-256).
if ($env:PET_TEST_TAK_FILES) {
    $TakFiles = @([IO.File]::ReadAllLines($env:PET_TEST_TAK_FILES) | Where-Object { $_ } | ForEach-Object { $p = $_ -split '\|'; @{ Name = $p[0]; Size = [long]$p[1]; Sha = $p[2] } })
}
# scrcpy 5.0.1 (D106, 3), the user's own download: its two files the kit runs.
$ScrcpyDir = Join-Path $Downloads 'scrcpy-win64-v5.0.1'
$ScrcpyExeSha = if ($env:PET_TEST_SCRCPY_SHA256) { $env:PET_TEST_SCRCPY_SHA256 } else { '64bcee493d9243dab1e84093928014348738e31f3225e67558210e6b6cfb9cd6' }
$BsConf = if ($env:PET_BLUESTACKS_CONF) { $env:PET_BLUESTACKS_CONF } else { Join-Path $env:ProgramData 'BlueStacks_nxt\bluestacks.conf' }

# --- the report ----------------------------------------------------------------
$script:pass = 0
$script:fail = 0
$script:report = $null
function Clean([string]$t) {
    if ($UserHome) { $t = $t.Replace($UserHome, '%USERPROFILE%') }
    if ($env:USERPROFILE) { $t = $t.Replace($env:USERPROFILE, '%USERPROFILE%') }
    if ($env:LOCALAPPDATA) { $t = $t.Replace($env:LOCALAPPDATA, '%LOCALAPPDATA%') }
    return $t
}
function Say([string]$t = '', [string]$c = '') {
    $t = Clean $t
    if ($c) { Write-Host $t -ForegroundColor $c } else { Write-Host $t }
    if ($script:report) { Add-Content -LiteralPath $script:report -Value $t -Encoding UTF8 }
}
function Ok([string]$t) { Say "PASS $t" 'Green'; $script:pass++ }
function Bad([string]$t) { Say "FAIL $t" 'Red'; $script:fail++ }
function Info([string]$t) { Say "INFO $t" }
function Warn([string]$t) { Say "WARN $t" 'Yellow' }
function Phone([string]$t) { Say "INFO [PHONE] $t" 'Yellow' }
function Open-Report([string]$name) {
    New-Item -ItemType Directory -Force -Path $St | Out-Null
    $script:report = Join-Path $St ("report-$name-" + (Get-Date).ToUniversalTime().ToString('yyyyMMddTHHmmssZ') + '.txt')
    Set-Content -LiteralPath $script:report -Value '' -Encoding UTF8
    try { $Host.UI.RawUI.WindowTitle = "PET: $name" } catch {}
    Say ("PET Windows kit: $name, " + (Get-Date).ToUniversalTime().ToString('yyyy-MM-dd HH:mm:ss') + " UTC, kit at $Kit")
}
function Hold-Window {
    if (-not $Hold -or [Console]::IsInputRedirected) { return }
    Say ''
    Write-Host 'This window stays open so you can read it. Close it with its X (top right).'
    while ($true) { try { [void][Console]::ReadKey($true) } catch { Start-Sleep -Seconds 3600 } }
}
function Finish {
    Say "PET Windows kit: $script:pass passed, $script:fail failed. Report: $script:report"
    Hold-Window
    if ($script:fail -eq 0) { exit 0 } else { exit 1 }
}
function Ask([string]$q) {
    Say "ASK  $q" 'Cyan'
    if ([Console]::IsInputRedirected) { $a = [Console]::In.ReadLine() } else { $a = Read-Host }
    if ($null -eq $a) { $a = 's' }
    $a = ($a -replace '\s', '').ToLowerInvariant()
    Say ("     your answer: " + $(if ($a) { $a } else { 'Enter' }))
    return $a
}
function Wait-S([int]$n, [string]$what) {
    Info "${what}: $n s"
    if (-not $NoSleep) { Start-Sleep -Seconds $n }
}
function Pause-S([int]$n) { if (-not $NoSleep) { Start-Sleep -Seconds $n } }
function Sha([string]$path) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return '' }
    return (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()
}

# Every file a folder's SHA256SUMS lists ("<sha256>  <path>"), checked.
function Test-Sums([string]$dir) {
    $sums = Join-Path $dir 'SHA256SUMS'
    $bad = New-Object System.Collections.Generic.List[string]
    $n = 0
    foreach ($line in [IO.File]::ReadAllLines($sums)) {
        # "<sha256>  <file>", or "<sha256> *<file>" (shasum's binary mark)
        if ($line -notmatch '^([0-9a-f]{64}) [ *](.+)$') { continue }
        $n++
        $p = Join-Path $dir ($Matches[2] -replace '/', '\')
        if ((Sha $p) -ne $Matches[1]) { $bad.Add($Matches[2]) }
    }
    return [pscustomobject]@{ Count = $n; Bad = $bad }
}

# --- native programs: wsl.exe, adb ---------------------------------------------
function Run-Exe([string]$exe, [string[]]$argv) {
    # An empty stdin: wsl.exe and adb shell forward their stdin to Linux and
    # Android, and would take a line typed for the kit's next question.
    $out = $null | & $exe @argv 2>&1 | ForEach-Object { ("$_" -replace "`0", '').TrimEnd("`r") }
    return [pscustomobject]@{ Code = $LASTEXITCODE; Out = @($out) }
}
function Wsl-Mgmt([string[]]$argv) { return Run-Exe $Wsl $argv }
function Distros { return @((Wsl-Mgmt @('-l', '-q')).Out | Where-Object { $_ -and $_.Trim() } | ForEach-Object { $_.Trim() }) }
function Running-Distros { return @((Wsl-Mgmt @('-l', '--running', '-q')).Out | Where-Object { $_ -and $_.Trim() -and $_ -notmatch 'no running' } | ForEach-Object { $_.Trim() }) }
function Have-Distro { return ((Distros) -contains $Distro) }
function Linux([string[]]$argv) { return Run-Exe $Wsl (@('-d', $Distro, '-u', 'root', '--exec') + $argv) }
# One of pet-wsl.sh's commands, its PASS/FAIL/INFO/WARN lines counted here.
function Relay([string[]]$argv) {
    $r = Linux (@('sh', $LinuxScript) + $argv)
    foreach ($l in $r.Out) {
        if ($l -match '^PASS (.*)$') { Ok $Matches[1] }
        elseif ($l -match '^FAIL (.*)$') { Bad $Matches[1] }
        elseif ($l -match '^WARN (.*)$') { Warn $Matches[1] }
        elseif ($l -match '^INFO (.*)$') { Info $Matches[1] }
        elseif ($l.Trim()) { Info $l }
    }
    return ($r.Code -eq 0)
}
# \\wsl.localhost\PET\<linux path>: how files go into the distribution.
function Unc([string]$linuxPath) {
    $rest = $linuxPath.TrimStart('/') -replace '/', '\'
    # PET_TEST_UNC_ROOT: only the kit's tests set it (a folder for the distribution's files).
    if ($env:PET_TEST_UNC_ROOT) { return (Join-Path $env:PET_TEST_UNC_ROOT $rest) }
    foreach ($root in @("\\wsl.localhost\$Distro", "\\wsl$\$Distro")) {
        if (Test-Path -LiteralPath "$root\") { return (Join-Path $root $rest) }
    }
    return (Join-Path "\\wsl.localhost\$Distro" $rest)
}
function Ensure-Running {
    $r = Linux @('true')
    return ($r.Code -eq 0)
}

# --- adb and the device ----------------------------------------------------------
$script:Dev = $null
$script:Sdk = 0
$script:AndV = ''
$script:Model = ''
$script:IsBs = $false
function Adb([string[]]$argv) { return Run-Exe $Adb $argv }
function A([string[]]$argv) { return ((Adb (@('-s', $script:Dev) + $argv)).Out -join "`n").Trim() }
function Sh-Ok([string]$cmd) { return ((Adb @('-s', $script:Dev, 'shell', $cmd)).Code -eq 0) }
function Adb-Ready {
    if (-not (Test-Path -LiteralPath $Adb -PathType Leaf)) {
        Bad "no adb at $Adb`: unpack Google's Platform-Tools $AdbPinned into your Downloads folder (the guide, section 4.8)"
        return $false
    }
    $r = Adb @('version')
    $v = ''
    foreach ($l in $r.Out) { if ($l -match '^Version ([0-9][0-9.]*)') { $v = $Matches[1]; break } }
    if (-not $v) { Bad ("adb will not run: " + ($r.Out | Select-Object -First 1)); return $false }
    if ($v -eq $AdbPinned) { Ok "adb: Platform-Tools $v, the version the guide pins" }
    else { Warn "adb: Platform-Tools $v, not $AdbPinned as the guide pins (it may still work)" }
    return $true
}
function Adb-Devices {
    $list = @()
    foreach ($l in (Adb @('devices')).Out) {
        if ($l -match '^(\S+)\s+(\S+)$' -and $l -notmatch '^List of devices') {
            $list += [pscustomobject]@{ Serial = $Matches[1]; State = $Matches[2] }
        }
    }
    return $list
}
function Is-BsSerial([string]$s) { return ($s -like 'emulator-*' -or $s -like '127.0.0.1:*' -or $s -like 'localhost:*') }
# BlueStacks' own settings file, read only (bluestacks-camera alone writes it).
function Read-BsConf {
    $h = @{}
    if (-not (Test-Path -LiteralPath $BsConf)) { return $h }
    foreach ($l in [IO.File]::ReadAllLines($BsConf)) { if ($l -match '^([^=]+)="(.*)"$') { $h[$Matches[1]] = $Matches[2] } }
    return $h
}
function Running-BsInstance {
    try {
        foreach ($p in Get-CimInstance Win32_Process -Filter "Name='HD-Player.exe'" -ErrorAction Stop) {
            if ($p.CommandLine -match '--instance\s+"?([A-Za-z0-9_]+)') { return $Matches[1] }
        }
    } catch {}
    return $null
}
# Exactly one device, allowed. BlueStacks may be listed twice, as
# emulator-55xx and, after any adb connect, 127.0.0.1:55xx: adb reverse
# refuses while both are listed (Corrections 3.56), so the 127.0.0.1 twin
# is disconnected and the emulator serial used. With no device listed and
# BlueStacks running with its ADB on, the kit connects to its port.
function One-Device {
    $devs = @(Adb-Devices)
    if ((@($devs | Where-Object { $_.Serial -like 'emulator-*' })).Count -gt 0) {
        foreach ($d in @($devs | Where-Object { $_.Serial -like '127.0.0.1:*' -or $_.Serial -like 'localhost:*' })) {
            [void](Adb @('disconnect', $d.Serial))
            Info "BlueStacks was listed twice by adb: its 127.0.0.1 twin disconnected, its emulator serial kept (Corrections 3.56)"
        }
        $devs = @(Adb-Devices)
    }
    if ($devs.Count -eq 0) {
        $inst = Running-BsInstance
        $conf = Read-BsConf
        if ($inst -and $conf['bst.enable_adb_access'] -eq '1') {
            $port = $conf["bst.instance.$inst.status.adb_port"]
            if (-not $port) { $port = $conf["bst.instance.$inst.adb_port"] }
            if ($port -match '^\d+$') {
                [void](Adb @('connect', "127.0.0.1:$port"))
                Info "BlueStacks is running with its ADB on: adb connected to its port"
                Pause-S 2
                $devs = @(Adb-Devices)
            }
        }
    }
    if ($devs.Count -eq 0) {
        $inst = Running-BsInstance
        if ($inst -and (Read-BsConf)['bst.enable_adb_access'] -ne '1') {
            Bad "BlueStacks is running, but its Android Debug Bridge is off: BlueStacks' Settings, Advanced, Android Debug Bridge on (the guide, section 5B)"
        } else {
            Bad "no device: plug the phone in with its cable and unlock it (USB debugging on), or start BlueStacks' instance with its ADB on"
        }
        return $false
    }
    if ($devs.Count -gt 1) {
        Bad "$($devs.Count) Android devices are attached: one at a time (unplug the phone, or close BlueStacks)"
        return $false
    }
    $script:Dev = $devs[0].Serial
    $script:IsBs = Is-BsSerial $script:Dev
    switch ($devs[0].State) {
        'device' { }
        'unauthorized' { Bad "the phone has not allowed this PC yet: unlock it, tap Allow on `"Allow USB debugging?`" (with `"Always allow from this computer`" ticked), then run this again"; return $false }
        default { Bad "the device is $($devs[0].State) to adb: unplug it, plug it in again, unlock it (or restart BlueStacks' instance), then run this again"; return $false }
    }
    $script:Model = A @('shell', 'getprop', 'ro.product.model')
    $script:AndV = A @('shell', 'getprop', 'ro.build.version.release')
    $s = A @('shell', 'getprop', 'ro.build.version.sdk')
    $script:Sdk = if ($s -match '^\d+$') { [int]$s } else { 0 }
    $kind = if ($script:IsBs) { 'BlueStacks' } else { 'one phone' }
    Ok "$kind attached and allowed: $(if ($script:Model) { $script:Model } else { 'its model not read' }), Android $(if ($script:AndV) { $script:AndV } else { 'not read' })"
    return $true
}
function Android-Ok {
    if ($script:Sdk -ge 26) { return $true }
    Bad "Android $($script:AndV) (API $($script:Sdk)): ATAK 5.8 needs Android 8.0 or newer; it stops at its start on older Android (BlueStacks: use its Android 11 or Pie 64-bit instance; the guide, section 3)"
    return $false
}
function Installed([string]$pkg) { return ((A @('shell', 'pm', 'list', 'packages', $pkg)) -split "`n" | ForEach-Object { $_.Trim() }) -contains "package:$pkg" }
function Version-Of([string]$pkg) {
    foreach ($l in ((A @('shell', 'dumpsys', 'package', $pkg)) -split "`n")) { if ($l -match '^\s*versionName=(.*)$') { return $Matches[1].Trim() } }
    return ''
}
function Device-Sha([string]$path) {
    $t = A @('shell', 'sha256sum', $path)
    if ($t -match '^([0-9a-f]{64})') { return $Matches[1] }
    return ''
}
function Atak-Running { return [bool](A @('shell', 'pidof', $AtakPkg)) }
function Atak-Note([string]$v) {
    if ($v -like '5.8.0.6 (bf63dbe)*' -or $v -like '5.8.0.5 (a306924)*') { Ok "ATAK $v`: the SDK build from tak.gov, which loads the plugin" }
    else { Warn "ATAK $v is not the tak.gov SDK build the guide names (5.8.0.6): the plugin may not load in it (the guide, section 5)" }
}
function Plugin-Note([string]$v) {
    if ($v -like "*($PluginBuild)*") { Ok "the plugin: $v, the build this package carries" }
    elseif (-not $v) { Info "the plugin is not on the device yet: '.\PET plugin <its SHA-256>'" }
    else { Info "the plugin on the device: $v, not $PluginBuild`: '.\PET plugin <its SHA-256>' updates it" }
}
function Location-State {
    $a = A @('shell', 'cmd', 'location', 'is-location-enabled')
    if ($a -eq 'true') { return 'on' }; if ($a -eq 'false') { return 'off' }
    $b = A @('shell', 'settings', 'get', 'secure', 'location_mode')
    if ($b -eq '0') { return 'off' }; if ($b -match '^[1-9]$') { return 'on' }
    # Android 9 and older (BlueStacks' Pie 64-bit): no "cmd location", and
    # location_mode null; the providers allowed say it (Corrections 3.62).
    $c = A @('shell', 'settings', 'get', 'secure', 'location_providers_allowed')
    if ($c -match 'gps|network') { return 'on' }
    if ($script:Sdk -le 29 -and ($c -eq '' -or $c -eq 'null')) { return 'off' }
    return 'unknown'
}
function Wifi-State {
    $a = A @('shell', 'settings', 'get', 'global', 'wifi_on')
    if ($a -eq '1' -or $a -eq '2') { return 'on' }; if ($a -eq '0') { return 'off' }
    return 'unknown'
}
function Links {
    $p = @()
    foreach ($l in ((A @('reverse', '--list')) -split "`n")) { if ($l -match 'tcp:(\d+) tcp:\d+') { $p += [int]$Matches[1] } }
    return (($p | Sort-Object) -join ' ')
}
function Stop-Atak {
    for ($i = 0; $i -lt 2; $i++) {
        [void](A @('shell', 'am', 'force-stop', $AtakPkg))
        for ($k = 0; $k -lt 5; $k++) { Pause-S 1; if (-not (Atak-Running)) { return $true } }
    }
    return $false
}
function Link([int]$port, [switch]$Retry) {
    for ($i = 1; $i -le 3; $i++) {
        $r = Adb @('-s', $script:Dev, 'reverse', "tcp:$port", "tcp:$port")
        $t = $r.Out -join ' '
        Add-Content -LiteralPath (Join-Path $St 'adb.log') -Value "reverse tcp:$port`: $t"
        if ($t -match 'already in use|cannot bind') {
            if (-not $Retry -or $i -ge 3) { return $false }
            Warn "port $port`: `"Address already in use`": ATAK holds it (try $i of 3): force stopping ATAK again, then 10 s"
            if (-not (Stop-Atak)) { return $false }
            Wait-S 10 "waiting for ATAK's old connections to close"
            continue
        }
        if ($t -match 'rror') { return $false }
        return ($r.Code -eq 0)
    }
    return $false
}
function Device-Off {
    if (-not (Test-Path -LiteralPath $Adb -PathType Leaf)) { return }
    foreach ($d in @(Adb-Devices)) {
        if ($d.State -ne 'device') { continue }
        $r = Adb @('-s', $d.Serial, 'reverse', '--remove-all')
        if ($r.Code -eq 0) { Info "the device's links to this PC removed (adb reverse)" }
    }
}
function Pkg-Folder([string]$sub) {
    $d = Join-Path $PkgDir $sub
    if (-not (Test-Path -LiteralPath (Join-Path $d 'SHA256SUMS'))) {
        Bad "no $d\SHA256SUMS: unzip the package into your Downloads folder (the guide, section 4.2)"
        return $false
    }
    $t = Test-Sums $d
    if ($t.Count -eq 0) { Bad "$sub\SHA256SUMS lists no file: unzip the package again"; return $false }
    if ($t.Bad.Count -gt 0) { Bad "$sub differs from its SHA256SUMS: $(($t.Bad | Select-Object -First 2) -join ', '): unzip the package again"; return $false }
    if ($t.Count -eq 1) { Ok "$sub`: its file matches its SHA256SUMS" } else { Ok "$sub`: every file matches its SHA256SUMS ($($t.Count) files)" }
    return $true
}
function Load-Note {
    Say 'Then turn the plugin on in ATAK (ATAK unloads a plugin when it is updated):'
    Say '  1. Open ATAK. If it asks whether to load Lingua Link Ledger: OK.'
    Say '  2. Otherwise: ATAK''s menu (three lines, top right) > Settings > Tool Preferences >'
    Say '     Package Management. Tick Lingua Link Ledger (it reads Not loaded), then Load.'
    Say '  3. The box reads Loaded. The plugin is in ATAK''s menu, near the end: Lingua Link Ledger.'
}

# --- check: the kit and this PC (reads only, but the kit's own files' mark) --
function Sync-Roots {
    $roots = @()
    foreach ($v in @($env:OneDrive, $env:OneDriveCommercial, $env:OneDriveConsumer)) { if ($v) { $roots += $v } }
    try {
        foreach ($k in Get-ChildItem 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\SyncRootManager' -ErrorAction Stop) {
            $u = Join-Path $k.PSPath 'UserSyncRoots'
            if (Test-Path $u) { foreach ($p in (Get-Item $u).Property) { $x = (Get-ItemProperty $u).$p; if ($x) { $roots += $x } } }
        }
    } catch {}
    return @($roots | Where-Object { $_ } | Sort-Object -Unique)
}
function In-Sync([string]$path) {
    foreach ($r in Sync-Roots) { if (($path.TrimEnd('\') + '\') -like ($r.TrimEnd('\') + '\*')) { return $r } }
    return $null
}
function Other-Docker {
    # WSL 2 distributions share one network (Corrections 3.62): another
    # one's Docker Engine would clash with the kit's.
    $found = @()
    foreach ($d in Running-Distros) {
        if ($d -eq $Distro) { continue }
        if ($d -like 'docker-desktop*') { $found += $d; continue }
        $r = Run-Exe $Wsl @('-d', $d, '--exec', 'pidof', 'dockerd')
        if (($r.Out -join '').Trim() -match '^\d') { $found += $d }
    }
    return $found
}
function Desktop-Running {
    # PET_TEST_DOCKER_DESKTOP: only the kit's tests set it ('1' running, '0' not).
    if ($env:PET_TEST_DOCKER_DESKTOP) { return ($env:PET_TEST_DOCKER_DESKTOP -eq '1') }
    return [bool](Get-Process -Name 'Docker Desktop', 'com.docker.backend' -ErrorAction SilentlyContinue)
}
function Wsl-Config {
    $h = @{}
    $f = Join-Path $UserHome '.wslconfig'
    if (Test-Path -LiteralPath $f) {
        foreach ($l in [IO.File]::ReadAllLines($f)) { if ($l -match '^\s*([A-Za-z]+)\s*=\s*(.*?)\s*$') { $h[$Matches[1].ToLowerInvariant()] = $Matches[2] } }
    }
    return $h
}
# WSL's networking, from .wslconfig (check and up; D119, 3.62's queue):
# none, or localhost forwarding off in NAT mode, cut Windows' 127.0.0.1 off
# from the kit's servers; mirrored mode shares one loopback, so it should
# work, but was never tested with the kit: a warning, not a refusal.
function Net-Check {
    $wc = Wsl-Config
    if ($wc['networkingmode'] -eq 'none') { Bad "your .wslconfig sets networkingMode=none: the device could not reach the servers; remove that line, then wsl --shutdown (the guide, section 10)"; return $false }
    if ($wc['networkingmode'] -ne 'mirrored' -and $wc['localhostforwarding'] -eq 'false') { Bad "your .wslconfig sets localhostForwarding=false: remove that line, then wsl --shutdown (the guide, section 10)"; return $false }
    if ($wc['networkingmode'] -eq 'mirrored') { Warn "your .wslconfig sets networkingMode=mirrored: Windows' 127.0.0.1 and the kit's servers share one loopback, so it should work, but the kit was not tested with it; if the device cannot reach the servers, see the guide, section 10" }
    else { Ok "WSL's networking: $(if ($wc['networkingmode']) { $wc['networkingmode'] } else { 'NAT, the default' }) (Windows' 127.0.0.1 reaches the kit's servers)" }
    return $true
}
function Cmd-Check {
    Open-Report 'check'
    if (-not (Test-Path -LiteralPath (Join-Path $Kit 'SHA256SUMS'))) { Bad "no SHA256SUMS in the kit's folder: unzip the package again"; Finish }
    $t = Test-Sums $Kit
    if ($t.Bad.Count -eq 0) { Ok "every kit file matches its SHA256SUMS ($($t.Count) files)" }
    else { Bad "kit files differ from SHA256SUMS: $(($t.Bad | Select-Object -First 3) -join ', '): unzip the package again (the guide, section 10)" }
    $n = 0
    Get-ChildItem -LiteralPath $Kit -Recurse -File -ErrorAction SilentlyContinue | ForEach-Object {
        if (Get-Item -LiteralPath $_.FullName -Stream Zone.Identifier -ErrorAction SilentlyContinue) { Unblock-File -LiteralPath $_.FullName; $n++ }
    }
    if ($n -gt 0) { Info "Windows' downloaded-file mark removed from $n of the kit's own files" }
    $synced = $false
    foreach ($p in @($Kit, $PkgDir)) {
        $r = In-Sync $p
        if ($r) { $synced = $true; Bad "$p is inside a synced folder ($r): the package holds secrets and must never sync; move it into your Downloads folder (the guide, section 4.2)" }
    }
    if (-not $synced) { Ok "the kit and the package are in no OneDrive, Google Drive or Dropbox folder" }
    $os = Get-CimInstance Win32_OperatingSystem
    $build = [int]$os.BuildNumber
    $arch = "$env:PROCESSOR_ARCHITECTURE $env:PROCESSOR_ARCHITEW6432"
    if ($arch -match 'ARM64' -or $os.OSArchitecture -match 'ARM') {
        Bad "this PC is Windows on ARM: this package is for x64 PCs only (its Ubuntu, Docker and images are amd64; BlueStacks 5 lists Intel and AMD only): stop here, and report it with the kit's report"
    } else { Ok "an x64 PC ($($os.OSArchitecture))" }
    if ($build -ge 22000) { Ok "$($os.Caption), build $build" }
    elseif ($build -ge 19045) { Warn "$($os.Caption), build $build`: Windows 10 22H2 should work but was not tested (the guide, section 3)" }
    else { Bad "$($os.Caption), build $build`: Windows 11, or Windows 10 22H2 (build 19045), is needed" }
    $cs = Get-CimInstance Win32_ComputerSystem
    $mem = [math]::Round($cs.TotalPhysicalMemory / 1GB, 1)
    if ($mem -ge 15) { Ok "memory: $mem GiB" } else { Bad "too little memory: $mem GiB; 16 GB or more is needed (the guide, section 3)" }
    $cpus = [int]$cs.NumberOfLogicalProcessors
    if ($cpus -ge 4) { Ok "$cpus processors" } else { Bad "too few processors ($cpus)" }
    $drive = Split-Path -Qualifier $DistroDir
    $free = [math]::Round((Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$drive'").FreeSpace / 1GB, 0)
    if ($free -ge 45) { Ok "free space on ${drive} $free GB" }
    elseif ($free -ge 30) { Warn "free space on ${drive} $free GB (45 GB is recommended)" }
    else { Bad "too little free space on ${drive} $free GB; free some space (at least 30 GB, 45 recommended)" }
    if ($cs.HypervisorPresent) { Ok "virtualization: a hypervisor is running (WSL 2 or Hyper-V)" }
    else {
        $vf = (Get-CimInstance Win32_Processor | Select-Object -First 1).VirtualizationFirmwareEnabled
        if ($vf) { Ok "virtualization: on in the firmware" } else { Bad "virtualization is off in the PC's firmware: turn it on (the guide, section 4.1), then check again" }
    }
    $r = Wsl-Mgmt @('--version')
    $wv = $null
    foreach ($l in $r.Out) { if ($l -match '^WSL[^:]*:\s*([0-9.]+)') { $wv = [version]$Matches[1]; break } }
    if (-not $wv) { Bad "WSL is not installed (or too old to say its version): in a Terminal run as administrator, wsl --install --no-distribution, then restart (the guide, section 4.1)" }
    elseif ($wv -ge $WslMin) { Ok "WSL $wv" }
    else { Bad "WSL $wv is older than $WslMin`: wsl --update (it may ask for administrator rights), then check again" }
    [void](Net-Check)
    $wc = Wsl-Config
    if ($wc['memory'] -match '^(\d+)\s*GB$') { if ([int]$Matches[1] -lt 6) { Bad "your .wslconfig gives WSL $($Matches[1]) GB: the servers need 6 GB or more (the guide, section 10)" } }
    if (Desktop-Running) { Bad "Docker Desktop is running: quit it (its whale icon, Quit Docker Desktop); it may stay installed" } else { Ok "Docker Desktop is not running" }
    $od = @(Other-Docker)
    if ($od.Count -gt 0) { Bad "another WSL distribution runs Docker Engine ($($od -join ', ')); WSL's distributions share one network: stop it (wsl --terminate <its name>) while you use the kit" }
    else { Ok "no other WSL distribution is running Docker Engine" }
    $busy = @()
    foreach ($p in $Ports) {
        $c = Get-NetTCPConnection -State Listen -LocalPort $p -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($c) { $pn = (Get-Process -Id $c.OwningProcess -ErrorAction SilentlyContinue).ProcessName; $busy += "$p ($pn)" }
    }
    if ($busy.Count -eq 0) { Ok "ports 8089, 8443, 5443 and 5480: free" }
    elseif (Have-Distro) { Info "in use: $($busy -join ', '): the kit's own servers, if they are running ('.\PET status')" }
    else { Bad "in use on this PC: $($busy -join ', '): quit the program that holds them, then check again" }
    if (Have-Distro) { Info "the kit's WSL distribution, $Distro, exists ('.\PET start' keeps it)" } else { Info "the kit's WSL distribution, $Distro, is made by '.\PET start'" }
    if ($script:fail -eq 0) { Set-Content -LiteralPath (Join-Path $St 'check-ok') -Value (Get-Date).ToString('o') -Encoding ASCII }
    Finish
}

# --- start: the kit's own distribution, Docker Engine, the images ------------
# The kit's Linux part, copied into the distribution's /opt/pet/kit:
# pet-wsl.sh, deploy/, tak-packages/, the .deb files, the images' lists.
function Kit-Sums { return [IO.File]::ReadAllLines((Join-Path $Kit 'SHA256SUMS')) }
function Linux-Lines {
    return @(Kit-Sums | Where-Object { $_ -match '^[0-9a-f]{64}  (linux/pet-wsl\.sh|deploy/.+|tak-packages/.+|files/debs/.+|images/images\.txt|images/ledger-images\.txt)$' })
}
function Linux-Dest([string]$rel) { return ($rel -replace '^linux/', '' -replace '^files/', '') }
function Copy-Linux-Part {
    $lines = @(Linux-Lines)
    # the same lines, with the paths the distribution has them at
    $want = @($lines | ForEach-Object { if ($_ -match '^([0-9a-f]{64})  (.+)$') { "$($Matches[1])  $(Linux-Dest $Matches[2])" } })
    $base = Unc '/opt/pet/kit'
    $manifest = Join-Path $base 'kit-files.sums'
    if ((Test-Path -LiteralPath $manifest) -and (((Get-Content -LiteralPath $manifest) -join "`n") -eq ($want -join "`n"))) {
        $v = Linux @('sh', '-c', 'cd /opt/pet/kit && sha256sum -c --quiet kit-files.sums')
        if ($v.Code -eq 0) { Ok "the kit's Linux part is in the distribution, every file as the kit lists it ($($lines.Count) files)"; return $true }
    }
    [void](Linux @('rm', '-rf', '/opt/pet/kit/deploy', '/opt/pet/kit/tak-packages', '/opt/pet/kit/debs', '/opt/pet/kit/images'))
    foreach ($line in $lines) {
        if ($line -notmatch '^[0-9a-f]{64}  (.+)$') { continue }
        $rel = $Matches[1]
        $dst = Join-Path $base ((Linux-Dest $rel) -replace '/', '\')
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dst) | Out-Null
        Copy-Item -LiteralPath (Join-Path $Kit ($rel -replace '/', '\')) -Destination $dst -Force
    }
    $debs = @($want | Where-Object { $_ -match '  debs/' } | ForEach-Object { $_ -replace '  debs/', '  ' })
    [IO.File]::WriteAllText((Join-Path $base 'debs\SHA256SUMS'), (($debs -join "`n") + "`n"))
    [IO.File]::WriteAllText($manifest, (($want -join "`n") + "`n"))
    $v = Linux @('sh', '-c', 'cd /opt/pet/kit && chmod 755 pet-wsl.sh && sha256sum -c --quiet kit-files.sums')
    if ($v.Code -eq 0) { Ok "the kit's Linux part copied into the distribution, every file checked there ($($lines.Count) files)"; return $true }
    Bad ("the copy in the distribution differs from the kit: " + (($v.Out | Select-Object -First 2) -join ' ') + ": run '.\PET start' again")
    return $false
}
function Cmd-Start {
    Open-Report 'start'
    if (-not (Test-Path -LiteralPath (Join-Path $St 'check-ok'))) { Bad "run '.\PET check' first, until it ends with 0 failed"; Finish }
    if (Desktop-Running) { Bad "Docker Desktop is running: quit it first"; Finish }
    $od = @(Other-Docker)
    if ($od.Count -gt 0) { Bad "another WSL distribution runs Docker Engine ($($od -join ', ')): wsl --terminate <its name> first"; Finish }
    if (-not (Have-Distro)) {
        $img = Join-Path $Kit "files\$UbuntuImage"
        if ((Sha $img) -ne $UbuntuSha) { Bad "files\$UbuntuImage is not Ubuntu's 24.04.5 image as the kit lists it: unzip the package again"; Finish }
        Ok "Ubuntu 24.04.5's WSL image, by its SHA-256 (Ubuntu's own SHA256SUMS)"
        New-Item -ItemType Directory -Force -Path $DistroDir | Out-Null
        Info "making the kit's own WSL distribution, $Distro, in $DistroDir (a minute or two; nothing downloaded)"
        $r = Wsl-Mgmt @('--import', $Distro, $DistroDir, $img, '--version', '2')
        if ($r.Code -ne 0) { Bad ("wsl --import: " + (($r.Out | Where-Object { $_ }) -join ' ')); Finish }
        Ok "the kit's WSL distribution, $Distro, made (your own distributions are not touched)"
    } else { Ok "the kit's WSL distribution, $Distro, is there" }
    if (-not (Ensure-Running)) { Bad "the kit's distribution will not start: '.\PET start' again; if it fails again, stop here, and report it with the kit's report"; Finish }
    if (-not (Copy-Linux-Part)) { Finish }
    if (-not (Relay @('setup'))) { Finish }
    if (-not (Relay @('docker'))) { Finish }
    $need = @((Linux @('sh', $LinuxScript, 'need-images')).Out | Where-Object { $_ -match '\.tar$' })
    if ($need.Count -gt 0) {
        Info "copying $($need.Count) image files into the distribution (about 1.2 GB the first time)"
        $dst = Unc '/opt/pet/incoming/images'
        New-Item -ItemType Directory -Force -Path $dst | Out-Null
        foreach ($f in $need) { Copy-Item -LiteralPath (Join-Path $Kit "images\$f") -Destination (Join-Path $dst $f) -Force }
    }
    [void](Relay @('load'))
    [void](Linux @('rm', '-rf', '/opt/pet/incoming/images'))
    Info "the distribution keeps running in the background: '.\PET stop' stops it, '.\PET start' starts it again"
    Finish
}

# --- build-tak: TAK Server's two images, from the package's tak.gov files ----
function Cmd-BuildTak {
    Open-Report 'build-tak'
    if (-not (Have-Distro) -or -not (Ensure-Running)) { Bad "the kit's distribution is not there: '.\PET start' first"; Finish }
    $dst = Unc '/opt/pet/tak-files'
    New-Item -ItemType Directory -Force -Path $dst | Out-Null
    foreach ($f in $TakFiles) {
        # D119: the package's tak-server folder (tak.gov's files, for the PET team only).
        $p = Join-Path $TakDir $f.Name
        if (-not (Test-Path -LiteralPath $p -PathType Leaf)) { Bad "the TAK build: missing $p (the package's tak-server folder): unzip the package again (the guide, section 4.2)"; continue }
        if ((Get-Item -LiteralPath $p).Length -ne $f.Size -or (Sha $p) -ne $f.Sha) { Bad "$($f.Name) does not match its size and SHA-256 (the guide, section 4.7): unzip the package again (4.2)"; continue }
        Ok "$($f.Name): the package's, its size and SHA-256 as the guide lists (4.7)"
        $d = Join-Path $dst $f.Name
        if ((Sha $d) -ne $f.Sha) { Copy-Item -LiteralPath $p -Destination $d -Force }
    }
    if ($script:fail -gt 0) { Finish }
    Info "building TAK's two images in the kit's distribution with no network: 10 to 30 minutes"
    [void](Relay @('build-tak'))
    Finish
}

# --- secrets: key set 1, from the package into the distribution --------------
function Cmd-Secrets {
    Open-Report 'secrets'
    $src = Join-Path $PkgDir "$KeySet\pet-secrets"
    if (-not (Test-Path -LiteralPath (Join-Path $src 'SHA256SUMS'))) { Bad "no $src\SHA256SUMS: unzip the package into your Downloads folder first (the guide, section 4.2)"; Finish }
    $t = Test-Sums $src
    if ($t.Bad.Count -gt 0) { Bad "the key set's pet-secrets differs from its SHA256SUMS: unzip the package again"; Finish }
    Ok "the key set's pet-secrets matches its SHA256SUMS ($($t.Count) files)"
    if (-not (Have-Distro) -or -not (Ensure-Running)) { Bad "the kit's distribution is not there: '.\PET start' first"; Finish }
    [void](Linux @('rm', '-rf', '/opt/pet/incoming/pet-secrets'))
    $dst = Unc '/opt/pet/incoming/pet-secrets'
    foreach ($line in [IO.File]::ReadAllLines((Join-Path $src 'SHA256SUMS'))) {
        if ($line -notmatch '^[0-9a-f]{64}  (.+)$') { continue }
        $rel = $Matches[1] -replace '/', '\'
        $d = Join-Path $dst $rel
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $d) | Out-Null
        Copy-Item -LiteralPath (Join-Path $src $rel) -Destination $d -Force
    }
    Copy-Item -LiteralPath (Join-Path $src 'SHA256SUMS') -Destination (Join-Path $dst 'SHA256SUMS') -Force
    [void](Relay @('secrets'))
    Info "the key set: $KeySet; in PET's reports this PC is `"win`", your device `"$DeviceName`"; in ATAK the server is `"PET win`""
    Finish
}

# --- device: what is on the phone or BlueStacks (reads only) -----------------
function Cmd-Device {
    Open-Report 'device'
    if (-not (Adb-Ready)) { Finish }
    if (-not (One-Device)) { Finish }
    if ($script:Sdk -lt 26) { Warn "Android $($script:AndV) (API $($script:Sdk)): ATAK 5.8 needs Android 8.0 or newer (the guide, section 3)" }
    if (Installed $AtakPkg) { Atak-Note (Version-Of $AtakPkg) } else { Info "ATAK is not on the device: '.\PET atak' (the guide, section 5)" }
    if (Installed $PluginPkg) { Plugin-Note (Version-Of $PluginPkg) } else { Plugin-Note '' }
    if ($script:IsBs) { Info "this is BlueStacks: its Location must stay off (the guide, section 5B); now: $(Location-State) (read only)" }
    else { Info "the phone's Location: $(Location-State); its Wi-Fi: $(Wifi-State) (read only)" }
    Finish
}

# --- atak: ATAK on a device that has none, from the package's tak.gov file (D119)
function Cmd-Atak {
    Open-Report 'atak'
    if (-not (Adb-Ready) -or -not (One-Device) -or -not (Android-Ok)) { Finish }
    if (Installed $AtakPkg) { $v = Version-Of $AtakPkg; Ok "ATAK is already on the device ($v): nothing installed (keep it as it is)"; Atak-Note $v; Finish }
    if (-not (Test-Path -LiteralPath $AtakApk -PathType Leaf)) { Bad "no $AtakApk`: the package's atak\atak.apk: unzip the package again (the guide, section 4.2)"; Finish }
    $h = Sha $AtakApk
    if ($h -eq $Atak5806) { Ok "atak.apk is tak.gov's ATAK-CIV 5.8.0.6 SDK build, by its SHA-256" }
    elseif ($h -eq $Atak5805) { Ok "atak.apk is tak.gov's ATAK-CIV 5.8.0.5 SDK build, by its SHA-256" }
    else { Bad "refused: $AtakApk is not tak.gov's SDK atak.apk (its SHA-256 is $h): do not install it; unzip the package again (the guide, section 4.2)"; Finish }
    Phone "installing ATAK (about 390 MB, a minute or two; a phone may ask to allow it: Install, or More details > Install anyway)"
    $r = Adb @('-s', $script:Dev, 'install', $AtakApk)
    $t = $r.Out -join ' '
    Add-Content -LiteralPath (Join-Path $St 'adb.log') -Value $t
    if ($t -match 'Success') { Ok "ATAK installed" }
    else { $e = [regex]::Match($t, 'INSTALL_[A-Z_]+|Failure.*').Value; Bad "ATAK did not install: $e (the guide, section 10)"; Finish }
    Atak-Note (Version-Of $AtakPkg)
    Say 'Next, on the device: open ATAK and allow what it asks (the guide, section 5.4).'
    Finish
}

# --- plugin: installed or updated, only if it is the build the user was sent -
function Cmd-Plugin([string]$want) {
    Open-Report 'plugin'
    $want = ($want -replace '\s', '').ToLowerInvariant()
    if ($want -notmatch '^[0-9a-f]{64}$') { Bad "give the plugin's SHA-256 that you were sent separately: .\PET plugin <its 64 letters and digits>"; Finish }
    $apks = @(Get-ChildItem -LiteralPath $PkgDir -Filter 'ATAK-Plugin-lingualinkledger-*.apk' -File -ErrorAction SilentlyContinue)
    if ($apks.Count -ne 1) { Bad "the package folder $PkgDir has no plugin APK, or more than one: unzip the package again"; Finish }
    $apk = $apks[0].FullName
    $h = Sha $apk
    if ($h -ne $want) { Bad "refused: the plugin's SHA-256 is $h, not the one you were sent: do not install it; if you typed it exactly, stop here, and report it with the kit's report"; Finish }
    Ok "the plugin's SHA-256 is the one you were sent: $($apks[0].Name)"
    if (-not (Adb-Ready) -or -not (One-Device) -or -not (Android-Ok)) { Finish }
    if (-not (Installed $AtakPkg)) { Bad "ATAK is not on the device: '.\PET atak' first (the guide, section 5.4)"; Finish }
    Atak-Note (Version-Of $AtakPkg)
    $cur = ''
    if (Installed $PluginPkg) { $cur = Version-Of $PluginPkg }
    if ($cur -like "*($PluginBuild)*") { Ok "the plugin on the device is already $PluginBuild ($cur): nothing installed"; Load-Note; Finish }
    elseif (-not $cur) { Info "no plugin on the device yet: installing $PluginBuild" }
    else { Info "the plugin on the device is $cur`: updating it to $PluginBuild (its records stay on the device)" }
    Phone "installing the plugin (if a phone shows Play Protect: More details > Install anyway)"
    $r = Adb @('-s', $script:Dev, 'install', '-r', $apk)
    $t = $r.Out -join ' '
    Add-Content -LiteralPath (Join-Path $St 'adb.log') -Value $t
    if ($t -notmatch 'Success') { $e = [regex]::Match($t, 'INSTALL_[A-Z_]+|Failure.*').Value; Bad "the plugin did not install: $e (the guide, section 10)"; Finish }
    $v = Version-Of $PluginPkg
    if ($v -like "*($PluginBuild)*") { Ok "the plugin is installed: $v" } else { Bad "the plugin on the device reads $v after the install, not $PluginBuild"; Finish }
    Load-Note
    Finish
}

# --- maps: the two USGS map sources, into ATAK's folder for them -------------
function Cmd-Maps {
    Open-Report 'maps'
    if (-not (Pkg-Folder 'PET-maps')) { Finish }
    if (-not (Adb-Ready) -or -not (One-Device)) { Finish }
    if (-not (Installed $AtakPkg)) { Bad "ATAK is not on the device: '.\PET atak' first"; Finish }
    $dest = '/sdcard/atak/imagery/mobile/mapsources'
    Phone "copying USGS-Imagery.xml and USGS-Topo.xml into $dest"
    [void](A @('shell', 'mkdir', '-p', $dest))
    foreach ($f in $MapSources) {
        $src = Join-Path $PkgDir "PET-maps\$f"
        [void](Adb @('-s', $script:Dev, 'push', $src, "$dest/$f"))
        if ((Device-Sha "$dest/$f") -eq (Sha $src)) { Ok "$f`: on the device, the same as the package's" } else { Bad "$f`: not on the device as it is in the package: run this again" }
    }
    Say "ATAK reads them when it starts again ('.\PET phone' or '.\PET bluestacks' restarts it). Then"
    Say "download your area's maps with ATAK's own Download map area (the guide, section 7)."
    Finish
}

# --- package: the key set's connection package, imported by ATAK, then every
# copy left on the device deleted (D97) -----------------------------------------
function Ours-On-Device {
    $t = A @('shell', "find /sdcard/ -type f \( -name 'PET-win-$DeviceName*.zip' -o -name '$DeviceName*.p12' -o -name 'truststore-demo-ca*.p12' -o -name 'pet-win.pref' \) 2>/dev/null")
    return @($t -split "`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ })
}
function Cmd-Package {
    Open-Report 'package'
    if (-not (Pkg-Folder "$KeySet\pet-device")) { Finish }
    if (-not (Adb-Ready) -or -not (One-Device)) { Finish }
    if (-not (Installed $AtakPkg)) { Bad "ATAK is not on the device: '.\PET atak' first"; Finish }
    $p = "PET-win-$DeviceName.zip"
    $src = Join-Path $PkgDir "$KeySet\pet-device\$p"
    $remote = "/sdcard/Download/$p"
    Info "Android $($script:AndV) (API $($script:Sdk)): the connection package $p"
    Phone "copying $p into the device's Download folder"
    [void](A @('shell', 'mkdir', '-p', '/sdcard/Download'))
    [void](Adb @('-s', $script:Dev, 'push', $src, $remote))
    if ((Device-Sha $remote) -ne (Sha $src)) { [void](A @('shell', 'rm', '-f', $remote)); Bad "$p did not reach the device as it is in the package: run this again"; Finish }
    Ok "$p is in the device's Download folder, as it is in the package"
    Say 'On the device, in ATAK:'
    Say '  1. The first icon of ATAK''s top bar (a box with an arrow into it): Select Import Type.'
    Say "  2. Local SD; open the Download folder, tick $p, then OK."
    Say '  3. Suggested Import Strategy: Move. ("connection refused" for 127.0.0.1 is right for now.)'
    $a = Ask 'Press Enter here once ATAK has imported it (or type s and Enter to stop):'
    $found = A @('shell', "find /sdcard/atak/tools/datapackage/files/ -type f \( -name '$DeviceName*.p12' -o -name 'pet-win.pref' \) 2>/dev/null")
    $dirs = @($found -split "`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ } | ForEach-Object { $_ -replace '/[^/]*$', '' } | Sort-Object -Unique)
    if ($a -eq 's') {
        # D97 even when stopped: an import done before s leaves ATAK's
        # unpacked copy (the .p12 files and their passwords): deleted too.
        foreach ($d in $dirs) { [void](A @('shell', 'rm', '-rf', $d)) }
        [void](A @('shell', 'rm', '-f', $remote))
        Bad "stopped: the pushed copy$(if ($dirs.Count) { ' and ATAK''s unpacked copy' }) deleted from the device; run this again"
        Finish
    }
    if ($dirs.Count -eq 0) { [void](A @('shell', 'rm', '-f', $remote)); Bad "ATAK has not imported the package (no unpacked copy in atak/tools/datapackage/files): the pushed copy deleted; run this again, and import it in ATAK when asked"; Finish }
    Ok "ATAK has imported the package (its unpacked copy found)"
    Phone "deleting every copy ATAK and the kit left on the device (D97)"
    foreach ($d in $dirs) { [void](A @('shell', 'rm', '-rf', $d)) }
    [void](A @('shell', 'rm', '-f', $remote))
    foreach ($f in Ours-On-Device) {
        if ($f -like '*/config/prefs/pet-win.pref') { if (Sh-Ok "grep -q Password0 '$f'") { [void](A @('shell', 'rm', '-f', $f)) } }
        else { [void](A @('shell', 'rm', '-f', $f)) }
    }
    $left = @(Ours-On-Device | Where-Object { -not ($_ -like '*/config/prefs/pet-win.pref') -or (Sh-Ok "grep -q Password0 '$_'") })
    if ($left.Count -eq 0) { Ok "no copy of the package, its .p12 files or its passwords is left in the device's storage (D97)" }
    else { Bad "still on the device after deleting: $($left -join ' '): run this again"; Finish }
    Say 'In ATAK, Settings > Network Preferences > TAK Servers now lists PET win (not connected until'
    Say "the servers run and '.\PET phone' or '.\PET bluestacks' links the device). Next: '.\PET key'."
    Finish
}

# --- key: the device's gateway key, typed into the plugin by adb (D111) ------
function Device-Key {
    $r = Linux @('sh', $LinuxScript, 'key')
    return (($r.Out | Select-Object -First 1) -as [string]).Trim()
}
function Cmd-Key([string]$mode) {
    Open-Report 'key'
    if (-not (Have-Distro) -or -not (Ensure-Running)) { Bad "the kit's distribution is not there: '.\PET start' and '.\PET secrets' first"; Finish }
    $k = Device-Key
    if (-not $k) { Bad "no key for $DeviceName in the kit's distribution: '.\PET secrets' first"; Finish }
    if ($k -notmatch '^[A-Za-z0-9]+$') { Bad "the key in the key set is not only letters and digits: '.\PET secrets' again"; Finish }
    if ($mode -eq 'show') {
        Info "the key is shown below on this screen only, at your request: not in this report, nor written anywhere"
        Write-Host ''
        Write-Host "    the key for $DeviceName`:   $k"
        Write-Host ''
        [void](Ask 'Type it into the plugin''s Type key box, tap Save, then press Enter here: the screen is then cleared.')
        Clear-Host
        Write-Host ([char]27 + '[3J') -NoNewline
        Ok "the screen and the Terminal's scrollback cleared"
        Finish
    }
    if (-not (Adb-Ready) -or -not (One-Device)) { Finish }
    if (-not (Installed $PluginPkg)) { Bad "the plugin is not on the device: '.\PET plugin <its SHA-256>' first"; Finish }
    Say 'On the device, in ATAK: the menu (three lines) > Lingua Link Ledger. At the top of its'
    Say 'pane tap Settings, then Type key. Tap the box, so that the keyboard opens.'
    $a = Ask 'Press Enter here once the box is open with the keyboard showing (or type s and Enter to stop):'
    if ($a -eq 's') { Bad "stopped: nothing typed"; Finish }
    Phone "typing the key into the box ($($k.Length) letters and digits; never written in a report)"
    if ((Adb @('-s', $script:Dev, 'shell', 'input', 'text', $k)).Code -eq 0) { Ok "the key typed into the device's box by adb" }
    else { Bad "adb could not type into the device: run this again, or '.\PET key show' to type it yourself"; Finish }
    Say 'On the device: tap Save. The plugin says: This phone''s key is saved.'
    $a = Ask 'Did it say so? (y or n)'
    if ($a -eq 'y' -or $a -eq 'yes') { Ok "the plugin has saved the key" } else { Bad "the key was not saved: run this again; or '.\PET key show' shows it, for you to type" }
    Finish
}

# --- up: TAK Server, the chain and the gateway, in the kit's distribution -----
function Stack-Up { return ((Linux @('sh', $LinuxScript, 'stack')).Code -eq 0) }
function Port-Answers([int]$p) {
    $c = New-Object System.Net.Sockets.TcpClient
    try { $t = $c.BeginConnect('127.0.0.1', $p, $null, $null); $ok = $t.AsyncWaitHandle.WaitOne(3000) -and $c.Connected; return $ok } catch { return $false } finally { $c.Close() }
}
function Cmd-Up {
    Open-Report 'up'
    if (-not (Have-Distro)) { Bad "run '.\PET check' and '.\PET start' first (the guide, sections 4.5 and 4.6)"; Finish }
    if (Desktop-Running) { Bad "Docker Desktop is running: quit it first"; Finish }
    $od = @(Other-Docker)
    if ($od.Count -gt 0) { Bad "another WSL distribution runs Docker Engine ($($od -join ', ')): wsl --terminate <its name> first"; Finish }
    if (-not (Net-Check)) { Finish }
    if (-not (Ensure-Running)) { Bad "the kit's distribution will not start: '.\PET start' again"; Finish }
    if (-not (Relay @('up'))) { Finish }
    foreach ($p in $Ports) {
        if (Port-Answers $p) { Ok "port $p answers on this PC's 127.0.0.1" } else { Bad "port $p`: nothing answers on this PC's 127.0.0.1: '.\PET up' again once; if it fails again, stop here, and report it with the kit's report" }
    }
    $wide = @()
    foreach ($p in $Ports) {
        foreach ($c in @(Get-NetTCPConnection -State Listen -LocalPort $p -ErrorAction SilentlyContinue)) {
            if ($c.LocalAddress -notin @('127.0.0.1', '::1')) { $wide += "$p on $($c.LocalAddress)" }
        }
    }
    if ($wide.Count -eq 0) { Ok "nothing listens for 8089, 8443, 5443 or 5480 on any address but this PC's own (127.0.0.1, ::1)" }
    else { Bad "listening beyond this PC: $($wide -join ', '): stop here, and report it with the kit's report" }
    Info "PET Dashboard, in this PC's own browser: http://127.0.0.1:5480/dashboard (D102, 1)"
    Finish
}

# --- phone and bluestacks: the start-up order that works (Corrections 3.52)
function Halt { Say "STOPPED: fix the cause, then run this again: it starts the device part over (the guide, section 10)." 'Red'; Finish }
function Stop-Now([string]$why) { Bad $why; Halt }
function Report-Mark {
    $r = Linux @('sh', $LinuxScript, 'mark')
    $m = (($r.Out | Select-Object -First 1) -as [string])
    if ($r.Code -eq 0 -and $m -match '^\d+$') { return [long]$m }
    return $null
}
function New-Reports([long]$mark) {
    $r = Linux @('sh', $LinuxScript, 'reports', "$mark")
    $l = (($r.Out | Select-Object -First 1) -as [string])
    if ($r.Code -eq 0 -and $l -match '^(\d+) (\d+) (\d+)$') { return [pscustomobject]@{ New = [int]$Matches[1]; NoFix = [int]$Matches[2]; NotManual = [int]$Matches[3] } }
    return $null
}
function Unlink-8089 { [void](Adb @('-s', $script:Dev, 'reverse', '--remove', 'tcp:8089')) }
function Device-Run([string]$mode) {
    $bs = ($mode -eq 'bluestacks')
    $cmd = if ($bs) { '.\PET bluestacks' } else { '.\PET phone' }
    if (-not (Adb-Ready) -or -not (One-Device) -or -not (Android-Ok)) { Halt }
    if ($bs -and -not $script:IsBs) { Stop-Now "this is a phone, not BlueStacks: '.\PET phone' links a phone" }
    if (-not $bs -and $script:IsBs) { Stop-Now "this is BlueStacks, not a phone: '.\PET bluestacks' links BlueStacks (its own position rules)" }
    if ((Have-Distro) -and (Stack-Up)) { Ok "TAK Server, the chain and the gateway are running ('.\PET up')" } else { Stop-Now "the servers are not running: '.\PET up' first" }
    if (-not (Installed $AtakPkg)) { Stop-Now "ATAK is not on the device: '.\PET atak' first" }
    if (Installed $PluginPkg) { Plugin-Note (Version-Of $PluginPkg) } else { Stop-Now "the plugin is not on the device: '.\PET plugin <its SHA-256>' first" }
    $loc = Location-State
    if ($bs) {
        # BlueStacks gives Android the PC's own position when its Location is
        # on, and once turned it on by itself at a start (Corrections 3.60).
        if ($loc -ne 'off') { Stop-Now "BlueStacks' Location is $loc`: in the instance, Settings > Location, turn it off (BlueStacks would give ATAK this PC's own position); nothing was linked" }
        Ok "BlueStacks' Location is off (read only: the kit changes no device setting)"
    } else {
        $wifi = Wifi-State
        if ($loc -ne 'on') { Stop-Now "the phone's Location is $loc`: turn it on (ATAK takes the phone's position from Location and Wi-Fi)" }
        if ($wifi -ne 'on') { Stop-Now "the phone's Wi-Fi is $wifi`: turn it on (it helps Location find the phone indoors)" }
        Ok "the phone's Location and Wi-Fi are on (read only: the kit changes no phone setting)"
    }
    Phone "removing any old links (adb reverse --remove-all)"
    [void](Adb @('-s', $script:Dev, 'reverse', '--remove-all'))
    if (Links) { Stop-Now "old links remain ($(Links)): unplug the cable and plug it in again (BlueStacks: close its instance and start it again)" }
    Phone "force stopping ATAK (as Settings > Apps > ATAK > Force stop; a swipe does not stop it)"
    if (-not (Stop-Atak)) { Stop-Now "ATAK did not stop: on the device, Settings > Apps > ATAK > Force stop" }
    Wait-S 10 "waiting for ATAK's old connections to close"
    Phone "linking 8443 and 5443 (not 8089 yet)"
    if (-not (Link 8443 -Retry)) { Stop-Now "port 8443 could not be linked (ATAK may hold it)" }
    if (-not (Link 5443 -Retry)) { Stop-Now "port 5443 could not be linked: unplug the cable and plug it in again" }
    if ((Links) -ne '5443 8443') { Stop-Now "the links are not 8443 and 5443 alone: $(Links)" }
    Ok "linked: 8443 and 5443"
    Phone "opening ATAK"
    [void](A @('shell', 'am', 'start', '-a', 'android.intent.action.MAIN', '-c', 'android.intent.category.LAUNCHER', '-n', $AtakLaunch))
    $i = 0
    while (-not (Atak-Running)) { $i++; if ($i -gt 20) { Stop-Now "ATAK did not start within 20 seconds" }; Pause-S 1 }
    Ok "ATAK is running"
    if ($bs) {
        Say 'In BlueStacks: if ATAK shows a GNSS Warning, tap OK, leave Location off, and go back to ATAK.'
        Say 'Then set ATAK''s position by hand on a public place, never your home: tap the red NO GNSS'
        Say 'text (bottom right), then tap the map at that place. The box then shows a position.'
    } else {
        Say 'On the phone: if ATAK asks to use your location, Allow. Then wait until ATAK''s location'
        Say 'box (bottom right) shows a position, not NO GNSS: indoors, a minute or two.'
    }
    Say '8089 is not linked yet: nothing reaches TAK Server until you press Enter.'
    $a = Ask 'Press Enter here once the box shows a position (or type s and Enter to stop):'
    if ($a -eq 's') { Stop-Now "you stopped while waiting for ATAK's position: 8089 not linked, nothing reached TAK Server" }
    if (-not (Atak-Running)) { Stop-Now "ATAK is not running: 8089 was not linked" }
    $loc = Location-State
    if ($bs -and $loc -ne 'off') { Stop-Now "BlueStacks' Location is now $loc`: turn it off in the instance; 8089 was not linked, nothing reached TAK Server" }
    if (-not $bs -and $loc -ne 'on') { Stop-Now "the phone's Location is now off: 8089 was not linked" }
    $mark = Report-Mark
    if ($null -eq $mark) { Stop-Now "TAK Server's database could not be read: '.\PET up' again" }
    Phone "linking 8089: ATAK can now reach TAK Server"
    if (-not (Link 8089)) { Stop-Now "port 8089 could not be linked" }
    if ((Links) -ne '5443 8089 8443') { Stop-Now "the links are not the three: $(Links)" }
    Ok "linked: 8443, 5443 and 8089"
    Info "waiting for ATAK to connect to TAK Server (up to $PhoneWait s; ATAK's connection indicator turns green)"
    $t = 0
    while ($true) {
        $r = New-Reports $mark
        if ($r) {
            if ($r.NoFix -gt 0) { Unlink-8089; Stop-Now "ATAK sent TAK Server a no-fix report ($($r.NoFix) of $($r.New) new): it had no position yet. 8089 is unlinked. Wait until ATAK's box shows a position before you press Enter" }
            if ($bs -and $r.NotManual -gt 0) { Unlink-8089; Stop-Now "ATAK sent TAK Server a report that is not a manual point: BlueStacks gave Android a position (its Location may have come on). 8089 is unlinked; turn Location off in the instance, then this again; '.\PET clear-reports' deletes that report" }
            if ($r.New -gt 0) { break }
        }
        if ($t -ge $PhoneWait) { Unlink-8089; Stop-Now "ATAK sent TAK Server no report within $PhoneWait s: 8089 is unlinked; check that PET win is in ATAK's TAK Servers (6.1), then this again" }
        Pause-S 3
        $t += 3
    }
    Ok "ATAK is connected to TAK Server: its first report after about $t s"
    Pause-S 5
    $r = New-Reports $mark
    if (-not $r) { Stop-Now "TAK Server's database could not be read" }
    if ($r.NoFix -gt 0) { Unlink-8089; Stop-Now "ATAK sent TAK Server a no-fix report ($($r.NoFix) of $($r.New) new): 8089 is unlinked" }
    if ($bs -and $r.NotManual -gt 0) { Unlink-8089; Stop-Now "ATAK sent TAK Server a report that is not a manual point: 8089 is unlinked; turn Location off in the instance, then this again" }
    if ($bs) { Ok "TAK Server's new reports from BlueStacks: $($r.New), each your manual point (no no-fix report, no other position)" }
    else {
        Ok "TAK Server's new reports from the phone: $($r.New), each with a real position (no no-fix report at 0, 0)"
        Warn "TAK Server on this PC now holds your phone's real position: clear it afterwards with '.\PET clear-reports' (the guide, section 9.1)"
    }
    Say 'In ATAK: the menu > Lingua Link Ledger; tap Status at the top of its pane.'
    $a = Ask 'Does Status read "Reachable: chain ID 31337 (Hardhat).", with the key set? (y or n)'
    if ($a -eq 'y' -or $a -eq 'yes') { Ok "Status: Reachable, chain ID 31337 (Hardhat), the key set" }
    else {
        Bad "Status did not read Reachable (the guide, section 10, Status)"
        Say 'The device stays linked and connected. Once Status reads Reachable, carry on; or run this again.'
        Finish
    }
    Say "READY: the device is linked and connected. If anything goes wrong on it, run '$cmd'" 'Green'
    Say 'again: it starts the device part over. The chain and its records are kept.' 'Green'
    Finish
}
function Cmd-Phone { Open-Report 'phone'; Device-Run 'phone' }
function Cmd-BlueStacks { Open-Report 'bluestacks'; Device-Run 'bluestacks' }

# --- bluestacks-camera [undo]: the instance's camera set to your own webcam ---
# Only when BlueStacks' camera preview stays blank (Corrections 3.60: on
# "Windows default", and with its ffmpeg backend, no frames came; the webcam
# by name with the qt backend worked). It changes only that instance's
# camera setting (its webcam and BlueStacks' camera backend), keeps a copy
# of BlueStacks' file, and "undo" puts the two values back.
$CamNote = Join-Path $St 'bluestacks-camera.txt'
function Set-ConfLine([string]$text, [string]$key, [string]$value) {
    $pat = '(?m)^' + [regex]::Escape($key) + '="[^"\r\n]*"'
    if ([regex]::IsMatch($text, $pat)) { return [regex]::Replace($text, $pat, ($key + '="' + $value.Replace('$', '$$') + '"')) }
    $nl = if ($text -match "`r`n") { "`r`n" } else { "`n" }
    return ($text.TrimEnd("`r", "`n") + $nl + $key + '="' + $value + '"' + $nl)
}
function Cmd-BsCamera([string]$mode) {
    Open-Report 'bluestacks-camera'
    if (-not (Test-Path -LiteralPath $BsConf)) { Bad "BlueStacks 5 is not installed here (no $BsConf)"; Finish }
    if (Get-Process -Name 'HD-Player' -ErrorAction SilentlyContinue) { Bad "BlueStacks is running: close its window (its X, then Close), then run this again"; Finish }
    $text = [IO.File]::ReadAllText($BsConf)
    if ($mode -eq 'undo') {
        if (-not (Test-Path -LiteralPath $CamNote)) { Bad "nothing to undo: bluestacks-camera has not changed BlueStacks' camera from this kit"; Finish }
        $n = @{}
        foreach ($l in [IO.File]::ReadAllLines($CamNote)) { if ($l -match '^(\w+)=(.*)$') { $n[$Matches[1]] = $Matches[2] } }
        $text = Set-ConfLine $text "bst.instance.$($n.instance).camera_device" $n.device
        $text = Set-ConfLine $text "bst.instance.$($n.instance).camera_backend" $n.backend
        try { [IO.File]::WriteAllText($BsConf, $text, (New-Object Text.UTF8Encoding($false))) } catch { Bad "BlueStacks' settings file cannot be written: $($_.Exception.Message)"; Finish }
        Remove-Item -LiteralPath $CamNote -Force
        Ok "BlueStacks' camera for its instance $($n.instance) put back: `"$($n.device)`", backend $($n.backend)"
        Finish
    }
    $conf = Read-BsConf
    $inst = @($conf.Keys | Where-Object { $_ -match '^bst\.instance\.([A-Za-z0-9_]+)\.display_name$' } | ForEach-Object { ($_ -split '\.')[2] } | Sort-Object)
    $want = @($inst | Where-Object { $_ -like 'Rvc*' -or $_ -like 'Pie*' })
    if ($want.Count -eq 0) { Bad "BlueStacks has no Android 11 or Pie 64-bit instance: make one in its Multi-Instance Manager first (the guide, section 5B)"; Finish }
    $pick = $want[0]
    if ($want.Count -gt 1) {
        for ($i = 0; $i -lt $want.Count; $i++) { Say ("  {0}. {1} ({2})" -f ($i + 1), $conf["bst.instance.$($want[$i]).display_name"], $want[$i]) }
        $a = Ask 'Which instance is ATAK''s? Type its number and Enter:'
        if ($a -notmatch '^\d+$' -or [int]$a -lt 1 -or [int]$a -gt $want.Count) { Bad "no instance chosen: nothing changed"; Finish }
        $pick = $want[[int]$a - 1]
    }
    $cams = @(Get-PnpDevice -Class Camera, Image -PresentOnly -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'OK' } | ForEach-Object { $_.FriendlyName } | Sort-Object -Unique)
    if ($cams.Count -eq 0) { Bad "Windows lists no working webcam: plug one in, or Type the ID in the plugin (the guide, section 8.5)"; Finish }
    $cam = $cams[0]
    if ($cams.Count -gt 1) {
        for ($i = 0; $i -lt $cams.Count; $i++) { Say ("  {0}. {1}" -f ($i + 1), $cams[$i]) }
        $a = Ask 'Which webcam? Type its number and Enter:'
        if ($a -notmatch '^\d+$' -or [int]$a -lt 1 -or [int]$a -gt $cams.Count) { Bad "no webcam chosen: nothing changed"; Finish }
        $cam = $cams[[int]$a - 1]
    }
    $oldDev = $conf["bst.instance.$pick.camera_device"]; if (-not $oldDev) { $oldDev = 'Windows default' }
    $oldBack = $conf["bst.instance.$pick.camera_backend"]; if (-not $oldBack) { $oldBack = 'ffmpeg' }
    $bak = Join-Path $St ('bluestacks.conf.' + (Get-Date).ToUniversalTime().ToString('yyyyMMddTHHmmssZ') + '.copy')
    Copy-Item -LiteralPath $BsConf -Destination $bak -Force
    $text = Set-ConfLine $text "bst.instance.$pick.camera_device" $cam
    $text = Set-ConfLine $text "bst.instance.$pick.camera_backend" 'qt'
    try { [IO.File]::WriteAllText($BsConf, $text, (New-Object Text.UTF8Encoding($false))) }
    catch { Bad "BlueStacks' settings file cannot be written ($($_.Exception.Message)): choose the webcam in BlueStacks' Settings > Devices > Camera instead"; Finish }
    if (-not (Test-Path -LiteralPath $CamNote)) { Set-Content -LiteralPath $CamNote -Value @("instance=$pick", "device=$oldDev", "backend=$oldBack") -Encoding ASCII }
    Ok "BlueStacks' camera for $($conf["bst.instance.$pick.display_name"]): `"$cam`" with the qt backend (it was `"$oldDev`", $oldBack)"
    Info "nothing else in BlueStacks' file changed; a copy of it before: state\$(Split-Path -Leaf $bak)"
    Say "To undo it: '.\PET bluestacks-camera undo' (with BlueStacks closed). Typing the ID stays the fallback."
    Finish
}

# --- end: the run's record list saved first, then everything stopped --------
function Cmd-End {
    Open-Report 'end'
    $running = (Have-Distro) -and ((Running-Distros) -contains $Distro)
    if ($running -and (Stack-Up)) {
        New-Item -ItemType Directory -Force -Path (Join-Path $Kit 'records') | Out-Null
        $f = Join-Path $Kit ('records\PET_Records_' + (Get-Date).ToString('yyyy-MM-dd_HHmmss') + '.txt')
        $r = Linux @('sh', $LinuxScript, 'records')
        if ($r.Code -eq 0 -and ($r.Out -match '^Records: \d+$')) {
            [IO.File]::WriteAllText($f, (($r.Out -join "`n") + "`n"))
            Ok "the record list saved before anything stopped: records\$(Split-Path -Leaf $f) ($(@($r.Out | Where-Object { $_ -match '^Record \d+$' }).Count) records; no positions)"
        } else {
            Bad "the chain is running but its record list could not be saved: nothing was stopped"
            Say "NOT SAFE TO CLOSE YET: '.\PET status', then this again." 'Red'
            Finish
        }
        $n = ((Linux @('sh', $LinuxScript, 'positions')).Out | Select-Object -First 1)
        if ($n -match '^\d+$') {
            if ([int]$n -eq 0) { Ok "TAK Server holds no report with a position" }
            else { Warn "TAK Server holds $n reports with a position (a phone's real one, or BlueStacks' manual point): to clear them, '.\PET up', then '.\PET clear-reports' (the guide, section 9.1)" }
        } else { Info "TAK Server's reports could not be counted" }
    } else { Info "the servers are not running: no record list to save" }
    $pidf = Join-Path $St 'scrcpy.pid'
    if (Test-Path -LiteralPath $pidf) {
        $sp = Get-Process -Id ([int](Get-Content -LiteralPath $pidf)) -ErrorAction SilentlyContinue
        if ($sp -and $sp.ProcessName -eq 'scrcpy') { Stop-Process -Id $sp.Id -Force; Info "the scrcpy window the kit opened is closed" }
        Remove-Item -LiteralPath $pidf -Force
    }
    Device-Off
    if ($running) {
        [void](Relay @('down'))
        $r = Wsl-Mgmt @('--terminate', $Distro)
        if ($r.Code -eq 0) { Ok "the kit's distribution stopped (your other distributions untouched)" } else { Bad "wsl --terminate $Distro`: $($r.Out -join ' ')" }
    } else { Info "the kit's distribution is not running" }
    if (Test-Path -LiteralPath $Adb -PathType Leaf) { [void](Adb @('kill-server')); Info "adb stopped" }
    if ($script:fail -eq 0) {
        Say 'READY TO CLOSE: everything is stopped. The device keeps every record it saved.' 'Green'
        Say 'Set the phone''s Location and Wi-Fi as you like them, and unplug it (or close BlueStacks).' 'Green'
    } else { Say "NOT SAFE TO CLOSE YET: see the FAIL lines above, then run '.\PET end' again." 'Red' }
    Finish
}

function Cmd-ClearReports {
    Open-Report 'clear-reports'
    if (-not (Have-Distro) -or -not (Ensure-Running)) { Bad "the servers are not running: '.\PET up' first"; Finish }
    [void](Relay @('clear-reports'))
    Finish
}
function Cmd-Status {
    Open-Report 'status'
    if (-not (Have-Distro)) { Info "the kit's distribution, $Distro, is not made yet ('.\PET start')"; Finish }
    if ((Running-Distros) -contains $Distro) { Ok "the kit's distribution, $Distro, is running"; [void](Relay @('status')) }
    else { Info "the kit's distribution, $Distro, is not running ('.\PET start')" }
    Finish
}
function Cmd-Down {
    Open-Report 'down'
    Device-Off
    if ((Have-Distro) -and ((Running-Distros) -contains $Distro)) { [void](Relay @('down')) } else { Info "the kit's distribution is not running" }
    Finish
}
function Cmd-Stop {
    Open-Report 'stop'
    Device-Off
    if ((Have-Distro) -and ((Running-Distros) -contains $Distro)) {
        [void](Relay @('down'))
        $r = Wsl-Mgmt @('--terminate', $Distro)
        if ($r.Code -eq 0) { Ok "the kit's distribution stopped" } else { Bad "wsl --terminate $Distro`: $($r.Out -join ' ')" }
    } else { Info "the kit's distribution is not running" }
    if (Test-Path -LiteralPath $Adb -PathType Leaf) { [void](Adb @('kill-server')); Info "adb stopped" }
    Finish
}

# --- screen: scrcpy, optional, to show a phone on this PC's screen ----------
function Cmd-Screen {
    Open-Report 'screen'
    $exe = Join-Path $ScrcpyDir 'scrcpy.exe'
    if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { Bad "no $exe`: download scrcpy-win64-v5.0.1.zip and unzip it in your Downloads folder (the guide, section 8.8)"; Finish }
    if ((Sha $exe) -ne $ScrcpyExeSha) { Bad "refused: scrcpy.exe is not scrcpy 5.0.1's, by its SHA-256: download it again (the guide, section 8.8)"; Finish }
    Ok "scrcpy.exe is scrcpy 5.0.1's, by its SHA-256"
    if (-not (Adb-Ready) -or -not (One-Device)) { Finish }
    $env:ADB = $Adb   # scrcpy runs the kit's adb, never its own copy
    Phone "scrcpy puts its small server in /data/local/tmp on the device and removes it when it stops"
    $p = Start-Process -FilePath $exe -ArgumentList @("--serial=$($script:Dev)", '--no-control', '--no-audio', '--window-title=PET: the device') -PassThru -WindowStyle Minimized
    Set-Content -LiteralPath (Join-Path $St 'scrcpy.pid') -Value $p.Id -Encoding ASCII
    Ok "scrcpy started in its own window (read only: it shows the device, it does not control it); '.\PET end' closes it"
    Finish
}

# --- remove: when the demonstrations are over -------------------------------
function Cmd-Remove {
    Open-Report 'remove'
    if (-not (Have-Distro)) { Info "the kit's distribution, $Distro, is not there: nothing to remove"; Finish }
    Say "This deletes the kit's WSL distribution, ${Distro}: TAK Server, the chain, their data and the key"
    Say 'set inside it. Your own WSL distributions, the package and the kit''s folder are not touched.'
    $a = Ask 'Type remove and Enter to delete it (anything else stops):'
    if ($a -ne 'remove') { Info "nothing deleted"; Finish }
    Device-Off
    if ((Running-Distros) -contains $Distro) { [void](Relay @('down')) }
    [void](Wsl-Mgmt @('--terminate', $Distro))
    $r = Wsl-Mgmt @('--unregister', $Distro)
    if ($r.Code -eq 0 -and -not (Have-Distro)) { Ok "the kit's WSL distribution, $Distro, deleted" } else { Bad "wsl --unregister $Distro`: $($r.Out -join ' ')" }
    if ((Test-Path -LiteralPath $DistroDir) -and -not (Get-ChildItem -LiteralPath $DistroDir -Force)) { Remove-Item -LiteralPath $DistroDir -Force }
    Remove-Item -LiteralPath (Join-Path $St 'check-ok') -Force -ErrorAction SilentlyContinue
    Finish
}

function Cmd-Help {
    Open-Report 'help'
    Say 'PET Windows kit. In a Terminal opened in the kit''s folder, each as .\PET <command>:'
    Say '  check           the kit and this PC; first, once (the guide, 4.5)'
    Say '  start           the kit''s own WSL distribution, Docker Engine, the images (4.6)'
    Say '  build-tak       TAK Server from the package''s tak.gov files (4.7)'
    Say '  secrets         key set 1 into the kit''s distribution (4.9)'
    Say '  device          what is on the phone or BlueStacks; changes nothing (5.2)'
    Say '  atak            ATAK from the package''s atak.apk, on a device with none (5.4)'
    Say '  plugin <SHA-256>  the PET plugin installed or updated (5.5)'
    Say '  maps            the two USGS map sources into ATAK (7)'
    Say '  package         the connection package, imported by ATAK, every copy deleted (6.1)'
    Say '  key [show]      the gateway key typed into the plugin (6.2)'
    Say '  up              TAK Server, the chain and the gateway (8.2)'
    Say '  phone           links a phone; run it again to recover (8.3)'
    Say '  bluestacks      links BlueStacks; run it again to recover (8.3B)'
    Say '  bluestacks-camera [undo]  BlueStacks'' camera set to your webcam, or put back (5B)'
    Say '  end             saves the record list, then stops everything (8.7)'
    Say '  clear-reports   deletes the positions TAK Server stored (9.1)'
    Say '  screen          scrcpy, optional, shows a phone on this PC (8.8)'
    Say '  status | down | stop | remove'
    Finish
}

switch ($Command.ToLowerInvariant()) {
    'check' { Cmd-Check }
    'start' { Cmd-Start }
    'build-tak' { Cmd-BuildTak }
    'secrets' { Cmd-Secrets }
    'device' { Cmd-Device }
    'atak' { Cmd-Atak }
    'plugin' { Cmd-Plugin $Arg1 }
    'maps' { Cmd-Maps }
    'package' { Cmd-Package }
    'key' { Cmd-Key $Arg1 }
    'up' { Cmd-Up }
    'phone' { Cmd-Phone }
    'bluestacks' { Cmd-BlueStacks }
    'bluestacks-camera' { Cmd-BsCamera $Arg1 }
    'end' { Cmd-End }
    'clear-reports' { Cmd-ClearReports }
    'status' { Cmd-Status }
    'down' { Cmd-Down }
    'stop' { Cmd-Stop }
    'screen' { Cmd-Screen }
    'remove' { Cmd-Remove }
    default { Cmd-Help }
}
