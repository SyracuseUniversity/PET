# PET: Your Guide to the Windows and Android Demonstration

Release 4.0, 23 November 2026: an Android phone, or BlueStacks 5.

This guide takes you through everything, one step at a time, on your own: what PET is, what you need, setting up your Windows PC and your Android phone or BlueStacks from the package, and running the demonstration. Nobody else needs to install anything for you, and there is no set-up meeting. The same text is in the package twice: as a PDF (PET-Guide-Windows.pdf) and as plain text (PET-Guide-Windows.md).

Each command the kit runs ends with a line saying how many checks passed and failed, and every step is safe to run again: running a step again is always the way to recover. Section 10 says what to do for every failure a command can report.

Contents:

1. What PET is
2. What the demonstration shows
3. What you need
4. Your PC
5. Your device: ATAK and the PET plugin (a phone, or BlueStacks 5 in 5B)
6. Your device: the connection package and the key
7. The maps
8. Running a demonstration
9. The rules
10. If something goes wrong
11. What to send if something goes wrong
12. At a glance: every command, and the order to run them

## 1. What PET is

PET keeps a chain of custody for seed batches: who collected, cleaned, stored and planted each batch, where, and when, in a form nobody can quietly change afterwards.

- **On the device.** PET is a plugin, Lingua Link Ledger, inside ATAK, the Android map app. You photograph a batch's label (a QR code). The plugin saves a record on the device: a package of the photos and their details, with the package's fingerprint (its SHA-256).
- **The PET gateway.** As soon as a record is saved, the plugin sends its fingerprint (only the fingerprint: never the photos, never the position) to the PET gateway. The gateway writes it to a smart contract on a blockchain.
- **The blockchain.** For the demonstration it is Hardhat, a private test chain that runs on your PC. It starts empty each time it starts.
- **TAK Server.** ATAK connects to TAK Server, and a record's package can be sent there with ATAK's own Send.
- **PET Dashboard.** A web page on your PC lists every record on the chain, so anyone can compare a fingerprint with the package it came from.

All the servers run on your PC, inside the kit's own small Linux system (a WSL distribution called PET). Your device reaches them only through adb, the Android debugging link: a phone through its USB cable, BlueStacks inside your PC. Nothing travels over a network between the device and the PC. A phone's Wi-Fi is on only to help it find its own position. No network is needed during the demonstration.

## 2. What the demonstration shows

The reduced version of PET, on your device and your PC, on the local chain:

1. Your PC starts TAK Server, the blockchain and the PET gateway (one command).
2. Your phone, on its USB cable, or BlueStacks connects to them (one command).
3. In ATAK, the plugin's Status reads **Reachable: chain ID 31337 (Hardhat).**
4. You record a batch through all four stages with your test labels: two batches collected, combined at Cleaning into a new batch, which is then stored and planted.
5. After each record the plugin says it was sent: **record 1 on its chain**, then 2, and so on. PET Dashboard on your PC shows each one, with the same fingerprint as on the device.
6. You send a record's package to TAK Server with ATAK's Send.
7. Your PC saves the list of records and stops everything (one command).

Not part of this demonstration: the public test chain (Sepolia), several devices at once, Wi-Fi networking between devices.

In PET's scripts and reports your PC is called **win** and your device **pet-device**. In ATAK, the TAK Server is called **PET win**. They are only names, the same for everyone in the team.

## 3. What you need

> **Check this today.** Each of these would block the demonstration. If one falls short and you cannot fix it, stop here, and report it with the kit's report (section 11): `check` (4.5) reports on your PC, `device` (5.2) on your phone or BlueStacks.
> - **Windows 11, on an x64 PC** (Intel or AMD): Settings, System, About. Windows 10 22H2 should work but was not tested. **Windows on ARM (for example a Snapdragon laptop) cannot run this package.**
> - **Memory: 16 GB or more**: the same page (Installed RAM). The kit refuses less than 15 GB.
> - **Free disk space: 45 GB or more** on drive C: (Settings, System, Storage).
> - **Virtualization on**: Task Manager (Ctrl+Shift+Esc), Performance, CPU: "Virtualization: Enabled".
> - **Your Android phone: Android 8.0 or newer**, or **BlueStacks 5 with its Android 11 or Pie 64-bit instance** (5B). ATAK 5.8 stops at its start on Android 7 and older.

**Your PC**

- Windows 11 (Home, Pro, Education or Enterprise) on an x64 PC. Windows 10 22H2 should work but was not tested; older Windows cannot.
- At least 16 GB of memory, and about 45 GB of free disk space.
- WSL 2.4.10 or later (4.1): the one part that needs administrator rights, once, and a restart.
- Docker Desktop not running while you use the kit (it may stay installed; the kit does not use it).
- The kit itself needs no administrator rights. Your user name may contain spaces.

**Your device: an Android phone, or BlueStacks 5**

- A phone: Android 8.0 or newer, a camera, about 1 GB free, and a USB cable that carries data (the one that came with the phone usually does).
- Or BlueStacks 5 on the same PC, with an Android 11 or Pie 64-bit instance (5B). Its camera is your PC's webcam.
- Either ATAK and the PET plugin already on it (from the team test: App v1), or nothing yet: section 5 covers both.

**What you are sent**

- This package, Windows+Android_Bluestack.zip.
- Separately, by a different route than the package, so that you can trust it: the SHA-256 fingerprint of the PET plugin's file in the package.

