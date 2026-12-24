# ถอนการติดตั้ง "ศูนย์รวมระบบงาน"
param([string]$Dest = (Join-Path $env:LOCALAPPDATA 'SystemsHub'))
$AppName = 'ศูนย์รวมระบบงาน'

Write-Host ''
Write-Host "  ถอนการติดตั้ง $AppName" -ForegroundColor Cyan
Write-Host '  ระบบที่อัปโหลดและคู่มือที่แก้ไขในเบราว์เซอร์จะยังอยู่ในเบราว์เซอร์'
Write-Host '  แนะนำให้กด "สำรอง / นำเข้า" > ดาวน์โหลดไฟล์สำรอง ก่อน ถ้าจะไม่ใช้เครื่องนี้อีก'
Write-Host ''
$ans = Read-Host '  ยืนยันการถอนการติดตั้ง? (Y/N)'
if ($ans -notmatch '^[Yy]') { Write-Host '  ยกเลิกแล้ว'; return }

foreach ($d in @([Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('Programs'))) {
  $l = Join-Path $d "$AppName.lnk"
  if (Test-Path $l) { Remove-Item $l -Force }
}
if (Test-Path $Dest) {
  Set-Location $env:TEMP
  Remove-Item $Dest -Recurse -Force
}
Write-Host '  ถอนการติดตั้งเรียบร้อย' -ForegroundColor Green
