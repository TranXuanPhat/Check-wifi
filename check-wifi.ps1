# check-wifi.ps1 - Kiem tra chat luong WiFi tren Windows
# Chay: PowerShell (khong can Admin)
#   .\check-wifi.ps1
# Neu bi chan: Set-ExecutionPolicy -Scope CurrentUser RemoteSigned

$ErrorActionPreference = 'Continue'

function Header($t) { Write-Host "`n=== $t ===" -ForegroundColor Cyan }
function Ok($t)     { Write-Host "[OK] $t" -ForegroundColor Green }
function Warn($t)   { Write-Host "[!]  $t" -ForegroundColor Yellow }
function Err($t)    { Write-Host "[X]  $t" -ForegroundColor Red }

# 1. Card WiFi
Header "1. Thiet bi WiFi"
$adapter = Get-NetAdapter | Where-Object {
    $_.Status -eq 'Up' -and ($_.InterfaceDescription -match 'Wi-?Fi|Wireless|802\.11' -or $_.Name -match 'Wi-?Fi|Wireless')
} | Select-Object -First 1

if (-not $adapter) { Err "Khong tim thay card WiFi dang ket noi"; exit 1 }
Ok "Interface: $($adapter.Name)  ($($adapter.InterfaceDescription))"

# 2. SSID, tin hieu, kenh, toc do
Header "2. SSID / tin hieu / kenh / toc do"
$wlan = netsh wlan show interfaces
$wlan | Where-Object { $_ -match '^\s*(SSID|BSSID|Signal|Radio type|Authentication|Channel|Receive rate|Transmit rate|Band)\s' } |
    ForEach-Object { "   $_" }

$signal = ($wlan | Select-String '^\s*Signal\s*:\s*(\d+)%').Matches.Groups[1].Value
if ($signal) {
    $s = [int]$signal
    if     ($s -ge 80) { Ok   "Tin hieu $s% - Rat tot" }
    elseif ($s -ge 60) { Ok   "Tin hieu $s% - Tot" }
    elseif ($s -ge 40) { Warn "Tin hieu $s% - Trung binh, nen lai gan router" }
    else               { Err  "Tin hieu $s% - Yeu" }
}

$band = ($wlan | Select-String '^\s*Band\s*:\s*(.+)$').Matches.Groups[1].Value
if ($band) {
    if ($band -match '2\.4') { Warn "Dang dung $band - cham hon. Neu router co 5 GHz, hay ket noi SSID 5 GHz." }
    else { Ok "Dang dung $band - toc do toi uu." }
}

# 3. Ping router & Internet
Header "3. Do tre (ping)"
$gw = (Get-NetRoute -DestinationPrefix "0.0.0.0/0" -ErrorAction SilentlyContinue |
       Sort-Object RouteMetric | Select-Object -First 1).NextHop
if ($gw) {
    Write-Host "   -> Router ($gw):"
    Test-Connection -ComputerName $gw -Count 4 -ErrorAction SilentlyContinue |
        Select-Object Address, ResponseTime | Format-Table | Out-String | Write-Host
}
Write-Host "   -> Internet (1.1.1.1):"
$pings = Test-Connection -ComputerName 1.1.1.1 -Count 4 -ErrorAction SilentlyContinue
if ($pings) {
    $avg = ($pings | Measure-Object ResponseTime -Average).Average
    Ok ("Trung binh: {0:N1} ms" -f $avg)
} else { Err "Khong ping duoc 1.1.1.1" }

# 4. DNS
Header "4. Do tre DNS"
foreach ($d in @('1.1.1.1','8.8.8.8','9.9.9.9')) {
    try {
        $ms = (Measure-Command { Resolve-DnsName google.com -Server $d -NoHostsFile -DnsOnly -ErrorAction Stop }).TotalMilliseconds
        "   {0,-10} : {1,6:N0} ms" -f $d, $ms | Write-Host
    } catch { "   {0,-10} : khong phan hoi" -f $d | Write-Host }
}

# 5. Toc do tai (Cloudflare 50 MB) hoac speedtest neu co
Header "5. Toc do tai"
if (Get-Command speedtest -ErrorAction SilentlyContinue) {
    speedtest --accept-license --accept-gdpr
} else {
    Warn "Chua cai speedtest (cai bang: winget install Ookla.Speedtest.CLI)"
    Write-Host "   Tam thoi do bang Cloudflare 50 MB..."
    $tmp = Join-Path $env:TEMP 'spd.bin'
    try {
        $t = Measure-Command {
            Invoke-WebRequest -Uri 'https://speed.cloudflare.com/__down?bytes=50000000' `
                              -OutFile $tmp -UseBasicParsing
        }
        $mb = (Get-Item $tmp).Length / 1MB
        $mbps = ($mb * 8) / $t.TotalSeconds
        Ok ("Tai {0:N1} MB trong {1:N1}s = {2:N1} Mbps" -f $mb, $t.TotalSeconds, $mbps)
        Remove-Item $tmp -ErrorAction SilentlyContinue
    } catch { Err "Khong tai duoc - kiem tra ket noi." }
}

# 6. Mat goi
Header "6. Mat goi (20 ping toi 1.1.1.1)"
$r = Test-Connection -ComputerName 1.1.1.1 -Count 20 -ErrorAction SilentlyContinue
if ($r) {
    $loss = 20 - $r.Count
    $pct  = [math]::Round($loss / 20 * 100, 1)
    if ($loss -eq 0)        { Ok   "Khong mat goi - mang on dinh." }
    elseif ($pct -lt 5)     { Warn "Mat $loss/20 goi ($pct%)" }
    else                    { Err  "Mat $loss/20 goi ($pct%) - tin hieu/router co van de" }
}

Write-Host "`n=== HOAN TAT ===" -ForegroundColor Cyan
Write-Host "De toi uu mang, chay (voi quyen Admin):  .\speedup-wifi.ps1"
