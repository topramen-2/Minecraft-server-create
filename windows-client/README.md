# Alaska ATM10 for the official Windows launcher

Minecraft 1.21.1, All the Mods 10 version 8.6, NeoForge 21.1.266 and Eclipse Temurin Java 21 for Windows x64. The release locks the Java patch and SHA-256 when it is built. The profile uses an 8 GB maximum heap.

## Publish from the Arch PC

Close the tested client and run `bash windows-client/publish.sh` from this checkout with Python 3.11+ and a signed-in GitHub CLI. It reads the installed mods in ~/.minecraft-atm10-alaska-test and the original ATM10 client ZIP in ~/Downloads/atm10-8.6-setup. It packages active top-level mod JARs, pack-supplied configuration and resource overrides from the installed profile, shared scripts, and the client Distant Horizons config when present. Saves, launcher accounts, DH terrain caches, and personal graphics options are excluded. Java and NeoForge download from their providers. The first publish creates a private atm10-alaska-client repository under the signed-in account. Invite each Windows user as a reader or deliver all release assets to them directly. Set ALASKA_RELEASE_TAG to a new tag for a later build. Pass --game, --pack or --server to override a source or the default LAN server. A remote player needs a reachable server address or a VPN into the LAN.

## Install on Windows

1. Open the private release and download Windows-Setup.zip. Right-click it, choose Extract All, then open the extracted folder.
2. Double-click Install.cmd. If prompted, sign in through the browser with an account that can read the release. To skip GitHub sign-in on this PC, download each client ZIP part beside Install.cmd and leave those parts zipped.
3. On a new PC, setup attempts to install Minecraft Launcher through the Microsoft Store. Open it, sign in with the Microsoft account that owns Java Edition, open Java Edition once and close the launcher. Double-click Install.cmd again. For an existing launcher, close it before setup.
4. Open Minecraft Launcher, select Java Edition and choose Alaska ATM10 8.6, then Play. In Multiplayer select Alaska ATM10 Test. If the profile is hidden, enable Modded under Installations.

Each build gets its own directory under %LOCALAPPDATA%/AlaskaATM10/instances. The installer backs up launcher profiles and adds or updates the Alaska entry. For a custom launcher *root* (the directory containing launcher_profiles.json), run Install.ps1 with -LauncherRoot. The regular installation uses %APPDATA%/.minecraft. The first setup requires internet for Java, NeoForge and launcher libraries.
