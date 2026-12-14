# PET (D115, 2; the trims of Corrections 3.61, h): pet-win.ps1's own tests,
# its Windows side only (the Linux side is the Mac's tested deploy scripts,
# and pet-wsl.sh runs for real in the test on this PC). Stand-ins for adb.exe
# and wsl.exe answer from a state file and log every call; everything runs
# from a folder whose path has spaces, as a user name with spaces would give.
#   powershell -NoProfile -ExecutionPolicy Bypass -File deploy\winkit\test-pet-win.ps1
$ErrorActionPreference = 'Continue'
$Src = $PSScriptRoot
$Root = Join-Path ([IO.Path]::GetTempPath()) ('PET kit test ' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$HomeT = Join-Path $Root 'Test User With Spaces'
$Kit = Join-Path $HomeT 'PET-win-kit'
$Dl = Join-Path $HomeT 'Downloads'
$Pkg = Join-Path $Dl 'Windows+Android_Bluestack'
$Bin = Join-Path $Root 'stand ins'
New-Item -ItemType Directory -Force -Path $Kit, $Pkg, $Bin, (Join-Path $Dl 'platform-tools') | Out-Null
Copy-Item -LiteralPath (Join-Path $Src 'pet-win.ps1') -Destination $Kit
$script:passed = 0; $script:failed = 0
function T([bool]$cond, [string]$what) {
    if ($cond) { $script:passed++; Write-Host "PASS $what" } else { $script:failed++; Write-Host "FAIL $what" -ForegroundColor Red }
}
$StateF = Join-Path $Root 'state.json'
$CallsF = Join-Path $Root 'calls.log'
function Set-State($h) { $h | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $StateF -Encoding UTF8 }
# --- the stand-ins ------------------------------------------------------------
$standin = @'
# No param block: every argument ("-a", "-s", "-d" too) arrives as plain text in $args.
$a = @($args | ForEach-Object { "$_" })
$root = Split-Path -Parent $PSScriptRoot
$s = Get-Content -LiteralPath (Join-Path $root 'state.json') -Raw | ConvertFrom-Json
Add-Content -LiteralPath (Join-Path $root 'calls.log') -Value ("TOOL " + ($a -join ' | '))
$j = $a -join ' '
function Bump([string]$k) { $n = [int]$s.$k; $s.$k = $n + 1; $s | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $root 'state.json') -Encoding UTF8; return $n }
if ($env:STANDIN -eq 'adb') {
    if ($j -eq 'version') { 'Android Debug Bridge version 1.0.41'; 'Version 37.0.1-15733141'; exit 0 }
    if ($j -eq 'devices') { 'List of devices attached'; foreach ($d in $s.devices) { "$d" }; ''; exit 0 }
    if ($a[0] -eq 'disconnect') { $s.devices = @($s.devices | Where-Object { $_ -notlike "$($a[1])*" }); $s | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $root 'state.json') -Encoding UTF8; "disconnected $($a[1])"; exit 0 }
    if ($a[0] -eq 'kill-server') { exit 0 }
    if ($a[0] -eq '-s') {
        $r = $a[2..($a.Count - 1)] -join ' '
        if ($r -eq 'shell getprop ro.product.model') { 'Test model'; exit 0 }
        if ($r -eq 'shell getprop ro.build.version.release') { '11'; exit 0 }
        if ($r -eq 'shell getprop ro.build.version.sdk') { "$($s.sdk)"; exit 0 }
        if ($r -like 'shell pm list packages *') { if ($s.installed -contains $a[-1]) { "package:$($a[-1])" }; exit 0 }
        if ($r -like 'shell dumpsys package com.atakmap.app.civ') { '    versionName=5.8.0.6 (bf63dbe)'; exit 0 }
        if ($r -like 'shell dumpsys package com.atakmap.android.lingualinkledger.plugin') { '    versionName=1.0 (bebad572) - [5.8.0]'; exit 0 }
        if ($r -eq 'shell cmd location is-location-enabled') { $n = Bump 'locReads'; $l = @($s.location); "$($l[[math]::Min($n, $l.Count - 1)])"; exit 0 }
        if ($r -eq 'shell settings get secure location_mode') { 'null'; exit 0 }
        if ($r -eq 'shell settings get secure location_providers_allowed') { "$($s.providers)"; exit 0 }
        if ($r -eq 'shell settings get global wifi_on') { '1'; exit 0 }
        if ($r -eq 'reverse --list') { foreach ($p in $s.links) { "host-1 tcp:$p tcp:$p" }; exit 0 }
        if ($r -eq 'reverse --remove-all') { $s.links = @(); $s | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $root 'state.json') -Encoding UTF8; exit 0 }
        if ($r -like 'reverse --remove tcp:*') { $p = [int]$a[-1].Substring(4); $s.links = @($s.links | Where-Object { $_ -ne $p }); $s | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $root 'state.json') -Encoding UTF8; exit 0 }
        if ($r -like 'reverse tcp:*') { $p = [int]$a[3].Substring(4); $s.links = @(@($s.links) + $p | Sort-Object -Unique); $s | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $root 'state.json') -Encoding UTF8; exit 0 }
        if ($r -like 'shell am force-stop *') { $s.atak = $false; $s | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $root 'state.json') -Encoding UTF8; exit 0 }
        if ($r -like 'shell am start *') { $s.atak = $true; $s | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $root 'state.json') -Encoding UTF8; exit 0 }
        if ($r -like 'shell pidof *') { if ($s.atak) { '4242' }; exit 0 }
        if ($r -like 'shell input text *') { exit 0 }
        if ($r -like 'install *') { 'Success'; exit 0 }
        exit 0
    }
    exit 0
}
# wsl.exe
if ($j -eq '-l -q') { foreach ($d in $s.distros) { "$d" }; exit 0 }
if ($j -eq '-l --running -q') { foreach ($d in $s.running) { "$d" }; exit 0 }
if ($j -like '-d PET -u root --exec sh /opt/pet/kit/pet-wsl.sh *') {
    $c = $a[7]
    if ($c -eq 'stack') { exit 0 }
    if ($c -eq 'mark') { '100'; exit 0 }
    if ($c -eq 'reports') { "$($s.reports)"; exit 0 }
    if ($c -eq 'key') { 'TESTKEYabcdefghijklmnop0123456789'; exit 0 }
    'PASS stand-in ' + $c; exit 0
}
if ($j -like '-d PET -u root --exec true') { exit 0 }
if ($j -like '-d * --exec pidof dockerd') { if ($s.otherDocker) { '777' }; exit 0 }
exit 0
'@
Set-Content -LiteralPath (Join-Path $Bin 'standin.ps1') -Value $standin -Encoding UTF8
Set-Content -LiteralPath (Join-Path $Bin 'adb.cmd') -Value "@echo off`r`nset STANDIN=adb`r`npowershell.exe -NoProfile -ExecutionPolicy Bypass -File `"%~dp0standin.ps1`" %*`r`n" -Encoding ASCII
Set-Content -LiteralPath (Join-Path $Bin 'wsl.cmd') -Value "@echo off`r`nset STANDIN=wsl`r`npowershell.exe -NoProfile -ExecutionPolicy Bypass -File `"%~dp0standin.ps1`" %*`r`n" -Encoding ASCII
$env:PET_WIN_HOME = $HomeT
$env:PET_ADB = Join-Path $Bin 'adb.cmd'
$env:PET_WSL_EXE = Join-Path $Bin 'wsl.cmd'
$env:PET_TEST_NOSLEEP = '1'
$env:PET_PHONE_WAIT = '6'
function Has($lines, [string]$pat) { return (@($lines | Where-Object { $_ -match $pat })).Count -gt 0 }
function Run([string]$cmd, [string]$arg = '', [string[]]$answers = @()) {
    Remove-Item -LiteralPath $CallsF -ErrorAction SilentlyContinue
    $o = ($answers -join "`n") | & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Kit 'pet-win.ps1') $cmd $arg 2>&1
    $calls = if (Test-Path -LiteralPath $CallsF) { Get-Content -LiteralPath $CallsF } else { @() }
    $rep = Get-ChildItem -LiteralPath (Join-Path $Kit 'state') -Filter "report-$cmd-*" | Sort-Object LastWriteTime | Select-Object -Last 1
    return [pscustomobject]@{ Out = ($o -join "`n"); Code = $LASTEXITCODE; Calls = $calls; Report = $(if ($rep) { Get-Content -LiteralPath $rep.FullName -Raw } else { '' }) }
}
$base = @{ devices = @('emulator-5554	device'); sdk = 30; installed = @('com.atakmap.app.civ', 'com.atakmap.android.lingualinkledger.plugin'); location = @('false'); providers = ''; locReads = 0; links = @(); atak = $false; reports = '2 0 0'; distros = @('PET'); running = @('PET'); otherDocker = $false }
function Fresh([hashtable]$over = @{}) { $h = $base.Clone(); foreach ($k in $over.Keys) { $h[$k] = $over[$k] }; Set-State $h }

