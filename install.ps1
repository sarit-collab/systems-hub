# ติดตั้ง "ศูนย์รวมระบบงาน" ลงเครื่อง + สร้างทางลัดบนเดสก์ท็อปและเมนู Start
# ใช้: ดับเบิลคลิก ติดตั้ง.bat  หรือ  powershell -ExecutionPolicy Bypass -File install.ps1
param(
  [string]$Dest = (Join-Path $env:LOCALAPPDATA 'SystemsHub'),
  [string]$ShortcutDir = '',
  [switch]$NoOpen
)
$ErrorActionPreference = 'Stop'
$AppName = 'ศูนย์รวมระบบงาน'
$src = $PSScriptRoot

Write-Host ''
Write-Host "  ติดตั้ง $AppName" -ForegroundColor Cyan
Write-Host '  ------------------------------------'

if (-not (Test-Path (Join-Path $src 'index.html')) -or -not (Test-Path (Join-Path $src 'systems'))) {
  throw "ไม่พบ index.html หรือโฟลเดอร์ systems ข้างไฟล์ติดตั้ง ($src) — กรุณาแตกไฟล์ zip ก่อนติดตั้ง"
}

# 1) คัดลอกไฟล์ (ติดตั้งซ้ำ = อัปเดตเวอร์ชัน ข้อมูลที่อัปโหลดในเบราว์เซอร์ยังอยู่)
$update = Test-Path (Join-Path $Dest 'index.html')
New-Item -ItemType Directory -Force $Dest | Out-Null
foreach ($n in 'index.html', 'version.js', 'hub.ico', 'manifest.json', 'update.json', 'launch.ps1', 'uninstall.ps1', 'ถอนการติดตั้ง.bat', 'systems') {
  $p = Join-Path $src $n
  if (Test-Path $p) { Copy-Item $p -Destination $Dest -Recurse -Force }
}
Get-ChildItem $Dest -Recurse -File | Unblock-File -ErrorAction SilentlyContinue
Write-Host ("  [1/3] {0}ไฟล์ไว้ที่ $Dest" -f $(if ($update) { 'อัปเดต' } else { 'คัดลอก' }))

# 2) หาเบราว์เซอร์ที่เก็บข้อมูลได้ (Chrome > Edge) แล้วสร้างทางลัด
$index = Join-Path $Dest 'index.html'
$browser = @(
  "$env:ProgramFiles\Google\Chrome\Application\chrome.exe",
  "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe",
  "$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe",
  "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe",
  "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe"
) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1

$dirs = if ($ShortcutDir) { @($ShortcutDir) } else {
  @([Environment]::GetFolderPath('Desktop'), (Join-Path ([Environment]::GetFolderPath('Programs')) ''))
}
$shell = New-Object -ComObject WScript.Shell
foreach ($d in $dirs) {
  New-Item -ItemType Directory -Force $d | Out-Null
  $lnk = $shell.CreateShortcut((Join-Path $d "$AppName.lnk"))
  # เปิดผ่าน launch.ps1 เพื่อเช็กเวอร์ชันใหม่ก่อนทุกครั้ง
  $lnk.TargetPath = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
  $lnk.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$(Join-Path $Dest 'launch.ps1')`""
  $lnk.WindowStyle = 7
  $lnk.IconLocation = "$(Join-Path $Dest 'hub.ico'),0"
  $lnk.WorkingDirectory = $Dest
  $lnk.Description = 'ระบบตรวจสอบข้อมูลนักศึกษา พร้อมคู่มือการใช้งาน'
  $lnk.Save()
}
Write-Host "  [2/3] สร้างทางลัด `"$AppName`" บนเดสก์ท็อปและเมนู Start"
if ($browser) { Write-Host "        เปิดด้วย $(Split-Path $browser -Leaf)" -ForegroundColor DarkGray }
else { Write-Host '        ไม่พบ Chrome/Edge — ใช้เบราว์เซอร์เริ่มต้นของเครื่อง' -ForegroundColor Yellow }

# 3) ดึงเวอร์ชันล่าสุดทันที เพราะไฟล์ติดตั้งที่ใช้อาจเป็นชุดเก่า
$log = Join-Path $Dest 'update.log'
if (Test-Path $log) { Remove-Item $log -Force }
Write-Host '  [3/3] กำลังตรวจเวอร์ชันล่าสุด...'
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Dest 'launch.ps1') -NoOpen
$mf = Join-Path $Dest 'manifest.json'
if (Test-Path $mf) { Write-Host "        เวอร์ชันในเครื่องนี้: $(([IO.File]::ReadAllText($mf) | ConvertFrom-Json).version)" -ForegroundColor Cyan }
$fail = if (Test-Path $log) { Get-Content $log -Encoding UTF8 -Tail 1 | Where-Object { $_ -match 'ไม่ได้อัปเดต' } }
if ($fail) {
  Write-Host '        ยังดึงเวอร์ชันล่าสุดไม่ได้ จะลองใหม่ทุกครั้งที่เปิดโปรแกรม' -ForegroundColor Yellow
  Write-Host "        $fail" -ForegroundColor Yellow
}

Write-Host ''
Write-Host '  ติดตั้งเสร็จแล้ว' -ForegroundColor Green
Write-Host '  ถ้าเคยสำรองข้อมูลไว้ (.json) นำเข้าได้ที่ปุ่ม "สำรอง / นำเข้า" ในหน้าหลัก' -ForegroundColor DarkGray
Write-Host ''

if (-not $NoOpen) {
  if ($browser) { Start-Process $browser "`"$index`"" } else { Start-Process $index }
}
