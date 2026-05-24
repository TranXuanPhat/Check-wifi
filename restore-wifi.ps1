# restore-wifi.ps1 - Hoan tac moi thay doi do speedup-wifi.ps1 tao ra
# YEU CAU: PowerShell chay voi quyen Administrator
#   .\restore-wifi.ps1

$ErrorActionPreference = 'Continue'

function Header($t) { Write-Host "`n=== $t ===" -ForegroundColor Cyan }
function Ok($t)     { Write-Host "[OK] $t" -ForegroundColor Green }
function Warn($t)   { Write-Host "[!]  $t" -ForegroundColor Yellow }
function Err($t)    { Write-Host "[X]  $t" -ForegroundColor Red }

$isAdmin = ([Security.Principal.WindowsPrincipal] `
    [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Err "Can quyen Administrator. Mo 'PowerShell (Admin)' va chay lai."
    exit 1
}

$adapter = Get-NetAdapter | Where-Object {
    $_.Status -eq 'Up' -and ($_.InterfaceDescription -match 'Wi-?Fi|Wireless|802\.11' -or $_.Name -match 'Wi-?Fi|Wireless')
} | Select-Object -First 1
if (-not $adapter) { Err "Khong tim thay card WiFi"; exit 1 }
$iface = $adapter.Name
Ok "Khoi phuc cho: $iface"

# 1. Tra DNS ve tu dong (DHCP)
Header "1. Tra DNS ve tu dong (DHCP)"
try {
    Set-DnsClientServerAddress -InterfaceAlias $iface -ResetServerAddresses -ErrorAction Stop
    Ok "DNS lay tu router"
} catch { Err "Khong reset duoc DNS: $_" }

# 2. Tra congestion provider ve CUBIC (mac dinh Windows 10/11)
Header "2. Tra congestion provider ve CUBIC"
netsh int tcp set supplemental Internet congestionprovider=cubic | Out-Null
Ok "Da tra ve CUBIC"

# 3. Reset cac thiet lap TCP global ve mac dinh
Header "3. Reset TCP global ve mac dinh"
netsh int tcp set global autotuninglevel=normal       | Out-Null
netsh int tcp set global rss=default                  | Out-Null
netsh int tcp set global ecncapability=default        | Out-Null
netsh int tcp set global timestamps=default           | Out-Null
netsh int tcp set global initialRto=3000              | Out-Null
netsh int tcp set global nonsackrttresiliency=default | Out-Null
Ok "Da reset TCP global"

# 4. Bat lai power-save WiFi (mac dinh = 3 = Maximum Power Saving khi dung pin / 0 khi AC)
Header "4. Bat lai power-save WiFi (mac dinh)"
# Tra ve "Medium" (=2) tren AC - day la mac dinh Windows
powercfg /setacvalueindex SCHEME_CURRENT SUB_WIRELESS 12bbebe6-58d6-4636-95bb-3217ef867c1a 0 | Out-Null
powercfg /setdcvalueindex SCHEME_CURRENT SUB_WIRELESS 12bbebe6-58d6-4636-95bb-3217ef867c1a 3 | Out-Null
powercfg /setactive SCHEME_CURRENT
Ok "AC=Maximum Performance, Battery=Maximum Power Saving (mac dinh)"

# Bat lai 'Allow computer to turn off this device'
try {
    Set-NetAdapterPowerManagement -Name $iface -AllowComputerToTurnOffDevice Enabled -ErrorAction Stop
    Ok "Da bat lai 'Allow computer to turn off this device'"
} catch { Warn "Khong chinh duoc (driver khong ho tro) - bo qua" }

# 5. Tra MTU ve 1500
Header "5. Tra MTU ve 1500"
netsh interface ipv4 set subinterface "$iface" mtu=1500 store=persistent | Out-Null
Ok "MTU = 1500"

# 6. Xoa cache DNS
Header "6. Xoa cache DNS"
ipconfig /flushdns | Out-Null
Ok "Da flush DNS cache"

Write-Host "`n=== HOAN TAT ===" -ForegroundColor Cyan
Write-Host "Khuyen nghi khoi dong lai may de chac chan moi thiet lap duoc reset."