# 1. the plugin's SHA-256 (D47)
$apk = Join-Path $Pkg 'ATAK-Plugin-lingualinkledger-1.0-bebad572-5.8.0-civ-debug.apk'
[IO.File]::WriteAllBytes($apk, [byte[]](1..64))
$good = (Get-FileHash -LiteralPath $apk).Hash.ToLowerInvariant()
Fresh
$r = Run 'plugin'
T ($r.Code -ne 0 -and $r.Out -match 'give the plugin''s SHA-256') "plugin: no SHA-256 given is refused"
$r = Run 'plugin' ('0' * 64)
T ($r.Code -ne 0 -and $r.Out -match 'refused: the plugin''s SHA-256 is') "plugin: a wrong SHA-256 is refused"
T (-not (Has $r.Calls 'install')) "plugin: nothing installed when refused"
$r = Run 'plugin' $good
T ($r.Out -match 'the plugin''s SHA-256 is the one you were sent' -and $r.Out -match 'already bebad572') "plugin: the right SHA-256 passes; bebad572 already there, nothing installed"

# 2. one device: BlueStacks' twin serial, two devices, unauthorized
Fresh @{ devices = @('emulator-5554	device', '127.0.0.1:5555	device') }
$r = Run 'device'
T (Has $r.Calls 'disconnect \| 127.0.0.1:5555') "device: BlueStacks' 127.0.0.1 twin disconnected"
T ($r.Code -eq 0 -and $r.Out -match 'BlueStacks attached and allowed') "device: then one BlueStacks device, its emulator serial kept"
Fresh @{ devices = @('ABC123	device', 'emulator-5554	device') }
$r = Run 'device'
T ($r.Code -ne 0 -and $r.Out -match '2 Android devices are attached') "device: a phone and BlueStacks together are refused"
Fresh @{ devices = @('ABC123	unauthorized') }
$r = Run 'device'
T ($r.Code -ne 0 -and $r.Out -match 'has not allowed this PC yet') "device: an unauthorized phone is refused"
T (-not ($r.Report -match 'ABC123')) "device: no serial number in the report"
Fresh @{ sdk = 25 }
$r = Run 'atak'
T ($r.Code -ne 0 -and $r.Out -match 'ATAK 5.8 needs Android 8.0') "atak: Android older than 8.0 refused"

