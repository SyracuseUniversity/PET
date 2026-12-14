# PET: Your Guide to the Mac and Android Demonstration

Release 4.0, 23 November 2026: phones. (BlueStacks comes in a later version of this guide.)

This guide takes you through everything, one step at a time, on your own: what PET is, what you need, setting up your Mac and your Android phone from the package, and running the demonstration. Nobody else needs to install anything for you, and there is no set-up meeting. The same text is in the package twice: as a PDF (PET-Guide.pdf) and as plain text (PET-Guide.md).

Each command the kit runs ends with a line saying how many checks passed and failed, and every step is safe to run again: running a step again is always the way to recover. Section 10 says what to do for every failure a command can report.

Contents:

1. What PET is
2. What the demonstration shows
3. What you need
4. Your Mac
5. Your phone: ATAK and the PET plugin
6. Your phone: the connection package and the key
7. The maps
8. Running a demonstration
9. The rules
10. If something goes wrong
11. What to send if something goes wrong
12. At a glance: every command, and the order to run them

## 1. What PET is

PET keeps a chain of custody for seed batches: who collected, cleaned, stored and planted each batch, where, and when, in a form nobody can quietly change afterwards.

- **On the phone.** PET is a plugin, Lingua Link Ledger, inside ATAK, the Android map app. You photograph a batch's label (a QR code). The plugin saves a record on the phone: a package of the photos and their details, with the package's fingerprint (its SHA-256).
- **The PET gateway.** As soon as a record is saved, the plugin sends its fingerprint (only the fingerprint: never the photos, never the position) to the PET gateway. The gateway writes it to a smart contract on a blockchain.
- **The blockchain.** For the demonstration it is Hardhat, a private test chain that runs on your Mac. It starts empty each time it starts.
- **TAK Server.** ATAK connects to TAK Server, and a record's package can be sent there with ATAK's own Send.
- **PET Dashboard.** A web page on your Mac lists every record on the chain, so anyone can compare a fingerprint with the package it came from.

All the servers run on your Mac, inside a small Linux virtual machine. Your phone reaches them through its USB cable, and only through it: nothing travels over a network between the phone and the Mac. The phone's Wi-Fi is on only to help the phone find its own position. No network is needed during the demonstration.

## 2. What the demonstration shows

The reduced version of PET, on your phone and your Mac, on the local chain:

1. Your Mac starts TAK Server, the blockchain and the PET gateway (one command).
2. Your phone, on its USB cable, connects to them (one command).
3. In ATAK, the plugin's Status reads **Reachable: chain ID 31337 (Hardhat).**
4. You record a batch through all four stages with your test labels: two batches collected, combined at Cleaning into a new batch, which is then stored and planted.
5. After each record the plugin says it was sent: **record 1 on its chain**, then 2, and so on. PET Dashboard on your Mac shows each one, with the same fingerprint as on the phone.
6. You send a record's package to TAK Server with ATAK's Send.
7. Your Mac saves the list of records and stops everything (one command).

Not part of this demonstration: the public test chain (Sepolia), several phones, Wi-Fi networking between devices, BlueStacks.

In PET's scripts and reports your Mac is called **mac** and your phone **pet-device**. In ATAK, the TAK Server is called **PET mac**. They are only names, the same for everyone in the team.

## 3. What you need

> **Check this today.** Each of these would block the demonstration. If one falls short and you cannot fix it, stop here, and report it with the kit's report (section 11): `check` (4.5) reports on your Mac, `device` (5.2) on your phone.
> - **Your Mac's chip**: Apple (M1 or later) or Intel; both work. Apple menu, About This Mac, Chip (or Processor).
> - **macOS 15 (Sequoia) or later**: the same window.
> - **Memory: 16 GB or more**: the same window. The kit refuses less than 14 GB.
> - **Free disk space: 45 GB or more**: Apple menu, System Settings, General, Storage.
> - **Your Android phone: Android 8.0 or newer.** On the phone: Settings, About phone, Software information (or Android version). ATAK 5.8 stops at its start on Android 7 and older.

**Your Mac**

- An Apple chip (M1 or later) or an Intel chip: the kit works on either and picks its own files.
- macOS 15 (Sequoia) or later.
- At least 16 GB of memory, and about 45 GB of free disk space.
- Docker Desktop not running while you use the kit (it may stay installed; the kit does not use it).
- No administrator password is needed for anything in the kit.

**Your phone**

- An Android phone with Android 8.0 or newer, a camera, and about 1 GB free.
- Either ATAK and the PET plugin already on it (from the team test: App v1), or nothing yet: section 5 covers both.
- Its USB cable: one that carries data, not only charging, and fits your Mac (USB-C on recent Macs). The cable that came with the phone usually does.

**What you are sent**

- This package, Mac+Android_Bluestack.zip.
- Separately, by a different route than the package, so that you can trust it: the SHA-256 fingerprint of the PET plugin's file in the package.

