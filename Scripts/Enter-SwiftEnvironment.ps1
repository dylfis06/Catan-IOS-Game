# Dot-source this helper if a new PowerShell cannot find Swift or the Windows SDK:
# . .\Scripts\Enter-SwiftEnvironment.ps1
$ErrorActionPreference = 'Stop'
$env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
$swiftSDK = [Environment]::GetEnvironmentVariable('SDKROOT', 'User')
if ($swiftSDK) { $env:SDKROOT = $swiftSDK }
$vswherePath = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
if (Test-Path -LiteralPath $vswherePath) {
    $vsInstall = & $vswherePath -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if ($vsInstall) {
        $devShellScript = Join-Path $vsInstall 'Common7\Tools\Launch-VsDevShell.ps1'
        if (Test-Path -LiteralPath $devShellScript) {
            $projectLocation = Get-Location
            & $devShellScript -Arch amd64 -HostArch amd64 -SkipAutomaticLocation -NoLogo
            Set-Location -LiteralPath $projectLocation.Path
        }
    }
}
swift --version
if ($LASTEXITCODE -ne 0) { throw 'Swift is not ready. Install the toolchain, MSVC, and Windows SDK using README.md.' }