# 3. bluestacks: the Location guards and the manual-point guard
Fresh @{ location = @('true') }
$r = Run 'bluestacks'
T ($r.Code -ne 0 -and $r.Out -match "BlueStacks' Location is on" -and -not (Has $r.Calls 'reverse \| tcp:')) "bluestacks: Location on refused before any link"
Fresh @{ location = @('false', 'true') }
$r = Run 'bluestacks' '' @('')
T ($r.Code -ne 0 -and $r.Out -match "Location is now on" -and -not (Has $r.Calls 'tcp:8089 \| tcp:8089')) "bluestacks: Location on at the second read stops before 8089"
Fresh @{ reports = '1 0 1' }
$r = Run 'bluestacks' '' @('')
T ($r.Code -ne 0 -and $r.Out -match 'not a manual point' -and (Has $r.Calls 'reverse \| --remove \| tcp:8089')) "bluestacks: a report that is not a manual point unlinks 8089 and stops"
Fresh @{ reports = '1 1 0' }
$r = Run 'bluestacks' '' @('')
T ($r.Code -ne 0 -and $r.Out -match 'no-fix report' -and (Has $r.Calls 'reverse \| --remove \| tcp:8089')) "bluestacks: a no-fix report unlinks 8089 and stops"
Fresh
$r = Run 'bluestacks' '' @('', 'y')
T ($r.Code -eq 0 -and $r.Out -match 'READY: the device is linked') "bluestacks: Location off, manual points: READY"
$order = @($r.Calls | Where-Object { $_ -match 'reverse \| (--remove-all|tcp:\d+)|am \| (force-stop|start)' } | ForEach-Object { if ($_ -match 'tcp:(\d+)') { $Matches[1] } elseif ($_ -match 'force-stop') { 'stop' } elseif ($_ -match 'remove-all') { 'unlink' } else { 'open' } })
T ((($order | Select-Object -Unique) -join ' ') -eq 'unlink stop 8443 5443 open 8089') "bluestacks: the order: unlink, force stop, 8443, 5443, ATAK opened, then 8089"
Fresh @{ devices = @('ABC123	device') }
$r = Run 'bluestacks' '' @('')
T ($r.Code -ne 0 -and $r.Out -match 'this is a phone, not BlueStacks') "bluestacks: a phone is sent to '.\PET phone'"

