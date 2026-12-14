PET MAC KIT
===========

This kit lets this Mac host PET's demonstration servers (TAK Server, the
blockchain and the PET gateway) in a small Linux virtual machine, using
Colima, and sets up your Android phone from the Mac over its USB cable.
It needs no administrator password, and keeps everything it makes inside
this folder and ~/pet-secrets. It works on a Mac with Apple silicon (M1 or
later) or with an Intel chip, on macOS 15 or later; it picks its files by
itself.

THE FULL STEP-BY-STEP GUIDE is the PDF beside this folder in the package
(PET-Guide.pdf, the same text as PET-Guide.md). This page is only a
summary of the commands.

BEFORE YOU START
  - Put this folder in your home folder, so it is ~/PET-mac-kit. Its path
    must have no spaces. Do not move or rename it after the first check.
  - Quit Docker Desktop, if it is running.
  - About 45 GB of free disk space is needed.

THE COMMANDS (in Terminal, from ~/PET-mac-kit)
  The Mac, once:
      sh pet-mac.sh check      checks every kit file and this Mac, and
                               unpacks the tools into the state folder
      sh pet-mac.sh start      starts the virtual machine (nothing is
                               downloaded) and loads the images
      sh pet-mac.sh build-tak  builds TAK Server from the package's
                               tak.gov files (its tak-server folder)
      sh pet-mac.sh secrets    copies the package's key set into
                               ~/pet-secrets and checks it
  The phone, once (its USB cable in; Google's Platform-Tools needed):
      sh pet-mac.sh device     shows what is on the phone
      sh pet-mac.sh atak       installs ATAK from the package's
                               atak/atak.apk (only on a phone without ATAK)
      sh pet-mac.sh plugin <SHA-256>
                               installs or updates the PET plugin, only if
                               its SHA-256 is the one you were sent
      sh pet-mac.sh maps       copies the USGS map sources into ATAK
      sh pet-mac.sh package    copies the connection package to the phone;
                               after ATAK imports it, deletes every copy left
      sh pet-mac.sh key        types the phone's gateway key into the plugin
                               ("key show" shows it, for typing by hand)
  Each demonstration:
      sh pet-mac.sh up         starts TAK Server, the blockchain and the
                               PET gateway
      sh pet-mac.sh phone      connects the phone (run it again to recover)
      sh pet-mac.sh end        saves the record list, then stops everything
                               and says when it is safe to close
      sh pet-mac.sh clear-reports
                               deletes the positions TAK Server stored
      sh pet-mac.sh status     whether the virtual machine is running
  Each command writes a report in the state folder and names it at the
  end. If something goes wrong, stop, and report it with the kit's
  report: the reports hold no passwords, keys, positions or personal
  files (the guide, section 11, says what is safe to send).

THE DASHBOARD, once "up" has run: http://127.0.0.1:5480/dashboard in this
Mac's own browser.

IF MACOS ASKS
  - Whether "limactl" or "ssh" may accept incoming network connections:
    Deny. With the phone on its USB cable nothing needs the network.
  - If macOS says a program "cannot be opened": run "sh pet-mac.sh check"
    again; if it still says so, stop here, and report it with the kit's
    report.

TO REMOVE EVERYTHING
      sh pet-mac.sh stop
  then delete the PET-mac-kit folder, and ~/pet-secrets. Nothing else on
  the Mac was changed (apart from Platform-Tools in ~/Downloads, which you
  installed yourself).
