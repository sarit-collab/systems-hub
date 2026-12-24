# เผยแพร่เวอร์ชันใหม่ขึ้น GitHub — ใช้เฉพาะเครื่องผู้พัฒนา (ดับเบิลคลิก เผยแพร่.bat)
#   -BuildOnly  สร้าง manifest + ไฟล์ติดตั้ง โดยไม่ส่งขึ้น GitHub
param([switch]$BuildOnly)
$ErrorActionPreference = 'Stop'
$src = $PSScriptRoot
Set-Location $src
$utf8 = New-Object Text.UTF8Encoding($false)
function Stop-Here($text) { Write-Host "  $text" -ForegroundColor Yellow; Write-Host ''; exit 1 }
function Invoke-Git { & $script:git -c core.quotepath=false @args; if ($LASTEXITCODE -ne 0) { throw "git $($args[0]) ไม่สำเร็จ" } }

function Build-Release {
  $manifest = Join-Path $src 'manifest.json'
  $today = Get-Date
  $day = '{0}.{1}.{2}' -f $today.Year, $today.Month, $today.Day
  $n = 1
  if (Test-Path $manifest) {
    $old = [version]([IO.File]::ReadAllText($manifest, $utf8) | ConvertFrom-Json).version
    if ($old -ge [version]"$day.1") { $day = "$($old.Major).$($old.Minor).$($old.Build)"; $n = $old.Revision + 1 }
  }
  $ver = "$day.$n"
  [IO.File]::WriteAllText((Join-Path $src 'version.js'), "window.HUB_VERSION='$ver';`n", $utf8)

  $web = @('index.html', 'version.js', 'hub.ico') + @(Get-ChildItem (Join-Path $src 'systems') -Filter *.html | Sort-Object Name | ForEach-Object { "systems/$($_.Name)" })
  $files = @($web | ForEach-Object { [ordered]@{ path = $_; sha256 = (Get-FileHash -LiteralPath (Join-Path $src $_)).Hash } })
  [IO.File]::WriteAllText($manifest, ([ordered]@{ version = $ver; files = $files } | ConvertTo-Json -Depth 4), $utf8)

  # ไฟล์ติดตั้งสำหรับเครื่องใหม่
  $zip = Join-Path $src 'setup.zip'
  if (Test-Path $zip) { Remove-Item $zip -Force }
  Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
  $z = [IO.Compression.ZipFile]::Open($zip, 'Create', [Text.Encoding]::UTF8)
  try {
    foreach ($p in $web + @('manifest.json', 'update.json', 'launch.ps1', 'install.ps1', 'uninstall.ps1', 'ติดตั้ง.bat', 'ถอนการติดตั้ง.bat')) {
      [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($z, (Join-Path $src $p), "systems-hub/$p")
    }
  } finally { $z.Dispose() }
  $ver
}

Write-Host ''
Write-Host '  เผยแพร่ ศูนย์รวมระบบงาน' -ForegroundColor Cyan
Write-Host '  ------------------------------------'

if ($BuildOnly) { Write-Host "  สร้างเวอร์ชัน $(Build-Release) แล้ว (ยังไม่ส่งขึ้น GitHub)"; return }

$git = @((Get-Command git -ErrorAction SilentlyContinue).Source, "$env:ProgramFiles\Git\cmd\git.exe", "$env:LOCALAPPDATA\Programs\Git\cmd\git.exe") |
  Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
if (-not $git) { Stop-Here 'ยังไม่มีโปรแกรม Git ในเครื่องนี้ ติดตั้งจาก https://git-scm.com/download/win แล้วลองใหม่' }

# ครั้งแรก: ผูกกับ repository
$cfg = Join-Path $src 'update.json'
if (-not (Test-Path $cfg)) {
  $url = Read-Host '  วางลิงก์ repository (เช่น https://github.com/ชื่อบัญชี/systems-hub)'
  if ($url -notmatch '^\s*https://github\.com/([A-Za-z0-9-]+)/([A-Za-z0-9._-]+?)(\.git)?/?\s*$') { Stop-Here 'ลิงก์ไม่ถูกต้อง' }
  [IO.File]::WriteAllText($cfg, ([ordered]@{ repo = "https://github.com/$($Matches[1])/$($Matches[2])"; baseUrl = "https://raw.githubusercontent.com/$($Matches[1])/$($Matches[2])/main/" } | ConvertTo-Json), $utf8)
}
$repo = ([IO.File]::ReadAllText($cfg, $utf8) | ConvertFrom-Json).repo
if ($repo -notmatch '^https://github\.com/([^/]+)/') { Stop-Here 'update.json ไม่มีลิงก์ repo ที่ถูกต้อง' }
$owner = $Matches[1]

if (-not (Test-Path (Join-Path $src '.git'))) {
  Invoke-Git init -q
  Invoke-Git symbolic-ref HEAD refs/heads/main
  Invoke-Git remote add origin "$repo.git"
  # ใช้อีเมล noreply ของ GitHub เพื่อไม่ให้อีเมลจริงติดไปกับประวัติสาธารณะ
  Invoke-Git config user.name $owner
  Invoke-Git config user.email "$owner@users.noreply.github.com"
}

$pending = @(Invoke-Git status --porcelain)
if ($pending.Count) {
  Write-Host '  ไฟล์ที่เปลี่ยน:'
  $pending | ForEach-Object { Write-Host "    $_" }
  Write-Host "  ปลายทาง: $repo (ทุกคนเปิดดูได้)"
  if ((Read-Host '  เผยแพร่ให้ทุกเครื่อง? (Y/N)') -notmatch '^[Yy]') { Write-Host '  ยกเลิกแล้ว'; return }
  $ver = Build-Release
  Invoke-Git add -A
  Invoke-Git commit -q -m "เวอร์ชัน $ver"
} else { Write-Host '  ไม่มีไฟล์ที่เปลี่ยน — ตรวจว่าส่งขึ้น GitHub ครบแล้ว' }

Invoke-Git push -u origin main
Write-Host ''
Write-Host '  เผยแพร่แล้ว เครื่องอื่นจะได้เวอร์ชันใหม่ตอนเปิดโปรแกรมครั้งถัดไป (อาจช้าราว 5 นาที)' -ForegroundColor Green
Write-Host "  ไฟล์ติดตั้งสำหรับเครื่องใหม่: $repo/raw/main/setup.zip"
Write-Host ''