# 3b. Android 9 (BlueStacks' Pie 64-bit): no "cmd location", location_mode null
Fresh @{ sdk = 28; location = @('No shell command implementation.'); providers = 'gps' }
$r = Run 'bluestacks'
T ($r.Code -ne 0 -and $r.Out -match "BlueStacks' Location is on") "bluestacks, Android 9: providers 'gps' read as Location on, refused"
Fresh @{ sdk = 28; location = @('No shell command implementation.'); providers = '' }
$r = Run 'bluestacks' '' @('', 'y')
T ($r.Code -eq 0 -and $r.Out -match "BlueStacks' Location is off") "bluestacks, Android 9: no providers read as Location off: READY"

# 4. phone: Location must be on
Fresh @{ devices = @('ABC123	device'); location = @('false') }
$r = Run 'phone' '' @('')
T ($r.Code -ne 0 -and $r.Out -match "the phone's Location is off") "phone: Location off refused"
Fresh @{ devices = @('ABC123	device'); location = @('true'); reports = '2 0 2' }
$r = Run 'phone' '' @('', 'y')
T ($r.Code -eq 0 -and $r.Out -match 'READY') "phone: Location and Wi-Fi on, real positions: READY"

# 5. the key: typed, never in the report
Fresh
$r = Run 'key' '' @('', 'y')
T (Has $r.Calls 'input \| text \| TESTKEY') "key: typed into the device by adb"
T (-not ($r.Report -match 'TESTKEY') -and -not ($r.Out -match 'TESTKEY')) "key: never shown or written in the report"

# 6. bluestacks-camera: only the instance's two camera lines, and undo
$conf = Join-Path $Root 'bluestacks.conf'
$orig = "bst.a=`"1`"`nbst.instance.Rvc64.camera_backend=`"ffmpeg`"`nbst.instance.Rvc64.camera_device=`"Windows default`"`nbst.instance.Rvc64.display_name=`"BlueStacks App Player 1`"`nbst.z=`"2`"`n"
[IO.File]::WriteAllText($conf, $orig)
$env:PET_BLUESTACKS_CONF = $conf
$cams = @(Get-PnpDevice -Class Camera, Image -PresentOnly -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'OK' })
if (Get-Process -Name 'HD-Player' -ErrorAction SilentlyContinue) {
    $r = Run 'bluestacks-camera' '' @('1')
    T ($r.Code -ne 0 -and $r.Out -match 'BlueStacks is running' -and [IO.File]::ReadAllText($conf) -eq $orig) "bluestacks-camera: refused while BlueStacks runs, nothing changed"
} elseif ($cams.Count -ge 1) {
    $r = Run 'bluestacks-camera' '' @('1')
    $now = [IO.File]::ReadAllText($conf)
    T ($now -match 'camera_backend="qt"' -and $now -notmatch 'Windows default') "bluestacks-camera: the instance's webcam by name, the qt backend"
    T (($now -split "`n" | Where-Object { $_ -notmatch 'camera_' }) -join "`n" -eq (($orig -split "`n" | Where-Object { $_ -notmatch 'camera_' }) -join "`n")) "bluestacks-camera: nothing else in the file changed"
    $r = Run 'bluestacks-camera' 'undo'
    T ([IO.File]::ReadAllText($conf) -eq $orig) "bluestacks-camera undo: the file as it was"
} else { Write-Host "INFO no webcam here: bluestacks-camera's tests skipped" }