**In the package, from tak.gov** (no download and no tak.gov account needed; tak.gov's files are for the PET team only: never pass them on, section 9):

- **TAK Server 5.8-RELEASE-92**: its four files, in the package's tak-server folder (4.7).
- **ATAK-CIV 5.8.0.6, the SDK build**: its atak.apk, in the package's atak folder, only for a device with no ATAK yet (5.4).

**What you get yourself** (each one's exact file, link and SHA-256 is in the section named):

- **WSL**, Microsoft's Windows Subsystem for Linux, if your PC does not have it: Windows installs it itself, with one command (4.1).
- **Android SDK Platform-Tools 37.0.1 for Windows** from Google: it contains adb (4.8). Google's terms do not let PET pass it on.
- **BlueStacks 5**, only if you use it (5B): BlueStacks' terms do not let PET pass it on.
- **scrcpy 5.0.1**, optional, to show a phone's screen on your PC (8.8): not needed to install or run the demonstration.

**Time**

- About an hour for your PC (section 4), most of it waiting.
- About half an hour for your device (sections 5 to 7); BlueStacks' own download adds a few minutes.
- About 15 minutes to start each demonstration, and 20 to 30 minutes for the run itself.

## 4. Your PC

Every command below is typed in **Windows Terminal** (or Windows PowerShell), one line at a time, each followed by Enter. Copy them exactly. To open Terminal in a folder: right-click the folder in File Explorer, then **Open in Terminal**. Every kit command starts with `.\PET`, the full stop and backslash included.

**If your PC already has a PET Windows kit from an earlier release**, set up fully or part-way: do section 13 instead of 4.2 to 4.4. It keeps the kit's Linux (with TAK Server's data), the key set and your device as they are, and mixes nothing.

### 4.1 WSL and virtualization (once)

The kit runs its servers in WSL 2, Microsoft's Linux for Windows. First see whether you have it: in Terminal type

```
wsl --version
```

- If it prints **WSL version: 2.4.10** or later (for example 2.5.10.0 or 3.0.5.0), go on to 4.2.
- If it prints an older WSL version: `wsl --update`, then check again. Windows may ask for administrator rights.
- If it prints help text, or "not recognized", WSL is not installed. Open Terminal **as administrator** (right-click Terminal in the Start menu, Run as administrator; Windows asks you to allow it), type `wsl --install --no-distribution`, and when it has finished, **restart the PC**. Then `wsl --version` again.

If WSL says virtualization is not enabled (an error such as 0x80370102), turn virtualization on in your PC's firmware (BIOS or UEFI) settings: your PC maker's guide says how; on a university or company PC, ask its IT staff. This is the only part of the set-up that may need someone else.

The kit makes its own WSL distribution, called PET. It never changes any Linux you already have in WSL, nor your .wslconfig file.

### 4.2 The package and unzipping it

```
Windows+Android_Bluestack/
  README.txt                what is in the package, in short
  PET-Guide-Windows.pdf     this guide
  PET-Guide-Windows.md      the same, as plain text
  ATAK-Plugin-lingualinkledger-1.0-bebad572-5.8.0-civ-debug.apk
                            the PET plugin for your device
  PET-win-kit/              the Windows kit: its scripts, Ubuntu's
                            image, Docker's packages, the server images
  PET-maps/                 the two USGS map sources for ATAK
  PET-labels/               your simulated test labels
  key-set-1/                the demonstration's secrets (key set 1)
  tak-server/               TAK Server 5.8-RELEASE-92's four files,
                            from tak.gov (4.7)
  atak/                     atak.apk, ATAK-CIV 5.8.0.6's SDK build,
                            from tak.gov (5.4)
  SHA256SUMS                every file's fingerprint (all but the
                            plugin's, which you are sent separately)
```

**key-set-1 holds secrets**: a TAK Server certificate and its key, TAK's certificate stores, the gateway's key for your device, database passwords, and your device's connection package. They are for demonstrations with simulated labels only, and they are the same for everyone in the team. Keep them only on your PC, never in a OneDrive, Google Drive or Dropbox folder, and keep the package only where you got it: never email it, never copy it to anyone (section 9).

**tak-server and atak hold tak.gov's files**, carried for the PET team only: never pass them on to anyone outside it (section 9).

Save Windows+Android_Bluestack.zip in your Downloads folder (not in a synced folder). Then, in Terminal:

```
cd $HOME\Downloads
Unblock-File .\Windows+Android_Bluestack.zip
tar -xf .\Windows+Android_Bluestack.zip
dir .\Windows+Android_Bluestack
```

You should see the eleven items above. (Unblock-File removes the mark Windows puts on downloaded files, so that Windows does not stop the kit's scripts; tar is Windows' own unzip.)

### 4.3 Check every file

```
cd $HOME\Downloads\Windows+Android_Bluestack
Get-Content SHA256SUMS | ForEach-Object { $h, $f = $_ -split '  ', 2; if ((Get-FileHash -LiteralPath $f).Hash -ne $h) { "FAILED $f" } }
```

This takes a few minutes. **If it prints nothing, every file is right.** If it prints any line starting FAILED, unzip again (4.2) and check again; if it still fails, stop here, and report it with what it printed (section 11).

Then the plugin's file, against the fingerprint you were sent separately:

```
(Get-FileHash .\ATAK-Plugin-lingualinkledger-1.0-bebad572-5.8.0-civ-debug.apk).Hash
```

The long number it prints must be exactly the one you were sent (PowerShell prints it in capital letters; the letters' case does not matter). If it is not, do not install that file: stop here, and report it with what it printed. (The kit checks it again when it installs it: 5.5.)

### 4.4 Put the kit in your home folder

```
Move-Item $HOME\Downloads\Windows+Android_Bluestack\PET-win-kit $HOME\PET-win-kit
cd $HOME\PET-win-kit
```

Leave the rest of the package where it is, in Downloads\Windows+Android_Bluestack: the kit reads the plugin, the maps and the key set from there. If Docker Desktop is running, quit it now (its whale icon by the clock, Quit Docker Desktop).

### 4.5 Step 1: check your PC

```
cd $HOME\PET-win-kit
.\PET check
```

A minute or two. It checks every kit file again, removes Windows' download mark from the kit's own files, and checks your PC: Windows and its build, x64, memory, processors, free space, virtualization, WSL's version and networking (your .wslconfig: networkingMode=none or localhostForwarding=false fail; networkingMode=mirrored is a WARN, as the kit was not tested with it), Docker Desktop (it must not be running), any other Linux in WSL running Docker Engine (Docker Desktop's own included), the ports, and that the kit and the package are in no synced folder. `.\PET start` and `.\PET up` check Docker Desktop, another Docker Engine and the networking again. It changes nothing else. Each line starts with:

- **PASS**: fine.
- **INFO**: for information only.
- **WARN**: worth knowing, not a failure.
- **FAIL**: something to fix. Section 10 says what to do for each.
- **ASK**: the kit waits for you to answer, then press Enter.

Some lines end with codes in brackets, such as (D89) or (D103, a): they are PET's internal reference codes, and you can ignore them.

The last line says how many passed and failed, and names the report it wrote, for example:

```
PET Windows kit: 13 passed, 0 failed. Report: %USERPROFILE%\PET-win-kit\state\report-check-...txt
```

### 4.6 Step 2: start the kit's Linux

Only once check ends with 0 failed:

```
.\PET start
```

A minute or two the first time. It makes the kit's own WSL distribution, PET, from the Ubuntu 24.04.5 image in the kit (checked by Ubuntu's own SHA-256; nothing is downloaded), copies the kit's Linux part into it, installs Docker Engine from the kit's own package files, and loads the four server images, each checked by its fingerprint. Expect, among others:

```
PASS the kit's WSL distribution, PET, made (your own distributions are not touched)
PASS Docker Engine 29.9.0 is running in the kit's distribution
PASS ledger image pet/chain:eca745f-amd64 loaded from images/... as recorded
```

It ends with 0 failed. The distribution keeps running in the background: `.\PET stop` stops it and `.\PET start` starts it again.

### 4.7 Step 3: TAK Server, from the package

The kit builds TAK Server from two of tak.gov's Debian packages. The package carries the four files of **TAK Server 5.8-RELEASE-92** it needs, in its tak-server folder: nothing to download, and no tak.gov account. They are tak.gov's files, for the PET team only: never pass them on (section 9).

```
tak-server\takserver-core_5.8-RELEASE92_all.deb       592,898,938 bytes
tak-server\takserver-database_5.8-RELEASE92_all.deb    71,652,708 bytes
tak-server\takserver-public-gpg.key                     1,331 bytes
tak-server\deb_policy.pol                                 473 bytes
```

4.3 has checked them already, against SHA256SUMS. To see their fingerprints yourself:

```
cd $HOME\Downloads\Windows+Android_Bluestack\tak-server
Get-FileHash * | Format-List Hash, Path
```

Each file's fingerprint must be (PowerShell prints capitals):

```
takserver-core_5.8-RELEASE92_all.deb
    5792ED1180869AD5A6A6A02A0D7130DB25368947952C058BD637EB43A62241DD
takserver-database_5.8-RELEASE92_all.deb
    E6445DD30936112AC40E907F1397F7F4B3DE1182E50CB9F797906EF21D60F0C8
takserver-public-gpg.key
    E003A51017A4F461FB9667E81E86C8B95C62209435271020D212BBE69A9A14DE
deb_policy.pol
    E1F1EB759D605B67CEB6E340C9C8E60A278B2A223D390B82AA65C71704B1523A
```

Then build:

```
cd $HOME\PET-win-kit
.\PET build-tak
```

It checks each file's size and fingerprint again, copies them into the kit's distribution, and builds TAK Server's two images there with no network: a few minutes. It ends with **PASS TAK's two images built with no network** and 0 failed.

### 4.8 Step 4: Google's Platform-Tools (adb)

The version to use is **37.0.1**, released by Google in July 2026. Google's release notes and download page: https://developer.android.com/tools/releases/platform-tools. Its terms apply to you as the person downloading it; please read them there.

Download that exact version in Terminal:

```
cd $HOME\Downloads
$ProgressPreference = 'SilentlyContinue'
Invoke-WebRequest -Uri https://dl.google.com/android/repository/platform-tools_r37.0.1-win.zip -OutFile platform-tools_r37.0.1-win.zip
```

Check it before unpacking:

```
(Get-Item platform-tools_r37.0.1-win.zip).Length
(Get-FileHash -Algorithm SHA1 platform-tools_r37.0.1-win.zip).Hash
(Get-FileHash platform-tools_r37.0.1-win.zip).Hash
```

They must print, in this order, exactly:

```
8044989
E03E78B1D80B396F1C3358E31251CB31740E1110
45F4D63113E895EBDE0C90F194099A4676B6AC653BD28D54314A9E022BBC1A99
```

The size and the SHA-1 are the ones Google lists for this file in its own SDK repository. Google publishes no SHA-256; the SHA-256 is the one winget and Scoop (two package managers for Windows) both record for the same file. **If any of the three differs, do not unpack it**: stop here, and report it with what it printed.

Unpack it (if you already have a folder Downloads\platform-tools from before, rename that one first):

```
tar -xf platform-tools_r37.0.1-win.zip
.\platform-tools\adb.exe version
```

The last command should print "Android Debug Bridge version 1.0.41" and "Version 37.0.1-15733141" (the number after "37.0.1-" may differ). The kit looks for adb exactly there, Downloads\platform-tools\adb.exe, so leave it in place.

### 4.9 Step 5: the key set into the kit's Linux

```
cd $HOME\PET-win-kit
.\PET secrets
```

It checks key-set-1 in the package against its own manifest, copies exactly the files the manifest lists into the kit's distribution (/root/pet-secrets, readable by its own Linux only), and checks the copy. Expect, with 0 failed:

```
PASS the key set's pet-secrets matches its SHA256SUMS (13 files)
PASS the key set copied into the kit's distribution (/root/pet-secrets): only the files its manifest lists
PASS the gateway key for pet-device is in the key set (never shown)
```

Your PC is now ready. Your device is next: a phone (5.1 to 5.5), or BlueStacks (5B first, then 5.2 to 5.5).

## 5. Your device: ATAK and the PET plugin

All the device's set-up is done from your PC, by the kit, over adb. Lines marked **[PHONE]** are said before the kit does anything on the device (a phone or BlueStacks alike). The kit never prints a serial number, a position or a key into a report. One device at a time: if both a phone and BlueStacks are connected, the kit asks you to disconnect one.

### 5.1 A phone: developer options and USB debugging

Once only, on the phone:

1. Settings, About phone (on a Samsung: About phone, Software information).
2. Tap **Build number** seven times. The phone asks for your PIN, then says Developer mode is on.
3. Back in Settings, open **Developer options** (on a Samsung, at the bottom of Settings).
4. Turn on **USB debugging**, and confirm.

### 5.2 Connect the device

**A phone**: unlock it and plug it into your PC with its cable. **BlueStacks**: set it up first (5B), and start its instance. Then:

```
cd $HOME\PET-win-kit
.\PET device
```

The first time with a phone:

