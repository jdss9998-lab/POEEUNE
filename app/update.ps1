# POEEUNE 자동 업데이트
# app\update-url.txt 에 적힌 주소의 manifest.json 을 보고, 버전이 더 높으면 바뀐 파일만 받아서 바꿉니다.
# 사용자 자료(설정, 목표빌드, 지도캐시, 채팅 등)는 manifest 에 없으므로 건드리지 않습니다.
# 인터넷이 안 되거나 받는 도중 하나라도 실패하면 아무것도 바꾸지 않고 그냥 끝납니다.
$ErrorActionPreference = 'Stop'
$App = Split-Path -Parent $MyInvocation.MyCommand.Path
$Root = Split-Path -Parent $App

# 압축 파일에서 풀었을 때 붙는 "인터넷에서 받은 파일" 표시 제거
try { Get-ChildItem -LiteralPath $Root -Recurse -File -Include *.ps1, *.bat -ErrorAction SilentlyContinue | Unblock-File -ErrorAction SilentlyContinue } catch {}

$urlFile = Join-Path $App 'update-url.txt'
$base = ''; if (Test-Path -LiteralPath $urlFile) { $base = (Get-Content -LiteralPath $urlFile -Raw -Encoding UTF8).Trim().TrimEnd('/') }
if ($env:POEEUNE_TESTBASE) { $base = $env:POEEUNE_TESTBASE }   # 개발 테스트용
if (-not $base -or $base -notmatch '^(https://|http://localhost:)') { exit 0 }

$local = '0.0.0'
try { $local = [string](Get-Content -LiteralPath (Join-Path $App 'version.json') -Raw -Encoding UTF8 | ConvertFrom-Json).version } catch {}

[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
function Get-Bytes([string]$url, [int]$timeout) {
    $rq = [Net.HttpWebRequest]::Create($url)
    $rq.UserAgent = 'POEEUNE-updater'; $rq.Timeout = $timeout; $rq.ReadWriteTimeout = $timeout
    $rs = $rq.GetResponse()
    try { $ms = New-Object IO.MemoryStream; $rs.GetResponseStream().CopyTo($ms); $ms.ToArray() } finally { $rs.Close() }
}
function Get-Sha([byte[]]$b) { $h = [Security.Cryptography.SHA256]::Create(); try { ([BitConverter]::ToString($h.ComputeHash($b)) -replace '-', '').ToLower() } finally { $h.Dispose() } }
function To-Url([string]$p) { ($p -split '/' | ForEach-Object { [Uri]::EscapeDataString($_) }) -join '/' }

try {
    $mf = [Text.Encoding]::UTF8.GetString((Get-Bytes "$base/manifest.json?t=$([DateTime]::UtcNow.Ticks)" 6000)).TrimStart([char]0xFEFF) | ConvertFrom-Json
} catch { exit 0 }
try { if ([version]$mf.version -le [version]$local) { exit 0 } } catch { exit 0 }

Write-Host "POEEUNE: v$local -> v$($mf.version) updating..."
$todo = New-Object Collections.ArrayList
foreach ($f in @($mf.files)) {
    $p = [string]$f.p
    # app\ 아래 파일만 (실행 중인 POEEUNE.bat 은 바꾸지 않음), 상위 폴더로 나가는 경로 금지
    if ($p -notmatch '^app/' -or $p -match '\.\.|\\|^/|:') { continue }
    $dest = Join-Path $Root ($p -replace '/', '\')
    if ((Test-Path -LiteralPath $dest) -and (Get-Sha ([IO.File]::ReadAllBytes($dest))) -eq ([string]$f.sha256).ToLower()) { continue }
    try { $b = Get-Bytes "$base/$(To-Url $p)?t=$([DateTime]::UtcNow.Ticks)" 30000 } catch { Write-Host "  download failed: $p"; exit 0 }
    if ((Get-Sha $b) -ne ([string]$f.sha256).ToLower()) { Write-Host "  checksum mismatch: $p"; exit 0 }
    [void]$todo.Add(@{ Dest = $dest; Bytes = $b; P = $p })
}
# 다 받은 뒤에 한꺼번에 바꿈 (version.json 은 맨 마지막)
foreach ($x in @($todo | Sort-Object { if ($_.P -eq 'app/version.json') { 1 } else { 0 } })) {
    $dir = Split-Path -Parent $x.Dest
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [IO.File]::WriteAllBytes($x.Dest, $x.Bytes)
    Write-Host "  updated: $($x.P)"
}
Write-Host "POEEUNE: now v$($mf.version)"
exit 0