# 8. a package folder's SHA256SUMS in shasum's binary form ("<sha> *<file>")
$maps = Join-Path $Pkg 'PET-maps'
New-Item -ItemType Directory -Force -Path $maps | Out-Null
foreach ($f in 'USGS-Imagery.xml', 'USGS-Topo.xml') { Set-Content -LiteralPath (Join-Path $maps $f) -Value "<map $f/>" -Encoding ASCII }
$sl = foreach ($f in 'USGS-Imagery.xml', 'USGS-Topo.xml') { (Get-FileHash -LiteralPath (Join-Path $maps $f)).Hash.ToLowerInvariant() + ' *' + $f }
[IO.File]::WriteAllText((Join-Path $maps 'SHA256SUMS'), (($sl -join "`n") + "`n"))
Fresh
$r = Run 'maps'
T ($r.Out -match 'PET-maps: every file matches its SHA256SUMS \(2 files\)') "maps: a SHA256SUMS with shasum's * mark is read (2 files)"
Add-Content -LiteralPath (Join-Path $maps 'USGS-Topo.xml') -Value 'changed'
$r = Run 'maps'
T ($r.Code -ne 0 -and $r.Out -match 'PET-maps differs from its SHA256SUMS') "maps: a changed map file is refused"

# 9. D119: build-tak reads the package's tak-server folder, each file by size
# and SHA-256 first; the copies go into the distribution's /opt/pet/tak-files.
$takSrc = Join-Path $Root 'tak stand-ins'
New-Item -ItemType Directory -Force -Path $takSrc | Out-Null
$takList = foreach ($n in 'takserver-core_5.8-RELEASE92_all.deb', 'takserver-database_5.8-RELEASE92_all.deb', 'takserver-public-gpg.key', 'deb_policy.pol') {
    $p = Join-Path $takSrc $n; [IO.File]::WriteAllText($p, "stand-in for $n`n")
    "$n|$((Get-Item -LiteralPath $p).Length)|$((Get-FileHash -LiteralPath $p).Hash.ToLowerInvariant())"
}
[IO.File]::WriteAllLines((Join-Path $Root 'tak-files.txt'), [string[]]$takList)
$env:PET_TEST_TAK_FILES = Join-Path $Root 'tak-files.txt'
$env:PET_TEST_UNC_ROOT = Join-Path $Root 'distribution'
Fresh
$r = Run 'build-tak'
T ($r.Code -ne 0 -and $r.Out -match 'missing .*Windows\+Android_Bluestack\\tak-server\\takserver-core.*unzip the package again' -and -not (Has $r.Calls 'pet-wsl.sh \| build-tak')) "build-tak: no tak-server folder in the package is refused, nothing built"
$tk = Join-Path $Pkg 'tak-server'
New-Item -ItemType Directory -Force -Path $tk | Out-Null
Copy-Item -Path (Join-Path $takSrc '*') -Destination $tk
Add-Content -LiteralPath (Join-Path $tk 'deb_policy.pol') -Value 'changed'
$r = Run 'build-tak'
T ($r.Code -ne 0 -and $r.Out -match 'deb_policy.pol does not match its size and SHA-256' -and -not (Has $r.Calls 'pet-wsl.sh \| build-tak')) "build-tak: a changed tak.gov file is refused, nothing built"
Copy-Item -LiteralPath (Join-Path $takSrc 'deb_policy.pol') -Destination $tk -Force
$r = Run 'build-tak'
$copied = @(Get-ChildItem -LiteralPath (Join-Path $env:PET_TEST_UNC_ROOT 'opt\pet\tak-files') -File | Where-Object { (Get-FileHash -LiteralPath $_.FullName).Hash -eq (Get-FileHash -LiteralPath (Join-Path $takSrc $_.Name)).Hash })
T ($r.Code -eq 0 -and ([regex]::Matches($r.Out, "the package's, its size and SHA-256 as the guide lists")).Count -eq 4 -and (Has $r.Calls 'pet-wsl.sh \| build-tak')) "build-tak: the package's four files pass, then the build runs"
T ($copied.Count -eq 4) "build-tak: the four files copied into the distribution, each the same"
Remove-Item Env:PET_TEST_TAK_FILES, Env:PET_TEST_UNC_ROOT