- The phone asks **Allow USB debugging?** and shows "The computer's RSA key fingerprint is: ...". Tick **Always allow from this computer** and tap **Allow**.
- If the command ended with a FAIL saying the phone has not allowed this PC yet, run `.\PET device` again after tapping Allow.
- **If it says "no device" although the phone is plugged in and unlocked**, Windows may need the phone maker's USB driver: for a Samsung, "Samsung Android USB Driver for Windows" from https://developer.samsung.com/android-usb-driver (its installer asks for administrator rights); for a Google Pixel, Google's USB Driver (https://developer.android.com/studio/run/win-usb); for other makers, their own. Install it, unplug and plug in the phone, and run device again.

It reads, and changes nothing. When all is well it shows, for example:

```
PASS adb: Platform-Tools 37.0.1, the version the guide pins
PASS one phone attached and allowed: <your phone's model>, Android <its version>
INFO ATAK is not on the device: '.\PET atak' (the guide, section 5)
INFO the plugin is not on the device yet: '.\PET plugin <its SHA-256>'
INFO the phone's Location: on; its Wi-Fi: on (read only)
```

With BlueStacks the second line reads "BlueStacks attached and allowed", and the last one says its Location must stay off (5B.4). BlueStacks may show a phone's model name: that is BlueStacks' own.

### 5.3 Which of four cases is yours

What `device` says about ATAK and the plugin tells you which steps to take:

- **A. Nothing yet** (INFO ATAK is not on the device): 5.4 (ATAK, from the package), then 5.5 (the plugin).
- **B. App v1 from the team test** (PASS ATAK 5.8.0.5 or 5.8.0.6, and INFO the plugin on the device: 1.0 (db1641df)...): keep ATAK as it is; 5.5 updates the plugin. Your App v1 records stay on the device (they are never sent).
- **C. bebad572 already** (PASS the plugin: 1.0 (bebad572)...): nothing to install; 5.5 says so and only reminds you how to load the plugin.
- **D. tak.gov's SDK build of ATAK, but no plugin** (PASS ATAK 5.8.0.6 (bf63dbe), and INFO the plugin is not on the device yet): 5.5 only.

If `device` shows **WARN ATAK ... is not the tak.gov SDK build** (for example the ATAK from Google Play), uninstall that ATAK on the device first, then follow case A: the ATAK from Google Play cannot load the PET plugin.

### 5.4 Case A only: ATAK, from the package

The plugin only loads in the SDK build of ATAK, from tak.gov's ATAK-CIV developer kit (SDK) 5.8.0.6. The package carries that build's atak.apk, 393,166,978 bytes, in its atak folder: nothing to download. It is tak.gov's file, for the PET team only: never pass it on (section 9). 4.3 has checked it already; its fingerprint is (PowerShell prints capitals):

```
atak\atak.apk
    D1117EBC8DAB068FBF6C1EC497877F6586E97BAC7D9B3B336F3C7773055D1149
```

With the device connected, install it from your PC:

```
cd $HOME\PET-win-kit
.\PET atak
```

The kit refuses any atak.apk whose SHA-256 is not that one, tak.gov's 5.8.0.6 SDK build. It takes a minute or two and ends with **PASS ATAK installed** and **PASS ATAK 5.8.0.6 (bf63dbe): the SDK build from tak.gov, which loads the plugin**. If a phone asks whether to allow the install, or Google Play Protect warns about it: Install (or More details, Install anyway).

**ATAK's first start**, on the device. Open ATAK (its icon is on the home screen or in the app list). It asks a series of questions, one after another; their wording varies a little between Android versions:

- **EULA Acceptance**: tap **I agree.**
- **Permission Rationale** (Android 10 and newer): scroll it to the end, then tap **I understand**.
- Android asks about the camera, the location, the microphone, phone calls, and photos and media: **While using the app** (or **Allow**) for each. (On BlueStacks' Pie 64-bit, BlueStacks grants these itself and nothing is asked.)
- **Use Your Location in the Background**, then **Android 11+ Warning** (Android 11 and newer): **I understand**, then **OK**; Android opens the location permission page for ATAK: choose **Allow all the time**, then go back. It reports your position only to TAK Server on your own PC, and only while it is connected.
- **File System Access Changes** (Android 11 and newer): **I understand**; Android opens **All files access** for ATAK: turn on **Allow access to manage all files**, then go back.
- **GNSS Warning**: with BlueStacks (whose Location stays off) always; on a phone, Location is off: tap **OK**. Android opens its Location page: on a phone turn Location on; with BlueStacks leave it off, and go back.
- **TAK Device Setup**: tap **Done**.
- **Disabling Battery Optimization**: **OK**; then **Let app always run in background?**: **Allow**.
- You then see ATAK's map, with DEVELOPER BUILD at the bottom: that is the SDK build, as it should be. Everything was tested in landscape.

### 5.5 The plugin

With the device connected, type this, with the SHA-256 you were sent separately in place of SHA-256:

```
cd $HOME\PET-win-kit
.\PET plugin SHA-256
```

The kit refuses to install the plugin unless its SHA-256 is exactly the one you typed. Then, by case:

- **A, a fresh device**: INFO no plugin on the device yet: installing bebad572, then PASS the plugin is installed: 1.0 (bebad572) - [5.8.0].
- **B, App v1**: INFO the plugin on the device is 1.0 (db1641df) - [5.8.0]: updating it to bebad572 (its records stay on the device), then the same PASS.
- **C, bebad572 already**: PASS the plugin on the device is already bebad572 ...: nothing installed.

If Google Play Protect blocks the plugin on a phone ("Harmful app blocked" or similar): you checked its SHA-256, so tap **More details**, then **Install anyway**, and run the plugin command again if it did not end with 0 failed.

**Then turn the plugin on in ATAK** (ATAK skips a newly installed or updated plugin until it is turned on):

1. Open ATAK. If it asks **Load plugin: Lingua Link Ledger**, tap **OK** and go to step 4.
2. Otherwise: ATAK's menu (the three lines, top right), scroll the Tools grid down to **Settings**, then **Tool Preferences**, then **Package Management**. Lingua Link Ledger is in the list, its box reading **Not loaded**.
3. Tick its box. ATAK asks **Load Lingua Link Ledger**: tap **Load**. The box reads **Loaded**.
4. Tap ATAK's menu again: **Lingua Link Ledger** is in the Tools grid, near the end (scroll down). Tap it: its pane opens on the right.
5. Tap **Status**, at the top of its pane. It reads **Gateway: not set up yet** until section 6 is done.

### 5B BlueStacks 5

Use this section if your device is BlueStacks rather than a phone; then carry on with 5.2 to 5.5, 6 and 7 as for a phone. BlueStacks runs Android in a window on your PC; its camera is your PC's webcam.

**5B.1 Install BlueStacks 5.** Download it from https://www.bluestacks.com/download.html: BlueStacks 5 (not BlueStacks X, nor BlueStacks Desktop). Its installer asks for administrator rights, and with WSL on it installs BlueStacks' Hyper-V build by itself. BlueStacks' current build cannot be pinned; the one tested was 5.22. Its program is signed by "Now.gg, INC" (older builds: BlueStack Systems, Inc.).

**5B.2 The Android instance.** Open **BlueStacks Multi-instance Manager** (from the Start menu, or BlueStacks' side bar). Tap **Instance**, then **Fresh instance**, then under **Choose Android Version** pick **Android 11**. If Android 11 is not in the list, pick **Pie 64-bit**; only if neither is offered, Android 13 (Beta), which was not tested. Do not use a Nougat instance (Android 7): ATAK 5.8 stops at its start there. Leave the other settings as they are (4 cores, 4 GB, landscape 1600 x 900), and tap **Download**. When it is ready, tap **Start** beside it. Use only this one instance with PET.

**5B.3 Android Debug Bridge (ADB).** In BlueStacks' window, open its Settings (the gear in its side bar), then **Advanced**, and turn on **Android Debug Bridge**. Close the instance and start it again. The kit finds the instance by itself, even when adb lists it twice (as emulator-5554 and 127.0.0.1:5555): it keeps one.

**5B.4 Location off, always.** BlueStacks has no GPS, and when Android's Location is on it gives Android your PC's own position, which ATAK would send to TAK Server. So in the instance: its system apps, Settings, Location (on Pie: Use location), **off**. BlueStacks has been seen turning Location on again by itself when an instance starts: the kit checks it every time, before and after ATAK starts, and stops if it is on. Your position in ATAK is then a point you set by hand on a public place, never your home (8.3B).

**5B.5 The camera.** BlueStacks' Settings, Devices, Camera: choose your webcam. On the first photo, Android's Camera app may ask **Allow Camera to access this device's location?**: **Deny**; and **Remember photo locations?**: untick the box, then **Next**. If the camera then opens as a full camera rather than for the plugin, go back once and start the step again.

**If the camera's preview stays blank** (a camera icon and no picture, and the shutter does nothing): close BlueStacks (its window's X, then Close), and in Terminal

```
cd $HOME\PET-win-kit
.\PET bluestacks-camera
```

It sets that instance's camera to your webcam by its name, with BlueStacks' other camera backend (qt), and changes nothing else in BlueStacks' settings; it keeps a copy of BlueStacks' settings file in the kit's state folder. To undo it, with BlueStacks closed: `.\PET bluestacks-camera undo`. Start the instance again.

**The labels' photos.** Hold the printed label up to your webcam, or show its image (PET-labels\png) on another screen, such as a phone or tablet. If the code cannot be read, **Type the ID** always works (the record then says the ID was typed). Look up batch needs the code read: if your webcam cannot read it, use **Saved batches** instead, which shows the same.

## 6. Your device: the connection package and the key

### 6.1 The connection package

The connection package tells ATAK where your PC's TAK Server and PET gateway are (127.0.0.1, through adb) and holds your device's TAK certificate. With the device connected and ATAK started at least once:

```
cd $HOME\PET-win-kit
.\PET package
```

The kit copies the package, PET-win-pet-device.zip, into the device's Download folder, checks it arrived unchanged, and then asks you to import it. On the device, in ATAK:

1. Tap the first icon of ATAK's top bar, on the right (a box with an arrow into it): **Select Import Type** opens.
2. Choose **Local SD**. **Select Files to Import** opens.
3. Open the **Download** folder, tick **PET-win-pet-device.zip**, then tap **OK**.
4. **Suggested Import Strategy**: tap **Move**.

Then press Enter in Terminal. The kit checks that ATAK imported the package, and **deletes every copy left on the device**: the copy in Download, and the copy ATAK unpacks (it holds your device's TAK certificate and its passwords). It ends with:

```
PASS ATAK has imported the package (its unpacked copy found)
PASS no copy of the package, its .p12 files or its passwords is left in the device's storage (D97)
```

In ATAK, Settings, Network Preferences, TAK Servers now lists **PET win** (127.0.0.1:8089:ssl, "connection refused" until section 8: that is right). If the device was set up before with the Mac package, its PET mac entry is replaced by PET win (they share the same address and certificate); the plugin's key stays.

If ATAK did not import it, the kit deletes its copy and says so: run `.\PET package` again, and import it when asked.

### 6.2 The key

The plugin needs your device's gateway key before the gateway accepts its records. The kit types it into the plugin for you, through adb, so it is never shown on your PC's screen:

```
cd $HOME\PET-win-kit
.\PET key
```

When the kit asks:

1. On the device, in ATAK: the menu, **Lingua Link Ledger**. At the top of its pane tap **Settings**, then **Type key**.
2. Tap the box, so that the keyboard opens (or, with BlueStacks, the box shows its cursor). Press Enter in Terminal.
3. The kit types the key into the box (letters and digits). On the device tap **Save**. The plugin says **This phone's key is saved.**
4. In Terminal, type **y** and Enter.

If typing does not work: `.\PET key show` shows the key on your PC's screen only, writes it nowhere, and clears the screen when you press Enter. Type it into the Type key box yourself, exactly, then Save.

## 7. The maps

ATAK-CIV 5.8 comes with no detailed map. The package's PET-maps folder has two map sources, USGS Imagery (aerial photographs) and USGS Topo (topographic maps), from USGS's public National Map. With the device connected:

```
cd $HOME\PET-win-kit
.\PET maps
```

It copies both into ATAK on the device (atak/imagery/mobile/mapsources) and checks them. ATAK reads them when it next starts (`.\PET phone` and `.\PET bluestacks` restart it).

Then download the tiles for the area of your demonstration, **once, while the device is online** and **before ATAK meets TAK Server** (that is, before section 8):

1. In ATAK, tap **Maps & Favorites** (the folded-map icon), then the **Mobile** tab, and choose **USGS Imagery**.
2. Move and zoom the map to the area of your demonstration.
3. In the same Mobile list, tap the download button, then **Select Area**, then **Rectangle**, and tap two opposite corners of the area.
4. Choose how fine to go (a few hundred metres is plenty), then download. Name it when ATAK asks, for example PET-USGS-Imagery.
5. Do the same with **USGS Topo**.

From then on both show offline, as long as you stay inside the area you downloaded. Keep the area small.

## 8. Running a demonstration

Allow 15 minutes before people arrive.

### 8.1 Before you start

- Your PC on power. Keep it awake: Settings, System, Power, Screen and sleep: "never" while plugged in, for the demonstration (set it back afterwards).
- Docker Desktop not running.
- **A phone**: Location on and Wi-Fi on, and USB debugging on. Wi-Fi is on only to help the phone find its own position: the cable carries everything.
- **BlueStacks**: its instance started, its ADB on, and its **Location off** (5B.4).
- Your labels ready: the package's PET-labels folder (8.5).

### 8.2 Your PC: start the servers

Double-click **1. Start the servers.cmd** in your PET-win-kit folder, or in Terminal:

```
cd $HOME\PET-win-kit
.\PET up
```

It checks the key set, starts TAK Server, the blockchain and the gateway in the kit's distribution, and checks them, then checks from Windows that the four ports answer on 127.0.0.1 and listen nowhere else: a few minutes. Expect, among others:

```
PASS 127.0.0.1: the device on its USB cable or BlueStacks, through adb reverse; nothing listens on any network (D103, a)
PASS TAK Server is up (state/up-tak.log)
PASS the chain and the gateway are up (state/up-ledger.log)
PASS TAK's check: 13 passed, 0 failed (state/up-check-tak.log)
PASS the ledger check: 16 passed, 0 failed (state/up-check-ledger.log)
PASS nothing listens for 8089, 8443, 5443 or 5480 on any address but this PC's own (127.0.0.1, ::1)
INFO PET Dashboard, in this PC's own browser: http://127.0.0.1:5480/dashboard (D102, 1)
```

and at the end 0 failed. Run it once at the start; do not run it again during the demonstration. (The double-click files' windows stay open until you close them with their X.)

### 8.3 A phone: connect it

Unlock the phone, plug it into the PC, and double-click **2. Connect the phone.cmd**, or:

```
.\PET phone
```

It checks the phone (Location and Wi-Fi on: it only reads them) and that the servers are running, then links the phone in the order that works:

1. **[PHONE]** It removes any old links, force-stops ATAK, waits 10 seconds, links ports 8443 and 5443 (not 8089 yet), and opens ATAK.
2. **On the phone:** if ATAK asks to use your location, Allow. Wait until ATAK's location box, at the bottom right, shows a position, not **NO GNSS** (indoors, a minute or two). Then press Enter in the window. Until then nothing reaches TAK Server.
3. **[PHONE]** It links 8089, and waits (up to 2 minutes) until ATAK connects to TAK Server.
4. It checks TAK Server's new reports. If one is a no-fix report at (0, 0), which means ATAK had no position yet, it unlinks 8089 and stops: run it again, and wait for the position before pressing Enter.
5. It asks: **Does Status read "Reachable: chain ID 31337 (Hardhat).", with the key set?** On the phone, in ATAK: the menu, Lingua Link Ledger, **Status**. Type **y** and Enter.

When all is well it ends with **READY: the device is linked and connected.** and 0 failed.

### 8.3B BlueStacks: connect it

With the instance started (ADB on, Location off), double-click **2. Connect BlueStacks.cmd**, or:

```
.\PET bluestacks
```

The same order as a phone, with BlueStacks' own position rule:

1. It checks that BlueStacks' Location is **off**, and stops at once if it is on.
2. **[PHONE]** It removes any old links, force-stops ATAK, waits 10 seconds, links 8443 and 5443, and opens ATAK.
3. **In BlueStacks:** ATAK shows a **GNSS Warning**: tap **OK**; Android opens its Location page: leave it off, and go back to ATAK. Then set ATAK's position by hand on a public place, never your home: tap the red **NO GNSS, Please tap here to set your location manually** (bottom right), then tap the map at that place (a first start may show "On Screen Hints" first: OK, then tap the place again). The box shows NO GPS and the position. Press Enter in the window.
4. It checks Location is still off, links 8089, waits for ATAK's first report, and checks each new report is your manual point. A report that is not (BlueStacks' Location came on) or a no-fix report unlinks 8089 and stops: turn Location off, then run it again.
5. It asks whether Status reads **Reachable: chain ID 31337 (Hardhat).** with the key set: **y** and Enter.

It ends with **READY: the device is linked and connected.**

**If anything goes wrong on the device at any point** (the cable came out, ATAK closed, Status says Not reachable): run `.\PET phone` or `.\PET bluestacks` again. It starts the device part over; the chain and its records are kept.

Status may also say that some records **need sending again because the gateway's chain was restarted**. That is expected: the demonstration chain starts empty every time the servers start. You may tap **Send unsent**; it is not needed for the demonstration.

### 8.4 PET Dashboard

On the PC, open Edge or Chrome and go to:

```
http://127.0.0.1:5480/dashboard
```

(type it exactly: http, not https; no certificate warning appears). PET Dashboard shows the chain (Hardhat, chain ID 31337), the number of records (0 at the start), and then each record, newest first, with its full fingerprint. Keep it open beside the phone or BlueStacks.

### 8.5 A full four-stage run with your labels

Your labels are in the package's PET-labels folder: PET_Test_Labels_0001-0030.pdf (print it at 100%, actual size, and cut along each card's frame) and the same cards as images in PET-labels\png (to show on a second screen, a phone or a tablet). They are simulated, SIMULATED TEST LABEL - NOT FOR NURSERY USE, and the plugin shows each as TEST LABEL. Each run uses three labels: run 01 uses SAR-TEST-TEAM-0001 (label A), 0002 (B) and 0003 (C); run 02 uses 0004 to 0006; and so on, ten runs in all. Use each run once on your device.

Hold the label so it fills much of the photo, flat, without glare, one label at a time. In the plugin's pane (ATAK's menu, Lingua Link Ledger):

1. **Collecting, label A.** Tap **Collecting**, photograph label A. The form shows the batch ID, TEST LABEL, and the position. Tap **Save**. The plugin says **Saved on this phone**, then **Sent to the gateway: record 1 on its chain**. PET Dashboard shows record 1, with the same fingerprint as the plugin.
2. **Collecting, label B.** The same with label B: record 2.
3. **Cleaning: A and B combined into C.** Tap **Cleaning**. Tap **Photograph a batch** and photograph A; tap **Add a batch** and photograph B; then tap **New label** and photograph C. Check that it reads **Combine at Cleaning?** with A and B into C, and tap **Save**: record 3. A and B are now closed: they were combined into C.
4. **Stored: C.** Tap **Stored**, then **One batch**, photograph C, and **Save**: record 4.
5. **Planting: C.** Tap **Planting**, and photograph C. The plugin asks **Record Planting for this batch?** and notes **Planting closes the batch: it can take no more events.** That is right for a planting: tap **Save**: record 5. C is now closed.
6. **Look up batch.** Tap **Look up batch** and photograph C: it shows C's stage (Planting, closed), what it was combined from (A and B), and its events. It records nothing. It needs the code read: if it cannot be read, use step 7.
7. **Saved batches.** Tap **Saved batches**: every batch on the device, with its stage, and how many of its records are on the gateway's chain. Tap C: its events, each with its package's full SHA-256 and **record N on its chain**. Compare a fingerprint with PET Dashboard's: the same.

If a code cannot be read, tap **Take again**, or **Type the ID** and type the ID printed on the label (the record then says the ID was typed). The plugin refuses any step its stage rules do not allow, with a message saying why, and saves nothing.

After the ten runs, use the same labels again: first clear the plugin's records on the device (9.2), then start again from run 01.

### 8.6 Send a package to TAK Server

1. In the plugin, open **Tools** (tap the Tools heading), then **Send Data Package**. ATAK's file browser, **Select a data package to send**, opens at /sdcard/atak/tools/datapackage/.
2. Tap the **back arrow** (the < just left of that folder's name), once: it now shows /sdcard/atak/tools/. Open **lingualinkledger**, then **packages**.
3. Tap **Date** until its arrow points down: the newest package is then at the top. Each name starts with the label and the stage, and ends with the time it was saved (in UTC), for example SAR-TEST-TEAM-0006_Planting_20261118T150000Z.zip; the list may shorten a long name in its middle. Tick the box at the right of the newest (or the one you want), and tap **Select**.
4. The plugin shows the package's full name and its SHA-256: tap **Continue**.
5. ATAK's Send dialog opens, with the package's name and three buttons (Contact, Select Server, Choose App): tap **Select Server**, then **PET win** (127.0.0.1:8089:ssl, with a green dot).
6. ATAK shows nothing more on its own screen. Swipe down from the top of the screen (BlueStacks: the same, in its window): its notifications say **Posted data package to server:** with the package's name, and **Data Package Uploaded** (... sent to TAK Server).

### 8.7 The end

When the demonstration is over, double-click **3. End the demonstration.cmd**, or:

```
cd $HOME\PET-win-kit
.\PET end
```

It asks nothing. In this order it saves PET Dashboard's record list (record numbers, fingerprints, transactions; no positions) to PET-win-kit\records\, **before anything stops**, because the local chain's records are gone once it stops; it counts TAK Server's stored reports with a position, and says how to clear them; it closes the scrcpy window if the kit opened it, removes the device's links, stops TAK Server, the chain and the gateway, checks that no container is left, stops the kit's distribution and adb. It ends with:

```
READY TO CLOSE: everything is stopped. The device keeps every record it saved.
```

Then unplug the phone and set its Location and Wi-Fi as you like them, or close BlueStacks. If it says **NOT SAFE TO CLOSE YET**, read the FAIL line above it (section 10) and run it again.

For your next demonstration: section 8 again, from 8.1, with the next run's labels.

### 8.8 Optional: show a phone's screen with scrcpy

scrcpy shows a phone's screen in a window on your PC, for an audience. It is not needed for BlueStacks, which is a window already. Download **scrcpy-win64-v5.0.1.zip** from https://github.com/Genymobile/scrcpy/releases/tag/v5.0.1 into Downloads, and check it:

```
cd $HOME\Downloads
(Get-Item scrcpy-win64-v5.0.1.zip).Length
(Get-FileHash scrcpy-win64-v5.0.1.zip).Hash
tar -xf scrcpy-win64-v5.0.1.zip
```

The first two must print 11264634 and B12A2C4EE8BE317422451FC7DCF8EE20A71B5EA7EF9AD73DDD825A25316227A5. Then, with the phone linked (8.3):

```
cd $HOME\PET-win-kit
.\PET screen
```

The kit checks scrcpy's program by its SHA-256, and runs it with the kit's own adb (scrcpy's own copy of adb is never run), showing the phone and not controlling it. scrcpy puts a small server on the phone while it runs and removes it when it stops. `.\PET end` closes its window.

## 9. The rules

1. **The package holds secrets** (key-set-1). Keep it only where you got it and on your own PC. Never email it, never put it in a chat, OneDrive, Google Drive, Dropbox or another shared folder, never copy it to a USB stick or to anyone.
2. **Never share the package** with anyone outside the PET team, nor pass on its tak.gov files (tak-server and atak.apk), Google's Platform-Tools or BlueStacks: tak.gov's files are carried for the PET team only, and Google's and BlueStacks' terms let no one pass theirs on.
3. **Never restart the chain mid-demonstration**: no `down`, `up`, `end`, `stop` or PC restart while people are watching. The chain starts empty after any restart, and the device then shows its records as needing sending again.
4. **Simulated labels and a test build only.** Use the package's test labels; never real nursery labels. Key set 1 is for demonstrations only: when PET goes public, every key and certificate in it is replaced.

### 9.1 Your real position: what is stored where

With a phone's Location on, its real position goes into:

- **Each record on the phone** (the plugin's folder, atak/tools/lingualinkledger, in plain text). It stays on the phone until you clear it (9.2).
- **TAK Server on your PC**, which stores ATAK's position reports and any package you send it, inside the kit's distribution. To clear them: with the servers running (`.\PET up` if they are not), **first unplug the phone or close BlueStacks**, so that ATAK sends no new report, then `.\PET clear-reports`. It deletes TAK Server's stored data, keeps its certificates, and starts it again. Then `.\PET end`.
- Never the chain or PET Dashboard: they hold only fingerprints. Never the kit's reports or the saved record list.

With BlueStacks, Location stays off and the only position is the point you set by hand (8.3B). If you tested at home with a phone, clear both afterwards.

### 9.2 Clearing the plugin's records on the device

When you want to: close ATAK with a Force stop (Settings, Apps, ATAK, Force stop), then in the device's Files app (My Files on a Samsung), Internal storage, atak, tools, delete the whole lingualinkledger folder. Do not send that folder, ATAK's logs or crash reports (atak/support/logs) to anyone: they hold positions and photos.

### 9.3 When the demonstrations are over

`.\PET remove` deletes the kit's WSL distribution (TAK Server, the chain, their data and the key set inside it); it asks you to type remove first. Then delete the package (Downloads\Windows+Android_Bluestack and the zip) and, if you no longer need it, the kit (PET-win-kit). If you used `.\PET bluestacks-camera`, `.\PET bluestacks-camera undo` puts BlueStacks' camera setting back.

## 10. If something goes wrong

Each command's report (PET-win-kit\state\report-...) says what failed, in its FAIL lines. Find the command below, then the message (or the start of it).

**check**

- *kit files differ from SHA256SUMS*: a file was damaged. Delete PET-win-kit, unzip again (4.2), check again (4.3), move again (4.4).
- *is inside a synced folder*: the kit or the package is in OneDrive (Windows may move Documents or Desktop there), Google Drive or Dropbox: move it to your Downloads folder, outside any synced folder, then check again.
- *this PC is Windows on ARM*: this package cannot run on it: stop here, and report it with the kit's report.
- *Windows 11, or Windows 10 22H2 (build 19045), is needed*: update Windows; if this PC cannot be updated, stop here, and report it with the kit's report.
- *too little memory*, *too few processors*: these cannot be changed: stop here, and report it with the kit's report. *too little free space*: free some disk space, then check again.
- *virtualization is off in the PC's firmware*: 4.1.
- *WSL is not installed*, or *WSL ... is older than 2.4.10*: 4.1.
- *your .wslconfig sets networkingMode=none*, or *localhostForwarding=false*, or *gives WSL ... GB*: edit %USERPROFILE%\.wslconfig (Notepad) to remove that line (or set memory=8GB), then `wsl --shutdown`, then check again. check, and up, refuse the first two.
- *WARN your .wslconfig sets networkingMode=mirrored*: it should work (Windows and the kit's servers share one 127.0.0.1), but the kit was not tested with it: go on. If later the device cannot reach the servers (phone or bluestacks stops at a port, or Status is Not reachable), remove that line from %USERPROFILE%\.wslconfig, then `wsl --shutdown`, `.\PET up` and the device step again; and report it with the kit's report.
- *Docker Desktop is running*: quit it (its whale icon, Quit Docker Desktop), then check again. start and up refuse it too.
- *another WSL distribution runs Docker Engine* (for example your own Ubuntu, or docker-desktop, Docker Desktop's own): WSL's distributions share one network, and two Docker Engines clash: `wsl --terminate <its name>` (its Linux keeps everything), then check again. Start it again after the demonstration. start and up refuse it too.
- *in use on this PC: 8089 (...)* (or 8443, 5443, 5480): another program uses that port: quit it, then check again.

**start**

- *run '.\PET check' first*: check has not passed yet (4.5).
- *wsl --import: ...* or *the kit's distribution will not start*: run start again; if it fails again, stop here, and report it with the kit's report.
- *the copy in the distribution differs from the kit*, *dpkg could not install*, *Docker Engine is not running*, or *base image ...* / *ledger image ...*: run start again; if it fails again, unzip the kit again (4.2 to 4.4) and start again; if it still fails, stop here, and report it with the kit's report.

**build-tak**

- *the kit's distribution is not there*: `.\PET start` first.
- *missing ...\tak-server\takserver-...*: the package is not unzipped in Downloads, or not under its own name: unzip it again (4.2). *does not match its size and SHA-256*: a damaged file: unzip the package again (4.2), check it (4.3), then build-tak again.
- *the TAK build: ...*: run build-tak again; if it fails again, stop here, and report it with the kit's report.

**secrets**

- *no ...key-set-1\pet-secrets\SHA256SUMS*: the package is not unzipped in Downloads, or not under its own name (4.2).
- *the key set's pet-secrets differs from its SHA256SUMS*: unzip the package again (4.2).
- *the servers are running with the old key set*: `.\PET down`, then secrets again.
- *the demo CA's key or its passphrase is in the key set*: do not use the package: stop here, and report it with the kit's report.

**up**

- *run '.\PET check' and '.\PET start' first*: 4.5 and 4.6.
- *no key set in the kit's distribution*, or *... differs from its manifest*: `.\PET secrets` again (4.9).
- *TAK's image ... is not built*: `.\PET build-tak` (4.7).
- *TAK: ...*, *the ledger group: ...*, a check with failures, or *port ...: nothing answers*: run up again once; if it fails again, stop here, and report it with the kit's report.
- *listening beyond this PC*: stop here, and report it with the kit's report.

**device, atak, plugin, maps, package, key, phone and bluestacks: the device itself**

- *no adb at ...*: Platform-Tools is not unpacked in Downloads (4.8). *WARN adb: Platform-Tools 37.0.2* (or another version): it will probably work: go on, and report it with the kit's report.
- *no device*: a phone's cable is not in, the phone is locked, USB debugging is off (5.1), the cable only charges (try another), or Windows needs the phone maker's USB driver (5.2). BlueStacks: its instance is not started, or its ADB is off (5B.3).
- *BlueStacks is running, but its Android Debug Bridge is off*: 5B.3.
- *the phone has not allowed this PC yet*: unlock it, tap Allow (with Always allow ticked), run the command again.
- *the device is offline to adb* (or another state): unplug and plug in the phone, unlock it (or close and start BlueStacks' instance), run the command again.
- *2 Android devices are attached*: one at a time: unplug the phone, or close BlueStacks.
- *Android ... (API ...): ATAK 5.8 needs Android 8.0 or newer*: use another phone, or BlueStacks' Android 11 or Pie 64-bit instance (5B.2).

**atak**

- *no ...\atak\atak.apk*: the package is not unzipped in Downloads, or not under its own name: unzip it again (4.2).
- *refused: ... is not tak.gov's SDK atak.apk*: the file is damaged: unzip the package again (4.2) and check it (4.3). Do not install any other atak.apk.
- *ATAK did not install: INSTALL_FAILED_INSUFFICIENT_STORAGE*: free about 1 GB on the device. *INSTALL_FAILED_UPDATE_INCOMPATIBLE* or another: an ATAK of another kind is on the device: uninstall it, then atak again.

**plugin**

- *give the plugin's SHA-256 that you were sent separately*: type it after plugin, all 64 letters and digits (5.5).
- *refused: the plugin's SHA-256 is ..., not the one you were sent*: do not install it; check that you typed it exactly; if it still differs, stop here, and report it with the kit's report.
- *the package folder ... has no plugin APK*: unzip the package again (4.2).
- *the plugin did not install*: if Play Protect blocked it, More details, Install anyway, then plugin again; otherwise stop here, and report it with the kit's report.

**maps**

- *PET-maps differs from its SHA256SUMS*, or *lists no file*: unzip the package again. *... not on the device as it is in the package*: run maps again.

**package**

- *ATAK is not on the device*: 5.4 and 5.5 first; open ATAK once (its first start) before package.
- *stopped*, or *ATAK has not imported the package*: the kit deleted every copy; run package again and import it when asked (6.1). If ATAK does not show the file, check ATAK's All files access (5.4).
- ATAK says *Unable to validate Truststore* after the import: run package again; if it still says so, stop here, and report it with the kit's report.
- *still on the device after deleting: ...*: run package again; if it still says so, stop here, and report it with the kit's report.
- *PET win* is not in ATAK's TAK Servers after the import: in ATAK, Settings, Callsign and Device Preferences, Preference Management: **Import Preferences Action** must be **Allow** (its default). Set it, then package again.

**key**

- *no key for pet-device in the kit's distribution*: `.\PET secrets` first (4.9).
- *adb could not type into the device*, or *the key was not saved*: make sure the Type key box was open, then key again; or `.\PET key show` and type it yourself.

**phone and bluestacks**

- *the servers are not running*: `.\PET up` first (8.2).
- *this is a phone, not BlueStacks* (or the reverse): use the other command.
- *the phone's Location is off*, *the phone's Wi-Fi is off*: turn them on, then phone again.
- *BlueStacks' Location is on*: in the instance, Settings, Location, off (5B.4); then bluestacks again. Nothing was linked.
- *ATAK did not stop*: on the device, Settings, Apps, ATAK, Force stop; then run it again.
- *old links remain*, *port 5443 could not be linked*, *port 8089 could not be linked*, *the links are not ...*: unplug and plug in the phone (BlueStacks: close and start its instance), then run it again.
- *port 8443 could not be linked (ATAK may hold it)*: force stop ATAK on the device, then run it again.
- *ATAK did not start within 20 seconds*: open ATAK yourself, then run it again.
- *you stopped while waiting for ATAK's position*: nothing reached TAK Server; run it again when ready.
- *TAK Server's database could not be read*: `.\PET status`; if the servers are not all running, `.\PET up` again (before people arrive), then run it again.
- *ATAK sent TAK Server a no-fix report*: ATAK had no position yet. Phone: wait until its location box shows a position (go near a window). BlueStacks: set the point by hand before pressing Enter (8.3B). Then run it again.
- *ATAK sent TAK Server a report that is not a manual point*: BlueStacks' Location came on: turn it off (5B.4), run bluestacks again, and afterwards `.\PET clear-reports` (9.1).
- *ATAK sent TAK Server no report within 120 s*: check that PET win is in ATAK's TAK Servers (6.1), then run it again.
- *Status did not read Reachable*: the device stays linked. If Status says *Not reachable*, run it again. If it says the key is not set, `.\PET key` (6.2). If it shows another chain ID, stop here, and report it with the kit's report.
- *WARN TAK Server on this PC now holds your phone's real position*: expected with a phone; clear it afterwards (9.1).

**end and clear-reports**

- *the chain is running but its record list could not be saved*: nothing was stopped. `.\PET status`; then end again. If it still fails, copy the records from PET Dashboard by hand if you want them, then `.\PET stop`.
- *... containers left* or *wsl --terminate PET: ...*: run end again; if it fails again, stop here, and report it with the kit's report.
- *WARN TAK Server holds ... reports with a position*: 9.1.
- clear-reports: *the servers are not running*: `.\PET up` first. *reset: ...*: stop here, and report it with the kit's report.

**bluestacks-camera and screen**

- *BlueStacks is running*: close it (its window's X, then Close), then run it again.
- *Windows lists no working webcam*: plug one in, or Type the ID (8.5).
- *BlueStacks' settings file cannot be written*: choose the webcam in BlueStacks' Settings, Devices, Camera instead.
- screen: *no ...scrcpy.exe*, or *refused: scrcpy.exe is not scrcpy 5.0.1's*: download and check it again (8.8).

**On the device, in the plugin**

- *Status: Not reachable*: the cable came out, the links went, or BlueStacks restarted: `.\PET phone` or `.\PET bluestacks` again. Or the servers stopped: `.\PET status`.
- *A record says "not sent"*: the gateway was not reachable when it was saved. Once Status reads Reachable, tap **Send unsent**.
- *Nothing was saved: this phone's position is not known*, or *Waiting for GPS*: a phone: go near a window or outside until ATAK has a position; BlueStacks: set the point by hand (8.3B).
- *No QR code could be read in this photo*: take it again with the label filling more of the photo, flat, without glare; or Type the ID. *This photo shows N QR codes*: one label at a time.
- *... is already recorded on this phone*: a new batch needs a new label: use the next run's labels. *... is closed*: a planted or combined batch takes no more events: expected.
- BlueStacks: *the camera's preview is blank*: 5B.5.

**On the PC**

- *PET Dashboard does not open*: type http://127.0.0.1:5480/dashboard exactly (http, not https), and check that up ended with 0 failed.
- *The PC went to sleep*: wake it, run `.\PET phone` or `.\PET bluestacks` again, and check Status on the device.
- *Windows says the script cannot be loaded, or is not digitally signed*: run the kit only as `.\PET <command>` (PET.cmd allows its own script for that run only), and unblock the zip before unzipping (4.2).

## 11. What to send if something goes wrong

**Safe to send:**

- The kit's reports: the files PET-win-kit\state\report-....txt (in File Explorer, %USERPROFILE%\PET-win-kit\state). They hold no passwords, keys, positions or serial numbers.
- What a check in this guide printed (4.3, 4.7, 4.8, 8.8): file names, sizes and fingerprints.

**Never send:**

- Anything from the package's key-set-1, or from the kit's distribution.
- The package, or any file from it.
- The plugin's records (atak/tools/lingualinkledger on the device), ATAK's logs or crash reports (atak/support/logs): they hold positions and photos.
- BlueStacks' own settings file or logs.



## 12. At a glance: every command, and the order to run them

In Terminal, in your PET-win-kit folder, each as `.\PET` and its name; each is safe to run again.

**Every command**

- `check`: checks the kit and your PC. First, once (4.5).
- `start`: the kit's own Linux, Docker Engine, the images. Once; again after `stop` or a restart (4.6).
- `build-tak`: builds TAK Server from the package's tak.gov files. Once (4.7).
- `secrets`: copies key set 1 into the kit's Linux and checks it. Once (4.9).
- `device`: shows what is on the phone or BlueStacks; changes nothing (5.2).
- `atak`: installs ATAK from the package's atak.apk. Only on a device without ATAK (5.4).
- `plugin <SHA-256>`: installs or updates the PET plugin. Once (5.5).
- `bluestacks-camera [undo]`: BlueStacks' camera set to your webcam, or put back. Only if its preview is blank (5B.5).
- `maps`: copies the two USGS map sources into ATAK. Once (7).
- `package`: the connection package, imported by ATAK, then every copy deleted. Once (6.1).
- `key`: types the gateway key into the plugin; `key show` shows it. Once (6.2).
- `up`: starts TAK Server, the blockchain and the gateway. Each demonstration (8.2).
- `phone` or `bluestacks`: links the device; run it again to recover. Each demonstration (8.3, 8.3B).
- `end`: saves the record list, then stops everything. Each demonstration (8.7).
- `screen`: scrcpy shows a phone's screen. Optional (8.8).
- `clear-reports`: deletes the positions TAK Server stored; the servers up (9.1).
- `status`: what runs. `down`: stops the servers. `stop`: the servers and the kit's Linux. `remove`: deletes the kit's Linux, at the very end (9.3).

**The first time, in this order**

1. [ ] WSL 2.4.10 or later; virtualization on (4.1)
2. [ ] the package unblocked, unzipped and checked; the kit moved (4.2 to 4.4)
3. [ ] `check` (4.5), then `start` (4.6)
4. [ ] `build-tak`, from the package's tak.gov files (4.7)
5. [ ] Google's Platform-Tools, for adb (4.8)
6. [ ] `secrets` (4.9)
7. [ ] the device: a phone with USB debugging on and its cable in, or BlueStacks set up with ADB on and Location off (5.1, 5B); `device` (5.2)
8. [ ] `atak`, only if the device has no ATAK; ATAK's first start (5.4)
9. [ ] `plugin <SHA-256>`, then load the plugin in ATAK (5.5)
10. [ ] `maps`, then ATAK's Download map area, the device online (7)
11. [ ] `package`, importing it in ATAK when asked (6.1)
12. [ ] `key` (6.2)

**Each demonstration**

1. [ ] the PC on power and awake; a phone's Location and Wi-Fi on, or BlueStacks' Location off (8.1)
2. [ ] `1. Start the servers.cmd` (8.2), then `2. Connect the phone.cmd` or `2. Connect BlueStacks.cmd`, and Status Reachable (8.3, 8.3B)
3. [ ] PET Dashboard: http://127.0.0.1:5480/dashboard (8.4)
4. [ ] the run, with the next run's labels (8.5), and a package to TAK Server (8.6)
5. [ ] `3. End the demonstration.cmd`, until READY TO CLOSE (8.7)

## 13. Updating from an earlier release

Release 4.0 is the first Windows release, so this section is for the releases after it. Follow it, in place of 4.2 to 4.4, if your PC already has a PET Windows kit from an earlier release, whether its set-up is finished or stopped part-way. The old kit and the old package are set aside first and deleted only once the new release works, so nothing is lost and nothing is mixed.

**What stays as it is**

- **The kit's own WSL distribution, PET** (in %LOCALAPPDATA%\PET\wsl): Docker Engine, the images it has loaded, TAK Server's two images, what TAK Server has stored (the device's positions too, until you clear them, 9.1), and the key set copied into it. The update keeps it: never run `.\PET remove` for an update, which deletes it.
- **The kit's state and records folders** (state\ holds the reports, check's mark and, if you used bluestacks-camera, BlueStacks' camera note, which `bluestacks-camera undo` needs): step 5 moves them into the new kit.
- **Your device**: ATAK, the plugin, the connection package (PET win in ATAK) and the key stay as they are, if the new release's README says key set 1 and the plugin are unchanged. If it says the key set changed, run `.\PET package` and `.\PET key` again (6.1, 6.2); if the plugin changed, `.\PET plugin` with its new SHA-256 (5.5).
- Google's Platform-Tools stays where it is, in Downloads\platform-tools; BlueStacks and its instance too.

**The steps**

1. **Stop the old kit**, if you ever ran `.\PET start` with it:

```
cd $HOME\PET-win-kit
.\PET end
```

It must end with **READY TO CLOSE** (it stops the kit's distribution; your other Linux in WSL is not touched). If you never ran start, skip this step.

2. **Set the old kit and the old package aside** (nothing is deleted yet):

```
cd $HOME
Move-Item $HOME\PET-win-kit $HOME\PET-win-kit-old
Move-Item $HOME\Downloads\Windows+Android_Bluestack $HOME\Downloads\Windows+Android_Bluestack-old
Move-Item $HOME\Downloads\Windows+Android_Bluestack.zip $HOME\Downloads\Windows+Android_Bluestack-old.zip
```

If a line says it cannot find the path, you did not have that one: go on. (Never unzip the new release over the old folder: that would mix the two.)

3. **Unzip the new release and check it**: 4.2, then 4.3, as written.

4. **Put the new kit in your home folder**: the lines of 4.4.

5. **Move the old kit's state and records folders into the new kit**:

```
Move-Item $HOME\PET-win-kit-old\state $HOME\PET-win-kit\
Move-Item $HOME\PET-win-kit-old\records $HOME\PET-win-kit\
```

Again, a path it cannot find means the old kit had none: go on.

6. **Run again, in this order** (each is safe to run again):

- `.\PET check` (4.5): the new kit's files and your PC. It must end with 0 failed.
- `.\PET start` (4.6): it keeps the distribution PET, copies the new kit's Linux part into it, and loads any image it lacks.
- `.\PET build-tak` (4.7), from the package's tak.gov files. If the new release's README says TAK Server's files are unchanged and your old kit's build-tak had ended with 0 failed, you may skip it.
- `.\PET secrets` (4.9): with the same key set it says **the kit's distribution already holds exactly this key set: nothing replaced**; with a new one it copies it in.
- `.\PET device` (5.2), the device connected: ATAK and the plugin as the release's README names them.

If your set-up had stopped part-way, carry on from the first step of section 12's "The first time" that you had not done.

7. **Once a demonstration works with the new release** (section 8), delete the old copies. The old package holds a copy of the key set:

```
Remove-Item -Recurse -Force $HOME\PET-win-kit-old, $HOME\Downloads\Windows+Android_Bluestack-old, $HOME\Downloads\Windows+Android_Bluestack-old.zip
```

If a step fails, see section 10 for the command that failed. If `start` fails after step 5, stop here, and report it with the kit's report: the old kit's files are still in PET-win-kit-old, and the distribution PET is untouched.
