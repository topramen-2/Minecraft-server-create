#requires -Version 5.1
param([string]$LauncherRoot = (Join-Path $env:APPDATA '.minecraft'))
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.IO.Compression.FileSystem
function Fetch($Url, $Path, $Hash, $Algorithm) {
    if (!(Test-Path -LiteralPath $Path) -or (Get-FileHash -LiteralPath $Path -Algorithm $Algorithm).Hash -ne $Hash) {
        Write-Host "Downloading $([IO.Path]::GetFileName($Path))..."
        Invoke-WebRequest -UseBasicParsing -Uri $Url -OutFile "$Path.part"
        if ((Get-FileHash -LiteralPath "$Path.part" -Algorithm $Algorithm).Hash -ne $Hash) { throw "Checksum mismatch for $Path" }
        Move-Item -Force -LiteralPath "$Path.part" -Destination $Path
    }
}
function LauncherClosed {
    if (Get-Process -Name 'MinecraftLauncher','MinecraftLauncherBeta','Minecraft' -ErrorAction SilentlyContinue) {
        throw 'Close the Minecraft Launcher completely, then run Install.cmd again.'
    }
}
function InstallClient {
    if (![Environment]::Is64BitOperatingSystem -or $env:PROCESSOR_ARCHITECTURE -eq 'ARM64' -or $env:PROCESSOR_ARCHITEW6432 -eq 'ARM64') { throw 'This release targets Intel/AMD 64-bit Windows.' }
    $spec = Join-Path $PSScriptRoot 'build.json'
    $m = Get-Content -LiteralPath $spec -Raw | ConvertFrom-Json
    $id = (Get-FileHash -LiteralPath $spec).Hash.Substring(0,12)
    $base = Join-Path $env:LOCALAPPDATA 'AlaskaATM10'
    $game = Join-Path $base "instances\$id"
    $cache = Join-Path $base "downloads\$id"
    New-Item -ItemType Directory -Force -Path $cache | Out-Null
    $profiles = @('launcher_profiles.json','launcher_profiles_microsoft_store.json') |
        ForEach-Object { Join-Path $LauncherRoot $_ } | Where-Object { Test-Path -LiteralPath $_ }
    if (!$profiles) {
        if (!(Get-Command winget -ErrorAction SilentlyContinue)) { throw 'Install Minecraft Launcher from Microsoft Store, open it and sign in, then close it and rerun setup.' }
        & winget install --id 9PGW18NPBZV5 --source msstore --accept-source-agreements --accept-package-agreements
        throw 'Open the official Minecraft Launcher, sign in and open Java Edition once, then close it and rerun Install.cmd. For a custom launcher root, pass -LauncherRoot to Install.ps1.'
    }
    LauncherClosed
    $javaHome = Join-Path $base "runtime\$($m.javaSha256)"
    if (!(Test-Path "$javaHome\ready")) {
        $runtime = Join-Path $cache 'java.zip'
        Fetch $m.javaUrl $runtime $m.javaSha256 SHA256
        $tmp = Join-Path $base ([guid]::NewGuid().ToString())
        try {
            [IO.Compression.ZipFile]::ExtractToDirectory($runtime,$tmp)
            $java = @(Get-ChildItem -Path "$tmp\*\bin\java.exe")
            if ($java.Count -ne 1) { throw 'Unexpected Java archive layout.' }
            & $($java[0].FullName) -version
            if ($LASTEXITCODE) { throw 'Java failed to start.' }
            New-Item -ItemType Directory -Force -Path (Split-Path $javaHome) | Out-Null
            New-Item -ItemType File -Path (Join-Path $java[0].Directory.Parent.FullName 'ready') | Out-Null
            Move-Item -LiteralPath $java[0].Directory.Parent.FullName -Destination $javaHome
        } finally { if (Test-Path $tmp) { Remove-Item -Recurse -Force -LiteralPath $tmp } }
    }
    if (!(Test-Path "$game\.alaska-ready")) {
        $tmp = Join-Path $base ([guid]::NewGuid().ToString())
        try {
            New-Item -ItemType Directory -Path $tmp | Out-Null
            foreach ($asset in $m.assets) {
                $file = Join-Path $PSScriptRoot $asset.name
                if (!(Test-Path -LiteralPath $file)) {
                    $file = Join-Path $cache $asset.name
                    if (!(Test-Path $file) -or (Get-FileHash $file).Hash -ne $asset.sha256) {
                        $gh = (Get-Command gh.exe -ErrorAction SilentlyContinue).Source
                        if (!$gh) {
                            $gh = "$env:ProgramFiles\GitHub CLI\gh.exe"
                            if (!(Test-Path $gh)) {
                                & winget install --id GitHub.cli -e --accept-source-agreements --accept-package-agreements
                                if (!(Test-Path $gh)) { throw 'Install GitHub CLI or download all client-*.zip release assets beside Install.cmd.' }
                            }
                        }
                        & $gh auth status --hostname github.com
                        if ($LASTEXITCODE) {
                            & $gh auth login --hostname github.com --web --git-protocol https
                            if ($LASTEXITCODE) { throw 'GitHub sign-in failed.' }
                        }
                        & $gh release download $m.tag --repo $m.repo --pattern $asset.name --dir $cache --clobber
                        if ($LASTEXITCODE) { throw "Could not download $($asset.name). Use an account with read access to $($m.repo), or place the asset beside Install.cmd." }
                    }
                }
                if ((Get-FileHash -LiteralPath $file).Hash -ne $asset.sha256) { throw "Checksum mismatch for $($asset.name)." }
                [IO.Compression.ZipFile]::ExtractToDirectory($file,$tmp)
            }
            if (@(Get-ChildItem "$tmp\mods\*.jar").Count -ne $m.jars) { throw 'Installed mod count differs from the release.' }
            New-Item -ItemType Directory -Force -Path (Split-Path $game) | Out-Null
            New-Item -ItemType File -Path "$tmp\.alaska-ready" | Out-Null
            [IO.Directory]::Move($tmp,$game)
        } finally { if (Test-Path $tmp) { Remove-Item -Recurse -Force -LiteralPath $tmp } }
    }
    LauncherClosed
    $stamp = [guid]::NewGuid().ToString()
    foreach ($p in $profiles) { Copy-Item -LiteralPath $p -Destination "$p.$stamp.bak" }
    $version = "neoforge-$($m.neoforge)"
    $descriptor = Join-Path $LauncherRoot "versions\$version\$version.json"
    if (!(Test-Path $descriptor)) {
        $installer = Join-Path $cache 'neoforge-installer.jar'
        Fetch $m.neoUrl $installer $m.neoSha1 SHA1
        Push-Location $cache
        try {
            & "$javaHome\bin\java.exe" -jar $installer --installClient $LauncherRoot
            if ($LASTEXITCODE -ne 0 -or !(Test-Path $descriptor)) { throw "NeoForge installation failed. Installer logs are in $cache" }
        } finally { Pop-Location }
    }
    LauncherClosed
    foreach ($p in $profiles) {
        $launcher = Get-Content -Encoding UTF8 -Raw -LiteralPath $p | ConvertFrom-Json
        if ($null -eq $launcher.profiles) { throw "Unexpected launcher profile format in $p." }
        $profile = [ordered]@{name='Alaska ATM10 8.6'; type='custom'; lastVersionId=$version; gameDir=$game; javaDir="$javaHome\bin\javaw.exe"; javaArgs='-Xms2G -Xmx8G'; icon='Furnace'}
        $launcher.profiles | Add-Member -MemberType NoteProperty -Name 'alaska-atm10-86' -Value $profile -Force
        $json = $launcher | ConvertTo-Json -Depth 100
        [IO.File]::WriteAllText("$p.$stamp.tmp",$json,(New-Object Text.UTF8Encoding($false)))
        [IO.File]::Replace("$p.$stamp.tmp",$p,"$p.$stamp.pre-profile.bak")
    }
    Write-Host 'Open Minecraft Launcher > Java Edition, choose Alaska ATM10 8.6 and click Play. The Alaska test server is in Multiplayer.'
}
$lock = New-Object Threading.Mutex($false,'Local\AlaskaATM10WindowsSetup')
try {
    if (!$lock.WaitOne(0)) { throw 'Another Alaska setup is running.' }
    InstallClient
} catch { Write-Host $_ -ForegroundColor Red; exit 1 }
finally { $lock.Dispose() }
