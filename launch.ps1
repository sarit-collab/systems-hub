# เปิด "ศูนย์รวมระบบงาน" — เช็กเวอร์ชันใหม่จาก GitHub ก่อน แล้วเปิดในเบราว์เซอร์
# อัปเดตไม่ได้ไม่ว่ากรณีใด = เปิดเวอร์ชันที่มีอยู่ในเครื่อง
param([switch]$NoOpen)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$app = $PSScriptRoot
$log = Join-Path $app 'update.log'

# รับเฉพาะไฟล์หน้าเว็บของโปรแกรม ไม่รับสคริปต์ที่รันบนเครื่อง (.ps1/.bat/.exe) ผ่านการอัปเดต
$allowed = '^(index\.html|version\.js|hub\.ico|systems/[^/\\:*?"<>|]+\.html)$'

function Write-Log($text) {
  if ((Test-Path $log) -and (Get-Item $log).Length -gt 100KB) { Remove-Item $log -Force }
  Add-Content $log "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')  $text" -Encoding UTF8
}
function Read-Json($path) { [IO.File]::ReadAllText($path, [Text.Encoding]::UTF8) | ConvertFrom-Json }

function Update-App {
  $cfgPath = Join-Path $app 'update.json'
  if (-not (Test-Path $cfgPath)) { return }
  $base = (Read-Json $cfgPath).baseUrl
  if (-not $base) { return }
  if ($base -notmatch '^(https://|http://localhost[:/])') { throw 'baseUrl ต้องเป็น https' }
  if (-not [Net.NetworkInformation.NetworkInterface]::GetIsNetworkAvailable()) { return }
  $base = $base.TrimEnd('/') + '/'
  [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

  $stage = Join-Path $app '.update'
  if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
  New-Item -ItemType Directory $stage | Out-Null
  try {
    $newManifest = Join-Path $stage 'manifest.json'
    Invoke-WebRequest "${base}manifest.json?t=$([DateTime]::UtcNow.Ticks)" -OutFile $newManifest -UseBasicParsing -TimeoutSec 5
    $remote = Read-Json $newManifest
    $localManifest = Join-Path $app 'manifest.json'
    $localVer = [version]'0.0'
    if (Test-Path $localManifest) { $localVer = [version](Read-Json $localManifest).version }
    if ([version]$remote.version -le $localVer) { return }

    # 1) ดาวน์โหลดเฉพาะไฟล์ที่เปลี่ยน และตรวจให้ครบทุกไฟล์ก่อนแตะของเดิม
    $changed = @()
    $i = 0
    foreach ($f in $remote.files) {
      if ($f.path -notmatch $allowed) { throw "ไม่อนุญาตไฟล์ $($f.path)" }
      $dest = Join-Path $app $f.path
      if ((Test-Path -LiteralPath $dest) -and (Get-FileHash -LiteralPath $dest).Hash -eq $f.sha256) { continue }
      $i++
      $tmp = Join-Path $stage "$i.new"
      $url = $base + (($f.path -split '/' | ForEach-Object { [Uri]::EscapeDataString($_) }) -join '/')
      Invoke-WebRequest "${url}?v=$($remote.version)" -OutFile $tmp -UseBasicParsing -TimeoutSec 30
      if ((Get-FileHash $tmp).Hash -ne $f.sha256) { throw "ไฟล์ $($f.path) ไม่ตรงกับที่เผยแพร่ จะลองใหม่ครั้งหน้า" }
      $changed += [pscustomobject]@{ Tmp = $tmp; Dest = $dest; Old = (Join-Path $stage "$i.old"); Had = (Test-Path -LiteralPath $dest) }
    }

    # 2) แทนที่ทั้งชุด ถ้าพลาดกลางทางให้คืนของเดิมทั้งหมด
    $done = @()
    try {
      foreach ($c in $changed) {
        New-Item -ItemType Directory -Force (Split-Path $c.Dest) | Out-Null
        if ($c.Had) { Copy-Item -LiteralPath $c.Dest $c.Old }
        $done += $c
        Copy-Item $c.Tmp -Destination $c.Dest -Force
      }
      Copy-Item $newManifest $localManifest -Force
    } catch {
      foreach ($c in $done) {
        if ($c.Had) { Copy-Item $c.Old -Destination $c.Dest -Force } else { Remove-Item -LiteralPath $c.Dest -Force -ErrorAction SilentlyContinue }
      }
      throw
    }
    Write-Log "อัปเดต $localVer -> $($remote.version) ($($changed.Count) ไฟล์)"
  } finally {
    Remove-Item $stage -Recurse -Force -ErrorAction SilentlyContinue
  }
}

$mutex = New-Object Threading.Mutex($false, 'Local\SystemsHubUpdate')
$owned = $false
try {
  try { $owned = $mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $owned = $true }
  if ($owned) { Update-App }
} catch {
  try { Write-Log "ไม่ได้อัปเดต: $($_.Exception.Message)" } catch {}
} finally {
  if ($owned) { $mutex.ReleaseMutex() }
}

if (-not $NoOpen) {
  $index = Join-Path $app 'index.html'
  $browser = @(
    "$env:ProgramFiles\Google\Chrome\Application\chrome.exe",
    "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe",
    "$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe",
    "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe",
    "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe"
  ) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
  if ($browser) { Start-Process $browser "`"$index`"" } else { Start-Process $index }
}