**In the package, from tak.gov** (no download and no tak.gov account needed; tak.gov's files are for the PET team only: never pass them on, section 9):

- **TAK Server 5.8-RELEASE-92**: its four files, in the package's tak-server folder (section 4.7).
- **ATAK-CIV 5.8.0.6, the SDK build**: its atak.apk, in the package's atak folder, only for a phone with no ATAK yet (section 5.4).

**The download you make yourself** (its exact file, link and SHA-256 are in the section named):

- **Android SDK Platform-Tools 37.0.1 for macOS** from Google: it contains adb, the program that connects your phone to your Mac over the cable (section 4.8). Google's terms do not let PET pass it on.

**Time**

- About an hour for your Mac (section 4), most of it waiting.
- About half an hour for your phone (sections 5 to 7).
- About 15 minutes to start each demonstration, and 20 to 30 minutes for the run itself.

## 4. Your Mac

Every command below is typed in **Terminal** (Applications, Utilities, Terminal), one line at a time, each followed by Return. Copy them exactly. Use Apple's own Terminal, not a terminal inside another app.

The first time Terminal touches your Downloads folder, macOS may ask **"Terminal" would like to access files in your Downloads folder.** Click **Allow**.

**If your Mac already has a PET kit from an earlier release** (3.1, 3.2 or 3.3), set up fully or part-way: do section 13 instead of 4.2 to 4.4. It keeps your virtual machine, TAK Server's data, ~/pet-secrets and your phone as they are, and mixes nothing.

### 4.1 What is in the package

```
Mac+Android_Bluestack/
  README.txt                what is in the package, in short
  PET-Guide.pdf             this guide
  PET-Guide.md              the same, as plain text
  ATAK-Plugin-lingualinkledger-1.0-bebad572-5.8.0-civ-debug.apk
                            the PET plugin for your phone
  PET-mac-kit/              the Mac kit: its script, its tools for
                            Apple and Intel chips, the server images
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

**key-set-1 holds secrets**: a TAK Server certificate and its key, TAK's certificate stores, the gateway's key for your phone, database passwords, and your phone's connection package. They are for demonstrations with simulated labels only, and they are the same for everyone in the team. Keep them only on your Mac, and keep the package only where you got it: never email it, never copy it to anyone (section 9).

**tak-server and atak hold tak.gov's files**, carried for the PET team only: never pass them on to anyone outside it (section 9).

### 4.2 Unzip it

Copy Mac+Android_Bluestack.zip into your Downloads folder, then:

```
cd ~/Downloads
unzip -q Mac+Android_Bluestack.zip
ls Mac+Android_Bluestack
```

You should see the eleven items above. (Double-clicking the zip in Finder does the same.)

If your browser has already unzipped it (Safari can, as it downloads), there is a folder Mac+Android_Bluestack in your Downloads folder already: skip the unzip line, and go on with the ls line.

### 4.3 Check every file

```
cd ~/Downloads/Mac+Android_Bluestack
shasum -a 256 -c SHA256SUMS | grep -v ': OK$'
```

This takes a minute or two. **If it prints nothing, every file is right.** If it prints any line ending in FAILED, unzip again and check again; if it still fails, stop here, and report it with what it printed (section 11).

Then the plugin's file, against the fingerprint you were sent separately:

```
shasum -a 256 ATAK-Plugin-lingualinkledger-1.0-bebad572-5.8.0-civ-debug.apk
```

The long number it prints must be exactly the one you were sent. If it is not, do not install that file: stop here, and report it with what it printed. (The kit checks it again when it installs it: section 5.5.)

### 4.4 Put the kit in your home folder

```
mv ~/Downloads/Mac+Android_Bluestack/PET-mac-kit ~/PET-mac-kit
cd ~/PET-mac-kit
```

The kit must stay at ~/PET-mac-kit from now on: do not move or rename it after the next step. Leave the rest of the package where it is, in ~/Downloads/Mac+Android_Bluestack: the kit reads the plugin, the maps and the key set from there.

If Docker Desktop is running, quit it now (its whale icon in the menu bar, Quit Docker Desktop).

### 4.5 Step 1: check your Mac

```
cd ~/PET-mac-kit
sh pet-mac.sh check
```

A few minutes. It checks every kit file again, checks your Mac (macOS version, chip, memory, processors, free space, ports) and unpacks the kit's tools into ~/PET-mac-kit/state. It changes nothing outside the kit's folder. Each line starts with:

- **PASS**: fine.
- **INFO**: for information only.
- **WARN**: worth knowing, not a failure (for example, Docker Desktop still running).
- **FAIL**: something to fix. Section 10 says what to do for each.
- **ASK**: the kit waits for you to answer, then press Return.

Some lines end with codes in brackets, such as (D103, b) or (D89): they are PET's internal reference codes, and you can ignore them.

The last line says how many passed and failed, and names the report it wrote, for example:

```
PET Mac kit: 16 passed, 0 failed. Report: ~/PET-mac-kit/state/report-check-...txt
```

Among the lines you should see one of these, depending on your chip:

```
PASS Apple silicon (arm64): the kit's arm64 files
PASS an Intel chip (x86_64): the kit's Intel files (D103, b)
```

and one naming the Lima version picked for your macOS (2.1.2 on macOS 26 or later; 1.2.3 on macOS 15).

### 4.6 Step 2: start the virtual machine

Only once check ends with 0 failed:

```
sh pet-mac.sh start
```

About five minutes the first time. It starts a small Linux virtual machine with Colima, from the disk image in the kit (nothing is downloaded), then loads the four server images from the kit, each checked by its fingerprint. Expect PASS lines such as:

```
PASS Colima's VM is running (Lima 2.1.2)
PASS base image loaded from images/eclipse-temurin.tar, at its pinned digest
PASS ledger image pet/chain:eca745f-arm64 loaded from images/... as recorded
```

(On an Intel Mac the ledger images end in -amd64.) It ends with 0 failed and names its report.

If macOS asks whether **limactl** or **ssh** may accept incoming network connections: click **Deny**. Nothing in PET needs the network.

The virtual machine keeps running in the background. You can stop it with `sh pet-mac.sh stop` and run `sh pet-mac.sh start` again later.

### 4.7 Step 3: TAK Server, from the package

The kit builds TAK Server from two of tak.gov's Debian packages. The package carries the four files of **TAK Server 5.8-RELEASE-92** it needs, in its tak-server folder: nothing to download, and no tak.gov account. They are tak.gov's files, for the PET team only: never pass them on (section 9).

```
tak-server/takserver-core_5.8-RELEASE92_all.deb       592,898,938 bytes
tak-server/takserver-database_5.8-RELEASE92_all.deb    71,652,708 bytes
tak-server/takserver-public-gpg.key                     1,331 bytes
tak-server/deb_policy.pol                                 473 bytes
```

The build reads the first three; the fourth stays beside them. 4.3 has checked them already, against SHA256SUMS. To see their fingerprints yourself:

```
cd ~/Downloads/Mac+Android_Bluestack/tak-server
shasum -a 256 *
```

Each file's fingerprint must be:

```
takserver-core_5.8-RELEASE92_all.deb
    5792ed1180869ad5a6a6a02a0d7130db25368947952c058bd637eb43a62241dd
takserver-database_5.8-RELEASE92_all.deb
    e6445dd30936112ac40e907f1397f7f4b3de1182e50cb9f797906ef21d60f0c8
takserver-public-gpg.key
    e003a51017a4f461fb9667e81e86c8b95c62209435271020d212bbe69a9a14de
deb_policy.pol
    e1f1eb759d605b67ceb6e340c9c8e60a278b2a223d390b82aa65c71704b1523a
```

Then build (the virtual machine must be running):

```
cd ~/PET-mac-kit
sh pet-mac.sh build-tak
```

It checks each file against the same fingerprints, then builds TAK Server's two images inside the virtual machine with no network. This can take 10 to 30 minutes. It ends with **PASS TAK's two images built with no network** and 0 failed.

### 4.8 Step 4: Google's Platform-Tools (adb)

The version to use is **37.0.1**, released by Google in July 2026. Google's release notes and download page: https://developer.android.com/tools/releases/platform-tools. Its terms apply to you as the person downloading it; please read them there.

Download that exact version in Terminal (this avoids Safari opening or moving the file):

```
cd ~/Downloads
u=https://dl.google.com/android/repository/platform-tools_r37.0.1-darwin.zip
curl -fL -o platform-tools_r37.0.1-darwin.zip "$u"
```

One file serves both Apple and Intel Macs. Check it before unpacking:

```
stat -f %z platform-tools_r37.0.1-darwin.zip
shasum -a 1 platform-tools_r37.0.1-darwin.zip
shasum -a 256 platform-tools_r37.0.1-darwin.zip
```

They must print, in this order, exactly these numbers (each of the last two followed by the file's name):

```
16110554
6ae73f4de6452dc57e62ec02b68eed92a4c21661
ee39ad5967e95c2a07f04dbcbde96b1a0c916ba376096db5d2f498b7727a5d1d
```

The size and the SHA-1 are the ones Google lists for this file in its own SDK repository. Google publishes no SHA-256; the SHA-256 is the one Homebrew records for the same file. **If any of the three differs, do not unpack it**: stop here, and report it with what it printed. (The file behind this link has changed once before without a new version number: Homebrew recorded its new SHA-256 on 1 August 2026.)

Unpack it (if you already have a folder ~/Downloads/platform-tools from before, rename that one first):

```
unzip -q platform-tools_r37.0.1-darwin.zip
~/Downloads/platform-tools/adb version
```

The last command should print something like:

```
Android Debug Bridge version 1.0.41
Version 37.0.1-15733141
Installed as /Users/<you>/Downloads/platform-tools/adb
```

The number after "37.0.1-" may differ; "Version 37.0.1" is what matters. The kit looks for adb exactly there, ~/Downloads/platform-tools/adb, so leave it in place.

**What macOS may ask the first time adb runs:**

- Downloaded with curl as above, the file carries no "downloaded from the internet" mark, so macOS shows nothing.
- If you downloaded it with Safari instead, Google's adb is expected to be signed and notarized, so macOS should still show nothing when you run it from Terminal. An optional check, which prints "notarized" if so:

```
cd ~/Downloads/platform-tools
codesign --verify -R=notarized --check-notarization adb && echo notarized
```

- If macOS ever shows **"adb" Not Opened** ("Apple could not verify "adb" is free of malware..."), click **Done** (not Move to Trash). Then open System Settings, Privacy & Security, scroll to Security, click **Open Anyway** next to the message about adb, and enter your login password. Run the adb command again.
- Never double-click adb in Finder: run it only from Terminal.

### 4.9 Step 5: the key set into ~/pet-secrets

```
cd ~/PET-mac-kit
sh pet-mac.sh secrets
```

It checks key-set-1 in the package against its own manifest, copies exactly the files the manifest lists into a new folder in your home folder, ~/pet-secrets (readable by you alone), and checks the copy. Expect, with 0 failed:

```
PASS the key set's pet-secrets matches its SHA256SUMS (13 files)
PASS the key set copied into ~/pet-secrets: only the files its manifest lists, readable by you alone
PASS ~/pet-secrets matches its manifest, 13 files, and holds nothing else (D89)
PASS the gateway key for pet-device is in ~/pet-secrets (never shown)
```

**Never open ~/pet-secrets in Finder, and never change anything in it**: Finder writes small files of its own (.DS_Store, and files starting with ._) into folders it opens. If something goes wrong with it, run `sh pet-mac.sh secrets` again: it replaces the folder with a fresh copy from the package. (If the servers are running, `sh pet-mac.sh down` first.)

Your Mac is now ready. The phone is next.

## 5. Your phone: ATAK and the PET plugin

All the phone's set-up is done from your Mac, over the USB cable, by the kit. Lines marked **[PHONE]** are said before the kit does anything on the phone. The kit never prints your phone's serial number, a position or a key into a report.

### 5.1 Developer options and USB debugging

Once only, on the phone:

1. Settings, About phone (on a Samsung: About phone, Software information).
2. Tap **Build number** seven times. The phone asks for your PIN, then says Developer mode is on.
3. Back in Settings, open **Developer options** (on a Samsung, at the bottom of Settings).
4. Turn on **USB debugging**, and confirm.

### 5.2 Connect the phone to your Mac

Unlock the phone and plug it into your Mac with its cable. Then:

```
cd ~/PET-mac-kit
sh pet-mac.sh device
```

The first time:

- On a Mac laptop with an Apple chip, macOS may ask **Allow accessory to connect?** Click **Allow** (unlock the Mac first if asked).
- The phone asks **Allow USB debugging?** and shows "The computer's RSA key fingerprint is: ...". Tick **Always allow from this computer** and tap **Allow**.
- If the command ended with a FAIL saying the phone has not allowed this Mac yet, run `sh pet-mac.sh device` again after tapping Allow.

It reads, and changes nothing. When all is well it shows, for example:

```
PASS adb: Platform-Tools 37.0.1, the version the guide pins
PASS one phone attached and allowed: <your phone's model>, Android <its version>
INFO ATAK is not on the phone: 'sh pet-mac.sh atak' (the guide, section 5)
INFO the plugin is not on the phone yet: 'sh pet-mac.sh plugin <its SHA-256>'
INFO the phone's Location: on; its Wi-Fi: on (read only)
```

### 5.3 Which of four cases is yours

What `device` says about ATAK and the plugin tells you which steps to take:

- **A. Nothing yet** (INFO ATAK is not on the phone): section 5.4 (ATAK, from the package), then 5.5 (the plugin).
- **B. App v1 from the team test** (PASS ATAK 5.8.0.5 or 5.8.0.6, and INFO the plugin on the phone: 1.0 (db1641df)...): keep ATAK as it is; section 5.5 updates the plugin. Your App v1 records stay on the phone (they are never sent: only records saved after the gateway is set up are sent).
- **C. bebad572 already** (PASS the plugin: 1.0 (bebad572)...): nothing to install; section 5.5 says so and only reminds you how to load the plugin.
- **D. tak.gov's SDK build of ATAK, but no plugin** (PASS ATAK 5.8.0.6 (bf63dbe): the SDK build from tak.gov, which loads the plugin; and INFO the plugin is not on the phone yet): section 5.5 only.

If `device` shows **WARN ATAK ... is not the tak.gov SDK build** (for example the ATAK from Google Play), uninstall that ATAK on the phone first (Settings, Apps, ATAK, Uninstall), then follow case A. The ATAK from Google Play cannot load the PET plugin.

### 5.4 Case A only: ATAK, from the package

The plugin only loads in the SDK build of ATAK, from tak.gov's ATAK-CIV developer kit (SDK) 5.8.0.6. The package carries that build's atak.apk, 393,166,978 bytes, in its atak folder: nothing to download. It is tak.gov's file, for the PET team only: never pass it on (section 9). 4.3 has checked it already; its fingerprint is:

```
atak/atak.apk
    d1117ebc8dab068fbf6c1ec497877f6586e97bac7d9b3b336f3c7773055d1149
```

With the phone plugged in, install it from your Mac:

```
cd ~/PET-mac-kit
sh pet-mac.sh atak
```

The kit refuses any atak.apk whose SHA-256 is not that one, tak.gov's 5.8.0.6 SDK build. It takes a minute or two and ends with **PASS ATAK installed** and **PASS ATAK 5.8.0.6 (bf63dbe): the SDK build from tak.gov, which loads the plugin**. If the phone asks whether to allow the install, or Google Play Protect warns about it: Install (or More details, Install anyway).

**ATAK's first start**, on the phone. Open ATAK (its icon is on the phone's home screen or in its app list). It asks a series of questions, one after another; their wording varies a little between Android versions:

- **EULA Acceptance**: tap **I agree.**
- **Permission Rationale**: scroll it to the end, then tap **I understand**.
- Android asks about the camera, the location, the microphone, phone calls, and photos and media: **While using the app** (or **Allow**) for each.
- **Use Your Location in the Background**, then **Android 11+ Warning**: tap **I understand**, then **OK**. Android opens the location permission page for ATAK: choose **Allow all the time**, then go back. (ATAK keeps returning to this page until it is chosen. It reports your position only to TAK Server on your own Mac, and only while it is connected.)
- **File System Access Changes** (or Required Missing Permissions): tap **I understand**. Android opens **All files access** for ATAK: turn on **Allow access to manage all files**, then go back. On Android 10 or older, allow ATAK's storage permission (Files and media, or Storage) instead. The plugin needs it: its records are kept in the phone's storage.
- **TAK Device Setup**: tap **Done**.
- **Disabling Battery Optimization**: **OK**; then Android asks **Let app always run in background?**: **Allow**.
- If ATAK shows a **GNSS Warning**, the phone's Location is off or not set to high accuracy: tap OK, and turn Location on (it is needed in section 8).
- You then see ATAK's map, with DEVELOPER BUILD at the bottom: that is the SDK build, as it should be. Turn the phone to landscape: everything was tested in landscape.

### 5.5 The plugin

With the phone plugged in, type this, with the SHA-256 you were sent separately in place of SHA-256:

```
cd ~/PET-mac-kit
sh pet-mac.sh plugin SHA-256
```

The kit refuses to install the plugin unless its SHA-256 is exactly the one you typed. Then, by case:

- **A, a fresh phone**: INFO no plugin on the phone yet: installing bebad572, then PASS the plugin is installed: 1.0 (bebad572) - [5.8.0].
- **B, App v1**: INFO the plugin on the phone is 1.0 (db1641df) - [5.8.0]: updating it to bebad572 (its records stay on the phone), then the same PASS.
- **C, bebad572 already**: PASS the plugin on the phone is already bebad572 ...: nothing installed.

If Google Play Protect blocks the plugin on the phone ("Harmful app blocked", "App blocked to protect your device", or similar): you checked its SHA-256, so tap **More details**, then **Install anyway**, and run `sh pet-mac.sh plugin SHA-256` again if the command did not end with 0 failed.

**Then turn the plugin on in ATAK** (ATAK unloads a plugin when it is updated, and skips it until it is turned on again):

1. On the phone, open ATAK. If it asks **Load plugin: Lingua Link Ledger - Would you like to load this installed plugin into ATAK?**, tap **OK** and go to step 4.
2. Otherwise: ATAK's menu (the three lines, top right), scroll the Tools grid down to **Settings**, then **Tool Preferences**, then **Package Management**. Lingua Link Ledger is in the list, its box reading **Not loaded**.
3. Tick its box, then tap **Load**. The box reads **Loaded**.
4. Tap ATAK's menu again: **Lingua Link Ledger** is in the Tools grid, near the end (scroll down). Tap it: its pane opens on the right.
5. Tap **Status**, at the top of its pane. It reads **Gateway: not set up yet** until section 6 is done.

## 6. Your phone: the connection package and the key

### 6.1 The connection package

The connection package tells ATAK where your Mac's TAK Server and PET gateway are (127.0.0.1, through the cable) and holds your phone's TAK certificate. With the phone plugged in and ATAK started at least once:

```
cd ~/PET-mac-kit
sh pet-mac.sh package
```

The kit copies the package, PET-mac-pet-device.zip, into the phone's Download folder, checks it arrived unchanged, and then asks you to import it. On the phone, in ATAK:

1. Tap the first icon of ATAK's top bar, on the right (a box with an arrow into it): **Select Import Type** opens.
2. Choose **Local SD**. **Select Files to Import** opens.
3. Open the **Download** folder, tick **PET-mac-pet-device.zip**, then tap **OK**.
4. **Suggested Import Strategy**: tap **Move**.
5. ATAK may then say it cannot reach 127.0.0.1, or show "connection refused": that is right for now (the servers are not running, and the phone is not linked yet). Tap Cancel.

Then press Return in Terminal. The kit checks that ATAK imported the package, and **deletes every copy left on the phone**: the copy in Download, and the copy ATAK unpacks into atak/tools/datapackage/files (it holds your phone's TAK certificate and its passwords). It ends with:

```
PASS ATAK has imported the package (its unpacked copy found)
PASS no copy of the package, its .p12 files or its passwords is left in the phone's storage (D97)
```

ATAK keeps what it needs in its own private storage. In ATAK, Settings, Network Preferences, TAK Servers now lists **PET mac**: not connected yet, which is right (the servers are not running, and the phone is not linked yet).

If ATAK did not import it, the kit deletes its copy and says so: run `sh pet-mac.sh package` again, and import it when asked.

### 6.2 The key

The plugin needs your phone's gateway key before the gateway accepts its records. The kit types it into the plugin for you, over the cable, so it is never shown on your Mac's screen:

```
cd ~/PET-mac-kit
sh pet-mac.sh key
```

When the kit asks:

1. On the phone, in ATAK: the menu, **Lingua Link Ledger**. At the top of its pane tap **Settings**, then **Type key**.
2. Tap the box, so that the keyboard opens. Press Return in Terminal.
3. The kit types the key into the box (letters and digits). On the phone tap **Save**. The plugin says **This phone's key is saved.**
4. In Terminal, type **y** and Return.

If typing does not work: `sh pet-mac.sh key show` shows the key on your Mac's screen only, writes it nowhere, and clears the screen when you press Return. Type it into the Type key box yourself, exactly, then Save.

## 7. The maps

ATAK-CIV 5.8 comes with no detailed map. The package's PET-maps folder has two map sources, USGS Imagery (aerial photographs) and USGS Topo (topographic maps), from USGS's public National Map. With the phone plugged in:

```
cd ~/PET-mac-kit
sh pet-mac.sh maps
```

It copies both into ATAK on the phone (atak/imagery/mobile/mapsources) and checks them. ATAK reads them when it next starts: close ATAK with a Force stop (Settings, Apps, ATAK, Force stop; a swipe from recent apps does not stop it), then open it again.

Then download the tiles for the area of your demonstration, **once, while the phone is online** (its Wi-Fi or mobile data) and **before ATAK meets TAK Server** (that is, before section 8):

1. In ATAK, tap **Maps & Favorites** (the folded-map icon), then the **Mobile** tab, and choose **USGS Imagery**. The map shows USGS's photographs where you are looking.
2. Move and zoom the map to the area of your demonstration.
3. In the same Mobile list, tap the download button, then **Select Area**, then **Rectangle**, and tap two opposite corners of the area.
4. Choose how fine to go (ATAK offers levels from about 78 km down to 2 m: a few hundred metres is plenty), then download. Name it when ATAK asks, for example PET-USGS-Imagery.
5. Do the same with **USGS Topo**.

From then on both show offline, through the USGS Imagery and USGS Topo entries, as long as you stay inside the area you downloaded. A large area at fine levels takes a long time and space: keep it small.

## 8. Running a demonstration

Allow 15 minutes before people arrive.

### 8.1 Before you start

- Your Mac on power, with its lid open throughout: a closed lid puts the Mac to sleep.
- Keep the Mac awake: in a second Terminal window (Shell, New Window) type `caffeinate -d` and leave it running; close that window afterwards.
- On the phone: **Location on and Wi-Fi on**, and USB debugging on. Wi-Fi is on only to help the phone find its own position: nothing travels over a network between the phone and the Mac (the cable carries everything).
- Your labels ready: the package's PET-labels folder (section 8.5).

### 8.2 Your Mac: start the servers

```
cd ~/PET-mac-kit
sh pet-mac.sh up
```

The first time after `secrets` it restarts the virtual machine so it can read ~/pet-secrets, then starts TAK Server, the blockchain and the gateway, and checks them: a few minutes. Expect, among others:

```
PASS ~/pet-secrets matches its manifest, 13 files, and holds nothing else (D89)
PASS 127.0.0.1: the phone on a USB cable, through adb reverse ('sh pet-mac.sh phone'); nothing listens on any network (D103, a)
PASS TAK Server is up (state/up-tak.log)
PASS the chain and the gateway are up (state/up-ledger.log)
PASS port 8089: forwarded to 127.0.0.1:8089 only
PASS TAK's check: ... passed, 0 failed (state/up-check-tak.log)
PASS the ledger check: ... passed, 0 failed (state/up-check-ledger.log)
INFO the dashboard, in this Mac's own browser: http://127.0.0.1:5480/dashboard (D102, 1)
```

and at the end 0 failed. Run `up` once at the start; do not run it again during the demonstration.

### 8.3 Your phone: connect it

Unlock the phone, plug it into the Mac, and:

```
sh pet-mac.sh phone
```

It checks the phone (Location and Wi-Fi on: it only reads them) and that the servers are running, then links the phone in the order that works:

1. **[PHONE]** It removes any old links, force-stops ATAK, waits 10 seconds, links ports 8443 and 5443 (not 8089 yet), and opens ATAK.
2. **On the phone:** if ATAK asks to use your location, Allow. Wait until ATAK's location box, at the bottom right, shows a position, not **NO GNSS** (indoors, a minute or two). Then press Return in Terminal. Until then nothing reaches TAK Server.
3. **[PHONE]** It links 8089, and waits (up to 2 minutes) until ATAK connects to TAK Server: ATAK's connection indicator turns green.
4. It checks TAK Server's new reports from the phone. If one is a no-fix report at (0, 0), which means ATAK had no position yet, it unlinks 8089 and stops: run it again, and wait for the position before pressing Return.
5. It asks: **Does Status read "Reachable: chain ID 31337 (Hardhat).", with the key set?** On the phone, in ATAK: the menu, Lingua Link Ledger, **Status**. Type **y** and Return.

When all is well it ends with **READY: the phone is linked and connected.** and 0 failed.

**If anything goes wrong on the phone at any point** (the cable came out, ATAK closed, Status says Not reachable): run `sh pet-mac.sh phone` again. It starts the phone part over; the chain and its records are kept.

Status may also say that some records **need sending again because the gateway's chain was restarted**. That is expected: the demonstration chain starts empty every time the servers start, so records sent before are not on today's chain. You may tap **Send unsent** to put them on it; it is not needed for the demonstration.

### 8.4 PET Dashboard

On the Mac, open Safari or Chrome and go to:

```
http://127.0.0.1:5480/dashboard
```

(type it exactly: http, not https; no certificate warning appears). PET Dashboard shows the chain (Hardhat, chain ID 31337), the number of records (0 at the start), and then each record, newest first, with its full fingerprint. Keep it open beside the phone.

### 8.5 A full four-stage run with your labels

Your labels are in the package's PET-labels folder: PET_Test_Labels_0001-0030.pdf (print it at 100%, actual size, and cut along each card's frame) and the same cards as images in PET-labels/png (to show on a second screen or a tablet). They are simulated, SIMULATED TEST LABEL - NOT FOR NURSERY USE, and the plugin shows each as TEST LABEL. Each run uses three labels: run 01 uses SAR-TEST-TEAM-0001 (label A), 0002 (B) and 0003 (C); run 02 uses 0004 to 0006; and so on, ten runs in all. Use each run once on your phone.

Hold the phone so the label fills much of the photo, flat, without glare, one label at a time. In the plugin's pane (ATAK's menu, Lingua Link Ledger):

1. **Collecting, label A.** Tap **Collecting**, photograph label A. The form shows the batch ID, TEST LABEL, and the position. Tap **Save**. The plugin says **Saved on this phone**, then **Sent to the gateway: record 1 on its chain**. PET Dashboard shows record 1, with the same fingerprint as the plugin.
2. **Collecting, label B.** The same with label B: record 2.
3. **Cleaning: A and B combined into C.** Tap **Cleaning**. Tap **Photograph a batch** and photograph A; tap **Add a batch** and photograph B; then tap **New label** and photograph C. Check that it reads **Combine at Cleaning?** with A and B into C, and tap **Save**: record 3. A and B are now closed: they were combined into C.
4. **Stored: C.** Tap **Stored**, then **One batch**, photograph C, and **Save**: record 4.
5. **Planting: C.** Tap **Planting**, and photograph C. The plugin asks **Record Planting for this batch?** and notes **Planting closes the batch: it can take no more events.** That is right for a planting: tap **Save**: record 5. C is now closed.
6. **Look up batch.** Tap **Look up batch** and photograph C: it shows C's stage (Planting, closed), what it was combined from (A and B), and its events. It records nothing.
7. **Saved batches.** Tap **Saved batches**: every batch on the phone, with its stage. Tap C: its events, each with its package's full SHA-256 and **record N on its chain**. Compare a fingerprint with PET Dashboard's: the same.

If a code cannot be read, tap **Take again**, or **Type the ID** and type the ID printed on the label (the record then says the ID was typed). The plugin refuses any step its stage rules do not allow, with a message saying why, and saves nothing.

After the ten runs, use the same labels again: first clear the plugin's records on the phone (9.2), then start again from run 01.

### 8.6 Send a package to TAK Server

1. In the plugin, open **Tools** (tap the Tools heading), then **Send Data Package**. ATAK's file browser, **Select a data package to send**, opens at /sdcard/atak/tools/datapackage/.
2. Tap the **back arrow** (the < just left of that folder's name), once: it now shows /sdcard/atak/tools/. Open **lingualinkledger**, then **packages**.
3. Tap **Date** until its arrow points down (the newest package first), and tick the box at the right of the newest package (or the one you want). Each name starts with the label and the stage, and ends with the time it was saved (in UTC), for example SAR-TEST-TEAM-0003_Planting_20261118T150000Z.zip; the newest has the latest time. The list may shorten a long name in its middle. Tap **Select**.
4. The plugin shows the package's full name and its SHA-256: tap **Continue**.
5. ATAK's Send dialog opens, with the package's name and three buttons (Contact, Select Server, Choose App): tap **Select Server**, then **PET mac** (127.0.0.1:8089:ssl, with a green dot).
6. ATAK shows nothing more on its own screen. Swipe down from the top of the phone's screen: its notifications say **Posted data package to server:** with the package's name, and **Data Package Uploaded** (... sent to TAK Server).

### 8.7 The end

When the demonstration is over, in Terminal:

```
cd ~/PET-mac-kit
sh pet-mac.sh end
```

It asks nothing. In this order it saves PET Dashboard's record list (record numbers, fingerprints, transactions; no positions) to ~/PET-mac-kit/records/, **before anything stops**, because the local chain's records are gone once it stops; it counts TAK Server's stored reports of your phone's position, and says how to clear them; it removes the phone's links, stops TAK Server, the chain and the gateway, checks that no container is left, and stops the virtual machine and adb. It ends with:

```
READY TO CLOSE: everything is stopped. The phone keeps every record it saved.
```

Then close the caffeinate window, unplug the phone, and set its Location and Wi-Fi as you like them. If it says **NOT SAFE TO CLOSE YET**, read the FAIL line above it (section 10) and run `sh pet-mac.sh end` again.

For your next demonstration: section 8 again, from 8.1, with the next run's labels.

## 9. The rules

1. **The package holds secrets** (key-set-1). Keep it only where you got it and on your own Mac. Never email it, never put it in a chat, AirDrop, iCloud Drive, Dropbox or another shared folder, never copy it to a USB stick or to anyone. The same goes for ~/pet-secrets: never copy it anywhere, never open it in Finder.
2. **Never share the package** with anyone outside the PET team, nor pass on its tak.gov files (tak-server and atak.apk) or Google's Platform-Tools: tak.gov's files are carried for the PET team only, and Google's terms let no one pass Platform-Tools on.
3. **Never restart the chain mid-demonstration**: no `down`, `up`, `end`, `stop` or Mac restart while people are watching. The chain starts empty after any restart, and the phone then shows its records as needing sending again.
4. **Simulated labels and a test build only.** Use the package's test labels; never real nursery labels. Key set 1 is for demonstrations only: when PET goes public, every key and certificate in it is replaced.

### 9.1 Your real position: what is stored where

With Location on, the phone's real position goes into:

- **Each record on the phone** (the plugin's folder, atak/tools/lingualinkledger, in plain text). It stays on the phone until you clear it (9.2).
- **TAK Server on your Mac**, which stores ATAK's position reports and any package you send it, inside the virtual machine. To clear them: first unplug the phone (so that ATAK sends no new report while they are cleared), then, with the servers running (`sh pet-mac.sh up` if they are not): `sh pet-mac.sh clear-reports`. It deletes TAK Server's stored data, keeps its certificates, and starts it again. Then `sh pet-mac.sh end`.
- Never the chain or PET Dashboard: they hold only fingerprints. Never the kit's reports or the saved record list.

If you tested at home, clear both afterwards.

### 9.2 Clearing the plugin's records on the phone

When you want to: close ATAK with a Force stop, then in the phone's Files app (My Files on a Samsung), Internal storage, atak, tools, delete the whole lingualinkledger folder. Do not send that folder, ATAK's logs or crash reports (atak/support/logs) to anyone: they hold positions.

### 9.3 When the demonstrations are over

When the demonstrations are over: `sh pet-mac.sh stop`, then delete ~/pet-secrets, the package (~/Downloads/Mac+Android_Bluestack and the zip) and, if you no longer need it, the kit (~/PET-mac-kit).

## 10. If something goes wrong

Each command's report (~/PET-mac-kit/state/report-...) says what failed, in its FAIL lines. Find the command below, then the message (or the start of it).

**check**

- *the kit's folder has spaces or other characters*, or *is too deep for Lima's sockets*: the kit is not at ~/PET-mac-kit: move it there (4.4).
- *kit files differ from SHA256SUMS*: a file was damaged. Delete ~/PET-mac-kit, unzip again (4.2), check again (4.3), move again (4.4).
- *macOS ...: Colima needs macOS 15.0 or later*: update macOS, then check again; if this Mac cannot be updated, stop here, and report it with the kit's report.
- *this Mac's chip is ...*: the kit works on Apple silicon and Intel only: stop here, and report it with the kit's report.
- *too little memory*, *too few processors*: memory and processors cannot be changed: stop here, and report it with the kit's report. *too little free space*: free some disk space, then check again.
- *in use on this Mac: 8443* (or 8089, 5443): another program uses that port. Quit Docker Desktop and any other server, then check again.
- *limactl ... will not run here*, or *colima version: ...*, *docker ...: ...*: stop here, and report it with the kit's report.
- *WARN Docker Desktop is running*: quit it before start.

**start**

- *run 'sh pet-mac.sh check' first*: check has not passed yet (4.5).
- *Colima did not start*: on macOS 26 or later the kit tries Lima 2.2.1 by itself after 2.1.2. If both fail, stop here, and report it with the kit's report and ~/PET-mac-kit/state/colima.log.
- *base image ...* or *ledger image ... from images/...*: run start again; if it fails again, unzip the kit again (4.2 to 4.4) and start again; if it still fails, stop here, and report it with the kit's report.

**build-tak**

- *the kit's VM is not running*: `sh pet-mac.sh start` first.
- *no ~/Downloads/Mac+Android_Bluestack/tak-server/...*: the package is not unzipped in ~/Downloads, or not under its own name: unzip it again (4.2). *... does not match its SHA-256*: a damaged file: unzip the package again (4.2), check it (4.3), then build-tak again.
- *the TAK build: ...*: run build-tak again once; if it fails again, stop here, and report it with the kit's report and ~/PET-mac-kit/state/build-tak.log.

**secrets**

- *no .../key-set-1/pet-secrets/SHA256SUMS*: the package is not unzipped in ~/Downloads, or not under its own name (4.2).
- *the key set's pet-secrets differs from its SHA256SUMS*: unzip the package again (4.2).
- *the servers are running with the old ~/pet-secrets*: `sh pet-mac.sh down`, then secrets again.
- *the copy in ~/pet-secrets.new did not match its manifest*: run secrets again; if it fails again, free some disk space.

**up**

- *run 'sh pet-mac.sh check' and 'start' first*: 4.5 and 4.6.
- *no ~/pet-secrets/SHA256SUMS*, *~/pet-secrets differs from its manifest*, *holds files its manifest does not list*, *no ~/pet-secrets/hosts/mac.env* or *not in ~/pet-secrets*: `sh pet-mac.sh secrets` again (4.9). (Finder's own .DS_Store and ._ files are not a problem: the kit removes them, and says so.)
- *the demo CA's key or its passphrase is in ~/pet-secrets*: do not use the package: stop here, and report it with the kit's report.
- *ledger image ... is not loaded as recorded*: `sh pet-mac.sh start`, then up again.
- *TAK: ...* or *the ledger group: ...*, or *port ...: nothing listens for it on this Mac*: run up again once; if it fails again, stop here, and report it with the kit's report and the log it names in state/.

**device, atak, plugin, maps, package, key and phone: the phone itself**

- *no adb at ~/Downloads/platform-tools/adb*: Platform-Tools is not unpacked there (4.8). *adb will not run*: see "What macOS may ask" in 4.8. *WARN adb: Platform-Tools 37.0.2* (or another version): it will probably work: go on, and report it with the kit's report.
- *no phone*: the cable is not in, the phone is locked, USB debugging is off (5.1), or the cable only charges: try another.
- *the phone has not allowed this Mac yet*: unlock the phone, tap Allow (with Always allow ticked), run the command again.
- *the phone is offline to adb* (or another state): unplug the cable, plug it in again, unlock the phone, run the command again.
- *2 Android devices are attached*: unplug any other phone or tablet, and close any Android emulator.
- *Android ... (API ...): ATAK 5.8 needs Android 8.0 or newer*: this phone cannot run the demonstration: use another phone; if you have none, stop here, and report it with the kit's report.

**atak**

- *no ~/Downloads/Mac+Android_Bluestack/atak/atak.apk*: the package is not unzipped in ~/Downloads, or not under its own name: unzip it again (4.2).
- *refused: ... is not tak.gov's SDK atak.apk*: the file is damaged: unzip the package again (4.2) and check it (4.3). Do not install any other atak.apk.
- *ATAK did not install: INSTALL_FAILED_INSUFFICIENT_STORAGE*: free about 1 GB on the phone, then atak again. *INSTALL_FAILED_UPDATE_INCOMPATIBLE* or another: an ATAK of another kind is on the phone: uninstall it (Settings, Apps, ATAK, Uninstall), then atak again.

**plugin**

- *give the plugin's SHA-256 that you were sent separately*: type it after plugin, all 64 letters and digits (5.5).
- *refused: the plugin's SHA-256 is ..., not the one you were sent*: do not install it; check that you typed the SHA-256 exactly; if it still differs, stop here, and report it with the kit's report.
- *the package folder ... has no plugin APK*: unzip the package again, in ~/Downloads (4.2).
- *ATAK is not on the phone*: 5.4 first.
- *the plugin did not install*: if Play Protect blocked it on the phone, More details, Install anyway, then plugin again; otherwise stop here, and report it with the kit's report.
- *WARN ATAK ... is not the tak.gov SDK build*: see 5.3.

**maps**

- *PET-maps differs from its SHA256SUMS*: unzip the package again. *... not on the phone as it is in the package*: run maps again.

**package**

- *ATAK is not on the phone*: 5.4 and 5.5 first; open ATAK once (its first start) before package.
- *... did not reach the phone as it is in the package*: run package again.
- *stopped before the import* or *ATAK has not imported the package*: the kit deleted its copy; run package again and import it in ATAK when asked (6.1). If ATAK does not show the file, check that ATAK has All files access (5.4, ATAK's first start).
- ATAK says *Unable to validate Truststore* after the import: run package again and import the package again; if it still says so, stop here, and report it with the kit's report.
- *still on the phone after deleting: ...*: run package again; if it still says so, stop here, and report it with the kit's report, which names the files.
- *PET mac* is not in ATAK's TAK Servers after the import: in ATAK, Settings, Callsign and Device Preferences, Preference Management: **Import Preferences Action** must be **Allow** (its default). Set it, then package again.

**key**

- *no key for pet-device in ~/pet-secrets*: `sh pet-mac.sh secrets` first (4.9).
- *the plugin is not on the phone*: 5.5 first.
- *adb could not type into the phone*, or *the key was not saved*: make sure the Type key box was open, with the keyboard showing, then key again; or `sh pet-mac.sh key show` and type it yourself.
- The plugin says the key must be 16 to 128 letters and digits: something else was typed into the box: clear it, and key again.

**phone**

- *the servers are not running*: `sh pet-mac.sh up` first (8.2).
- *the plugin is not on the phone*, or *ATAK is not on the phone*: section 5.
- *the phone's Location is off*, *the phone's Wi-Fi is off*: turn them on (the phone's quick settings), then phone again.
- *ATAK did not stop*: on the phone, Settings, Apps, ATAK, Force stop, OK; then phone again.
- *old links remain*, *port 5443 could not be linked*, *port 8089 could not be linked*, *the links are not ...*: unplug the cable, plug it in again, then phone again.
- *port 8443 could not be linked (ATAK may hold it)*: ATAK holds the phone's port 8443 while it runs. Force stop ATAK on the phone, then phone again.
- *ATAK did not start within 20 seconds*: open ATAK on the phone yourself, then phone again.
- *you stopped while waiting for ATAK's position*: nothing reached TAK Server; run phone again when ready.
- *ATAK is not running*, or *the phone's Location is now off*: 8089 was not linked: run phone again.
- *TAK Server's database could not be read*: `sh pet-mac.sh status`; if the servers are not all running, `sh pet-mac.sh up` again (before people arrive), then phone again.
- *ATAK sent TAK Server a no-fix report*: ATAK had no position yet. Wait until its location box shows a position (go near a window), then phone again.
- *ATAK sent TAK Server no report within 120 s*: unplug the cable, plug it in again, then phone again. Check up ended with 0 failed, and that PET mac is in ATAK's TAK Servers (6.1).
- *Status did not read Reachable*: the phone stays linked. If Status says *Not reachable*, run phone again. If it says the key is not set, `sh pet-mac.sh key` (6.2). If it shows another chain ID, stop here, and report it with the kit's report.
- *WARN TAK Server on this Mac now holds your phone's real position*: expected; clear it afterwards (section 9.1).

**end and clear-reports**

- *the chain is running but its record list could not be saved*: nothing was stopped. `sh pet-mac.sh status`; then end again. If it still fails, end cannot save the list: copy the records from PET Dashboard by hand if you want them, then `sh pet-mac.sh down` and `sh pet-mac.sh stop`.
- *... containers left* or *colima stop: ...*: run end again; if it fails again, stop here, and report it with the kit's report.
- *WARN TAK Server holds ... reports with your phone's real position*: section 9.1 (`up`, `clear-reports`, `end`).
- clear-reports: *the servers are not running*: `sh pet-mac.sh up` first. *reset: ...*: stop here, and report it with the kit's report and state/clear-reports.log.

**On the phone, in the plugin**

- *Status: Not reachable*: the cable came out, or the phone's links went: `sh pet-mac.sh phone` again. Or the servers stopped: `sh pet-mac.sh status`.
- *A record says "not sent"*: the gateway was not reachable when it was saved. Once Status reads Reachable, tap **Send unsent**.
- *Nothing was saved: this phone's position is not known*, or *Waiting for GPS*: go near a window or outside until ATAK has a position. *GPS accuracy is N m, worse than 50 m*: it can still be saved.
- *No QR code could be read in this photo*: take it again with the label filling more of the photo, flat, without glare; or Type the ID. *This photo shows N QR codes*: one label at a time.
- *... is already recorded on this phone*: a new batch needs a new label: use the next run's labels. *... is closed*: a planted or combined batch takes no more events: expected.

**On the Mac**

- *PET Dashboard does not open*: type http://127.0.0.1:5480/dashboard exactly (http, not https), and check that up ended with 0 failed.
- *The Mac went to sleep*: wake it, run `sh pet-mac.sh phone` again, and check Status on the phone.

## 11. What to send if something goes wrong

**Safe to send:**

- The kit's reports: the files ~/PET-mac-kit/state/report-....txt (to see them: `ls ~/PET-mac-kit/state/report-*`, then in Finder, Go, Go to Folder, ~/PET-mac-kit/state). They hold no passwords, keys, positions or serial numbers.
- The log a report names in ~/PET-mac-kit/state/, where section 10 says to send it with the report. A log may show your Mac's user name in a folder's path.
- What a check in this guide printed (4.3, 4.7, 4.8): file names, sizes and fingerprints.

**Never send:**

- Anything from ~/pet-secrets or the package's key-set-1.
- The package, or any file from it.
- The plugin's records (atak/tools/lingualinkledger on the phone), ATAK's logs or crash reports (atak/support/logs): they hold positions.


## 12. At a glance: every command, and the order to run them

In Terminal, in ~/PET-mac-kit, each as `sh pet-mac.sh` and its name; each is safe to run again.

**Every command**

- `check`: checks the kit and your Mac. First, once (4.5).
- `start`: starts the virtual machine. Once; again after `stop` or a restart (4.6).
- `build-tak`: builds TAK Server from the package's tak.gov files. Once (4.7).
- `secrets`: copies key set 1 into ~/pet-secrets and checks it. Once (4.9).
- `device`: shows what is on the phone; changes nothing (5.2).
- `atak`: installs ATAK from the package's atak.apk. Only on a phone without ATAK (5.4).
- `plugin <SHA-256>`: installs or updates the PET plugin. Once (5.5).
- `maps`: copies the two USGS map sources into ATAK. Once (7).
- `package`: the connection package, imported by ATAK, then every copy deleted. Once (6.1).
- `key`: types the gateway key into the plugin; `key show` shows it. Once (6.2).
- `up`: starts TAK Server, the blockchain and the gateway. Each demonstration (8.2).
- `phone`: links the phone; run it again to recover. Each demonstration (8.3).
- `end`: saves the record list, then stops everything. Each demonstration (8.7).
- `clear-reports`: deletes the positions TAK Server stored; the servers up (9.1).
- `status`: what runs. `down`: stops the servers. `stop`: the servers and the VM.

**The first time, in this order**

1. [ ] `check` (4.5)
2. [ ] `start` (4.6)
3. [ ] `build-tak`, from the package's tak.gov files (4.7)
4. [ ] Google's Platform-Tools, for adb (4.8)
5. [ ] `secrets` (4.9)
6. [ ] the phone: USB debugging on, its cable in, `device` (5.1, 5.2)
7. [ ] `atak`, only if the phone has no ATAK; ATAK's first start (5.4)
8. [ ] `plugin <SHA-256>`, then load the plugin in ATAK (5.5)
9. [ ] `maps`, then ATAK's Download map area, the phone online (7)
10. [ ] `package`, importing it in ATAK when asked (6.1)
11. [ ] `key` (6.2)

**Each demonstration**

1. [ ] the Mac on power, lid open, `caffeinate -d`; the phone's Location and Wi-Fi on (8.1)
2. [ ] `up` (8.2), then `phone`, and Status Reachable (8.3)
3. [ ] PET Dashboard: http://127.0.0.1:5480/dashboard (8.4)
4. [ ] the run, with the next run's labels (8.5), and a package to TAK Server (8.6)
5. [ ] `end`, until READY TO CLOSE (8.7)

## 13. Updating from an earlier release

Follow this section, in place of 4.2 to 4.4, if your Mac already has a PET kit from an earlier release (3.1, 3.2 or 3.3), whether its set-up is finished or stopped part-way. The old kit and the old package are set aside first and deleted only once the new release works, so nothing is lost and nothing is mixed.

**What stays as it is**

- **Key set 1 is the same** in every release so far (3.1 to 4.0). So ~/pet-secrets stays as it is, and so does your phone: ATAK, the plugin (bebad572, unchanged), the connection package (PET mac in ATAK) and the key. You need not run `atak`, `plugin`, `package` or `key` again. (If a later release's README says the key set changed, run `package` and `key` again too, 6.1 and 6.2.)
- **Your virtual machine and TAK Server's data** live in the kit's state folder, ~/PET-mac-kit/state: Colima's virtual machine, the images it has loaded, TAK Server's two images and what TAK Server has stored (the phone's positions too, until you clear them, 9.1). Step 5 moves that folder into the new kit, so all of it carries over. The kit's tools, disk image and server images are the same in 4.0 as in 3.1 to 3.3.
- **Your saved record lists**, ~/PET-mac-kit/records, carry over the same way.
- Google's Platform-Tools stays where it is, in ~/Downloads/platform-tools.

**The steps**

1. **Stop the old kit**, if you ever ran `start` with it:

```
cd ~/PET-mac-kit
sh pet-mac.sh end
```

`end` saves PET Dashboard's record list if the servers are running, then stops everything, the virtual machine too. It must end with **READY TO CLOSE**. If you never ran `start`, skip this step.

2. **Set the old kit and the old package aside** (nothing is deleted yet):

```
cd ~
mv ~/PET-mac-kit ~/PET-mac-kit-old
mv ~/Downloads/Mac+Android_Bluestack ~/Downloads/Mac+Android_Bluestack-old
mv ~/Downloads/Mac+Android_Bluestack.zip ~/Downloads/Mac+Android_Bluestack-old.zip
```

If a line says "No such file or directory", you did not have that one: go on. (Never unzip the new release over the old folder: that would mix the two.)

3. **Unzip the new release and check it**: 4.2, then 4.3, as written.

4. **Put the new kit in your home folder**: the two lines of 4.4.

5. **Move the old kit's state and record lists into the new kit**:

```
mv ~/PET-mac-kit-old/state ~/PET-mac-kit/
mv ~/PET-mac-kit-old/records ~/PET-mac-kit/
```

Again, "No such file or directory" means the old kit had none: go on.

6. **Run again, in this order** (each is safe to run again):

- `sh pet-mac.sh check` (4.5): the new kit's files and your Mac. It must end with 0 failed.
- `sh pet-mac.sh start` (4.6): it starts your own virtual machine again, not a new one, and says **already loaded** for each image.
- `sh pet-mac.sh build-tak` (4.7), from the package's tak.gov files. If your old kit's build-tak had ended with 0 failed, you may skip it: TAK Server's images are in the virtual machine already, built from the same files.
- `sh pet-mac.sh secrets` (4.9): it should say **~/pet-secrets already holds exactly this key set: nothing copied**. If you never ran it, it copies the key set now.
- With the phone plugged in, `sh pet-mac.sh device` (5.2): it should show ATAK 5.8.0.6 and the plugin bebad572.

If your set-up had stopped part-way, carry on from the first step of section 12's "The first time" that you had not done.

7. **Once a demonstration works with the new release** (`up`, `phone`, `end`: section 8), delete the old copies. The old package holds a copy of key set 1:

```
rm -rf ~/PET-mac-kit-old ~/Downloads/Mac+Android_Bluestack-old ~/Downloads/Mac+Android_Bluestack-old.zip
```

The tak.gov files you downloaded for an earlier release (the four TAK Server files and ATAK-CIV-5.8.0.6-SDK.zip, with its folder, in ~/Downloads) are no longer needed. They are yours, from your own tak.gov account: keep or delete them.

If a step fails, see section 10 for the command that failed. If `start` fails after step 5, stop here, and report it with the kit's report: the old kit's files are still in ~/PET-mac-kit-old, and its state in ~/PET-mac-kit/state.