# 10. D119: atak reads the package's atak\atak.apk
Fresh @{ installed = @() }
$r = Run 'atak'
T ($r.Code -ne 0 -and $r.Out -match "atak\\atak.apk: the package's atak\\atak.apk: unzip the package again" -and -not (Has $r.Calls 'install')) "atak: no atak.apk in the package is refused, nothing installed"
New-Item -ItemType Directory -Force -Path (Join-Path $Pkg 'atak') | Out-Null
[IO.File]::WriteAllText((Join-Path $Pkg 'atak\atak.apk'), "not tak.gov's`n")
$r = Run 'atak'
T ($r.Code -ne 0 -and $r.Out -match "is not tak.gov's SDK atak.apk" -and $r.Out -match 'unzip the package again' -and -not (Has $r.Calls 'install')) "atak: another atak.apk in the package is refused, nothing installed"
$env:PET_TEST_ATAK_SHA256 = (Get-FileHash -LiteralPath (Join-Path $Pkg 'atak\atak.apk')).Hash.ToLowerInvariant()
$r = Run 'atak'
T ($r.Out -match "atak.apk is tak.gov's ATAK-CIV 5.8.0.6 SDK build" -and (Has $r.Calls ([regex]::Escape('install | ') + '.*atak\\atak\.apk'))) "atak: the package's atak.apk, its SHA-256 the SDK build's, is installed"
Remove-Item Env:PET_TEST_ATAK_SHA256

# 11. D119 (3.62's queue): up refuses Docker Desktop and another Docker Engine
$env:PET_TEST_DOCKER_DESKTOP = '1'
Fresh
$r = Run 'up'
T ($r.Code -ne 0 -and $r.Out -match 'Docker Desktop is running: quit it first' -and -not (Has $r.Calls 'pet-wsl.sh \| up')) "up: Docker Desktop running is refused, nothing started"
$env:PET_TEST_DOCKER_DESKTOP = '0'
Fresh @{ running = @('PET', 'Ubuntu'); otherDocker = $true }
$r = Run 'up'
T ($r.Code -ne 0 -and $r.Out -match 'another WSL distribution runs Docker Engine \(Ubuntu\)' -and -not (Has $r.Calls 'pet-wsl.sh \| up')) "up: another distribution's Docker Engine is refused, nothing started"
Fresh @{ running = @('PET', 'docker-desktop') }
$r = Run 'up'
T ($r.Code -ne 0 -and $r.Out -match 'another WSL distribution runs Docker Engine \(docker-desktop\)') "up: Docker Desktop's own distribution running is refused"

# 12. D119 (3.62's queue): WSL's networking from .wslconfig, in up as in check
$wslc = Join-Path $HomeT '.wslconfig'
[IO.File]::WriteAllText($wslc, "[wsl2]`nnetworkingMode=none`n")
Fresh
$r = Run 'up'
T ($r.Code -ne 0 -and $r.Out -match 'networkingMode=none' -and -not (Has $r.Calls 'pet-wsl.sh \| up')) "up: networkingMode=none is refused, nothing started"
[IO.File]::WriteAllText($wslc, "[wsl2]`nlocalhostForwarding=false`n")
$r = Run 'up'
T ($r.Code -ne 0 -and $r.Out -match 'localhostForwarding=false' -and -not (Has $r.Calls 'pet-wsl.sh \| up')) "up: localhostForwarding=false is refused, nothing started"
[IO.File]::WriteAllText($wslc, "[wsl2]`nnetworkingMode=mirrored`n")
$r = Run 'up'
T ($r.Out -match 'WARN your .wslconfig sets networkingMode=mirrored' -and (Has $r.Calls 'pet-wsl.sh \| up')) "up: mirrored networking warned (not tested with the kit), and up goes on"
Remove-Item -LiteralPath $wslc
$r = Run 'up'
T ($r.Out -match "PASS WSL's networking: NAT, the default" -and (Has $r.Calls 'pet-wsl.sh \| up')) "up: no .wslconfig: NAT, the default, passes"
Remove-Item Env:PET_TEST_DOCKER_DESKTOP

# 7. every report: the home folder as %USERPROFILE%
$leak = @(Get-ChildItem -LiteralPath (Join-Path $Kit 'state') -Filter 'report-*' | Where-Object { (Get-Content -LiteralPath $_.FullName -Raw) -match [regex]::Escape($HomeT) })
T ($leak.Count -eq 0) "reports: the home folder shown as %USERPROFILE%, never its path"

Write-Host "PET Windows kit tests: $script:passed passed, $script:failed failed"
Remove-Item -LiteralPath $Root -Recurse -Force -ErrorAction SilentlyContinue
if ($script:failed -eq 0) { exit 0 } else { exit 1 }
