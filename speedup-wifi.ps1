# speedup-wifi.ps1 - Toi uu WiFi tren Windows 10/11
# YEU CAU: PowerShell chay voi quyen Administrator
#   Chuot phai Start -> "Terminal (Admin)" hoac "PowerShell (Admin)"
#   .\speedup-wifi.ps1

$ErrorActionPreference = 'Continue'

function Header($t) { Write-Host "`n=== $t ===" -ForegroundColor Cyan }
function Ok($t)     { Write-Host "[OK] $t" -ForegroundColor Green }
function Warn($t)   { Write-Host "[!]  $t" -ForegroundColor Yellow }
function Err($t)    { Write-Host "[X]  $t" -ForegroundColor Red }

# Kiem tra quyen Admin
$isAdmin = ([Security.Principal.WindowsPrincipal] `
    [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Err "Can quyen Administrator. Mo lai 'PowerShell (Admin)' va chay lai."
    exit 1
}

# Tim card WiFi
$adapter = Get-NetAdapter | Where-Object {
    $_.Status -eq 'Up' -and ($_.InterfaceDescription -match 'Wi-?Fi|Wireless|802\.11' -or $_.Name -match 'Wi-?Fi|Wireless')
} | Select-Object -First 1
if (-not $adapter) { Err "Khong tim thay card WiFi dang ket noi"; exit 1 }
$iface = $adapter.Name
Ok "Toi uu cho: $iface"

# 1. Doi DNS sang Cloudflare + Google
Header "1. Doi DNS -> 1.1.1.1, 8.8.8.8"
try {
    Set-DnsClientServerAddress -InterfaceAlias $iface -ServerAddresses ('1.1.1.1','8.8.8.8') -ErrorAction Stop
    Ok "Da doi DNS"
} catch { Err "Khong doi duoc DNS: $_" }

# 2. Bat thuat toan BBR2 (Win 11) - tot hon CUBIC mac dinh
Header "2. Bat BBR2 congestion provider"
$bbr = netsh int tcp set supplemental Internet congestionprovider=bbr2 2>&1
if ($LASTEXITCODE -eq 0) {
    Ok "Da bat BBR2"
} else {
    Warn "Win 10 cu khong ho tro BBR2 - dung CTCP"
    netsh int tcp set supplemental Internet congestionprovider=ctcp | Out-Null
}

# 3. Cac tuning TCP khac
Header "3. Tuning TCP global"
netsh int tcp set global autotuninglevel=normal     | Out-Null
netsh int tcp set global rss=enabled                | Out-Null
netsh int tcp set global ecncapability=enabled      | Out-Null
netsh int tcp set global timestamps=disabled        | Out-Null
netsh int tcp set global initialRto=2000            | Out-Null
netsh int tcp set global nonsackrttresiliency=disabled | Out-Null
Ok "Da bat autotuning, RSS, ECN; tat timestamps"

# 4. Tat power-saving cua card WiFi (Wireless Adapter Settings - On AC = Maximum Performance)
Header "4. Tat power-save WiFi (khi cam sac)"
# GUID 12bbebe6-58d6-4636-95bb-3217ef867c1a = Power Saving Mode
powercfg /setacvalueindex SCHEME_CURRENT SUB_WIRELESS 12bbebe6-58d6-4636-95bb-3217ef867c1a 0 | Out-Null
powercfg /setactive SCHEME_CURRENT
Ok "Da dat WiFi -> Maximum Performance (AC)"

# Tat Energy-Efficient Ethernet/Power Management cua driver (neu ho tro)
try {
    $pm = Get-NetAdapterPowerManagement -Name $iface -ErrorAction Stop
    $pm.AllowComputerToTurnOffDevice = 'Disabled'
    Set-NetAdapterPowerManagement -Name $iface -AllowComputerToTurnOffDevice Disabled -ErrorAction Stop
    Ok "Da tat 'Allow computer to turn off this device'"
} catch { Warn "Khong chinh duoc power management cua driver (driver khong ho tro)" }

# 5. Kiem tra MTU
Header "5. Kiem tra MTU"
$sub = netsh interface ipv4 show subinterfaces | Select-String -Pattern $iface
if ($sub) { Write-Host "   $sub" }
Write-Host "   (Neu nha mang dung PPPoE va ban gap loi truy cap 1 so trang, thu:"
Write-Host "    netsh interface ipv4 set subinterface `"$iface`" mtu=1492 store=persistent )"

# 6. Xoa cache DNS
Header "6. Xoa cache DNS"
ipconfig /flushdns | Out-Null
Ok "Da flush DNS cache"

# 7. Goi y
Header "7. Goi y bo sung"
Write-Host "   - Neu router co 5 GHz: ket noi vao SSID 5 GHz khi o gan router."
Write-Host "   - Cap nhat driver WiFi tu trang web hang san xuat laptop."
Write-Host "   - Reset Winsock/IP stack neu mang van te (CAN REBOOT sau do):"
Write-Host "       netsh winsock reset"
Write-Host "       netsh int ip reset"

Write-Host "`n=== HOAN TAT ===" -ForegroundColor Cyan
Write-Host "Chay lai  .\check-wifi.ps1  de so sanh truoc/sau."
Write-Host "Muon khoi phuc mac dinh: chay  .\restore-wifi.ps1  (Admin)"
