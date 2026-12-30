# "Restore" item (.mrimg) for the new Windows 11 context menu - installer and diagnostics
# Created by lokisaus (@lokisaus) and Claude (Anthropic)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$Name  = 'MacriumRestoreMenu'
$Clsid = 'b7c1d0a4-5e0b-4b52-9a3e-6d2f8c4e1a77'
$Thumb = '2FD9248BD937A5DD0F37508FB5335299DCB1F314'
$Msix  = Join-Path $PSScriptRoot "$Name.msix"
$Cer   = Join-Path $PSScriptRoot "$Name.cer"
$Log   = Join-Path $PSScriptRoot 'diagnostics.txt'

function Write-Log([string]$t, [string]$color = 'Gray') {
    Write-Host $t -ForegroundColor $color
    Add-Content -LiteralPath $Log -Value $t -Encoding UTF8
}
function Test-Step([string]$title, [scriptblock]$block) {
    try { Write-Log ("{0}: {1}" -f $title, ((& $block | Out-String).Trim())) }
    catch { Write-Log ("{0}: ERROR {1}" -f $title, $_.Exception.Message) 'Yellow' }
}
function Remove-MenuPackage {
    Get-AppxPackage -Name $Name | ForEach-Object { Remove-AppxPackage -Package $_.PackageFullName }
}
function Get-ExplorerOwner {
    $p = Get-CimInstance Win32_Process -Filter "Name='explorer.exe'" | Select-Object -First 1
    if ($p) { $o = Invoke-CimMethod -InputObject $p -MethodName GetOwner; "$($o.Domain)\$($o.User)" }
}

function Show-Diagnostics {
    Write-Log ''
    Write-Log '--- DIAGNOSTICS ---' 'Cyan'
    Test-Step 'Date' { Get-Date -Format 'yyyy-MM-dd HH:mm:ss' }
    Test-Step 'Windows' {
        $v = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
        "$($v.DisplayVersion) build $($v.CurrentBuild).$($v.UBR)"
    }
    Test-Step 'Macrium' {
        $f = Get-Item "$env:ProgramFiles\Macrium\Reflect\ReflectBin.exe"
        "$($f.FullName) $($f.VersionInfo.FileVersion)"
    }
    Test-Step 'Package' {
        $p = Get-AppxPackage -Name $Name
        if ($p) { $p | Select-Object PackageFullName, Status, SignatureKind, InstallLocation | Format-List }
        else { 'NOT INSTALLED' }
    }
    Test-Step 'Certificate' {
        if (Test-Path "Cert:\LocalMachine\TrustedPeople\$Thumb") { 'trusted' } else { 'missing' }
    }
    Test-Step 'Extension loads (may fail when elevated)' {
        $o = [Activator]::CreateInstance([Type]::GetTypeFromCLSID([Guid]$Clsid))
        if ($o) { [void][Runtime.InteropServices.Marshal]::ReleaseComObject($o); 'YES' } else { 'NO' }
    }
    Test-Step 'Smart App Control (0=off 1=on 2=evaluation)' {
        (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\CI\Policy').VerifiedAndReputablePolicyState
    }
    foreach ($h in 'HKLM:', 'HKCU:') {
        Test-Step "Blocked extensions $h" {
            $k = "$h\SOFTWARE\Microsoft\Windows\CurrentVersion\Shell Extensions\Blocked"
            if (Test-Path $k) { (Get-Item $k).Property -join ', ' } else { 'none' }
        }
    }
    Test-Step '.mrimg association' { (Get-ItemProperty 'Registry::HKEY_CLASSES_ROOT\.mrimg').'(default)' }
    Test-Step 'Installation events' {
        Get-WinEvent -LogName 'Microsoft-Windows-AppXDeploymentServer/Operational' -MaxEvents 400 |
            Where-Object { $_.Message -like "*$Name*" -and $_.Level -le 3 } |
            Select-Object -First 8 | ForEach-Object { "[$($_.TimeCreated)] $($_.Id) $($_.Message)" }
    }
    Test-Step 'Code blocking events' {
        Get-WinEvent -LogName 'Microsoft-Windows-CodeIntegrity/Operational' -MaxEvents 200 |
            Where-Object { $_.Message -like '*MacriumRestore*' } |
            Select-Object -First 5 | ForEach-Object { "[$($_.TimeCreated)] $($_.Id) $($_.Message)" }
    }
    Write-Log ''
    Write-Log "File saved: $Log" 'Cyan'
}

function Install-Menu {
    if (-not (Test-Path "$env:ProgramFiles\Macrium\Reflect\ReflectBin.exe") -and
        -not (Test-Path "$env:ProgramFiles\Macrium\Reflect\reflect.exe")) {
        throw "Macrium not found in $env:ProgramFiles\Macrium\Reflect"
    }
    $me = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    $owner = Get-ExplorerOwner
    if ($owner -and $owner -ne $me) {
        throw "UAC opened as '$me', but the desktop belongs to '$owner'. The item would go to the wrong account."
    }
    $c = New-Object Security.Cryptography.X509Certificates.X509Certificate2 $Cer
    if ($c.Thumbprint -ne $Thumb) { throw 'The certificate in the ZIP is not the expected one.' }

    Write-Log '[1/4] Trusting the package certificate...'
    [void](Import-Certificate -FilePath $Cer -CertStoreLocation 'Cert:\LocalMachine\TrustedPeople')
    Write-Log '[2/4] Removing the previous version...'
    Remove-MenuPackage
    Write-Log '[3/4] Installing...'
    Add-AppxPackage -Path $Msix
    if (-not (Get-AppxPackage -Name $Name)) { throw 'The package was not registered.' }
    Write-Log '[4/4] Restarting Explorer...'
    Stop-Process -Name explorer -Force
    Start-Sleep -Seconds 4
    Write-Log 'Installed.' 'Green'
}

function Uninstall-Menu {
    Remove-MenuPackage
    $c = "Cert:\LocalMachine\TrustedPeople\$Thumb"
    if (Test-Path $c) { Remove-Item $c }
    Write-Log 'Package and certificate removed.' 'Green'
}

Set-Content -LiteralPath $Log -Value 'Restore for the Windows 11 context menu (.mrimg) v1.1.1' -Encoding UTF8
Write-Host ''
Write-Host ' 1 - Install (restarts Explorer)'
Write-Host ' 2 - Remove everything'
Write-Host ' 3 - Diagnostics only'
Write-Host ' 4 - Exit'
$choice = Read-Host 'Option'
try {
    switch ($choice) {
        '1' { Install-Menu }
        '2' { Uninstall-Menu }
        '3' { }
        default { exit }
    }
} catch { Write-Log "ERROR: $($_.Exception.Message)" 'Red' }
if ($choice -ne '2') { Show-Diagnostics }
[void](Read-Host 'Press Enter to close')
