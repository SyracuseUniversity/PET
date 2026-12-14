PET's Windows kit
=================

The kit sets up and runs PET's demonstration servers (TAK Server, a local
blockchain and the PET gateway) on your Windows PC, and sets up your Android
phone or BlueStacks over adb. Follow the guide, PET-Guide-Windows.pdf, from
the start: it says what to do at each step and what to expect.

Keep this folder at %USERPROFILE%\PET-win-kit. In a Terminal opened in it
(right-click the folder, Open in Terminal), every command is typed as

    .\PET <command>

for example .\PET check. .\PET help lists them. For each demonstration you
may instead double-click "1. Start the servers.cmd", then "2. Connect the
phone.cmd" or "2. Connect BlueStacks.cmd", and at the end "3. End the
demonstration.cmd"; each window stays open until you close it.

The kit needs no administrator rights. It makes its own WSL distribution,
PET, and changes nothing in your own ones. Each command writes a report in
the state folder: safe to send if something goes wrong (no passwords, keys,
positions or serial numbers).

If something goes wrong, stop, and report it with the kit's report.

What the kit holds: pet-win.ps1 (the Windows side), linux\pet-wsl.sh (the
Linux side, run inside the kit's distribution), deploy\ (PET's server
scripts), files\ (Ubuntu 24.04.5's WSL image from Ubuntu, Docker Engine's
packages from Docker, and Ubuntu's packages they need), images\ (the
server images), tak-packages\ (Debian's packages for TAK Server's images),
and SHA256SUMS (every file's fingerprint, checked by .\PET check).
