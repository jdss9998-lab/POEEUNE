# POEEUNE - POE2 게임 도우미 패널 (보조 모니터용)
# 게임 로그를 읽어 현재 레벨/지역을 자동으로 따라가며 [액트 가이드] / [빌드 가이드]를 보여줍니다.
# 게임 파일은 읽기만 하고, 게임 조작은 하지 않습니다.
param(
    [switch]$Test,          # GUI 없이 HTML만 만들어 확인
    [string]$Target,
    [string]$TestOut,
    [int]$TestLevel,
    [string]$TestTargetsDir,
    [string]$SelfTestLog,
    [switch]$ChatTest,
    [string]$TestLog,
    [string]$TestImport,
    [string]$TestImportUrl,
    [string]$TestDownloads,
    [string]$TestPlannerDir,
    [switch]$TestBuildFile,
    [string]$TestMap,
    [switch]$TestTree,
    [string]$TestMyPob,
    [string]$TestPrice
)

$ErrorActionPreference = 'Stop'
$PanelDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$DataDir = $PanelDir
. (Join-Path $PanelDir 'build-compare.ps1') -LibOnly

$TargetsDir   = Join-Path $PanelDir '목표빌드'
if ($TestTargetsDir) { $TargetsDir = $TestTargetsDir }
$SettingsFile = Join-Path $PanelDir 'panel-settings.json'
$AreaFile     = Join-Path $PanelDir '지역이름.txt'
$AppName = 'POEEUNE'
$AppVersion = ''
try { $AppVersion = [string](Get-Content -LiteralPath (Join-Path $PanelDir 'version.json') -Raw -Encoding UTF8 | ConvertFrom-Json).version } catch {}
$UpdateBase = ''
try { $UpdateBase = (Get-Content -LiteralPath (Join-Path $PanelDir 'update-url.txt') -Raw -Encoding UTF8).Trim().TrimEnd('/') } catch {}
if (-not (Test-Path $TargetsDir)) { New-Item -ItemType Directory -Path $TargetsDir | Out-Null }

# ================================================================ 설정
$script:Cfg = @{ LogPath = ''; Target = ''; Tab = 'act'; TopMost = $true; Checks = @(); X = $null; Y = $null; W = 520; H = 0 }
try {
    if (Test-Path $SettingsFile) {
        $j = Get-Content $SettingsFile -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($p in $j.PSObject.Properties) { $script:Cfg[$p.Name] = $p.Value }
    }
} catch {}
$script:Splash = $null; $script:OneShow = $null; $script:OneAck = $null
if (-not $PSBoundParameters.Count) {
    try {
        $oneId = [BitConverter]::ToString([Security.Cryptography.MD5]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($PanelDir.ToLower()))).Replace('-', '')
        $script:OneShow = New-Object Threading.EventWaitHandle($false, [Threading.EventResetMode]::AutoReset, "Local\POEEUNE_show_$oneId")
        $script:OneAck = New-Object Threading.EventWaitHandle($false, [Threading.EventResetMode]::AutoReset, "Local\POEEUNE_ack_$oneId")
        $script:OneMx = New-Object Threading.Mutex($false, "Local\POEEUNE_one_$oneId")
        $mine = $false; try { $mine = $script:OneMx.WaitOne(0) } catch { $mine = $true }   # 먼저 켠 것이 갑자기 꺼졌으면 예외 = 내 차례
        if (-not $mine) {
            [void]$script:OneAck.Reset(); [void]$script:OneShow.Set(); $one0 = Get-Date
            while (-not $mine -and ((Get-Date) - $one0).TotalSeconds -lt 25) {   # 25초 동안 대답이 없으면 멈춘 것으로 보고 새로 켬
                if ($script:OneAck.WaitOne(0)) { exit }
                try { $mine = $script:OneMx.WaitOne(200) } catch { $mine = $true }
            }
        }
        [void]$script:OneShow.Reset()
    } catch {}
    try {
        Add-Type -AssemblyName System.Windows.Forms, System.Drawing
        $spScr = [Windows.Forms.Screen]::AllScreens | Where-Object { -not $_.Primary } | Select-Object -First 1; if (-not $spScr) { $spScr = [Windows.Forms.Screen]::PrimaryScreen }
        if ($null -ne $script:Cfg.X -and $null -ne $script:Cfg.Y) { $spScr = [Windows.Forms.Screen]::FromPoint((New-Object Drawing.Point(([int]$script:Cfg.X + 60), ([int]$script:Cfg.Y + 60)))) }
        # 안내창은 따로 돌림: 같이 돌리면 본 창이 안내창에 딸린 창이 되어, 안내창을 닫을 때 본 창까지 닫힘
        if (-not ('P2Splash' -as [type])) { Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing @"
using System; using System.Drawing; using System.Threading; using System.Windows.Forms;
public class P2Splash {
    Form f; readonly ManualResetEvent ready = new ManualResetEvent(false);
    public double Opacity = 1;
    public void Start(string text, Rectangle r) {
        Thread t = new Thread(delegate() {
            try {
                f = new Form(); f.FormBorderStyle = FormBorderStyle.None; f.StartPosition = FormStartPosition.Manual; f.ShowInTaskbar = false; f.TopMost = true; f.BackColor = Color.FromArgb(28, 24, 20); f.Bounds = r; f.Opacity = Opacity;
                Label l = new Label(); l.Dock = DockStyle.Fill; l.TextAlign = ContentAlignment.MiddleCenter; l.ForeColor = Color.FromArgb(250, 204, 21); l.Font = new Font("Malgun Gothic", 13, FontStyle.Bold); l.Text = text; f.Controls.Add(l);
                f.Shown += delegate { ready.Set(); };
                Application.Run(f);
            } catch { } finally { ready.Set(); }
        });
        t.SetApartmentState(ApartmentState.STA); t.IsBackground = true; t.Start();
    }
    public void Stop() { ready.WaitOne(3000); try { if (f != null && f.IsHandleCreated) f.BeginInvoke((MethodInvoker)delegate { f.Close(); }); } catch { } }
}
"@ }
        $sa = $spScr.WorkingArea; $sp = New-Object P2Splash
        $sp.Start('POEEUNE 켜는 중…', (New-Object Drawing.Rectangle(($sa.Left + [int](($sa.Width - 340) / 2)), ($sa.Top + [int](($sa.Height - 90) / 2)), 340, 90))); $script:Splash = $sp
    } catch {}
}
$script:Cfg.Checks = @($script:Cfg.Checks)
$as = @{}; if ($script:Cfg.AutoSeen -is [hashtable]) { $as = $script:Cfg.AutoSeen } elseif ($script:Cfg.AutoSeen) { foreach ($p in $script:Cfg.AutoSeen.PSObject.Properties) { $as[$p.Name] = 1 } }; $script:Cfg.AutoSeen = $as
if ($script:Cfg.Tab -eq 'settings') { $script:Cfg.Tab = 'act' }
# 캐릭터별로 따로 기억하는 것: 따라하는 빌드, 영구 보상 체크
$pc = @{}
if ($script:Cfg.PerChar) { foreach ($p in $script:Cfg.PerChar.PSObject.Properties) { $pc[$p.Name] = @{ Target = [string]$p.Value.Target; Checks = @($p.Value.Checks | Where-Object { $_ }) } } }
$script:Cfg.PerChar = $pc
if ($null -eq $script:Cfg.Char) { $script:Cfg.Char = '' }
# 내 캐릭터 구분 (로그에는 파티원 레벨업도 똑같이 찍힘)
#  - 직접 고른 캐릭터(MyChars), 게임 설정 파일의 빌드 플래너 연결 캐릭터 → 내 캐릭터
#  - "OOO 님이 지역에 들어왔습니다/나갔습니다"가 찍힌 이름 → 다른 사람 (내 캐릭터에는 이 줄이 안 찍힘)
#  - 그 밖에 레벨 2부터 시작했거나, 패시브 획득/잃음 줄이 있거나, 레벨업이 3번 이상인 이름 → 내 캐릭터
#  - 사용자가 뺀 이름(NotMine)은 항상 제외
$script:Cfg.MyChars = @($script:Cfg.MyChars | Where-Object { $_ })
$script:Cfg.NotMine = @($script:Cfg.NotMine | Where-Object { $_ })
$script:Others = @{}; $script:GameCfgChars = @()
function Read-GameCfgChars {
    $ini = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'My Games\Path of Exile 2\poe2_production_Config.ini'
    $list = @()
    try { if (Test-Path -LiteralPath $ini) { foreach ($m in [regex]::Matches([IO.File]::ReadAllText($ini, [Text.Encoding]::UTF8), '"character"\s*:\s*"([^"]+)"')) { $list += $m.Groups[1].Value } } } catch {}
    @($list | Select-Object -Unique)
}
function Test-MyChar([string]$n) {
    if (-not $n -or $script:Cfg.NotMine -contains $n) { return $false }
    if ($script:Cfg.MyChars -contains $n -or $script:GameCfgChars -contains $n) { return $true }
    if ($script:Others.ContainsKey($n)) { return $false }
    $c = $null; if ($script:Chars.ContainsKey($n)) { $c = $script:Chars[$n] }
    if (-not $c) { return $false }
    if ($c.Created -or $c.Gain) { return $true }
    $strong = $script:GameCfgChars.Count -gt 0; if (-not $strong) { foreach ($o in $script:Chars.Values) { if ($o.Created -or $o.Gain) { $strong = $true; break } } }
    [bool](-not $strong -and $c.Ups -ge 3)
}
function Add-MyChar([string]$n) {
    if ($n -and $script:Cfg.MyChars -notcontains $n) { $script:Cfg.MyChars = @($script:Cfg.MyChars) + $n }
    $script:Cfg.NotMine = @($script:Cfg.NotMine | Where-Object { $_ -ne $n })
}
function Save-Cfg { if ($Test) { return }; try { $script:Cfg | ConvertTo-Json -Depth 4 | Set-Content -Path $SettingsFile -Encoding UTF8 } catch {} }

# ================================================================ 지역 이름 (사용자가 고칠 수 있는 파일)
if (-not (Test-Path $AreaFile)) {
    $default = @'
# 지역 ID = 표시할 이름
# 게임 로그에는 지역 ID만 남아서, 여기 적힌 이름으로 바꿔 보여줘요.
# 이름이 틀렸거나 없는 지역은 직접 고치거나 추가하면 돼요. (패널의 [새로고침]으로 반영)
G1_town = 클리어펠 야영지
G1_1 = 강둑
G1_2 = 클리어펠
G1_3 = 진흙 토굴
G1_4 = 그렐우드
G1_5 = 붉은 계곡
G1_6 = 으스스한 덩굴
G1_7 = 영원한 자의 공동묘지
G1_9 = 집정관의 능묘
G1_8 = 배우자의 무덤
G1_11 = 사냥터
G1_12 = 프레이쏜
G1_13_1 = 오검 농지
G1_13_2 = 오검 마을
G1_14 = 저택 성벽
G1_15 = 오검 저택
'@
    [IO.File]::WriteAllText($AreaFile, $default, (New-Object Text.UTF8Encoding($true)))
}
function Load-AreaNames {
    $h = @{}
    foreach ($l in (Get-Content $AreaFile -Encoding UTF8)) {
        if ($l -match '^\s*#' -or $l -notmatch '=') { continue }
        $k, $v = $l -split '=', 2
        if ($k.Trim()) { $h[$k.Trim()] = $v.Trim() }
    }
    $h
}
$script:AreaNames = Load-AreaNames

function Get-AreaInfo([string]$id) {
    $act = 0; $kind = 'etc'
    if ($id -match '^(C_)?G(\d+)_') { $act = [int]$Matches[2]; $kind = 'camp'; if ($Matches[1]) { $kind = 'cruel' } }
    elseif ($id -match '(?i)hideout') { $kind = 'hideout' }
    elseif ($id -match '^Map') { $kind = 'map' }
    if ($script:AreaNames.ContainsKey($id)) { $name = $script:AreaNames[$id] }
    elseif ($script:P2WNames -and $script:P2WNames.ContainsKey($id)) { $name = $script:P2WNames[$id] }
    elseif ($id -match '_town$') { $name = "액트 $act 마을" }
    elseif ($kind -eq 'hideout') { $name = '은신처' }
    elseif ($kind -eq 'map') { $name = '맵 · ' + ($id -replace '^Map', '') }
    elseif ($kind -in 'camp', 'cruel') { $name = "액트 $act 지역" }
    else { $name = $id }
    [pscustomobject]@{ Id = $id; Act = $act; Kind = $kind; Name = $name; IsTown = ($id -match '_town$') }
}

# ================================================================ 놓치면 안 되는 영구 보상 (영구보상.txt 에서 읽음, 사용자가 고칠 수 있음)
$RewardFile = Join-Path $PanelDir '영구보상.txt'
function Load-Rewards {
    $list = @(); $steps = @{}
    if (-not (Test-Path -LiteralPath $RewardFile)) { return $list }
    foreach ($l in [IO.File]::ReadAllLines($RewardFile, [Text.Encoding]::UTF8)) {
        if ($l -match '^\s*#' -or -not $l.Trim()) { continue }
        $p = @($l -split '\|' | ForEach-Object { $_.Trim() })
        if ($p[0] -eq '순서' -and $p.Count -ge 5) { if (-not $steps[$p[1]]) { $steps[$p[1]] = New-Object Collections.ArrayList }; [void]$steps[$p[1]].Add([pscustomobject]@{ Zones = @($p[2] -split ',' | ForEach-Object { $_.Trim() }); Where = $p[3]; T = $p[4] }); continue }
        if ($p.Count -lt 6 -or $p[0] -notmatch '^\d+$') { continue }
        $list += [pscustomobject]@{ Act = [int]$p[0]; Id = $p[1]; Kind = $p[2]; Where = $p[3]; T = $p[4]; R = (($p | Select-Object -Skip 5) -join ' | '); Steps = @() }
    }
    foreach ($r in $list) { if ($steps[$r.Id]) { $r.Steps = @($steps[$r.Id]) } }
    $list
}
$script:Rewards = @(Load-Rewards)
# ================================================================ 게임 로그 읽기
# 게임 로그 찾기: 1) 실행 중인 게임 폴더 2) 모든 드라이브의 흔한 설치 위치
function Find-GameLog {
    $dirs = New-Object Collections.ArrayList
    try { foreach ($p in @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -like 'PathOfExile*' })) { try { if ($p.Path) { [void]$dirs.Add((Split-Path -Parent $p.Path)) } } catch {} } } catch {}
    $rel = @('Daum Games\Path of Exile2', 'Kakao Games\Path of Exile2', 'Games\Path of Exile2', 'Daum Games\Path of Exile 2', 'Kakao Games\Path of Exile 2', 'Program Files (x86)\Grinding Gear Games\Path of Exile 2', 'Program Files\Grinding Gear Games\Path of Exile 2', 'Grinding Gear Games\Path of Exile 2', 'Program Files (x86)\Steam\steamapps\common\Path of Exile 2', 'SteamLibrary\steamapps\common\Path of Exile 2', 'Steam\steamapps\common\Path of Exile 2', 'Games\Path of Exile 2')
    foreach ($d in @([IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'Fixed' -and $_.IsReady })) { foreach ($r in $rel) { [void]$dirs.Add((Join-Path $d.RootDirectory.FullName $r)) } }
    foreach ($k in 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*') {
        try { foreach ($e in @(Get-ItemProperty $k -ErrorAction SilentlyContinue | Where-Object { [string]$_.DisplayName -match 'Path of Exile ?2|패스 오브 엑자일 ?2' })) { $il = ([string]$e.InstallLocation).Trim().Trim('"'); if ($il) { [void]$dirs.Add($il) } } } catch {}
    }
    $best = $null
    foreach ($dir in $dirs) {
        foreach ($n in 'KakaoClient.txt', 'Client.txt') {
            $p = Join-Path $dir "logs\$n"
            if (Test-Path -LiteralPath $p) { $fi = Get-Item -LiteralPath $p; if (-not $best -or $fi.LastWriteTime -gt $best.LastWriteTime) { $best = $fi } }
        }
    }
    if ($best) { $best.FullName } else { $null }
}
if (-not $script:Cfg.LogPath -or -not (Test-Path $script:Cfg.LogPath)) { $script:Cfg.LogPath = Find-GameLog }
function Test-StaleLog {
    if (-not @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -like 'PathOfExile*' }).Count) { return }
    $cur = $null; try { $cur = Get-Item -LiteralPath $script:Cfg.LogPath -ErrorAction Stop } catch {}
    if ($cur -and ((Get-Date) - $cur.LastWriteTime).TotalMinutes -lt 3) { return }
    $lp = Find-GameLog; if (-not $lp -or $lp -eq $script:Cfg.LogPath) { return }
    $nw = Get-Item -LiteralPath $lp; if ($cur -and $nw.LastWriteTime -le $cur.LastWriteTime) { return }
    $script:Cfg.LogPath = $lp; Save-Cfg; Initialize-Log; Update-View
}
$script:LogSearchAt = Get-Date

$script:LogPos = 0L; $script:Leftover = ''
$script:Char = @{ Name = ''; Class = ''; Level = 0 }
$script:Area = $null; $script:AreaLevel = 0; $script:AreaSince = $null
$script:Visits = New-Object Collections.ArrayList
$script:LevelLog = New-Object Collections.ArrayList
$script:Deaths = 0; $script:SessionStart = Get-Date
$script:Chars = @{}          # 로그에 나온 캐릭터: 이름 → @{ Name; Class; Level; Seen }
$script:DeathsBy = @{}       # 패널 켠 뒤 캐릭터별 사망 수
$script:Live = $false        # 처음 읽기가 끝나고 실시간으로 따라가는 중인지
function Get-Deaths { $n = $script:Cfg.Char; if ($n -and $script:DeathsBy.ContainsKey($n)) { $script:DeathsBy[$n] } else { 0 } }
function Sync-Char {
    $c = $null; if ($script:Cfg.Char -and $script:Chars.ContainsKey($script:Cfg.Char)) { $c = $script:Chars[$script:Cfg.Char] }
    if ($c) { $script:Char = @{ Name = $c.Name; Class = $c.Class; Level = $c.Level } } else { $script:Char = @{ Name = ''; Class = ''; Level = 0 } }
}
# 캐릭터를 바꾸면 그 캐릭터의 빌드/보상 체크로 갈아 끼움
function Set-TypedChar([string]$nm, [int]$lv) { $script:Cfg.TypedChars = @(@($script:Cfg.TypedChars) | Where-Object { $_ -and ([string]$_).Split('|')[0] -ne $nm }) + "$nm|$lv" }
function Read-CharInput([string]$q, [string]$def) { Add-Type -AssemblyName Microsoft.VisualBasic; [Microsoft.VisualBasic.Interaction]::InputBox($q, 'POEEUNE · 내 캐릭터', $def) }
function Switch-Char([string]$name) {
    if (-not $name -or $name -eq $script:Cfg.Char) { return }
    $old = $script:Cfg.Char
    if ($old) { $script:Cfg.PerChar[$old] = @{ Target = [string]$script:Cfg.Target; Checks = @($script:Cfg.Checks) } }
    $script:Cfg.Char = $name; Add-MyChar $name
    foreach ($v in $script:Visits) { if ($null -eq $v.Char -and $v.Maybe -eq $name) { $v.Char = $name } }
    if ($script:Cfg.PerChar.ContainsKey($name)) {
        $s = $script:Cfg.PerChar[$name]; $script:Cfg.Checks = @($s.Checks)
        if ($s.Target -ne $script:Cfg.Target) { $script:Cfg.Target = $s.Target; $script:Guide = Get-GuideData $s.Target; $script:Cfg.TreeView = '' }
    } else { $script:Cfg.Checks = @() }   # 처음 보는 캐릭터: 보상 체크는 새로, 빌드는 지금 것 유지
    $script:StageOverride = -1; $script:ManualLevel = 0
    Sync-Char; [void](Resolve-Gains)
}
function Note-Char([string]$name, [string]$cls, [int]$lv, [datetime]$t, [bool]$count = $true) {
    $c = $null; if ($script:Chars.ContainsKey($name)) { $c = $script:Chars[$name] }
    if (-not $c) { $c = @{ Name = $name; Class = $cls; Level = $lv; Seen = $t; Ups = 0; Created = $false; Gain = $false }; $script:Chars[$name] = $c }
    if ($t -ge $c.Seen) { $c.Class = $cls; $c.Level = $lv; $c.Seen = $t }
    if ($count) { $c.Ups++; if ($lv -eq 2) { $c.Created = $true }; if (@($script:Cfg.TypedChars) | Where-Object { $_ -and ([string]$_).Split('|')[0] -eq $name }) { Set-TypedChar $name $c.Level } }
}
function Note-Gain([string]$name) { if ($script:Chars.ContainsKey($name)) { $script:Chars[$name].Gain = $true } else { $script:Chars[$name] = @{ Name = $name; Class = ''; Level = 0; Seen = [datetime]::MinValue; Ups = 0; Created = $false; Gain = $true } } }
$reJoinKo = '\] : (.+?) 님이 지역(?:에 들어왔습니다|에서 나갔습니다)'
$reJoinEn = '\] : (.+?) has (?:joined|left) the area'
$reGainKo = '\] : ([^\s\(\)\[\]]+) 님이 \[.*(?:획득했습니다|잃었습니다)'
# 게임 로그는 하루에 100MB씩 커지는데 쓸모 있는 줄은 아주 적음 → 필요한 줄만 빠르게 골라 읽음
if (-not ('P2Log' -as [type])) { Add-Type -TypeDefinition @"
using System; using System.IO; using System.Text; using System.Collections.Generic;
public static class P2Log {
    static readonly string[] Keys = { " 님이 ", "획득했습니다", "Generating level", "is now level", " the area", "has been slain", "] 연무 속의 왕: ", "] 히네코라: ", "] 테크로드: ", "늑대 지오너: ", "마석학자 도리아니: ", "그걸 작동시켜", "이 탑을 작동해라", "다음 단계로 넘어가라", "이제... 물러서라", "첫 번째 칙령은", "나는 여기 남겠다", "YellowExceptionalNotable" };
    static readonly byte[] G = Encoding.ASCII.GetBytes("Generating level"), L = Encoding.ASCII.GetBytes("is now level"), A = Encoding.ASCII.GetBytes("the area"), S = Encoding.ASCII.GetBytes("has been slain");
    static bool At(byte[] b, int i, int end, byte[] k) { if (i + k.Length > end) return false; for (int j = 1; j < k.Length; j++) if (b[i + j] != k[j]) return false; return true; }
    public static bool Hit(string l) { foreach (string k in Keys) if (l.IndexOf(k, StringComparison.Ordinal) >= 0) return true; return false; }
    public static string[] Pick(string[] lines, int count) { var r = new List<string>(); for (int i = 0; i < count; i++) if (Hit(lines[i])) r.Add(lines[i]); return r.ToArray(); }
    public static long End;
    // from부터 끝까지, 줄바꿈이 끝난 줄만. End = 다음에 이어 읽을 자리
    public static string[] Scan(string path, long from, bool skipFirst) {
        var r = new List<string>(); End = from;
        using (var fs = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete, 65536, FileOptions.SequentialScan)) {
            if (from > fs.Length) { from = 0; End = 0; }
            fs.Seek(from, SeekOrigin.Begin); byte[] buf = new byte[4 << 20]; int have = 0; bool skip = skipFirst;
            while (true) {
                if (have == buf.Length) Array.Resize(ref buf, buf.Length * 2);
                int n = fs.Read(buf, have, buf.Length - have); if (n <= 0) break;
                int total = have + n, start = 0, last = -1;
                for (int i = total - 1; i >= 0; i--) if (buf[i] == 10) { last = i; break; }
                if (last < 0) { have = total; continue; }
                bool hit = false;
                for (int i = 0; i <= last; i++) {
                    byte c = buf[i];
                    if (c == 10) {
                        if (skip) skip = false;
                        else if (hit) { int e = i; if (e > start && buf[e - 1] == 13) e--; string l = Encoding.UTF8.GetString(buf, start, e - start); if (Hit(l)) r.Add(l); }
                        hit = false; start = i + 1;
                    } else if (!hit) {
                        if (c >= 0x80) hit = true;
                        else if (c == 71) hit = At(buf, i, last, G);
                        else if (c == 105) hit = At(buf, i, last, L);
                        else if (c == 116) hit = At(buf, i, last, A);
                        else if (c == 104) hit = At(buf, i, last, S);
                    }
                }
                End += last + 1; have = total - last - 1; if (have > 0) Buffer.BlockCopy(buf, last + 1, buf, 0, have);
            }
        }
        return r.ToArray();
    }
}
"@ }
# 로그 전체에서 골라낸 줄. 이미 읽은 곳까지는 지도캐시\로그요약.txt에서 가져와 다시 안 읽음
function Get-LogLines {
    $p = $script:Cfg.LogPath; $f = Join-Path (Join-Path $DataDir '지도캐시') '로그요약.txt'; $pos = 0L; $old = @(); $mark = ''
    try {
        $fs = [IO.File]::Open($p, 'Open', 'Read', 'ReadWrite, Delete'); try { $b = New-Object byte[] 4096; $n = $fs.Read($b, 0, 4096); $len = $fs.Length } finally { $fs.Dispose() }
        $mark = if ($n -lt 4096) { '' } else { "v1|$p|$([BitConverter]::ToString([Security.Cryptography.SHA1]::Create().ComputeHash($b)))" }   # 로그 첫 부분이 달라지면 새 로그
        if ($mark -and (Test-Path -LiteralPath $f)) {
            $a = [IO.File]::ReadAllLines($f, [Text.Encoding]::UTF8)
            if ($a.Count -ge 2 -and $a[0] -eq $mark -and [long]$a[1] -le $len) { $pos = [long]$a[1]; if ($a.Count -gt 2) { $old = $a[2..($a.Count - 1)] } }
        }
    } catch { $pos = 0L; $old = @() }
    $new = [P2Log]::Scan($p, $pos, $false); $end = [P2Log]::End
    $all = New-Object Collections.Generic.List[string]; foreach ($x in $old) { $all.Add($x) }; foreach ($x in $new) { $all.Add($x) }
    if ($mark -and -not $Test -and $end -gt $pos) { try { $all.InsertRange(0, [string[]]@($mark, "$end")); [IO.File]::WriteAllLines("$f.new", $all, (New-Object Text.UTF8Encoding($false))); Move-Item -LiteralPath "$f.new" -Destination $f -Force; $all.RemoveRange(0, 2) } catch { if ($all.Count -and $all[0] -eq $mark) { $all.RemoveRange(0, 2) } } }
    , $all
}
# 로그 전체에서 캐릭터 목록 모으기 (레벨업 줄만 빠르게 훑음)
function Scan-Chars {
    if (-not $script:Cfg.LogPath -or -not (Test-Path -LiteralPath $script:Cfg.LogPath)) { return }
    foreach ($l in (Get-LogLines)) {
            if ($l.IndexOf(' 님이 ') -lt 0 -and $l.IndexOf('is now level') -lt 0 -and $l.IndexOf(' the area') -lt 0) { continue }
            if ($l -match $reLvKo -or $l -match $reLvEn) {
                $n = $Matches[1].Trim(); $c = $Matches[2].Trim(); $v = [int]$Matches[3]
                try { Note-Char $n $c $v ([datetime]::ParseExact($l.Substring(0, 19), 'yyyy/MM/dd HH:mm:ss', $null)) } catch {}
            }
            elseif ($l -match $reJoinKo -or $l -match $reJoinEn) { $script:Others[$Matches[1].Trim()] = 1 }
            elseif ($l -match $reGainKo) { Note-Gain $Matches[1].Trim() }
    }
}
$script:ManualLevel = 0   # 0 = 로그 따라감

$reArea  = '^(\d{4}/\d\d/\d\d \d\d:\d\d:\d\d).*Generating level (\d+) area "([^"]+)"(?: with seed (\d+))?'
$reLvKo  = '\] : (.+?)\((.+?)\) 님이 (\d+)레벨이 되었습니다'
$reLvEn  = '\] : (.+?) \((.+?)\) is now level (\d+)'
$reDieKo = '^(\d{4}/\d\d/\d\d \d\d:\d\d:\d\d).*\] : (.+?) 님이 사망했습니다'
$reDieEn = '^(\d{4}/\d\d/\d\d \d\d:\d\d:\d\d).*\] : (.+?) has been slain'

# ---- 영구 보상 자동 체크: 게임 로그의 "획득했습니다" 줄로 알아냄 (로그에 없는 보상은 건드리지 않음)
$script:Gains = New-Object Collections.ArrayList
$reGotSet = '\] : 무기 세트 패시브 스킬 포인트를 \d+ 획득했습니다'
$reGotBy  = '\] : (\S+) 님이 (.+)획득했습니다'
# 막, 글 모양, 보상 아이디
$GainRules = @(
    @(1, '냉기\] 저항 \+10%', 'a1_beira'), @(1, '정신력\] \+30', 'a1_king'), @(1, '생명력.*\+20', 'a1_candle'),
    @(2, '호신부\] 슬롯 \+1', 'a2_vows'), @(2, '번개\] 저항 \+10%', 'a2_garukhan'),
    @(3, '정신력\] \+30', 'a3_ignagduk'), @(3, '화염\] 저항 \+10%', 'a3_blackjaw'), @(3, '기절|상태 이상|마나 재생', 'a3_venom'),
    @(4, '마나 5% 증가', 'a4_mana'), @(4, '번개\] 저항 \+5%|민첩.*\+5', 'a4_tawhoa'), @(4, '냉기\] 저항 \+5%|지능.*\+5', 'a4_tasalio'), @(4, '화염\] 저항 \+5%|힘.*\+5', 'a4_ngamahu'),
    @(4, '플라스크\]', 'a4_prison'), @(4, '방어도|회피|보호막', 'a4_medicine'),
    @(5, '생명력 5% 증가', 'a5_vial'), @(5, '정신력\] \+40', 'a5_blight')
)
# 1.0은 저항·정신력·생명력 보상을 기록에 안 남김 → 쓰러질 때/통과할 때만 하는 대사로 알아냄 (지역, 대사, 보상 아이디)
$TalkRules = @(
    @('G1_12', '] 연무 속의 왕: 우리는 다시 만나게 될', 'a1_king'),
    @('G4_4_2', '] 히네코라: 생명의 순환이 계속되', 'a4_tawhoa'), @('G4_4_2', '] 히네코라: 바다는 많은 비밀을', 'a4_tasalio'), @('G4_4_2', '] 히네코라: 칼데라로부터 새로 태어난', 'a4_ngamahu')
)
function Note-Talk([string]$line) {
    if (-not $script:Visits.Count) { return $false }
    $v = $script:Visits[$script:Visits.Count - 1]
    foreach ($r in $TalkRules) { if ($v.Id -eq $r[0] -and $line.IndexOf($r[1]) -ge 0) { [void]$script:Gains.Add([pscustomobject]@{ Name = ''; Text = "ID:$($r[2])"; Visit = $v }); return $true } }
    $false
}
function Note-Reward([string]$line) {
    $n = ''; $x = ''
    if ($line -match $reGotSet) { $x = 'SET' } elseif ($line -match $reGotBy) { $n = $Matches[1]; $x = $Matches[2] } else { return $false }
    if (-not $script:Visits.Count) { return $false }
    [void]$script:Gains.Add([pscustomobject]@{ Name = $n; Text = $x; Visit = $script:Visits[$script:Visits.Count - 1] }); if ($script:Gains.Count -gt 400) { $script:Gains.RemoveRange(0, 100) }
    $true
}
# 지금 캐릭터가 받은 보상을 찾아 체크. 한 번 자동 체크한 것은 다시 건드리지 않음 (직접 체크를 지운 경우 존중)
function Resolve-Gains {
    if (-not $script:Cfg.Char -or -not $script:Gains.Count -or -not $script:Rewards) { return $false }
    $mine = @($script:Visits | Where-Object { Test-Mine $_ }); $rs = Get-RunStart; $from = [datetime]::MinValue; if ($rs -ge 0) { $from = $script:Visits[$rs].Time }
    $got = @{}; $chg = $false
    foreach ($e in $script:Gains) {
        if ($e.Name -and $e.Name -ne $script:Cfg.Char) { continue }
        if (-not (Test-Mine $e.Visit) -or $e.Visit.Time -lt $from) { continue }
        $i = [array]::IndexOf($mine, $e.Visit); if ($i -lt 0) { continue }
        $act = 0; for ($j = $i; $j -ge 0 -and -not $act; $j--) { if ($mine[$j].Id -match '^G(\d)_') { $act = [int]$Matches[1] } }
        $id = ''
        if ($e.Text -like 'ID:*') { $id = $e.Text.Substring(3) }
        elseif ($e.Text -eq 'SET') {   # 무기 세트 패시브: 지금 지역부터 거꾸로, 아직 못 받은 패시브 보상이 있는 가장 가까운 지역
            for ($j = $i; $j -ge 0 -and -not $id; $j--) {
                if ($mine[$j].Id -notmatch '^G(\d)_' -or $Matches[1] -ne "$act") { continue }
                $zn = @(Get-ZoneNames $mine[$j].Id); if (-not $zn.Count) { continue }
                $r = @($script:Rewards | Where-Object { $_.Kind -eq '패시브' -and $_.Act -eq $act -and -not $got[$_.Id] -and $zn -contains ($_.Where -replace '\s', '') }); if ($r.Count) { $id = $r[0].Id }
            }
        } else { foreach ($g in $GainRules) { if ($g[0] -eq $act -and $e.Text -match $g[1]) { $id = $g[2]; break } } }
        if (-not $id) { continue }
        $got[$id] = 1; $k = "$($script:Cfg.Char)|$id"
        if (-not $script:Cfg.AutoSeen.ContainsKey($k)) { $script:Cfg.AutoSeen[$k] = 1; $chg = $true; if ($script:Cfg.Checks -notcontains $id) { $script:Cfg.Checks = @($script:Cfg.Checks) + $id } }
    }
    if ($chg) { Save-Cfg }
    $chg
}

# 엔드게임 단계: 깨거나 잡은 뒤에만 나오는 대사 (지역, 대사, 끝난 단계). 가부장·가모장은 아무 기록도 안 남아서, 둘의 재료를 기원의 탑에 넣는 순간 확정됨
$EndTalk = @(
    @('^MapUniqueReactor_02$', '] 테크로드: 쿨레막이 이제', 'gate'),
    @('^MapUberBoss_Monolith$', '] 도리아니: 나는 여기 남겠다', 'mono'),
    @('^MapUniqueReactor_01$', '] 도리아니: 진행해라. 그걸 작동시켜', 'gw'),
    @('^MapUniqueReactor_03$', '] 도리아니: 다 왔다. 이 탑을 작동해라', 'ge'),
    @('^MapUberBoss_Monolith$', '] 도리아니: 좋다. 다음 단계로 넘어가라', 'mono,gw,cw,ge,ce'),
    @('^MapUberBoss_Monolith$', '] 테크로드: 이 힘은 한때', 'mono,gw,cw,ge,ce,ash'),
    @('^MapUberBoss_Divinity$', '] 도리아니: 좋다. 이제... 물러서라', 'hm,hf'),
    @('^MapUberBoss_Divinity$', '] 도리아니: 중재자! 첫 번째 칙령은', 'hm,hf,divine')
)
# 석실 보스는 죽을 때 하는 말이 없음 → 싸우다가 안 죽고 나왔으면 잡은 것 (지역, 보스 말, 끝난 단계)
$EndFights = @(@('^MapUberBoss_IronCitadel_Quest$', '늑대 지오너: ', 'gw,cw'), @('^MapUberBoss_StoneCitadel_Quest$', '마석학자 도리아니: ', 'ge,ce'))
$script:EndEv = New-Object Collections.ArrayList; $script:EndFight = $null
function Add-EndEv($v, [string]$ids) { [void]$script:EndEv.Add([pscustomobject]@{ Visit = $v; Ids = @($ids -split ',' | ForEach-Object { "end_$_" }) }) }
function Note-End([string]$line) {
    if (-not $script:Visits.Count -or $line.Length -lt 20) { return }
    $v = $script:Visits[$script:Visits.Count - 1]
    if ($line.IndexOf('Generating level') -ge 0) {
        $ft = $script:EndFight; $script:EndFight = $null
        if ($ft) { try { if (([datetime]::ParseExact($line.Substring(0, 19), 'yyyy/MM/dd HH:mm:ss', $null) - $ft.Time).TotalSeconds -ge 15) { Add-EndEv $ft.Visit $ft.Ids } } catch {} }
        return
    }
    if ($line.IndexOf('allocated passive skill id: YellowExceptionalNotable') -ge 0) { Add-EndEv $v 'atlas'; return }
    if ($v.Id -notmatch '^Map(UberBoss|UniqueReactor)_') { return }
    if ($script:EndFight -and ($line -match $reDieKo -or $line -match $reDieEn) -and (Test-MyChar $Matches[2].Trim())) { $script:EndFight = $null; return }
    foreach ($r in $EndTalk) { if ($v.Id -match $r[0] -and $line.IndexOf($r[1]) -ge 0) { Add-EndEv $v $r[2]; return } }
    foreach ($r in $EndFights) { if ($v.Id -match $r[0] -and $line.IndexOf($r[1]) -ge 0) { try { $script:EndFight = @{ Visit = $v; Ids = $r[2]; Time = [datetime]::ParseExact($line.Substring(0, 19), 'yyyy/MM/dd HH:mm:ss', $null) } } catch {}; return } }
}
function Process-Line([string]$line) {
    try { Note-End $line } catch {}
    if (($line.IndexOf('] 연무 속의 왕: ') -ge 0 -or $line.IndexOf('] 히네코라: ') -ge 0) -and (Note-Talk $line)) { return $true }
    if ($line.IndexOf('획득했습니다') -ge 0 -and (Note-Reward $line)) { if ($script:Live -and $line -match $reGainKo) { Note-Gain $Matches[1].Trim() }; return $true }
    if ($line -match $reArea) {
        $t = [datetime]::ParseExact($Matches[1], 'yyyy/MM/dd HH:mm:ss', $null)
        $id = $Matches[3]; $lv = [int]$Matches[2]; $script:AreaSeed = [string]$Matches[4]
        if ($script:Area -and $script:Area.Id -eq $id) { return $true }
        $script:Area = Get-AreaInfo $id; $script:AreaLevel = $lv; $script:AreaSince = $t; $script:MechSeen = @(); $mk0 = "$id|$($script:AreaSeed)"; if ($script:MechBySeed.ContainsKey($mk0)) { $script:MechSeen = @($script:MechBySeed[$mk0]) }
        [void]$script:Visits.Add([pscustomobject]@{ Id = $id; Level = $lv; Time = $t; Char = $null; Maybe = $null })
        if ($script:Visits.Count -gt 600) { $script:Visits.RemoveRange(0, 100) }
        return $true
    }
    if ($line -match $reLvKo -or $line -match $reLvEn) {
        $nm = $Matches[1].Trim(); $cl = $Matches[2].Trim(); $lvv = [int]$Matches[3]
        $t = Get-Date; try { $t = [datetime]::ParseExact($line.Substring(0, 19), 'yyyy/MM/dd HH:mm:ss', $null) } catch {}
        Note-Char $nm $cl $lvv $t $script:Live   # 처음 읽기 때는 이미 전체 훑기에서 셌으니 다시 안 셈
        [void]$script:LevelLog.Add([pscustomobject]@{ Name = $nm; Level = $lvv; Time = $t })
        if ($script:LevelLog.Count -gt 200) { $script:LevelLog.RemoveRange(0, 50) }
        # 아직 주인이 안 정해진 지역 방문은 이 캐릭터의 것
        # 파티원 레벨업은 무시하고, 내 캐릭터일 때만 방문 기록 주인 지정 + 자동 전환
        if (Test-MyChar $nm) {
            for ($i = $script:Visits.Count - 1; $i -ge 0 -and $null -eq $script:Visits[$i].Char; $i--) { $script:Visits[$i].Char = $nm }
            if ($script:Live -and $nm -ne $script:Cfg.Char) { Switch-Char $nm; Save-Cfg }
        } else {
            # 아직 내 캐릭터가 아닌 이름: 나중에 이 캐릭터를 고르면 그동안의 방문을 넘겨줌 (새로 만든 캐릭터의 강둑 시작 등)
            for ($i = $script:Visits.Count - 1; $i -ge 0 -and $null -eq $script:Visits[$i].Char; $i--) { if (-not $script:Visits[$i].Maybe) { $script:Visits[$i].Maybe = $nm } }
        }
        Sync-Char
        return $true
    }
    if ($script:Live) {
        if ($line -match $reJoinKo -or $line -match $reJoinEn) { $script:Others[$Matches[1].Trim()] = 1; return $false }
        if ($line -match $reGainKo) { Note-Gain $Matches[1].Trim(); return $false }
    }
    if ($line -match $reDieKo -or $line -match $reDieEn) {
        $t = [datetime]::ParseExact($Matches[1], 'yyyy/MM/dd HH:mm:ss', $null)
        if ($t -ge $script:SessionStart.AddSeconds(-5)) {
            $dn = $Matches[2].Trim(); if (-not $script:DeathsBy.ContainsKey($dn)) { $script:DeathsBy[$dn] = 0 }; $script:DeathsBy[$dn]++
            if ($dn -eq $script:Cfg.Char) { return $true }
        }
    }
    return $false
}

function Read-LogChunk([long]$from) {
    $fs = [IO.File]::Open($script:Cfg.LogPath, 'Open', 'Read', 'ReadWrite')
    try {
        $len = $fs.Length
        if ($from -gt $len) { $from = [Math]::Max(0, $len - 2MB) }
        $fs.Seek($from, 'Begin') | Out-Null
        $count = $len - $from
        if ($count -le 0) { return @{ Text = ''; End = $len } }
        $buf = New-Object byte[] $count
        $read = 0; while ($read -lt $count) { $n = $fs.Read($buf, $read, $count - $read); if ($n -le 0) { break }; $read += $n }
        return @{ Text = [Text.Encoding]::UTF8.GetString($buf, 0, $read); End = $from + $read }
    } finally { $fs.Dispose() }
}

function Initialize-Log {
    $script:Visits.Clear(); $script:Gains.Clear(); $script:EndEv.Clear(); $script:EndFight = $null; $script:LevelLog.Clear(); $script:Area = $null; $script:Leftover = ''; $script:Live = $false
    if (-not $script:Cfg.LogPath -or -not (Test-Path $script:Cfg.LogPath)) { return }
    $script:Chars = @{}; $script:Others = @{}; $script:GameCfgChars = Read-GameCfgChars; Scan-Chars
    $len = (Get-Item $script:Cfg.LogPath).Length
    $start = [Math]::Max(0L, $len - 12MB)
    $lines = [P2Log]::Scan($script:Cfg.LogPath, $start, ($start -gt 0)); $logEnd = [P2Log]::End
    foreach ($l in $lines) { [void](Process-Line $l) }
    # 마지막 레벨업 기록이 없으면 더 앞에서 찾기
    foreach ($tc in @($script:Cfg.TypedChars)) { if (-not $tc) { continue }; $tp = ([string]$tc).Split('|'); $tl = 1; [void][int]::TryParse($tp[-1], [ref]$tl); if ($tp[0] -and -not $script:Chars.ContainsKey($tp[0])) { Note-Char $tp[0] '' $tl ([datetime]::Now.AddDays(-1)) $false } }
    # 고른 캐릭터가 없으면 마지막으로 레벨업한 캐릭터
    if (-not $script:Cfg.Char -or -not $script:Chars.ContainsKey($script:Cfg.Char)) {
        $pool = @($script:Chars.Values | Where-Object { $_.Level -and (Test-MyChar $_.Name) }); if (-not $pool.Count) { $pool = @($script:Chars.Values | Where-Object { $_.Level }) }
        $last = @($pool | Sort-Object { $_.Seen } | Select-Object -Last 1)
        if ($last.Count) { $script:Cfg.Char = $last[0].Name }
    }
    if ($script:Cfg.Char -and -not (Test-MyChar $script:Cfg.Char) -and -not @($script:Chars.Values | Where-Object { $_.Level -and $_.Name -ne $script:Cfg.Char -and (Test-MyChar $_.Name) }).Count) { Add-MyChar $script:Cfg.Char }
    Sync-Char
    $script:LogPos = $logEnd; [void](Resolve-Gains)
    $script:Live = $true
}

function Poll-Log {
    if (-not $script:Cfg.LogPath -or -not (Test-Path $script:Cfg.LogPath)) { return $false }
    $len = (Get-Item $script:Cfg.LogPath).Length
    if ($len -lt $script:LogPos) { $script:LogPos = 0 }
    if ($len -eq $script:LogPos) { return $false }
    $chunk = Read-LogChunk $script:LogPos
    $script:LogPos = $chunk.End
    $text = $script:Leftover + $chunk.Text
    $parts = $text -split "`n"
    $script:Leftover = $parts[-1]
    $changed = $false
    foreach ($pl in [P2Log]::Pick($parts, $parts.Count - 1)) { if (Process-Line $pl) { $changed = $true } }
    try { if (Scan-Mech @($parts | Select-Object -First ($parts.Count - 1))) { $changed = $true } } catch {}
    if ($changed) { [void](Resolve-Gains) }
    return $changed
}

function Get-CurLevel { if ($script:ManualLevel -gt 0) { $script:ManualLevel } else { $script:Char.Level } }

# ================================================================ 빌드 가이드 데이터
function Parse-Range([string]$t) {
    if (-not $t) { return $null }
    if ($t -match '(\d+)\s*[-~–]\s*(\d+)') { return @([int]$Matches[1], [int]$Matches[2]) }
    if ($t -match '(?i)late\s*end') { return @(90, 100) }
    if ($t -match '(?i)early\s*end') { return @(65, 89) }
    if ($t -match '(?i)end\s*game|엔드|maps?\b') { return @(65, 100) }
    if ($t -match '(?i)(?:lv\.?|lvl|level|레벨)\s*(\d+)') { return @([int]$Matches[1], 100) }
    if ($t -match '(\d+)\s*\+') { return @([int]$Matches[1], 100) }
    return $null
}

function Read-SkillGroups($setNode) {
    $groups = @()
    if (-not $setNode) { return $groups }
    foreach ($g in $setNode.SelectNodes('Skill')) {
        $gems = @()
        foreach ($gem in $g.SelectNodes('Gem')) {
            $n = $gem.GetAttribute('nameSpec'); if (-not $n) { continue }
            $sup = ($gem.GetAttribute('gemId') -match 'Support') -or ($gem.GetAttribute('skillId') -match '^Support')
            $gems += [pscustomobject]@{ Name = (Tr $n); Support = $sup }
        }
        if (-not $gems.Count) { continue }
        $act = @($gems | Where-Object { -not $_.Support }); if (-not $act.Count) { $act = @($gems[0]) }
        $groups += [pscustomobject]@{ Active = $act[0].Name; Supports = @($gems | Where-Object { $_.Support } | ForEach-Object { $_.Name }); Enabled = ($g.GetAttribute('enabled') -ne 'false') }
    }
    $groups
}

# ---------------- 게임 빌드 플래너(.build) 파일 → 가이드
# ---------------- 한글 번역 (POE2WAY가 받아 둔 게임 데이터 → 번역사전.json, 데이터가 바뀌면 자동으로 다시 만듦)
$DictFile = Join-Path $PanelDir '번역사전.json'
$script:Ko = $null
function Load-Dict([switch]$NoBuild) {
    try {
        $ser = New-Object System.Web.Script.Serialization.JavaScriptSerializer; $ser.MaxJsonLength = [int]::MaxValue
        $p2w = Join-Path $env:APPDATA 'com.poe2way.overlay\game-data\current.json'
        $rev = ''; if (Test-Path -LiteralPath $p2w) { $rev = (Get-Content -LiteralPath $p2w -Raw -Encoding UTF8 | ConvertFrom-Json).revision }
        $part = "$DictFile.part"   # 지난번에 뒤에서 만들다 다 만든 것이 남아 있으면 그걸 씀
        if (-not $script:DictJob -and (Test-Path -LiteralPath $part) -and ((Get-Date) - (Get-Item -LiteralPath $part).LastWriteTime).TotalSeconds -gt 5) {
            try { $k = $ser.DeserializeObject([IO.File]::ReadAllText($part)); if ($k -and $k['names']) { Move-Item -LiteralPath $part -Destination $DictFile -Force } else { Remove-Item -LiteralPath $part -Force } } catch { Remove-Item -LiteralPath $part -Force -ErrorAction SilentlyContinue }
        }
        if (Test-Path -LiteralPath $DictFile) { $script:Ko = $ser.DeserializeObject([IO.File]::ReadAllText($DictFile)); $script:KoLower = $null; $script:KoRev = $null }
        $need = (-not $script:Ko) -or ($rev -and ($script:Ko['revision'] -ne $rev -or -not $script:Ko.ContainsKey('gems') -or -not $script:Ko.ContainsKey('atlas') -or -not $script:Ko.ContainsKey('maps')))
        if ($need -and $rev -and -not $NoBuild -and -not $script:DictJob) {
            $bd = Join-Path $PanelDir 'build-dict.ps1'
            if (-not $script:Ko -or $Test) {   # 사전이 아예 없으면 만들 때까지 기다림
                & powershell -NoProfile -ExecutionPolicy Bypass -File $bd | Out-Null
                $script:Ko = $ser.DeserializeObject([IO.File]::ReadAllText($DictFile))
            } else {   # 있던 사전으로 먼저 켜고, 새 사전은 뒤에서 만들어 다 되면 바꿔 씀 (예전엔 여기서 40초쯤 멈췄음)
                Remove-Item -LiteralPath $part -Force -ErrorAction SilentlyContinue
                $script:DictJob = Start-Process powershell.exe -WindowStyle Hidden -PassThru -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -File "{0}" -Out "{1}"' -f $bd, $part)
                try { $script:DictJob.PriorityClass = 'BelowNormal' } catch {}
            }
        }
    } catch { }
}
# 뒤에서 만들던 사전이 다 되면 바꿔 끼움. 바뀌었으면 $true
function Poll-Dict {
    if (-not $script:DictJob -or -not $script:DictJob.HasExited) { return $false }
    $script:DictJob = $null; $part = "$DictFile.part"
    if (-not (Test-Path -LiteralPath $part) -or (Get-Item -LiteralPath $part).Length -lt 100000) { return $false }
    try { $ser = New-Object System.Web.Script.Serialization.JavaScriptSerializer; $ser.MaxJsonLength = [int]::MaxValue; $k = $ser.DeserializeObject([IO.File]::ReadAllText($part)); if (-not $k -or -not $k['names']) { return $false } } catch { return $false }
    Move-Item -LiteralPath $part -Destination $DictFile -Force
    $script:Ko = $k; $script:KoLower = $null; $script:KoRev = $null
    try { $script:Guide = Get-GuideData $script:Cfg.Target } catch {}
    $true
}
Load-Dict
# 이름 사전: 게임 데이터(번역사전) → 대소문자 무시 → POE2WAY 검색 목록(고유 아이템·젬 등)
$script:KoLower = $null; $script:P2WSearch = @{}
function Find-Ko([string]$en) {
    if (-not $en) { return $null }
    if ($script:Ko) { $n = $script:Ko['names']; if ($n.ContainsKey($en)) { return [string]$n[$en] } }
    if ($script:Ko -and -not $script:KoLower) { $script:KoLower = @{}; foreach ($k in $script:Ko['names'].Keys) { $lk = $k.ToLower(); if (-not $script:KoLower.ContainsKey($lk)) { $script:KoLower[$lk] = [string]$script:Ko['names'][$k] } } }
    $lk = $en.ToLower()
    if ($script:KoLower -and $script:KoLower.ContainsKey($lk)) { return $script:KoLower[$lk] }
    if ($script:P2WSearch.ContainsKey($lk)) { return $script:P2WSearch[$lk] }
    $null
}
# 게임 데이터에 없는 이름 (직접 번역, 1.0 데이터가 나오면 거기 표기가 우선)
$ManualKo = @{ 'Crossbow Shot' = '석궁 사격'; 'Parry Sword' = '흘려보내기 (검)'; 'ParrySword' = '흘려보내기 (검)'; 'Player Default1HSword' = '기본 공격 (한손 검)' }
function Tr([string]$en) {
    if (-not $en) { return $en }
    $k = Find-Ko $en; if ($k) { return $k }
    if ($ManualKo.ContainsKey($en)) { return $ManualKo[$en] }
    if ($en -match '^(.+?)(\s*\(.+\))$') { $k = Find-Ko $Matches[1]; if ($k) { return $k + $Matches[2] } }
    if ($en -match '^(?:Ascendancy|Player Default)\s+(.+)$') { $k = Find-Ko $Matches[1]; if ($k) { return $k } }
    $en
}
# 게임 자료에 한글이 없는 패시브 효과 (직접 옮긴 말)
$ManualMod = @{
    '#% increased Attack Speed with Swords per Enemy killed Recently, up to a maximum of #%' = '최근 처치한 적 하나당 검 공격 속도 {0}% 증가 (최대 {1}%)'
    'Sword Skills have #% increased Area of Effect per Enemy killed Recently, up to a maximum of #%' = '최근 처치한 적 하나당 검 스킬 효과 범위 {0}% 증가 (최대 {1}%)'
    '#% increased Movement Speed if you''ve Killed Recently' = '최근 적을 처치했다면 이동 속도 {0}% 증가'
    '#% increased Attack Speed if you''ve killed Recently' = '최근 적을 처치했다면 공격 속도 {0}% 증가'
    '#% increased Damage if you''ve Killed Recently' = '최근 적을 처치했다면 피해 {0}% 증가'
}
function Tr-Mod([string]$line) {
    if (-not $line -or -not $script:Ko) { return $line }
    $key = [regex]::Replace($line.Trim(), '\d+(?:\.\d+)?', '#')
    $m = $script:Ko['mods']; if ($ManualMod.ContainsKey($key) -and -not $m.ContainsKey($key)) { $m = $ManualMod }
    if (-not $m.ContainsKey($key)) {
        $l = $line.Trim()
        if ($l -match '^Bonded: (.+)$') { return "결속: $(Tr-Mod $Matches[1])" }
        if ($l -match '^Grants Skill: Level (\d+) (.+)$') { return "스킬 부여: $(Tr $Matches[2]) ($($Matches[1])레벨)" }
        if ($l -match '^Grants Skill: (.+)$') { return "스킬 부여: $(Tr $Matches[1])" }
        if ($l -match '^Has (\d+) Charm Slots?$') { return "호신부 슬롯 $($Matches[1])개" }
        if ($l -match '^([A-Za-z][A-Za-z '']+?): (.+)$') { $lab = $Matches[1]; $val = $Matches[2]; $k = @{ 'Charm Slots' = '호신부 슬롯'; 'Evasion' = '회피'; 'Evasion Rating' = '회피'; 'Armour' = '방어도'; 'Energy Shield' = '에너지 보호막'; 'Block chance' = '막기 확률'; 'Spirit' = '정신력' }[$lab]; if (-not $k) { $k = Find-Ko $lab }; if ($k) { return "$($k): $val" } }
        # 게임 데이터에 "• " 붙은 형태로만 있는 줄 (예: Legacy of Gold)
        $k = Find-Ko "• $l"; if ($k) { return ($k -replace '^•\s*', '') }
        # 거래소 데이터(영어/한국어 같은 번호)로 찾기
        $k = Tr-TradeStat $l; if ($k) { return $k }
        # "~ per Socket filled" = "채운 홈 하나당 ~"
        if ($l -match '^(.+) per Socket filled$') { $in = Tr-Mod $Matches[1]; if ($in -ne $Matches[1]) { return "채운 홈 하나당 $in" } }
        # 여러 줄짜리 효과는 줄마다
        if ($l.IndexOf("`n") -ge 0) { return ((@($l -split "\r?\n") | ForEach-Object { Tr-Mod $_ }) -join "`n") }
        return $line
    }
    $tpl = [string]$m[$key]
    $nums = @([regex]::Matches($line, '\d+(?:\.\d+)?') | ForEach-Object { $_.Value })
    for ($i = 0; $i -lt $nums.Count; $i++) { $tpl = $tpl.Replace('{' + $i + '}', $nums[$i]) }
    $tpl
}
# 거래소 능력치 목록: 영어 문장 틀 → 한국어 문장 틀 (# 자리에 숫자를 순서대로)
$script:TStat = $null
function Tr-TradeStat([string]$l) {
    if ($null -eq $script:TStat) {
        $script:TStat = @{}
        try {
            $pe = Join-Path $MapDir 'trade-stats-en.json'; $pk = Join-Path $MapDir 'trade-stats-ko.json'
            if ((Test-Path -LiteralPath $pe) -and (Test-Path -LiteralPath $pk)) {
                $ser = New-Object System.Web.Script.Serialization.JavaScriptSerializer; $ser.MaxJsonLength = [int]::MaxValue
                $ko = @{}; foreach ($g in $ser.DeserializeObject([IO.File]::ReadAllText($pk))['result']) { foreach ($e in $g['entries']) { $ko[[string]$e['id']] = [string]$e['text'] } }
                foreach ($g in $ser.DeserializeObject([IO.File]::ReadAllText($pe))['result']) { foreach ($e in $g['entries']) { $id = [string]$e['id']; if ($ko.ContainsKey($id)) { $k = Get-StatKey ([string]$e['text']); if (-not $script:TStat.ContainsKey($k)) { $script:TStat[$k] = $ko[$id] } } } }
            }
        } catch {}
    }
    $k = Get-StatKey $l
    if (-not $script:TStat.ContainsKey($k)) { return $null }
    $tpl = $script:TStat[$k]; $nums = @([regex]::Matches($l, '[+-]?\d+(?:\.\d+)?') | ForEach-Object { $_.Value })
    $out = $tpl; foreach ($n in $nums) { $ix = $out.IndexOf('#'); if ($ix -lt 0) { break }; if ($ix -gt 0 -and $out[$ix - 1] -in [char]'+', [char]'-') { $n = $n.TrimStart('+', '-') }; $out = $out.Remove($ix, 1).Insert($ix, $n) }
    $out
}
# 아이템 이름: 고유는 이름 번역, 희귀(무작위 이름)는 한국어 바탕 아이템 이름, 마법은 접두/접미 번역
function Tr-ItemName($x) {
    $nm = [string]$x.Name; $bs = [string]$x.Base
    $k = Find-Ko $nm; if ($k) { return $k }
    if ($x.Rarity -eq 'RARE') { if ($bs) { return (Tr $bs) } else { return $nm } }
    if ($x.Rarity -eq 'MAGIC' -or $x.Rarity -eq 'NORMAL') {
        if ($bs -and $nm -ne $bs -and $nm.Contains($bs)) {
            $i = $nm.IndexOf($bs); $pre = $nm.Substring(0, $i).Trim(); $suf = $nm.Substring($i + $bs.Length).Trim()
            $pk = ''; if ($pre) { $pk = Find-Ko $pre }; $sk = ''; if ($suf) { $sk = Find-Ko $suf }
            if ((-not $pre -or $pk) -and (-not $suf -or $sk)) { return ((@($pk, (Tr $bs), $sk) | Where-Object { $_ }) -join ' ') }
        }
        if ($bs) { return (Tr $bs) }
    }
    Tr $nm
}
function Tr-Gem([string]$id) {
    if ($id -match 'SkillGemSummonBeast$') { return '반려수 (길들인 야수)' } elseif ($id -match 'SkillGemSkeletalWarriorWeaponSkill$') { return '해골 전사' }
    if ($id -match 'SkillGemPlayerDefault(\w+)$') { $dk = @{ Unarmed = '기본 공격 (맨손)'; Quarterstaff = '기본 공격 (육척봉)'; '1HSword' = '기본 공격 (한손 검)'; SwordShield = '기본 공격 (한손 검)'; SwordSword = '기본 공격 (쌍검)'; '2HSword' = '기본 공격 (양손 검)'; '1HMace' = '기본 공격 (한손 철퇴)'; MaceMace = '기본 공격 (쌍철퇴)'; '2HMace' = '기본 공격 (양손 철퇴)'; Spear = '기본 공격 (창)'; SpearOffHand = '기본 공격 (창)'; Bow = '활 사격'; Crossbow = '석궁 사격' }[$Matches[1]]; if ($dk) { return $dk } }
    if ($id -match 'SkillGemParrySwordTwoHand$') { return '흘려보내기 (양손 검)' }
    $seg = ($id -split '/')[-1]
    if ($script:Ko -and $script:Ko['ids'].ContainsKey($seg)) { $k = [string]$script:Ko['ids'][$seg]; if ($k -match '[가-힣]') { return $k } }
    # 번호와 실제 이름이 다른 젬 (예: WeaponmasterTriggeredBladePillar = 검은 근위대의 칼날) → 빌드자료.zip의 gid
    if ((Load-BuildData) -and $script:BD.ContainsKey('gid') -and $script:BD['gid'].ContainsKey($seg)) { return [string]$script:BD['gid'][$seg] }
    Tr (ConvertFrom-GemId $id)
}
function Tr-Node([string]$id, [string]$en) {
    if ($script:Ko -and $script:Ko['passiveKo'] -and $script:Ko['passiveKo'].ContainsKey($id)) { return [string]$script:Ko['passiveKo'][$id] }
    Tr $en
}
function Tr-Stage([string]$t) {
    $t = $t -replace '\bLvl\b', 'Lv' -replace '(?i)\bLate Endgame\b', '엔드게임 후반' -replace '(?i)\bEarly Endgame\b', '엔드게임 초반' -replace '(?i)\bEndgame\b', '엔드게임' -replace '(?i)\bLeveling\b', '레벨링' -replace '(?i)\bCampaign\b', '캠페인'
    $t
}

$PlannerDir = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'My Games\Path of Exile 2\BuildPlanner'
if ($TestPlannerDir) { $PlannerDir = $TestPlannerDir }
$PlannerPrefix = '플래너: '
$PlannerSlotKo = @{ Weapon1 = 'Weapon 1'; Weapon2 = 'Weapon 2'; Helm1 = 'Helmet'; BodyArmour1 = 'Body Armour'; Gloves1 = 'Gloves'; Boots1 = 'Boots'; Amulet1 = 'Amulet'; Ring1 = 'Ring 1'; Ring2 = 'Ring 2'; Belt1 = 'Belt' }

function ConvertFrom-GemId([string]$id) {
    $n = ($id -split '/')[-1] -replace '^(SkillGem|SupportGem)', ''
    $roman = ''
    if ($n -cmatch '(?<=[a-z])(One|Two|Three|Four|Five)$') { $roman = @{ One = ' I'; Two = ' II'; Three = ' III'; Four = ' IV'; Five = ' V' }[$Matches[1]]; $n = $n -creplace '(One|Two|Three|Four|Five)$', '' }
    (($n -creplace '(?<=[a-z])(?=[A-Z])', ' ').Trim()) + $roman
}

$script:PlannerGroups = @{}
# 플래너의 전직 표기(Mercenary3 등) → 한글 전직 이름
function Get-AscKo([string]$asc) {
    if (-not $asc) { return '' }
    $aid = Find-AscId $asc; if ($aid) { return [string](Get-AscData)[$aid]['ko'] }
    if ($asc -match '^([A-Za-z]+?)(\d)$') {
        try { $lay = Get-TreeLayout ''; if ($lay) { $c = @($lay.Classes | Where-Object { $_.Name -eq $Matches[1] }); $k = [int]$Matches[2]; if ($c.Count -and $c[0].Asc.Count -ge $k) { return (Tr $c[0].Asc[$k - 1]) } } } catch {}
    }
    $k = Tr $asc; if ($k -ne $asc) { return $k }
    (($asc -split '-') | ForEach-Object { if ($_.Length) { $_.Substring(0, 1).ToUpper() + $_.Substring(1) } }) -join ' '
}
# 플래너 파일 이름 → @(단계, 빌드). Mobalytics는 "단계 - 빌드", Maxroll은 "빌드 - 단계" 순서
function Split-PlannerName([string]$nm, [string]$link) {
    if ($link -match 'maxroll\.gg' -and $nm -match '^(.+)\s+-\s+(.+?)$') { return @($Matches[2].Trim(), ($Matches[1].Trim() -replace '(?i)\s+Leveling(\s+(and|&)(\s+\w*)?)?$', '')) }
    if ($nm -match '^(.+?)\s+-\s+(.+)$') { return @($Matches[1].Trim(), $Matches[2].Trim()) }
    @($nm, $nm)
}
# Maxroll 파일은 한 파일 안에 레벨 구간이 들어 있음 → 구간마다 한 단계로 나눔 (그 레벨에 쓸 스킬·장비·패시브만)
function Split-MaxrollFiles($files) {
    $from = { param($x) if ($x -and $x['level_interval']) { [int]@($x['level_interval'])[0] } else { 1 } }
    $to = { param($x) if ($x -and $x['level_interval']) { [int]@($x['level_interval'])[1] } else { 100 } }
    $fl = @($files | ForEach-Object { $j = $_.Json; $ps = @($j['passives'] | Where-Object { $_ }); if (-not $ps.Count) { $ps = @($j['skills'] | Where-Object { $_ }) }; $st = 1; if ($ps.Count) { $st = [int]($ps | ForEach-Object { & $from $_ } | Measure-Object -Minimum).Minimum }; [pscustomobject]@{ Title = $_.Title; Json = $j; From = $st } } | Sort-Object From)
    $out = @()
    for ($i = 0; $i -lt $fl.Count; $i++) {
        $f = $fl[$i]; $end = 100; if ($i + 1 -lt $fl.Count -and $fl[$i + 1].From -gt $f.From) { $end = $fl[$i + 1].From - 1 }
        $set = @{}; $cuts = @($f.From)
        foreach ($k in 'skills', 'inventory_slots', 'passives') {
            $a = @($f.Json[$k] | Where-Object { $_ }); $min = $f.From; if ($a.Count) { $min = [int]($a | ForEach-Object { & $from $_ } | Measure-Object -Minimum).Minimum }
            $set[$k] = @($a | ForEach-Object { $b = & $from $_; if ($b -eq $min) { $b = $f.From }; [pscustomobject]@{ X = $_; A = $b; B = (& $to $_) } }); $cuts += @($set[$k] | ForEach-Object { $_.A })
        }
        $cuts = @($cuts | Where-Object { $_ -ge $f.From -and $_ -le $end } | Sort-Object -Unique)
        for ($c = 0; $c -lt $cuts.Count; $c++) {
            $s0 = $cuts[$c]; $s1 = $end; if ($c + 1 -lt $cuts.Count) { $s1 = $cuts[$c + 1] - 1 }
            $n = @{}; foreach ($k in $f.Json.Keys) { $n[$k] = $f.Json[$k] }; foreach ($k in $set.Keys) { $n[$k] = @($set[$k] | Where-Object { $_.A -le $s0 -and $_.B -ge $s0 } | ForEach-Object { $_.X }) }
            $ti = $f.Title -replace '(?i)\s*\((level|lv\.?)\s*\d+\+?\)', '' -replace '(?i)\bCrossbow\b', '석궁' -replace '(?i)\bMinions?\b', '소환수' -replace '(?i)\bEarly Mapping\b', '맵 초반' -replace '(?i)\bMapping\b', '맵' -replace '(?i)^Early\b', '초반' -replace '(?i)^Mid\b', '중반' -replace '(?i)^Late\b', '후반'
            $out += [pscustomobject]@{ Title = "$ti · Lv $s0-$s1"; Json = $n }
        }
    }
    $out
}
$MaxSlotKo = @{ Offhand1 = 'Weapon 2'; Weapon2 = 'Weapon 1 Swap'; Offhand2 = 'Weapon 2 Swap'; Weapon3 = 'Weapon 1 Set 3'; Offhand3 = 'Weapon 2 Set 3' }
# Maxroll 장비 줄 다듬기: 사이트 안에서만 쓰는 표시를 빼고 한글로
function Convert-MaxLine([string]$t) {
    $t = ($t -replace '^\s*\d+\.\s+', '' -replace '\s*\(local\)', '').Trim()
    if ($t -match '^(Notes|Weapon Filters.*|local_\S+.*)$') { return '' }
    $m = @{ 'Required:' = '꼭 필요:'; 'Optional:' = '있으면 좋음:'; 'Pseudo +#% total Resistance' = '저항 합계 +#%'; 'Pseudo +#% total Elemental Resistance' = '원소 저항 합계 +#%'; 'Pseudo +# total Attributes' = '능력치 합계 +#'; 'Pseudo +# total maximum Life' = '생명력 합계 +#' }
    if ($m.ContainsKey($t)) { return $m[$t] }
    (Tr-Mod $t) -replace '\{\d\}', '#'
}
# 장비 설명의 꾸밈 표시(<b>{...}) 지우기
function Clean-PlannerText([string]$t) { (($t -replace '<[a-z]+(\([^)]*\))?>', '') -replace '[{}]', '').Trim() }
function Get-PlannerGroups {
    $groups = [ordered]@{}
    $ser = New-Object System.Web.Script.Serialization.JavaScriptSerializer; $ser.MaxJsonLength = [int]::MaxValue
    $seen = @{}
    foreach ($f in @(@($PlannerDir, (Join-Path $TargetsDir 'Maxroll')) | Where-Object { Test-Path -LiteralPath $_ } | ForEach-Object { Get-ChildItem -LiteralPath $_ -Filter '*.build' -File -ErrorAction SilentlyContinue } | Sort-Object LastWriteTime -Descending)) {
        try { $j = $ser.DeserializeObject([IO.File]::ReadAllText($f.FullName)) } catch { continue }
        $nm = [string]$j['name']; if (-not $nm) { $nm = $f.BaseName }
        $stageTitle, $guideName = Split-PlannerName $nm ([string]$j['link'])
        if ([string]$j['link'] -match 'maxroll\.gg') { if ($seen["$($j['link'])|$nm"]) { continue }; $seen["$($j['link'])|$nm"] = 1 }   # 같은 단계를 다시 받았으면 최신 것만
        $key = [string]$j['link']; if (-not $key) { $key = $guideName }
        if (-not $groups.Contains($key)) { $groups[$key] = @{ Names = @(); Files = @(); Link = [string]$j['link']; Author = [string]$j['author']; Asc = [string]$j['ascendancy'] } }
        $groups[$key].Names += $guideName
        $groups[$key].Files += [pscustomobject]@{ Title = $stageTitle; Json = $j }
    }
    $out = [ordered]@{}
    foreach ($k in $groups.Keys) {
        $g = $groups[$k]
        $short = ($g.Names | Sort-Object Length | Select-Object -First 1) -replace '[\s/]+$', ''
        if ($g.Author -and $g.Author -ne '작성자') { $short += " ($($g.Author))" }
        $nm = $PlannerPrefix + ($short -replace '[\\/:*?"<>|]', ' ')
        $out[$nm] = $g
    }
    $script:PlannerGroups = $out
    $out
}

function Get-PlannerStages($g) {
    $stages = @(); $files = $g.Files; $mx = $g.Link -match 'maxroll\.gg'; if ($mx) { $files = Split-MaxrollFiles $g.Files }
    foreach ($f in $files) {
        $j = $f.Json
        $skills = @()
        foreach ($s in @($j['skills'])) {
            if (-not $s) { continue }
            $sups = @(); foreach ($x in @($s['support_skills'])) { if ($x) { $sups += (Tr-Gem $x['id']) } }
            $nm = Tr-Gem $s['id']
            if (-not $mx -and $s['level_interval']) { $li = @($s['level_interval']); if ([int]$li[0] -gt 1) { $nm += " (Lv $($li[0])~)" } }
            $skills += [pscustomobject]@{ Active = $nm; Supports = $sups; Enabled = $true }
        }
        $items = @()
        foreach ($i in @($j['inventory_slots'])) {
            if (-not $i) { continue }
            $slot = [string]$i['inventory_id']; if ($mx -and $slot -match '^Trinket') { continue }
            if ($mx -and $MaxSlotKo.ContainsKey($slot)) { $slot = $MaxSlotKo[$slot] } elseif ($PlannerSlotKo.ContainsKey($slot)) { $slot = $PlannerSlotKo[$slot] } elseif ($slot -match '^(Flask|Charm)') { continue }
            $lines = @(([string]$i['additional_text']) -split "`n" | ForEach-Object { Clean-PlannerText $_ } | Where-Object { $_ -and $_ -notmatch '^(-{3,}|Stat Priority)$' })
            if ($mx) { $lines = @($lines | ForEach-Object { $q = 0 } { $q++; if ($q -eq 1) { $_ -replace '\s*\((Str|Dex|Int)[^)]*Base\)', '' } else { Convert-MaxLine $_ } } | Where-Object { $_ }) }
            if ($i['unique_name']) { $rar = 'UNIQUE'; $name = [string]$i['unique_name']; $base = ''; $modLines = $lines }
            else { $rar = 'RARE'; $name = ''; if ($lines.Count) { $name = $lines[0] }; $base = ''; $modLines = @($lines | Select-Object -Skip 1) }
            if (-not $modLines.Count -and $rar -ne 'UNIQUE') { $rar = 'NORMAL' }
            if (-not $mx -and $i['level_interval']) { $li = @($i['level_interval']); $base = "Lv $($li[0])~" }
            $mods = @($modLines | ForEach-Object { [pscustomobject]@{ Text = ($_ -replace '^\s*\d+\.\s*', '').Trim(); Tag = '' } })
            $items += [pscustomobject]@{ Slot = $slot; Item = [pscustomobject]@{ Rarity = $rar; Name = $name; Base = $base; Mods = $mods; Corrupted = $false } }
        }
        $pc = 0; $nodes = @(); $ws1 = @(); $ws2 = @(); $ws3 = @(); $miss = 0
        if ($j['passives']) {
            $pc = @($j['passives']).Count
            if ($script:Ko -and $script:Ko['passiveIds']) {
                foreach ($x in @($j['passives'])) {
                    if (-not $x) { continue }
                    $k = ([string]$x['id']).ToLower()
                    if ($script:Ko['passiveIds'].ContainsKey($k)) { $nid = [string]$script:Ko['passiveIds'][$k]; $nodes += $nid; if ([string]$x['weapon_set'] -eq '1') { $ws1 += $nid } elseif ([string]$x['weapon_set'] -eq '2') { $ws2 += $nid } elseif ([string]$x['weapon_set'] -eq '3') { $ws3 += $nid } } else { $miss++ }
                }
            }
        }
        $p = [pscustomobject]@{ Title = (Tr-Stage $f.Title); Range = (Parse-Range $f.Title); Skills = $skills; Items = $items; Nodes = $nodes; TreeVersion = ''; PlannerPassives = $pc; Class = ''; Ascend = [string]$j['ascendancy']; Sockets = @{}; WS1 = $ws1; WS2 = $ws2; WS3 = $ws3; Attr = @{}; Anoints = @(); Missing = $miss }
        $stages += $p
    }
    @($stages | Sort-Object { if ($_.Range) { $_.Range[0] } else { 999 } }, { if ($_.Range) { -$_.Range[1] } else { 0 } })
}

function Get-GuideData([string]$name) {
    $d = [ordered]@{ Name = $name; Stages = @(); Notes = ''; Intro = @(); Error = $null; Link = '' }
    if (-not $name) { return [pscustomobject]$d }
    $safe = ($name -replace '[\\/:*?"<>|]', ' ').Trim()   # 파일 이름에 못 쓰는 글자 정리
    $xmlPath = [IO.Path]::Combine($TargetsDir, "$safe.xml")
    $txtPath = [IO.Path]::Combine($TargetsDir, "$safe.가이드.txt")
    $pob = @()
    if ($name.StartsWith($PlannerPrefix)) {
        if (-not $script:PlannerGroups.Contains($name)) { [void](Get-PlannerGroups) }
        if ($script:PlannerGroups.Contains($name)) {
            $g = $script:PlannerGroups[$name]
            $pob = @(Get-PlannerStages $g); $d.Link = $g.Link
            $d.Intro += "$(if ($g.Link -match 'maxroll') { 'Maxroll 빌드' } else { '게임 빌드 플래너' }) 파일 $($g.Files.Count)개에서 읽었어요. 전직: $(Get-AscKo $g.Asc)"
        } else { $d.Error = '빌드 플래너 파일을 찾지 못했어요.' }
    }
    try {
        if ([IO.File]::Exists($xmlPath)) {
            [xml]$doc = [IO.File]::ReadAllText($xmlPath)
            $r = $doc.DocumentElement
            $itemsMap = @{}; foreach ($x in $r.SelectNodes('Items/Item')) { $itemsMap[$x.GetAttribute('id')] = $x.InnerText }
            $specs = @($r.SelectNodes('Tree/Spec'))
            $sks = @($r.SelectNodes('Skills/SkillSet')); if (-not $sks.Count) { $s0 = $r.SelectSingleNode('Skills'); if ($s0) { $sks = @($s0) } }
            $isets = @($r.SelectNodes('Items/ItemSet'))
            $n = [Math]::Max(1, [Math]::Max($specs.Count, [Math]::Max($sks.Count, $isets.Count)))
            for ($i = 0; $i -lt $n; $i++) {
                $sp = $null; if ($specs.Count) { $sp = $specs[[Math]::Min($i, $specs.Count - 1)] }
                $sk = $null; if ($sks.Count) { $sk = $sks[[Math]::Min($i, $sks.Count - 1)] }
                $is = $null; if ($isets.Count) { $is = $isets[[Math]::Min($i, $isets.Count - 1)] }
                $title = ''
                foreach ($c in @($sp, $sk, $is)) { if ($c) { $tt = $c.GetAttribute('title'); if ($tt -and $tt -ne 'Default' -and -not $title) { $title = $tt } } }
                $items = @(); $anoint = @()
                if ($is) {
                    foreach ($sl in $is.SelectNodes('Slot')) {
                        $id = $sl.GetAttribute('itemId')
                        if ($id -and $id -ne '0' -and $itemsMap.ContainsKey($id)) {
                            $items += [pscustomobject]@{ Slot = $sl.GetAttribute('name'); Item = (Parse-PobItem $itemsMap[$id]) }
                            if ($sl.GetAttribute('name') -eq 'Amulet') { foreach ($am in [regex]::Matches($itemsMap[$id], 'Allocates ([^\r\n{}]+)')) { $anoint += $am.Groups[1].Value.Trim() } }
                        }
                    }
                }
                $nodes = @(); $ver = ''; $sock = @{}; $ws1 = @(); $ws2 = @(); $ws3 = @(); $attr = @{}
                if ($sp) {
                    $ver = $sp.GetAttribute('treeVersion'); $nodes = @($sp.GetAttribute('nodes') -split ',' | Where-Object { $_ })
                    foreach ($so in $sp.SelectNodes('Sockets/Socket')) { $iid = $so.GetAttribute('itemId'); if ($iid -and $iid -ne '0' -and $itemsMap.ContainsKey($iid)) { $sock[$so.GetAttribute('nodeId')] = (Parse-PobItem $itemsMap[$iid]) } }
                    $w = $sp.SelectSingleNode('WeaponSet1'); if ($w) { $ws1 = @($w.GetAttribute('nodes') -split ',' | Where-Object { $_ }) }
                    $w = $sp.SelectSingleNode('WeaponSet2'); if ($w) { $ws2 = @($w.GetAttribute('nodes') -split ',' | Where-Object { $_ }) }
                    $w = $sp.SelectSingleNode('WeaponSet3'); if ($w) { $ws3 = @($w.GetAttribute('nodes') -split ',' | Where-Object { $_ }) }
                    $ao = $sp.SelectSingleNode('Overrides/AttributeOverride'); if ($ao) { foreach ($ak in 'str', 'dex', 'int') { foreach ($x in ($ao.GetAttribute("$($ak)Nodes") -split ',')) { if ($x) { $attr[$x] = $ak } } } }
                }
                $bd = $r.SelectSingleNode('Build'); $cls = ''; $asc = ''; if ($bd) { $cls = $bd.GetAttribute('className'); $asc = $bd.GetAttribute('ascendClassName') }
                $pob += [pscustomobject]@{ Title = $title; Range = (Parse-Range $title); Skills = @(Read-SkillGroups $sk); Items = $items; Nodes = $nodes; TreeVersion = $ver; Class = $cls; Ascend = $asc; Sockets = $sock; WS1 = $ws1; WS2 = $ws2; WS3 = $ws3; Attr = $attr; Anoints = $anoint }
            }
            $nt = $r.SelectSingleNode('Notes')
            if ($nt) { $d.Notes = (($nt.InnerText -replace '\^x[0-9A-Fa-f]{6}', '') -replace '\^\d', '').Trim() }
        }
    } catch { $d.Error = "POB 빌드를 읽지 못했어요: $($_.Exception.Message)" }

    $txt = @()
    if ([IO.File]::Exists($txtPath)) {
        $cur = $null
        foreach ($l in ([IO.File]::ReadAllLines($txtPath, [Text.Encoding]::UTF8))) {
            if ($l -match '^\s*##\s*(.+)$') {
                $cur = [pscustomobject]@{ Title = $Matches[1].Trim(); Range = (Parse-Range $Matches[1]); Lines = (New-Object Collections.ArrayList) }
                $txt += $cur
            } elseif ($cur) { if ($l.Trim()) { [void]$cur.Lines.Add($l.TrimEnd()) } }
            elseif ($l.Trim() -and $l -notmatch '^\s*#') { $d.Intro += $l.Trim() }
        }
    }

    # 단계 합치기: 가이드 메모 단계가 있으면 그것을 기준으로, POB 단계를 레벨 구간/순서로 짝지음
    $stages = @()
    if ($txt.Count) {
        for ($i = 0; $i -lt $txt.Count; $i++) {
            $t = $txt[$i]; $match = $null
            if ($pob.Count -eq 1) { $match = $pob[0] }
            elseif ($pob.Count -gt 1) {
                if ($t.Range) { $match = $pob | Where-Object { $_.Range -and $_.Range[0] -le $t.Range[1] -and $_.Range[1] -ge $t.Range[0] } | Select-Object -Last 1 }
                if (-not $match) { $match = $pob[[Math]::Min($i, $pob.Count - 1)] }
            }
            $stages += [pscustomobject]@{ Title = $t.Title; Range = $t.Range; Lines = $t.Lines; Pob = $match }
        }
    } else {
        foreach ($p in $pob) { $tt = $p.Title; if (-not $tt) { $tt = '빌드' }; $stages += [pscustomobject]@{ Title = $tt; Range = $p.Range; Lines = @(); Pob = $p } }
    }
    $d.Stages = $stages
    [pscustomobject]$d
}

# ---------------- 빌드 가져오기: POB 코드 / pobb.in·pastebin·poe2db 주소 / poe.ninja(복사한 코드) → 목표빌드\<이름>.xml
$script:ImportMsg = $null; $script:ImportOpen = $false
function ConvertFrom-PobCode([string]$code) {
    $c = ($code -replace '\s', '').Replace('-', '+').Replace('_', '/')
    switch ($c.Length % 4) { 2 { $c += '==' } 3 { $c += '=' } }
    $bytes = [Convert]::FromBase64String($c)
    $ms = New-Object IO.MemoryStream(, $bytes)
    if ($bytes.Length -gt 2 -and $bytes[0] -eq 0x78) { [void]$ms.ReadByte(); [void]$ms.ReadByte() }   # zlib 머리 2바이트
    $ds = New-Object IO.Compression.DeflateStream($ms, [IO.Compression.CompressionMode]::Decompress)
    $sr = New-Object IO.StreamReader($ds, [Text.Encoding]::UTF8)
    try { $sr.ReadToEnd() } finally { $sr.Dispose() }
}
function Get-PobAutoName([xml]$x) {
    $b = $x.PathOfBuilding2.Build; if (-not $b) { $b = $x.PathOfBuilding.Build }
    $cls = [string]$b.ascendClassName; if (-not $cls -or $cls -eq 'None') { $cls = [string]$b.className }
    $main = ''
    try {
        $skills = @($x.SelectNodes('//Skills//Skill'))
        $mi = [int]$b.mainSocketGroup - 1
        if ($mi -ge 0 -and $mi -lt $skills.Count) {
            $g = @($skills[$mi].Gem | Where-Object { $_.nameSpec -and $_.skillId -notmatch '^Support' -and $_.gemId -notmatch 'Support' })
            if ($g.Count) { $main = Tr ([string]$g[0].nameSpec) }
        }
    } catch {}
    $n = (Tr $cls); if ($main) { $n = "$n · $main" }
    if ($b.level) { $n += " (Lv $($b.level))" }
    $n
}
function Import-Build([string]$text, [string]$fromClip = '') {
    $text = ([string]$text).Trim(); $name = ''; $code = ''; $src = ''
    try {
        if ($text -match '^https?://(?:www\.)?pobb\.in/(?:u/[^/\s]+/)?([\w-]+)') {
            $src = 'pobb.in'; $code = (Invoke-WebRequest -Uri "https://pobb.in/$($Matches[1])/raw" -UseBasicParsing -TimeoutSec 20).Content
        } elseif ($text -match '^https?://(?:www\.)?poe2db\.tw/pob/([\w-]+)') {
            $src = 'poe2db'; $rs = Invoke-WebRequest -Uri "https://poe2db.tw/pob/$($Matches[1])/raw" -UseBasicParsing -TimeoutSec 20 -UserAgent 'Mozilla/5.0 POEEUNE'; $code = [Text.Encoding]::UTF8.GetString($rs.RawContentStream.ToArray())
        } elseif ($text -match '^https?://(?:www\.)?pastebin\.com/(?:raw/)?(\w+)') {
            $src = 'pastebin'; $code = (Invoke-WebRequest -Uri "https://pastebin.com/raw/$($Matches[1])" -UseBasicParsing -TimeoutSec 20).Content
        } elseif ($text -match '^https?://(?:www\.)?poe\.ninja/') {
            # poe.ninja는 프로그램이 직접 데이터를 받는 걸 막아 둬서, 페이지에서 복사한 코드를 씀
            if ($text -match '/character/[^/]+/([^/?#]+)') { $name = [Uri]::UnescapeDataString($Matches[1]) }
            if ($fromClip -and $fromClip -notmatch '^https?://') { $code = $fromClip; $src = 'poe.ninja' }
            else { throw 'NINJA' }
        } elseif ($text -match '^https?://(?:www\.)?maxroll\.gg/') {
            $final = Import-Maxroll $text
            $script:Cfg.Target = $final; $script:Cfg.TreeView = ''; $script:StageOverride = -1; $script:Guide = Get-GuideData $final
            $script:ImportMsg = @{ Ok = $true; Text = "Maxroll 빌드를 추가하고 골랐어요: $($final.Substring($PlannerPrefix.Length)) · 레벨별 $($script:Guide.Stages.Count)단계" }; $script:ImportOpen = $false
            return
        } elseif ($text -match '^https?://') {
            throw '아직 이 사이트 주소는 못 읽어요. 그 페이지의 Path of Building 코드 복사 버튼으로 코드를 복사해서 붙여 넣어 주세요.'
        } else { $code = $text }
        if (-not $code -or ($code -replace '\s', '').Length -lt 100) { throw 'POB 코드나 빌드 주소가 아니에요.' }
        $xmlText = ConvertFrom-PobCode $code
        if ($xmlText -notmatch '<PathOfBuilding') { throw 'POB 코드를 풀었는데 빌드 내용이 없어요.' }
        [xml]$x = $xmlText
        if (-not $name) { $name = Get-PobAutoName $x } else { $name = "$name · " + (Get-PobAutoName $x) }
        $safe = ($name -replace '[\\/:*?"<>|]', ' ' -replace '\s+', ' ').Trim()
        if ($safe.Length -gt 80) { $safe = $safe.Substring(0, 80).Trim() }
        $final = $safe; $k = 2
        while ([IO.File]::Exists([IO.Path]::Combine($TargetsDir, "$final.xml"))) {
            if ([IO.File]::ReadAllText([IO.Path]::Combine($TargetsDir, "$final.xml"), [Text.Encoding]::UTF8) -eq $xmlText) { break }   # 같은 빌드면 덮어씀
            $final = "$safe ($k)"; $k++
        }
        [IO.File]::WriteAllText([IO.Path]::Combine($TargetsDir, "$final.xml"), $xmlText, (New-Object Text.UTF8Encoding($false)))
        $script:Cfg.Target = $final; $script:Cfg.TreeView = ''; $script:StageOverride = -1
        $script:Guide = Get-GuideData $final
        $via = ''; if ($src) { $via = " ($src)" }
        $script:ImportMsg = @{ Ok = $true; Text = "빌드를 추가하고 골랐어요: $final$via" }; $script:ImportOpen = $false
    } catch {
        $m = $_.Exception.Message
        if ($m -eq 'NINJA') { $m = 'poe.ninja는 프로그램이 직접 읽는 걸 막아 둬서, 캐릭터 페이지의 "Import Code for Path of Building" 칸 옆 복사 버튼을 누른 뒤 [클립보드에서 가져오기]를 눌러 주세요.' }
        elseif ($m -match 'Base-64|base64|invalid') { $m = 'POB 코드가 잘렸거나 올바르지 않아요. 다시 복사해 주세요.' }
        $script:ImportMsg = @{ Ok = $false; Text = $m }
    }
}

# ---------------- 빌드자료.zip: 젬 그림(작은 jpg) + index.json(젬 이름 → 그림, 고유 아이템 번호 → 이름, 옵션 번호 → 한글)
$script:BD = $null; $script:BDZip = $null; $script:GemImg = @{}
function Load-BuildData {
    if ($script:BD) { return $true }
    try {
        Add-Type -AssemblyName System.IO.Compression
        $ms = New-Object IO.MemoryStream(, [IO.File]::ReadAllBytes((Join-Path $PanelDir '빌드자료.zip')))
        $script:BDZip = New-Object IO.Compression.ZipArchive($ms, [IO.Compression.ZipArchiveMode]::Read)
        $sr = New-Object IO.StreamReader($script:BDZip.GetEntry('index.json').Open(), [Text.Encoding]::UTF8)
        $ser = New-Object System.Web.Script.Serialization.JavaScriptSerializer; $ser.MaxJsonLength = [int]::MaxValue
        try { $script:BD = $ser.DeserializeObject($sr.ReadToEnd()) } finally { $sr.Dispose() }
        return $true
    } catch { return $false }
}
# 젬 이름 → <img>에 넣을 그림 (없으면 빈 글)
function Get-GemImg([string]$name) {
    $n = ($name -replace ' \(Lv \d+~\)$', '').Trim()
    if ($n -match '^(반려수|Companion)\b') { $n = '반려수 (길들인 야수)' }
    if ($script:GemImg.ContainsKey($n)) { return $script:GemImg[$n] }
    $r = ''
    if (Load-BuildData) {
        try {
            $g = $script:BD['gem']; $k = ''
            if ($g.ContainsKey($n)) { $k = $n } else { $b = $n -replace '\s+(I|II|III|IV|V)$', ''; foreach ($x in $b, "$b I", "$b II") { if ($g.ContainsKey($x)) { $k = $x; break } } }
            if ($k) {
                $st = $script:BDZip.GetEntry("$($g[$k]).jpg").Open(); $ms = New-Object IO.MemoryStream
                try { $st.CopyTo($ms) } finally { $st.Dispose() }
                $r = 'data:image/jpeg;base64,' + [Convert]::ToBase64String($ms.ToArray())
            }
        } catch {}
    }
    $script:GemImg[$n] = $r
    $r
}
# 젬에 마우스를 대면 보이는 설명 (게임 데이터의 공식 한국어 설명 → 없으면 빌드자료의 전직 스킬 설명)
function Get-GemTip([string]$name) {
    $n = ($name -replace ' \(Lv \d+~\)$', '').Trim(); if (-not $n) { return '' }
    $g = $null
    if ($script:Ko -and $script:Ko.ContainsKey('gems') -and $script:Ko['gems'].ContainsKey($n)) { $g = @($script:Ko['gems'][$n]) }
    elseif ((Load-BuildData) -and $script:BD.ContainsKey('gd') -and $script:BD['gd'].ContainsKey($n)) { $g = @($script:BD['gd'][$n]) }
    elseif ($n -match '^기본 공격') { $g = @('', '무기를 들면 젬 없이 처음부터 쓸 수 있는 기본 공격이에요.', '기본 스킬') }
    else { $kn = ($n -replace ' \([^)]*\)$', ''); if ($script:Ko -and $script:Ko.ContainsKey('kw') -and $script:Ko['kw'].ContainsKey($kn)) { $g = @('', [string]$script:Ko['kw'][$kn], '스킬') } }
    if (-not $g) { return '' }
    $tg = [string]$g[0]; $kind = '스킬 젬'
    if ($tg -match '(^| · )보조( · |$)') { $kind = '보조 젬'; $tg = (($tg -replace '(^| · )보조(?= · |$)', '') -replace '^ · ', '') }
    if ($g.Count -gt 2 -and $g[2]) { $kind = [string]$g[2] }
    $sub = $kind; if ($tg) { $sub += " · $tg" }
    $h = "<b>$(Esc $n)</b><div class=""tk"">$(Esc $sub)</div>$(Esc ([string]$g[1]))"
    ' data-tip="' + ((($h -replace '&', '&amp;') -replace '"', '&quot;' -replace '<', '&lt;') -replace '>', '&gt;') + '"'
}
# 장비 옵션 글: 거래소에서 검색할 때 쓰는 이름 그대로 (거래소 목록에 없는 줄은 게임 글)
function Tr-GearMod([string]$line) {
    if (-not $line) { return $line }
    if ($line.IndexOf("`n") -lt 0) { $k = Tr-TradeStat $line.Trim(); if ($k) { return $k } }
    Tr-Mod $line
}
function Gem-Html([string]$name, [string]$cls) {
    $im = Get-GemImg $name
    if ($im) { "<img class=""$cls"" src=""$im"" alt="""">" } else { "<span class=""$cls noimg"">$(Esc $name.Substring(0, [Math]::Min(1, $name.Length)))</span>" }
}

# ---------------- 전직: 빌드자료.zip 안의 asc.json (전직마다 한글 이름·노드 위치·효과·연결) + 그림 a9xxx.jpg / bg_xxx.jpg
$script:AscD = $null; $script:AscIx = $null; $script:AscPics = @{}; $script:AscPar = @{}; $script:AscPlan = $null; $script:AscPh = ''
function Get-AscData {
    if ($null -eq $script:AscD) {
        $script:AscD = @{}; $script:AscIx = @{}
        if (Load-BuildData) {
            try {
                $e = $script:BDZip.GetEntry('asc.json')
                if ($e) {
                    $sr = New-Object IO.StreamReader($e.Open(), [Text.Encoding]::UTF8); $ser = New-Object System.Web.Script.Serialization.JavaScriptSerializer; $ser.MaxJsonLength = [int]::MaxValue
                    try { $script:AscD = $ser.DeserializeObject($sr.ReadToEnd()) } finally { $sr.Dispose() }
                    foreach ($k in $script:AscD.Keys) { foreach ($n in $script:AscD[$k]['nodes'].Keys) { if ($script:AscIx.ContainsKey($n)) { $script:AscIx[$n] += $k } else { $script:AscIx[$n] = @($k) } } }
                }
            } catch { $script:AscD = @{}; $script:AscIx = @{} }
        }
    }
    $script:AscD
}
# 전직 표기(Duelist1, Spirit Walker, spirit-walker) → 자료 이름표(duelist1)
function Find-AscId([string]$asc) {
    if (-not $asc) { return '' }
    $d = Get-AscData; $a = $asc.ToLower()
    if ($d.ContainsKey($a)) { return $a }
    $a = $a -replace '[-_]', ' '
    foreach ($k in $d.Keys) { if (([string]$d[$k]['en']).ToLower() -eq $a -or [string]$d[$k]['ko'] -eq $asc) { return $k } }
    ''
}
function Get-AscPic([string]$n) {
    if ($script:AscPics.ContainsKey($n)) { return $script:AscPics[$n] }
    $r = ''
    if (Load-BuildData) {
        try {
            $e = $script:BDZip.GetEntry("$n.jpg")
            if ($e) { $st = $e.Open(); $ms = New-Object IO.MemoryStream; try { $st.CopyTo($ms) } finally { $st.Dispose() }; $r = 'data:image/jpeg;base64,' + [Convert]::ToBase64String($ms.ToArray()) }
        } catch {}
    }
    $script:AscPics[$n] = $r
    $r
}
# 시작점에서 뻗어 나가는 순서: 노드 → 바로 앞 노드
function Get-AscParents([string]$aid) {
    if ($script:AscPar.ContainsKey($aid)) { return $script:AscPar[$aid] }
    $a = (Get-AscData)[$aid]; $par = @{}; $seen = @{ ([string]$a['start']) = 1 }; $q = New-Object Collections.Queue; $q.Enqueue([string]$a['start'])
    while ($q.Count) {
        $c = $q.Dequeue()
        foreach ($e in $a['edges']) { $o = ''; if ($e[0] -eq $c) { $o = [string]$e[1] } elseif ($e[1] -eq $c) { $o = [string]$e[0] }; if ($o -and -not $seen.ContainsKey($o)) { $seen[$o] = 1; $par[$o] = $c; $q.Enqueue($o) } }
    }
    $script:AscPar[$aid] = $par
    $par
}
# 빌드의 단계들 → 전직 배치. 앞 단계에 노드가 더해지기만 하면 한 배치, 빠지는 노드가 있으면 '다시 찍기'라서 새 배치
function Get-AscPlan($g) {
    if (-not $g -or -not $g.Stages.Count) { return $null }
    if ($script:AscPlan -and [object]::ReferenceEquals($script:AscPlan.G, $g)) { return $script:AscPlan }
    $d = Get-AscData; $cnt = @{}; $name = ''; $planner = $false
    foreach ($st in $g.Stages) {
        if (-not $st.Pob) { continue }
        if ($st.Pob.Ascend) { $name = [string]$st.Pob.Ascend }; if ($st.Pob.PSObject.Properties['PlannerPassives']) { $planner = $true }
        foreach ($n in $st.Pob.Nodes) { if ($script:AscIx.ContainsKey([string]$n)) { foreach ($k in $script:AscIx[[string]$n]) { $cnt[$k] = 1 + $cnt[$k] } } }
    }
    $aid = Find-AscId $name
    if ($cnt.Count) { $top = ($cnt.Values | Measure-Object -Maximum).Maximum; if (-not $aid -or $cnt[$aid] -lt $top) { $aid = @($cnt.Keys | Where-Object { $cnt[$_] -eq $top } | Sort-Object)[0] } }
    $plan = [pscustomobject]@{ G = $g; Id = $aid; Ko = ''; Class = ''; Phases = @(); Ord = @(); Pos = @{}; Ordered = ($planner -and $g.Stages.Count -gt 1) }
    if ($aid) {
        $a = $d[$aid]; $nd = $a['nodes']; $par = Get-AscParents $aid; $plan.Ko = [string]$a['ko']
        $c = ($aid -replace '\d.*$', ''); $c = $c.Substring(0, 1).ToUpper() + $c.Substring(1); $plan.Class = $(if ($ClassKoFallback.ContainsKey($c)) { $ClassKoFallback[$c] } else { $c })
        $ph = @()
        $ord = New-Object Collections.ArrayList; for ($i = 0; $i -lt $g.Stages.Count; $i++) { $t = [string]$g.Stages[$i].Title; $at = -1; if ($t -match '^(.+?)\s*초반$') { $b0 = $Matches[1]; for ($q = 0; $q -lt $ord.Count; $q++) { if ([string]$g.Stages[$ord[$q]].Title -eq $b0) { $at = $q; break } } }; if ($at -ge 0) { $ord.Insert($at, $i) } else { [void]$ord.Add($i) } }
        $plan.Ord = @($ord); for ($i = 0; $i -lt $plan.Ord.Count; $i++) { $plan.Pos[$plan.Ord[$i]] = $i }
        for ($i = 0; $i -lt $plan.Ord.Count; $i++) {
            $p = $g.Stages[$plan.Ord[$i]].Pob; if (-not $p) { continue }
            $ids = @($p.Nodes | ForEach-Object { [string]$_ } | Where-Object { $nd.ContainsKey($_) } | Select-Object -Unique); if (-not $ids.Count) { continue }
            $l = $null; if ($ph.Count) { $l = $ph[-1] }
            if ($l -and -not @($l.Ids | Where-Object { $ids -notcontains $_ }).Count) { foreach ($x in $ids) { if ($l.Ids -notcontains $x) { $l.Ids += $x; $l.At[$x] = $i } }; $l.To = $i }
            elseif ($l -and -not @($ids | Where-Object { $l.Ids -notcontains $_ }).Count) { $l.To = $i }
            else { $at = @{}; foreach ($x in $ids) { $at[$x] = $i }; $ph += [pscustomobject]@{ Ids = $ids; At = $at; From = $i; To = $i; Steps = @(); Points = 0; Aid = $aid } }
        }
        foreach ($f in $ph) {
            # 주요 노드마다 그 앞의 작은 노드를 먼저 → 2포인트씩 묶어서 1~4차
            $list = New-Object Collections.ArrayList
            $want = @($f.Ids | Where-Object { $nd[$_]['t'] -eq 1 }) + @($f.Ids | Where-Object { $nd[$_]['t'] -ne 1 })
            foreach ($x in $want) { $chain = @(); $c = $x; while ($c -and $f.Ids -contains $c -and -not $list.Contains($c)) { $chain = @($c) + $chain; $c = $par[$c] }; foreach ($y in $chain) { [void]$list.Add($y) } }
            $steps = @(); $of = @{}
            foreach ($x in $list) {
                if ($nd[$x]['f']) { $k = $par[$x]; if ($of.ContainsKey($k)) { $of[$k].Free += $x; $of[$x] = $of[$k] }; continue }
                if (-not $steps.Count -or $steps[-1].Nodes.Count -ge 2) { $steps += [pscustomobject]@{ No = $steps.Count + 1; Nodes = @(); Free = @(); At = 0 } }
                $steps[-1].Nodes += $x; $steps[-1].At = [Math]::Max($steps[-1].At, $f.At[$x]); $of[$x] = $steps[-1]; $f.Points++
            }
            $f.Steps = $steps
        }
        $plan.Phases = $ph
    }
    $script:AscPlan = $plan
    $plan
}
function Get-AscPhaseIndex($plan, [int]$si) { $r = 0; for ($i = 0; $i -lt $plan.Phases.Count; $i++) { if ($plan.Phases[$i].From -le $si) { $r = $i } }; $r }
function Get-AscNodeName($a, [string]$id) { [string]$a['nodes'][$id]['n'] }
$AscWhen = @(
    @('2막 · 세케마의 시련', '배반자의 통로에서 발바라를 잡고 <b>발바라의 바리야</b>를 받아 세케마의 시련을 깨면 전직을 고르고 2포인트를 받아요.'),
    @('3막 · 혼돈의 시련', '<b>키메랄 새겨진 결전</b>(3막 퀘스트 아이템)으로 혼돈의 시련을 깨면 2포인트를 더 받아요.'),
    @('캠페인 끝 무렵 ~ 지도 초반', '레벨 60 이상 <b>진 바리야</b>(시련 3개)로 세케마의 시련, 또는 레벨 65 이상 <b>새겨진 결전</b>(시련 10개)으로 혼돈의 시련. 둘 중 하나만 깨면 돼요.'),
    @('엔드게임', '레벨 75 이상 <b>진 바리야</b>(시련 4개)로 마지막 보스 시간의 자로크까지, 또는 혼돈의 시련 10개를 깨고 <b>비겁한·치명적인·승리의 운명</b> 3개로 시련의 대가까지 잡아야 해요.')
)
function Get-StageWhen($g, [int]$i) { $st = $g.Stages[$script:AscPlan.Ord[$i]]; if ($st.Range) { "Lv $($st.Range[0])~$($st.Range[1])" } else { [string]$st.Title } }
# 빌드 파일에 안 적힌 선택지 중 가이드에서 확인한 것: '빌드 주소 끝|노드' → 게임에 나오는 번호
$AscPick = @{ 'cyclone-duelist-build-leveling-starter|635' = 1; 'prozureofficial-4985/Prozuuuuu|30726' = 1 }
function Get-AscPick([string]$id) { $l = [string]$script:Guide.Link; foreach ($k in $AscPick.Keys) { $w = $k -split '\|'; if ($w[1] -eq $id -and $l -like "*$($w[0])*") { return [int]$AscPick[$k] } }; 0 }
function Get-AscShown($plan, [int]$si) {
    $k = "$($script:Cfg.Target)|$si|"; $r = Get-AscPhaseIndex $plan $plan.Pos[$si]
    if ($script:AscPh.StartsWith($k)) { $r = [Math]::Min([int]$script:AscPh.Substring($k.Length), $plan.Phases.Count - 1) }
    $r
}
function Render-AscSvg($a, $f, [int]$si, [switch]$Full) {
    $nd = $a['nodes']; $inv = [Globalization.CultureInfo]::InvariantCulture; $of = @{}; foreach ($s in $f.Steps) { foreach ($x in @($s.Nodes) + @($s.Free)) { $of[$x] = $s } }
    $seq = @{}; foreach ($s in $f.Steps) { $q = 0; foreach ($x in $s.Nodes) { $q++; $seq[$x] = "$($s.No)-$q"; foreach ($y in $s.Free) { if ((Get-AscParents $f.Aid)[$y] -eq $x) { $q++; $seq[$y] = "$($s.No)-$q" } } } }
    # 같은 자리에 겹친 노드(고른 갈래에 따라 바뀌는 칸)는 하나만 그림: 찍은 것 → 효과 글이 있는 것
    $show = @(); foreach ($id in @($nd.Keys | Sort-Object { if ($of.ContainsKey($_)) { 0 } elseif ([string]$nd[$_]['n'] -match '^군벌:') { 1 } else { 2 } })) { $n = $nd[$id]; $hit = $false; foreach ($o in $show) { if ([Math]::Abs($nd[$o]['x'] - $n['x']) -lt 30 -and [Math]::Abs($nd[$o]['y'] - $n['y']) -lt 30) { $hit = $true; break } }; if (-not $hit) { $show += $id } }
    $xs = @($show | ForEach-Object { $nd[$_]['x'] }) + $a['sx']; $ys = @($show | ForEach-Object { $nd[$_]['y'] }) + $a['sy']
    $x0 = ($xs | Measure-Object -Minimum).Minimum - 330; $x1 = ($xs | Measure-Object -Maximum).Maximum + 330; $y0 = ($ys | Measure-Object -Minimum).Minimum - 190; $y1 = ($ys | Measure-Object -Maximum).Maximum + 260
    $w = $x1 - $x0; $h = $y1 - $y0; if ($w -lt 2300) { $x0 -= (2300 - $w) / 2; $w = 2300 }
    $o = New-Object Text.StringBuilder; $tips = New-Object Text.StringBuilder
    if ($Full) { [void]$o.Append('<div id="ascov"><svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" viewBox="0 0 3000 3000" width="100%" height="100%"><defs><clipPath id="kbg"><circle cx="1500" cy="1500" r="1385"/></clipPath>') }
    else { [void]$o.Append("<div class=""ascb"" style=""max-width:calc((100vh - 500px) * $(([Math]::Round($w / $h, 3)).ToString($inv)))""><div class=""ascw"" style=""padding-bottom:$(([Math]::Round(100 * $h / $w, 2)).ToString($inv))%""><svg xmlns=""http://www.w3.org/2000/svg"" xmlns:xlink=""http://www.w3.org/1999/xlink"" viewBox=""$([int]$x0) $([int]$y0) $([int]$w) $([int]$h)""><defs>") }
    foreach ($id in $show) { $n = $nd[$id]; $r = $(if ($n['t'] -eq 1) { 96 } else { 60 }); [void]$o.Append("<clipPath id=""k$id""><circle cx=""$($n['x'])"" cy=""$($n['y'])"" r=""$r""/></clipPath>") }
    [void]$o.Append('</defs>')
    $bg = Get-AscPic ([string]$a['pic'])
    if ($Full) { [void]$o.Append("<circle cx=""1500"" cy=""1500"" r=""1385"" fill=""#0b0907""/>$(if ($bg) { "<image x='0' y='0' width='3000' height='3000' opacity='0.72' clip-path='url(#kbg)' xlink:href='$bg'/>" })<circle cx=""1500"" cy=""1500"" r=""1385"" fill=""none"" stroke=""#8a7548"" stroke-width=""16""/>") }
    elseif ($bg) { [void]$o.Append("<image x=""0"" y=""0"" width=""3000"" height=""3000"" opacity=""0.42"" xlink:href=""$bg""/>") }
    $st = [string]$a['start']
    foreach ($pass in 0, 1) {
        foreach ($e in $a['edges']) {
            $on = ($of.ContainsKey([string]$e[0]) -or $e[0] -eq $st) -and ($of.ContainsKey([string]$e[1]) -or $e[1] -eq $st)
            if ([int]$on -ne $pass) { continue }
            $vis = ($e[0] -eq $st -or $show -contains $e[0]) -and ($e[1] -eq $st -or $show -contains $e[1]); if (-not $vis) { continue }
            [void]$o.Append("<path d=""$($e[2])"" fill=""none"" stroke=""$(if ($on) { '#ffc861' } else { '#6b6257' })"" stroke-width=""$(if ($on) { 22 } else { 10 })""/>")
        }
    }
    [void]$o.Append("<circle cx=""$($a['sx'])"" cy=""$($a['sy'])"" r=""46"" fill=""#7fd7ff""/><text x=""$($a['sx'])"" y=""$($a['sy'] + 120)"" class=""al s"">시작</text>")
    $tx = ''
    foreach ($id in @($show | Sort-Object { [int]$of.ContainsKey($_) })) {
        $n = $nd[$id]; $r = $(if ($n['t'] -eq 1) { 96 } else { 60 }); $on = $of.ContainsKey($id); $now = $on -and $of[$id].At -le $si
        $tip = [string]$n['n'] + "`n" + ((@($n['s']) + @($n['c'] | Where-Object { $_ } | ForEach-Object { "· 선택: $_" })) -join "`n")
        $pk = Get-AscPick $id; if ($on -and $pk) { $tip += "`n★ $($pk)번을 고르세요" }
        if ($Full) { $th = "<b>$(Esc ([string]$n['n']))</b>$(if ($on) { " <span style='color:#ffd27a'>· $($of[$id].No)차 전직 때 찍기</span>" })<br>" + ((@($tip -split "`n" | Select-Object -Skip 1) | ForEach-Object { Esc $_ }) -join '<br>'); [void]$tips.Append("[$($n['x'] - 1500),$($n['y'] - 1500),$r,""$($th -replace '\\', '' -replace '"', "'")""],") }
        $im = Get-AscPic "a$($n['i'])"
        [void]$o.Append("<g><title>$(Esc $tip)</title><circle cx=""$($n['x'])"" cy=""$($n['y'])"" r=""$r"" fill=""#15120f""/>")
        if ($im) { [void]$o.Append("<image x=""$($n['x'] - $r)"" y=""$($n['y'] - $r)"" width=""$(2 * $r)"" height=""$(2 * $r)"" clip-path=""url(#k$id)"" opacity=""$(if ($on) { '1' } elseif ($Full) { '0.6' } else { '0.38' })"" xlink:href=""$im""/>") }
        [void]$o.Append("<circle cx=""$($n['x'])"" cy=""$($n['y'])"" r=""$r"" fill=""none"" stroke=""$(if ($now) { '#ffc861' } elseif ($on) { '#8fb4ff' } else { '#6b6257' })"" stroke-width=""$(if ($on) { 18 } else { 9 })""/></g>")
        if ($on) { $bx = $n['x'] + [int]($r * 0.85); $by = $n['y'] - [int]($r * 0.85); $tx += "<rect x=""$($bx - 68)"" y=""$($by - 42)"" width=""136"" height=""84"" rx=""42"" ry=""42"" fill=""$(if ($now) { '#ffc861' } else { '#8fb4ff' })"" stroke=""#15120f"" stroke-width=""8""/><text x=""$bx"" y=""$($by + 23)"" class=""ab"">$($seq[$id])</text>" }
    }
    # 이름: 찍은 주요 노드 → 찍은 작은 노드 → 나머지 순서로 자리를 잡고, 겹치면 노드 위쪽, 그래도 겹치면 생략 (마우스를 올리면 보임)
    $lb = ''; $used = New-Object Collections.ArrayList
    foreach ($id in @($show | Sort-Object { if ($of.ContainsKey($_)) { if ($nd[$_]['t'] -eq 1) { 0 } else { 1 } } else { 2 } }, { $nd[$_]['y'] })) {
        $n = $nd[$id]; $on = $of.ContainsKey($id); if (-not $on -and ($n['t'] -ne 1 -or $n['f'] -or [string]$n['n'] -match '^군벌:')) { continue }
        $r = $(if ($n['t'] -eq 1) { 96 } else { 60 }); $hw = 0; foreach ($ch in ([string]$n['n']).ToCharArray()) { $hw += $(if ($ch -match '[가-힣]') { 29 } else { 14 }) }
        foreach ($ly in ($n['y'] + $r + 66), ($n['y'] - $r - 24)) {
            $hit = $false; foreach ($u in $used) { if ([Math]::Abs($u[1] - $ly) -lt 64 -and [Math]::Abs($u[0] - $n['x']) -lt $u[2] + $hw + 10) { $hit = $true; break } }
            if ($hit) { continue }
            [void]$used.Add(@($n['x'], $ly, $hw)); $lc = $(if ($on) { 'al on' } else { 'al' }); $lt = " x=""$($n['x'])"" y=""$ly"">$(Esc ([string]$n['n']))</text>"; $lb += "<text class=""$lc o""$lt<text class=""$lc""$lt"; break
        }
    }
    if ($Full) {
        $ny = $(if ($a['sy'] -gt 1500) { 330 } else { 2750 })
        [void]$o.Append("$lb$tx<text id=""ascnm"" x=""1500"" y=""$ny"" class=""al on o"" style=""font-size:104px"">$(Esc ([string]$a['ko']))</text><text id=""ascnm2"" x=""1500"" y=""$ny"" class=""al on"" style=""font-size:104px"">$(Esc ([string]$a['ko']))</text></svg></div>")
        $script:AscTips = '[' + $tips.ToString().TrimEnd(',') + ']'
    } else { [void]$o.Append($lb + $tx + '</svg></div></div>') }
    $o.ToString()
}
function Render-AscNode($a, [string]$id, [string]$note) {
    $n = $a['nodes'][$id]; $im = Get-AscPic "a$($n['i'])"; $b = ''
    foreach ($l in @($n['s'])) { if ($l) { $b += "<div class=""md"">$(Esc $l)</div>" } }
    if (@($n['c'] | Where-Object { $_ }).Count) {
        $pk = Get-AscPick $id; $q = 0
        $b += $(if ($pk) { "<div class=""md ch1"">★ <b>$($pk)번</b>을 고르세요 (가이드 추천)</div>" } else { '<div class="md ch1">아래에서 하나를 골라요 (어느 것인지는 빌드 파일에 안 적혀 있어요)</div>' })
        foreach ($l in $n['c']) { $q++; $b += "<div class=""md""$(if ($pk -and $pk -ne $q) { ' style="color:#7d7364"' } elseif ($pk) { ' style="color:#ffe9b8;font-weight:bold"' })>$($q)번 · $(Esc $l)</div>" }
    }
    "<div class=""an1$(if ($n['t'] -eq 1) { ' big' })""><img src=""$im"" alt=""""><div class=""tx""><b>$(Esc ([string]$n['n']))</b>$note$b</div></div>"
}
function Render-Asc($g, [int]$si) {
    $plan = Get-AscPlan $g
    if (-not $plan -or -not $plan.Id) { return '<div class="col"><div class="hero"><b>이 빌드에는 전직 정보가 없어요</b>빌드 플래너 파일, Maxroll 주소, POB 빌드처럼 전직이 들어 있는 빌드를 고르면 여기에 나와요.</div></div>' }
    $a = (Get-AscData)[$plan.Id]
    $hd = "<div class=""asch""><span class=""sub"">이 빌드의 전직</span><div class=""nm"">$(Esc $plan.Class) → <b>$(Esc $plan.Ko)</b></div><div class=""sub"">1차 전직 때 <b style=""color:#ffe3a3"">$(Esc $plan.Ko)</b>$(if ($plan.Ko -match '[가-힣]$' -and ([int][char]$plan.Ko[-1] - 0xAC00) % 28) { '을' } else { '를' }) 고르면 돼요.</div></div>"
    if (-not $plan.Phases.Count) {
        $f0 = [pscustomobject]@{ Steps = @(); Ids = @(); Aid = $plan.Id }
        return "<div class=""col w15""><div class=""card"">$hd$(Render-AscSvg $a $f0 $si)</div></div><div class=""col"">$(Card '전직 노드' '' '<div class="empty">이 빌드 파일에는 어떤 전직 노드를 찍는지 들어 있지 않아요. 왼쪽 트리에서 노드에 마우스를 올리면 효과가 보여요.</div>')</div>"
    }
    $pi = Get-AscShown $plan $si; $si = $plan.Pos[$si]
    $f = $plan.Phases[$pi]; $tabs = ''
    if ($plan.Phases.Count -gt 1) {
        $tabs = '<div class="asct">'
        for ($i = 0; $i -lt $plan.Phases.Count; $i++) { $x = $plan.Phases[$i]; $t = [string]$g.Stages[$plan.Ord[$x.From]].Title; if ($x.To -ne $x.From) { $t += " ~ $($g.Stages[$plan.Ord[$x.To]].Title)" }; $tabs += "<a class=""btn$(if ($i -eq $pi) { ' on' })"" href=""javascript:go('app://ascph/$i')"">$(if ($i) { '다시 찍기: ' })$(Esc $t)</a>" }
        $tabs += '</div>'
    }
    $lg = '<div class="sub" style="margin-top:6px"><span class="dot a"></span>지금 단계까지 찍을 노드 <span class="dot" style="background:#8fb4ff"></span>나중에 찍을 노드 · 숫자는 몇 차 전직인지 · 마우스를 올리면 효과가 보여요</div>'
    $o = "<div class=""col w15""><div class=""card"">$hd$tabs$(Render-AscSvg $a $f $si)$lg</div></div><div class=""col"">"
    if ($pi) {
        $pv = $plan.Phases[$pi - 1]; $out = @($pv.Ids | Where-Object { $f.Ids -notcontains $_ } | ForEach-Object { Get-AscNodeName $a $_ }); $in = @($f.Ids | Where-Object { $pv.Ids -notcontains $_ } | ForEach-Object { Get-AscNodeName $a $_ })
        $o += "<div class=""note""><b>여기서 전직을 다시 찍어요.</b> 두건 쓴 자에게 골드를 내고 되돌릴 수 있어요.<br>빼기: $(Esc ($out -join ', '))<br>넣기: $(Esc ($in -join ', '))</div>"
    }
    foreach ($s in $f.Steps) {
        $w = $(if ($s.No -le 4) { $AscWhen[$s.No - 1] } else { @('추가', '') })
        $tag = $(if ($s.At -le $si) { '<span class="tag new">지금 단계까지</span>' } else { "<span class=""tag chg"">$(Esc (Get-StageWhen $g $s.At))에</span>" })
        $body = ''; foreach ($x in $s.Nodes) { $body += Render-AscNode $a $x ''; foreach ($y in @($s.Free | Where-Object { (Get-AscParents $plan.Id)[$_] -eq $x })) { $body += Render-AscNode $a $y '<span class="tag new">포인트 없이 같이 고름</span>' } }
        $o += Card "$($s.No)차 전직$tag" $w[0] "<div class=""sub"" style=""line-height:1.6;margin-bottom:6px"">$($w[1])</div>$body"
    }
    $n = $f.Steps.Count
    if ($n -lt 4) {
        $t = "이 빌드 파일에는 전직 포인트가 $($f.Points)개까지만 나와요."
        if ($pi + 1 -lt $plan.Phases.Count) { $t = "$($n + 1)차부터는 전직을 다시 찍는 다음 배치(<a href=""javascript:go('app://ascph/$($pi + 1)')"">$(Esc $g.Stages[$plan.Ord[$plan.Phases[$pi + 1].From]].Title)</a>)로 넘어가요." }
        $rest = ''; for ($i = $n; $i -lt 4; $i++) { $rest += "<div class=""sub"" style=""line-height:1.6;margin-top:6px""><b>$($i + 1)차 · $($AscWhen[$i][0])</b><br>$($AscWhen[$i][1])</div>" }
        $o += Card "$($n + 1)차 이후" '' "<div>$t</div>$rest"
    }
    $o += "<div class=""sub"" style=""line-height:1.6;padding:0 4px"">$(if ($plan.Ordered) { '찍는 순서는 빌드 파일에 적힌 차례를 따랐어요.' } else { '이 빌드는 완성된 모습만 있어서, 순서는 트리 연결에 맞춰 적은 거예요. 1~4차 순서는 바꿔도 돼요.' })</div></div>"
    $o
}
# 구성 보기에 넣는 작은 카드
function Render-AscCard($g, [int]$si) {
    $plan = Get-AscPlan $g; if (-not $plan -or -not $plan.Id) { return '' }
    $a = (Get-AscData)[$plan.Id]; $b = "<div style=""font-size:17px;font-weight:bold;color:#fff"">$(Esc $plan.Class) → <span style=""color:#ffc861"">$(Esc $plan.Ko)</span></div>"
    if ($plan.Phases.Count) {
        $si = $plan.Pos[$si]; $pi = Get-AscPhaseIndex $plan $si; $f = $plan.Phases[$pi]
        if ($pi -and $f.From -eq $si) { $b += '<div class="sub" style="color:#f0b25e;margin-top:4px">이 단계에서 전직 노드를 다시 찍어요</div>' }
        foreach ($s in $f.Steps) {
            $nm = (@($s.Nodes) + @($s.Free) | ForEach-Object { Esc (Get-AscNodeName $a $_) }) -join ' · '
            $lt = ''; $wh = ''; if ($s.At -gt $si) { $lt = ' later'; $wh = ' <span class="sub">(' + (Esc (Get-StageWhen $g $s.At)) + ')</span>' }
            $b += "<div class=""ascr$lt""><b>$($s.No)차</b> $nm$wh</div>"
        }
    }
    Card '전직' '' ($b + '<div style="margin-top:8px"><a class="btn" href="javascript:go(''app://bview/asc'')">전직 트리 크게 보기</a></div>')
}
# ---------------- Maxroll 주소 → 단계 파일(.build 모양)로 바꿔서 목표빌드\Maxroll 에 넣음
function Get-WebText([string]$url) {
    $rs = Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 25 -UserAgent 'Mozilla/5.0 POEEUNE'
    [Text.Encoding]::UTF8.GetString($rs.RawContentStream.ToArray())
}
function Get-MaxMin($o) { if ($o -and $o['buildMetadata'] -and $o['buildMetadata']['minLevel']) { [int]$o['buildMetadata']['minLevel'] } else { 1 } }
# 단계 목록 → 레벨 구간 (다음 단계 시작 전까지, 시작 레벨이 같으면 뒤의 것만)
function Get-MaxSpans($list, [int]$lo, [string]$need) {
    $i = 0; $a = @($list | Where-Object { $_ -and $_[$need] -and @($_[$need]).Count } | ForEach-Object { [pscustomobject]@{ X = $_; A = (Get-MaxMin $_); I = $i++ } } | Sort-Object A, I)
    for ($k = 0; $k -lt $a.Count; $k++) {
        $to = 100; if ($k + 1 -lt $a.Count) { if ($a[$k + 1].A -eq $a[$k].A) { continue }; $to = $a[$k + 1].A - 1 }
        $from = [Math]::Max($lo, $a[$k].A); if ($to -ge $from) { [pscustomobject]@{ X = $a[$k].X; A = $from; B = $to } }
    }
}
function ConvertFrom-MaxProfile($pp, $d) {
    [void](Load-BuildData)
    $uq = @{}; $stt = @{}; if ($script:BD) { $uq = $script:BD['uq']; $stt = $script:BD['st'] }
    $rev = @{}; if ($script:Ko -and $script:Ko['passiveIds']) { foreach ($k in $script:Ko['passiveIds'].Keys) { $rev[[string]$script:Ko['passiveIds'][$k]] = $k } }
    $slots = @{ Weapon = 'Weapon1'; Offhand = 'Offhand1'; Weapon2 = 'Weapon2'; Offhand2 = 'Offhand2'; Weapon3 = 'Weapon3'; Offhand3 = 'Offhand3'; Helm = 'Helm1'; BodyArmour = 'BodyArmour1'; Gloves = 'Gloves1'; Boots = 'Boots1'; Belt = 'Belt1'; Amulet = 'Amulet1'; Ring = 'Ring1'; Ring2 = 'Ring2'; Ring3 = 'Ring3' }
    $profs = @($d['profiles'] | Where-Object { $_ -and -not $_['hidden'] }); if (-not $profs.Count) { $profs = @($d['profiles'] | Where-Object { $_ }) }
    $ac = @($profs | Where-Object { $_['ascendancy'] }); if ($ac.Count) { $cl = [string]$ac[0]['class']; $profs = @($profs | Where-Object { [string]$_['class'] -eq $cl }) }
    $bn = [string]$pp['name']; if ($bn.Length -gt 40) { $bn = $bn.Substring(0, 40) }
    $au = ''; try { $au = [string]$pp['user']['nickname'] } catch {}; if (-not $au) { try { $au = [string]$d['author']['user']['nickname'] } catch {} }
    foreach ($f in $profs) {
        $lo = Get-MaxMin $f; $sk = @(); $inv = @(); $pas = [ordered]@{}
        if ($f['skills']) {
            foreach ($v in @(Get-MaxSpans $f['skills']['steps'] $lo 'skills')) {
                foreach ($g in @($v.X['skills'])) {
                    $act = @($g['gems'] | Where-Object { $_ -and $_['id'] -notmatch 'SupportGem[^/]*$' }); if (-not $act.Count) { continue }
                    $a0 = [Math]::Max($v.A, (Get-MaxMin $act[0])); if ($a0 -gt $v.B) { continue }
                    $sup = @(); foreach ($x in @($g['gems'])) { if ($x -and $x['id'] -match 'SupportGem[^/]*$' -and (Get-MaxMin $x) -le $v.B) { $sup += @{ id = [string]$x['id']; level_interval = @([Math]::Max($a0, (Get-MaxMin $x)), $v.B) } } }
                    $sk += @{ id = [string]$act[0]['id']; level_interval = @($a0, $v.B); support_skills = $sup }
                }
            }
        }
        if ($f['equipment']) {
            foreach ($v in @(Get-MaxSpans $f['equipment']['variants'] $lo 'items')) {
                foreach ($q in @($v.X['items'].Keys)) {
                    if (-not $slots.ContainsKey($q)) { continue }
                    $it = $d['items'][[string]$v.X['items'][$q]]; if (-not $it) { continue }
                    $a0 = [Math]::Max($v.A, (Get-MaxMin $it)); if ($a0 -gt $v.B) { continue }
                    $seg = ([string]$it['base'] -split '/')[-1]; $base = ''; if ($script:Ko -and $script:Ko['ids'].ContainsKey($seg)) { $base = [string]$script:Ko['ids'][$seg] }
                    $un = ''; if ([string]$it['rarity'] -eq 'unique' -and $it['unique'] -and $uq.ContainsKey([string]$it['unique'])) { $un = [string]$uq[[string]$it['unique']] }
                    if (-not $base) { if ($un) { $base = '고유 아이템' } elseif ($it['name']) { $base = [string]$it['name'] } else { $base = '(이름을 모르는 장비)' } }
                    $lines = @($base); $pr = $null; if ($v.X['priority']) { $pr = $v.X['priority'][$q] }
                    $nm = { param($ids) $o = @(); foreach ($z in $ids) { if ($z -and $stt.ContainsKey([string]$z) -and $o -notcontains $stt[[string]$z]) { $o += [string]$stt[[string]$z] } }; $o }
                    $r1 = @(); $r2 = @(); if ($pr) { $r1 = @(& $nm @($pr['required'] | ForEach-Object { if ($_) { $_['id'] } })); $r2 = @(& $nm @($pr['optional'] | ForEach-Object { if ($_) { $_['id'] } })) }
                    if ($r1.Count) { $lines += 'Required:'; $lines += $r1; if ($r2.Count) { $lines += 'Optional:' } }
                    $lines += $r2
                    if (-not $r1.Count -and -not $r2.Count -and $it['stats']) { foreach ($sg in 'explicit', 'implicit') { if ($it['stats'][$sg]) { $lines += @(& $nm @($it['stats'][$sg].Keys)) } } }
                    $e = @{ inventory_id = $slots[$q]; level_interval = @($a0, $v.B); additional_text = ($lines -join "`r`n") }; if ($un) { $e['unique_name'] = $un }
                    $inv += $e
                }
            }
        }
        if ($f['passives']) {
            # 작성자가 아직 다 찍지 않은 판(앞 판의 절반도 안 되는 것)은 건너뜀
            $vs = @(); $big = 0; foreach ($v in @($f['passives']['variants'] | Where-Object { $_ -and $_['history'] })) { $c = @($v['history']).Count; if ($c -ge $big / 2) { $vs += $v }; if ($c -gt $big) { $big = $c } }
            foreach ($v in @(Get-MaxSpans $vs $lo 'history')) {
                $on = [ordered]@{}
                foreach ($h in @($v.X['history'])) {
                    $add = @(); if ($h -is [Collections.IDictionary]) { foreach ($z in @($h['remove'])) { if ($null -ne $z) { $on.Remove([string]$z) } }; if ($h.ContainsKey('id')) { $add = @($h) } else { $add = @($h['add']) } } else { $add = @($h) }
                    foreach ($z in $add) { if ($null -eq $z) { continue }; if ($z -is [Collections.IDictionary]) { $on[[string]$z['id']] = [int]$z['set'] } else { $on[[string]$z] = 0 } }
                }
                foreach ($z in @($on.Keys)) {
                    if (-not $rev.ContainsKey($z)) { continue }
                    if ($pas.Contains($z)) { $o = $pas[$z]; $o['level_interval'] = @([Math]::Min($o['level_interval'][0], $v.A), [Math]::Max($o['level_interval'][1], $v.B)) } else { $o = @{ id = $rev[$z]; level_interval = @($v.A, $v.B) }; $pas[$z] = $o }
                    if ($on[$z]) { $o['weapon_set'] = $on[$z] } else { $o.Remove('weapon_set') }
                }
            }
        }
        if (-not $sk.Count -and -not $inv.Count -and -not $pas.Count) { continue }
        @{ name = "$bn - $($f['name'])"; author = $au; link = "https://maxroll.gg/poe2/planner/$($pp['id'])"; ascendancy = [string]$f['ascendancy']; passives = @($pas.Values); skills = $sk; inventory_slots = $inv }
    }
}
function Import-Maxroll([string]$url) {
    $bad = '이 Maxroll 주소에는 POE2 빌드가 없어요. 빌드 가이드 페이지(maxroll.gg/poe2/build-guides/…) 주소를 넣어 주세요.'
    if ($url -notmatch 'maxroll\.gg/poe2/') { throw $bad }
    $id = ''
    try {
        if ($url -match 'maxroll\.gg/poe2/planner/([A-Za-z0-9]{6,12})') { $id = $Matches[1] }
        else {
            $h = Get-WebText ($url -replace '[?#].*$', '')
            foreach ($re in 'data-poe2-profile="([A-Za-z0-9]+)"[^>]*data-poe2-type="downloadBuildGuide"', '"plannerProfile":\{"id":"([A-Za-z0-9]+)"', 'data-poe2-profile="([A-Za-z0-9]+)"', 'maxroll\.gg/poe2/planner/([A-Za-z0-9]{8})') { $m = [regex]::Match($h, $re); if ($m.Success) { $id = $m.Groups[1].Value; break } }
        }
        if ($id) { $raw = Get-WebText "https://planners.maxroll.gg/profiles/load/poe2/$id" }
    } catch { throw 'Maxroll에서 빌드를 받지 못했어요. 주소가 맞는지, 인터넷이 되는지 확인하고 다시 눌러 주세요. 계속 안 되면 그 페이지의 [Download Build File]로 파일을 받아서 [다운로드한 플래너 파일 넣기]로 넣을 수 있어요.' }
    if (-not $id) { throw $bad }
    $ser = New-Object System.Web.Script.Serialization.JavaScriptSerializer; $ser.MaxJsonLength = [int]::MaxValue; $ser.RecursionLimit = 500
    $pp = $ser.DeserializeObject($raw); $d = $pp['data']; if ($d -is [string]) { $d = $ser.DeserializeObject($d) }
    $fl = @(ConvertFrom-MaxProfile $pp $d); if (-not $fl.Count) { throw $bad }
    $dir = Join-Path $TargetsDir 'Maxroll'; if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
    Get-ChildItem -LiteralPath $dir -Filter "$id - *.build" -File | Remove-Item -Force   # 같은 빌드를 다시 넣으면 최신 내용으로 바꿈
    $n = 0; foreach ($x in $fl) { $n++; [IO.File]::WriteAllText((Join-Path $dir ("$id - {0:00}.build" -f $n)), $ser.Serialize($x), (New-Object Text.UTF8Encoding($false))) }
    $lk = [string]$fl[0]['link']; $tg = $null
    foreach ($k in (Get-TargetNames)) { if ($script:PlannerGroups.Contains($k) -and $script:PlannerGroups[$k].Link -eq $lk) { $tg = $k; break } }
    if (-not $tg) { throw '빌드는 받았는데 목록에 넣지 못했어요.' }
    $tg
}

# ---------------- 다운로드한 게임 빌드 플래너 파일(.build, poe.ninja의 Export Build Planner file 등) → 게임 BuildPlanner 폴더로 복사
function Get-DownloadsDir {
    if ($TestDownloads) { return $TestDownloads }
    try { $p = (New-Object -ComObject Shell.Application).NameSpace('shell:Downloads').Self.Path; if ($p -and (Test-Path -LiteralPath $p)) { return $p } } catch {}
    Join-Path $env:USERPROFILE 'Downloads'
}
function Import-PlannerFile {
    try {
        $dl = Get-DownloadsDir
        $src = Get-ChildItem -LiteralPath $dl -Filter '*.build' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
        if (-not $src) { throw "다운로드 폴더에 빌드 플래너 파일(.build)이 없어요. poe.ninja 캐릭터 페이지에서 [Export Build Planner file]을 눌러 먼저 받아 주세요." }
        $ser = New-Object System.Web.Script.Serialization.JavaScriptSerializer; $ser.MaxJsonLength = [int]::MaxValue
        $raw = [IO.File]::ReadAllText($src.FullName, [Text.Encoding]::UTF8)
        $j = $null; try { $j = $ser.DeserializeObject($raw) } catch {}
        if (-not $j -or -not ($j['passives'] -or $j['skills'] -or $j['inventory_slots'])) { throw "$($src.Name) 은(는) 빌드 플래너 파일이 아닌 것 같아요." }
        if (-not (Test-Path -LiteralPath $PlannerDir)) { New-Item -ItemType Directory -Path $PlannerDir -Force | Out-Null }
        $dest = Join-Path $PlannerDir $src.Name; $already = $false; $k = 2
        while (Test-Path -LiteralPath $dest) {
            if ([IO.File]::ReadAllText($dest, [Text.Encoding]::UTF8) -eq $raw) { $already = $true; break }
            $dest = Join-Path $PlannerDir ("{0} ({1}){2}" -f $src.BaseName, $k, $src.Extension); $k++
        }
        if (-not $already) { Copy-Item -LiteralPath $src.FullName -Destination $dest }
        # 같은 빌드(같은 주소)의 다른 단계 파일도 다운로드 폴더에 있으면 같이 넣음 (최근 7일)
        $more = 0; $lk = [string]$j['link']; $names = @{ ([string]$j['name']) = 1 }
        if ($lk) {
            foreach ($o in @(Get-ChildItem -LiteralPath $dl -Filter '*.build' -File -ErrorAction SilentlyContinue | Where-Object { $_.FullName -ne $src.FullName -and $_.LastWriteTime -gt $src.LastWriteTime.AddDays(-7) } | Sort-Object LastWriteTime -Descending)) {
                $r2 = [IO.File]::ReadAllText($o.FullName, [Text.Encoding]::UTF8); $j2 = $null; try { $j2 = $ser.DeserializeObject($r2) } catch {}
                if (-not $j2 -or [string]$j2['link'] -ne $lk -or $names[[string]$j2['name']]) { continue }
                $names[[string]$j2['name']] = 1; $more++; $d2 = Join-Path $PlannerDir $o.Name; $k = 2; $same = $false
                while (Test-Path -LiteralPath $d2) { if ([IO.File]::ReadAllText($d2, [Text.Encoding]::UTF8) -eq $r2) { $same = $true; break }; $d2 = Join-Path $PlannerDir ("{0} ({1}){2}" -f $o.BaseName, $k, $o.Extension); $k++ }
                if (-not $same) { Copy-Item -LiteralPath $o.FullName -Destination $d2; $already = $false }
            }
        }
        # 패널 목록에서 이 빌드 이름 찾기 (Get-PlannerGroups와 같은 규칙)
        $nm = [string]$j['name']; if (-not $nm) { $nm = [IO.Path]::GetFileNameWithoutExtension($dest) }
        $guideName = @(Split-PlannerName $nm $lk)[1]
        $target = $null
        foreach ($n in (Get-TargetNames)) { if ($script:PlannerGroups -and $script:PlannerGroups.Contains($n) -and ($script:PlannerGroups[$n].Names -contains $guideName)) { $target = $n; break } }
        if ($target) { $script:Cfg.Target = $target; $script:Cfg.TreeView = ''; $script:StageOverride = -1; $script:Guide = Get-GuideData $target }
        $lw = $src.LastWriteTime; $when = "$($lw.Month)/$($lw.Day) " + $lw.ToString('HH:mm')
        $what = "$($src.Name) ($when 받음)"; if ($more) { $what = "$guideName · 단계 파일 $($more + 1)개" }
        if ($already) { $msg = "이미 게임 빌드 플래너에 들어 있어서 골라 두었어요: $what" }
        else { $msg = "게임 빌드 플래너 폴더에 넣고 골랐어요: $what · 게임 빌드 플래너 목록에도 보여요" }
        $script:ImportMsg = @{ Ok = $true; Text = $msg }; $script:ImportOpen = $false
    } catch { $script:ImportMsg = @{ Ok = $false; Text = $_.Exception.Message } }
}

function Get-TargetNames {
    $names = @()
    foreach ($f in (Get-ChildItem $TargetsDir -File -ErrorAction SilentlyContinue)) {
        if ($f.Name -match '\.가이드\.txt$') { $names += ($f.Name -replace '\.가이드\.txt$', '') }
        elseif ($f.Extension -eq '.xml') { $names += $f.BaseName }
    }
    $names = @($names | Sort-Object -Unique)
    foreach ($k in (Get-PlannerGroups).Keys) { if ($names -notcontains $k) { $names += $k } }
    $names
}

function Select-Stage($guide, [int]$lv) {
    if (-not $guide.Stages.Count) { return -1 }
    if ($script:StageOverride -ge 0 -and $script:StageOverride -lt $guide.Stages.Count) { return $script:StageOverride }
    if ($lv -le 0) { return 0 }
    $best = -1; $bestMin = -1
    for ($i = 0; $i -lt $guide.Stages.Count; $i++) {
        $r = $guide.Stages[$i].Range
        if ($r -and $lv -ge $r[0] -and $lv -le $r[1] -and $r[0] -gt $bestMin) { $best = $i; $bestMin = $r[0] }
    }
    if ($best -ge 0) { return $best }
    for ($i = 0; $i -lt $guide.Stages.Count; $i++) { $r = $guide.Stages[$i].Range; if ($r -and $r[0] -le $lv -and $r[0] -gt $bestMin) { $best = $i; $bestMin = $r[0] } }
    if ($best -ge 0) { return $best }
    return 0
}

$script:StageOverride = -1
$script:Guide = Get-GuideData $script:Cfg.Target

# ================================================================ HTML (넓은 화면 = 3단 대시보드, 좁은 화면 = 1단으로 자동 전환)
$PanelCss = @'
*{box-sizing:border-box}
html,body,.col,#main,.notes,.steps{scrollbar-face-color:#3a3229;scrollbar-track-color:#100e0c;scrollbar-arrow-color:#706657;scrollbar-shadow-color:#3a3229;scrollbar-highlight-color:#3a3229;scrollbar-3dlight-color:#100e0c;scrollbar-darkshadow-color:#100e0c}
html,body{margin:0;padding:0;height:100%;overflow:hidden;background:#100e0c;color:#efe7da;font-family:"Malgun Gothic",sans-serif;font-size:14px;line-height:1.5}
a{color:#f0c27e;text-decoration:none;cursor:pointer}
#top{position:absolute;left:0;right:0;top:0;background:#15120f;border-bottom:1px solid #322b23}
#main{position:absolute;left:0;right:0;bottom:0;top:150px;display:flex;padding:14px 8px 0}
.col{flex:1 1 0%;width:0;min-width:0;overflow-y:auto;padding:0 8px 20px}
.col.w2{flex:2 1 0%}
.col.w11{flex:1.15 1 0%}
.col.w15{flex:1.55 1 0%}
.hud{display:flex;flex-wrap:wrap;align-items:stretch;padding:12px 16px 8px}
.hud>div{margin:0 26px 6px 0}
.lbl{font-size:11px;color:#968a78;font-weight:bold;letter-spacing:1px}
.hud .char .lvl{font-size:34px;font-weight:bold;color:#fff;line-height:1.1}
.hud .char .who{font-size:13px;color:#bcb09e}
.hud .zone{flex:1 1 280px;min-width:240px}
.hud .zone .zn{font-size:24px;font-weight:bold;color:#fff;line-height:1.25}
.hud .time .tm{font-size:32px;font-weight:bold;color:#fff;font-family:Consolas,monospace;line-height:1.2}
.hud .ctl{margin-left:auto;margin-right:0;text-align:right}
.btn{display:inline-block;padding:5px 11px;margin:0 0 4px 4px;border:1px solid #40372d;border-radius:6px;background:#221e19;color:#d9cfbf;font-size:13px}
.hud .ctl .brand{font-size:20px;font-weight:bold;color:#e8a04a;letter-spacing:2px;margin:0 0 8px 0}.hud .ctl .brand span{font-size:13px;color:#968a78;letter-spacing:0;font-weight:normal}.hud .ctl .brand span i{font-style:normal;font-size:11px;color:#7a7063}
.ege{display:block;padding:6px 10px 6px 34px;margin:3px 0;border-radius:6px;font-size:15px;line-height:1.55;color:#d9cfbf;text-decoration:none;position:relative}.ege .k{position:absolute;left:9px}.ege:hover{background:#221d17}.ege.now{background:#2b2213;border-left:3px solid #f0a84e}.ege.now .n{color:#f0a84e;font-size:13px;font-weight:bold}.ege.done{opacity:.5}.egh{font-size:16px;font-weight:bold;color:#f0c27e;margin:14px 0 4px}.egl{font-size:15px;line-height:1.75;color:#d9cfbf}.egl b,.egw b{color:#fff}.egw{font-size:15px;line-height:1.7;color:#ffc2b0;background:#33140f;border:1px solid #7f2d24;border-radius:6px;padding:6px 10px;margin:8px 0}table.egt{border-collapse:collapse;margin:6px 0 4px;font-size:14px}table.egt th,table.egt td{border:1px solid #40372d;padding:4px 10px;text-align:left;color:#d9cfbf}table.egt th{color:#968a78;font-weight:normal}
.mico{vertical-align:middle;margin:0 10px 0 0;border-radius:50%;border:2px solid #6b5733}
.mbar{display:flex;align-items:center;flex-wrap:wrap;margin:10px 0 0;padding:8px 12px;background:#1a1712;border:1px solid #6b5733;border-radius:10px;font-size:14px;color:#d9cfbf}.mbar>span{margin-right:10px}.mbar b{color:#f0c27e}.mbar .btn{margin-left:4px}.mb{display:inline-block;padding:3px 12px 3px 4px;margin:2px 6px 2px 0;border:1px solid #4c4236;border-radius:18px;color:#d9cfbf;text-decoration:none;font-size:14px}.mb:hover{border-color:#a08a64;color:#fff}.mb.on{background:#3d2f15;border-color:#f0c27e;color:#fff;font-weight:bold}.mb .mico{margin:0 6px 0 0;border-width:1px}.mscan{flex-basis:100%;margin-top:6px;color:#7ee0a0;font-size:14px}.mpend{flex-basis:100%;display:flex;align-items:center;flex-wrap:wrap;margin-top:8px;padding-top:8px;border-top:1px solid #3a3229}.mpend img{width:40px;height:40px;border-radius:50%;margin-right:10px;border:2px solid #f0c27e}.mpend>span{margin-right:10px;color:#ffd27a}.dot.ws{background:transparent;border:2px solid #7ee0a0}.atr{font-size:13px;color:#d9cfbf;line-height:1.6}.atr b{color:#fff}
.atn{border-top:1px solid #2c2620;padding:7px 0}.atn .atl{font-size:14px;color:#cfc4b2;line-height:1.6;margin-top:2px}.atn.ks b{color:#ff9f6b}.atn.nt b{color:#f0c27e}.akt{font-size:12px;color:#968a78;border:1px solid #40372d;border-radius:4px;padding:0 5px}.atc{font-size:13px;color:#cfc4b2;margin:4px 0 0 12px;line-height:1.6}.wsn{font-size:12px;color:#1d1a16;background:#7ee0a0;border-radius:4px;padding:0 5px}
.hud .ctl .btn.upd{background:#2f6b3a;border-color:#4caf6a;color:#fff}
.hud .ctl .brand .btn.gear{display:inline-block;width:auto;font-size:18px;padding:5px 18px;margin:0 0 0 14px;letter-spacing:0;border:2px solid #b06a22;color:#f0c27e;vertical-align:3px}.hud .ctl .brand .btn.gear .gi{font-size:24px;line-height:1;vertical-align:-3px}
.hud .ctl .brand .btn.gear.on{background:#b06a22;color:#fff}
.helpbar{background:#4a2a12;border:2px solid #f0a040;border-radius:8px;margin:10px 16px;padding:12px 16px;font-size:16px;line-height:1.6;color:#ffe9cc}.helpbar .btn{margin-right:14px}.helpbar .hm{color:#ffb0a0;margin-top:6px}
.vt{font-weight:bold;color:#8cd7ff;padding:2px 0 8px}.vths{padding:8px 0}.vth{display:inline-block;position:relative;border:1px solid #3a3228;border-radius:8px;margin:0 6px 6px 0;padding:2px}.vth img{display:block;width:84px;height:84px}.vth b{position:absolute;left:7px;top:4px;color:#f2c94c}.vth.on{border-color:#e89a3c}.vauto{margin:0 8px 6px 0;vertical-align:top}
.bovrow{display:flex;flex-wrap:wrap;align-items:center;padding:2px 16px 10px}.bovrow>*{margin-right:10px}
.lootsum{background:#26211b;border:1px solid #40372d;border-left:4px solid #e8a04a;border-radius:8px;padding:14px 18px;margin-top:10px}
.lootbig{font-size:26px;color:#efe7da;margin-top:4px}.lootbig b{color:#f0b25e;font-size:30px}
.lootdiv{font-size:17px;color:#d9cfbf;margin-top:6px}.lootdiv b{color:#7ee0a0;font-size:20px}
.setv{max-width:1200px;padding:18px 24px}.setv .card{padding:22px 28px}
.sett{font-size:28px;font-weight:bold;color:#f0b25e;margin-bottom:6px}.sett span{font-size:20px;color:#efe7da;margin-left:8px}
.setsub{font-size:15px;color:#bcb09e;line-height:1.7;margin-bottom:14px}.setsub b{color:#f0c27e}
.missbox{border:2px solid #c8452f;background:#33140f;border-radius:8px;padding:12px 14px;margin-bottom:14px}.missbox .mt{font-size:17px;font-weight:bold;color:#ff8a70;margin-bottom:6px}.miss{color:#ff7a60;margin-left:6px}.unsure{color:#c9b48f;margin-left:6px}
.setmsg{font-size:16px;padding:10px 14px;border-radius:8px;background:#1f3324;border:1px solid #2f6b3a;color:#bfe8c8;margin-bottom:12px}.setmsg.bad{background:#3a1d1a;border-color:#7f2d24;color:#f5c2b8}
.keyrow{display:flex;flex-wrap:wrap;align-items:center;padding:16px 0;border-bottom:1px solid #2c2620}
.keyrow .kn{width:330px;font-size:20px;font-weight:bold;color:#efe7da}
.kchip{font-size:22px;font-weight:bold;color:#f0b25e;background:#2a241e;border:2px solid #6b5a44;border-radius:10px;padding:8px 18px;min-width:200px;text-align:center;margin-right:22px}
select.ks{font-size:18px;padding:7px 8px;background:#1d1a16;color:#efe7da;border:1px solid #5e5244;border-radius:6px;min-width:150px}
.kplus{font-size:22px;color:#968a78;margin:0 10px}
.keyrow .btn.kdef{font-size:15px;padding:7px 12px;margin-left:16px}
.kfail{width:100%;margin-top:8px;font-size:15px;color:#f5a99c}
.setbtns{margin-top:22px}.setbtns .btn.big{font-size:18px;padding:10px 22px;margin:0 12px 0 0;font-weight:bold}
.hud .ctl .btn{font-size:15px;padding:8px 16px;margin:0 0 6px 8px;border-radius:8px;font-weight:bold}
.hud .time .lbl,.hud .zone .lbl,.hud .char .lbl{font-size:13px}
.hud .time .sub{font-size:14px;color:#bcb09e;margin-top:2px}
.qbtn{display:inline-block;width:22px;height:22px;line-height:21px;text-align:center;border-radius:50%;border:1px solid #6b5a44;color:#f0b25e;font-size:13px;font-weight:bold;margin-left:8px;text-decoration:none;vertical-align:1px;background:#221e19}
.qbtn.on{background:#b06a22;color:#fff;border-color:#b06a22}
.helpbox{background:#26211b;border:1px solid #40372d;border-left:3px solid #e8a04a;border-radius:6px;padding:10px 14px;margin:8px 0;font-size:13px;line-height:1.8;color:#d9cfbf}
.helpbox b{color:#f0c27e}.helpbox ul{margin:0;padding-left:18px}
.keyhint{font-size:13px;font-weight:normal;color:#bcb09e;margin-left:10px}.keyhint b{color:#f0b25e}
.btn:hover{background:#2c2620;color:#fff}
.btn.on{border-color:#c27a2c;color:#fff}
#tipbox{display:none;position:fixed;z-index:9999;max-width:330px;background:#1b1712;border:1px solid #96693a;border-radius:6px;padding:8px 11px;color:#e8dfd0;font-size:13px;line-height:1.55;pointer-events:none;box-shadow:0 2px 10px rgba(0,0,0,.7)}
#tipbox b{color:#f0c27e;font-size:14px}#tipbox .tk{color:#8fd0c0;font-size:12px;margin:1px 0 5px}
[data-tip]{cursor:help}
.gauge{position:relative;height:8px;border-radius:4px;overflow:hidden;margin:8px 0 4px;max-width:360px;background:#222}
.gauge span{float:left;height:8px}
.gwrap{position:relative;max-width:360px}
.gmark{position:absolute;top:2px;width:4px;height:16px;margin-left:-2px;background:#fff;border-radius:2px;box-shadow:0 0 0 2px #15120f}
.fit{font-size:13px;margin-top:2px}
.tabs{display:flex;flex-wrap:wrap;align-items:center;padding:0 16px}
.rates{margin-left:auto;display:flex;flex-wrap:wrap;align-items:center;padding:3px 0}
.rate{display:inline-block;white-space:nowrap;background:#241d15;border:1px solid #5a4327;border-radius:9px;padding:3px 13px 4px;margin:2px 0 2px 8px;font-size:15px;color:#d9cfbf}
.rate img{width:27px;height:27px;vertical-align:middle;margin:0 5px 0 0}.rate b+img{margin:0 2px 0 4px}
.rate b{font-size:23px;color:#ffd98a;vertical-align:middle}.rate .rk,.rate .req{vertical-align:middle}.rate .req{margin:0 8px;color:#968a78}
.rsrc{font-size:11px;line-height:1.3;color:#968a78;margin-left:10px}
.cool{display:inline-block;margin-top:8px;padding:5px 12px;border-radius:8px;background:#12301f;color:#9be3b5;font-size:14px;font-weight:bold}.cool.wait{background:#3a2d0e;color:#facc15}
.pwhy{font-size:15px;color:#efe7da;margin:4px 0 2px}.pwhy.y{color:#facc15}
.cmp2 td:nth-child(2){font-weight:700}.cmp2 td.g2{color:#4ade80}.cmp2 td.g1{color:#facc15}.cmp2 td.g0{color:#f87171}.cmp2 th b{color:#6ed791;font-size:14px}
.tab{padding:10px 22px 9px;color:#968a78;font-weight:bold;font-size:15px;border-bottom:3px solid transparent}
.tab:hover{color:#d9cfbf}
.tab.on{color:#fff;border-bottom-color:#e8a04a}
.card{background:#1b1814;border:1px solid #322b23;border-radius:10px;padding:14px 16px;margin-bottom:14px}
.ch{display:flex;justify-content:space-between;align-items:baseline;margin-bottom:10px}
.ch .t{font-size:13px;font-weight:bold;color:#bcb09e;letter-spacing:.5px}
.ch .r{font-size:12px;color:#968a78}
.sub{font-size:12px;color:#968a78}
.empty{color:#857a6a;font-size:13px;padding:6px 0}
.pill{display:inline-block;font-size:12px;padding:1px 8px;border-radius:10px;background:#322b23;color:#d9cfbf;margin:2px 4px 0 0}
.ok{color:#4ade80}.mid{color:#facc15}.bad{color:#f87171}.hot{color:#fb923c}
.note{border-radius:8px;padding:9px 12px;margin-bottom:14px;font-size:13px;background:#2f2a12;color:#f4e6a8}
/* 타임라인 */
.tl{position:relative;padding-left:18px}
.tl:before{content:"";position:absolute;left:5px;top:6px;bottom:6px;width:2px;background:#3a3229}
.ti{position:relative;display:flex;justify-content:space-between;padding:5px 0}
.ti:before{content:"";position:absolute;left:-17px;top:11px;width:10px;height:10px;border-radius:50%;background:#3a3229;border:2px solid #1b1814}
.ti.cur{color:#fff;font-weight:bold}
.ti.cur:before{background:#e8a04a}
.ti.town{color:#968a78}
.ti .d{font-family:Consolas,monospace;font-size:13px;color:#bcb09e}
.bar{height:8px;background:#2c2620;border-radius:4px;overflow:hidden;margin-top:3px}
.bar span{display:block;height:8px;background:#c27a2c;border-radius:4px}
.bar.g span{background:#3fbf7f}
.arow{padding:6px 0}
.arow .top{display:flex;justify-content:space-between}
/* 체크리스트 */
.grp{margin-bottom:12px}
.grp .gh{display:flex;justify-content:space-between;font-size:12px;color:#968a78;font-weight:bold;margin-bottom:2px}
.grp.cur .gh{color:#f0c27e}
.chk{display:flex;align-items:flex-start;padding:8px 6px;border-radius:7px;color:#efe7da}
.chk:hover{background:#241f1a}
.box{flex:0 0 18px;width:18px;height:18px;border:2px solid #5e5244;border-radius:5px;margin:2px 10px 0 0;text-align:center;font-size:12px;line-height:14px;color:#fff}
.chk.done{color:#857a6a}
.chk.done .nm{text-decoration:line-through}
.chk.done .box{background:#b06a22;border-color:#b06a22}
.chk .rw{display:block;font-size:12px;color:#ab9f8d;margin-top:1px}
.kt{display:inline-block;font-size:11px;padding:0 6px;border-radius:6px;margin-right:6px;font-weight:bold;vertical-align:1px}
.k-sp{background:#3a2a17;color:#f5d9b0}.k-spi{background:#3b2463;color:#e2d0ff}.k-res{background:#123a3a;color:#a5f3e8}.k-life{background:#3d1717;color:#fecaca}.k-ch{background:#3a3112;color:#fde68a}
.wh{font-size:12px;color:#a09482;margin-right:6px}
.chk.done .rw{color:#706657}
.chk .st{display:block;font-size:12.5px;color:#d9ccb8;margin-top:4px;padding-left:20px;position:relative;line-height:1.55}.chk .st b{color:#f2c94c}.chk .st i{position:absolute;left:0;top:2px;width:15px;height:15px;line-height:15px;border-radius:8px;background:#4a3a22;color:#f2c94c;font-size:10px;font-style:normal;text-align:center}.chk .st.now{color:#fff;background:#3a2c14;border-radius:5px}
/* 숫자 타일 */
.tiles{display:flex;flex-wrap:wrap;margin:0 -5px}
.tile{flex:1 1 90px;margin:0 5px 10px;background:#221e19;border-radius:8px;padding:8px 10px}
.tile .v{font-size:20px;font-weight:bold;color:#fff;font-family:Consolas,"Malgun Gothic",monospace}
.tile .k{font-size:11px;color:#968a78}
.lvrow{display:flex;justify-content:space-between;padding:4px 0;border-bottom:1px solid #26211b;font-size:13px}
.lvrow:last-child{border-bottom:0}
/* 빌드 상단 */
.bsel{display:flex;flex-wrap:wrap;align-items:center;padding:0 16px 10px}
.bsel select{flex:1 1 260px;max-width:420px;margin-right:10px}
.bsel{position:relative;padding-right:300px}
.bact{position:absolute;right:16px;top:0;white-space:nowrap}
.bact .btn{margin-left:6px;margin-right:0}
select{background:#100e0c;color:#efe7da;border:1px solid #40372d;border-radius:6px;padding:5px 8px;font-family:"Malgun Gothic";font-size:13px}
.lvctl{white-space:nowrap;font-size:13px;color:#bcb09e}
.lvctl a{display:inline-block;width:26px;text-align:center;background:#221e19;border:1px solid #40372d;border-radius:5px;color:#efe7da;margin-left:4px}
.steps{display:flex;padding:0 16px 12px;overflow-x:auto}
.step{flex:1 1 0%;min-width:110px;margin-right:6px;padding:7px 10px;border-radius:8px;background:#1d1a16;border:1px solid #322b23;color:#a09482}
.step:last-child{margin-right:0}
.step .n{font-size:11px}
.step .st{font-size:13px;font-weight:bold;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.step.past{opacity:.55}
.step.cur{background:#33240f;border-color:#e8a04a;color:#fff}
.step.view{border-color:#facc15;color:#fff}
.step .pb{height:4px;background:#3d2d1c;border-radius:2px;margin-top:5px;overflow:hidden}
.step .pb span{display:block;height:4px;background:#f0b25e}
/* 스킬 */
.sk{padding:10px 0;border-bottom:1px solid #26211b}
.sk:last-child{border-bottom:0}
.sk .an{font-size:15px;font-weight:bold;color:#fff}
.sk.gone .an{color:#857a6a;text-decoration:line-through}
.sk .gi{width:38px;height:38px;border:1px solid #6b5432;vertical-align:middle;margin-right:10px}
.sk.gone .gi{opacity:.4}
.gbar{margin-top:8px;padding:8px 6px 6px;background:#0f0d0a;border:1px solid #3a2f20;border-radius:8px}
.sock{display:inline-block;width:66px;text-align:center;vertical-align:top;margin:0 2px 2px 0}
.sock.mn{width:62px}
.gs{width:40px;height:40px;border-radius:50%;border:2px solid #77797d;background:#000}
.gm{width:50px;height:50px;border-radius:50%;border:3px solid #b98d45;background:#000}
.noimg{display:inline-block;background:#2a241e;color:#b9a98c;text-align:center;font-weight:bold}
.gs.noimg{line-height:40px}.gm.noimg{line-height:50px}.gi.noimg{line-height:38px}
.gn{display:block;font-size:11px;line-height:1.25;color:#d9cfbf;margin-top:3px;word-wrap:break-word}
.gno{margin:4px 0 0 50px}
.chip{display:inline-block;font-size:12px;padding:2px 8px;border-radius:9px;background:#2a241e;color:#d9cfbf;margin:5px 4px 0 0}
.chip .i{color:#e8a04a;font-weight:bold;margin-right:4px}
.tag{display:inline-block;font-size:11px;padding:0 7px;border-radius:8px;margin-left:6px;vertical-align:2px}
.tag.new{background:#3a2a17;color:#f8e6c8}
.tag.gone{background:#3d1717;color:#fca5a5}
.tag.chg{background:#3a3112;color:#fde68a}
/* 장비 */
.gear{display:flex;flex-wrap:wrap;margin:0 -5px}
.slot{width:50%;padding:0 5px 10px}
.slot .in{background:#221e19;border-radius:8px;padding:9px 11px;height:100%}
.slot .sl{font-size:11px;color:#968a78;font-weight:bold}
.slot .nm{font-weight:bold;margin-top:1px}
.UNIQUE .nm{color:#f59e0b}.RARE .nm{color:#fde047}.MAGIC .nm{color:#93c5fd}.NORMAL .nm{color:#efe7da}
.slot .bs{font-size:12px;color:#968a78}
.slot .md{font-size:12px;color:#c7bcab;margin-top:3px}
.gdir{font-size:19px;font-weight:bold;color:#ffc861}.gl{margin-top:7px;line-height:1.55;color:#efe7da}.gl b{display:inline-block;color:#f0b25e;margin-right:8px}.gb{margin-top:3px;color:#efe7da}.gb b{color:#fde047}.gu{color:#f59e0b;font-weight:bold;margin-top:2px}.gw{margin-top:5px;color:#8fdcaa;font-size:13px}
/* 패시브 */
.nodes .chip{cursor:default}
.chip.key{border:1px solid #f59e0b;color:#fde68a}
.chip.asc{border:1px solid #a78bfa;color:#ddd6fe}
.asch .nm{font-size:22px;color:#efe7da;margin:2px 0}.asch .nm b{color:#ffc861}.asct{margin:10px 0 0}.asct .btn{margin:0 6px 4px 0}.ascb{margin:0 auto;min-width:440px}.ascw{position:relative;height:0;margin-top:10px;background:#0d0b09;border-radius:8px;overflow:hidden}.ascw svg{position:absolute;left:0;top:0;width:100%;height:100%}.al{font:56px "Malgun Gothic";fill:#a69b8a;text-anchor:middle}.al.on{font-weight:bold;font-size:62px;fill:#ffe9b8}.al.o{fill:#0d0b09;stroke:#0d0b09;stroke-width:16px;stroke-linejoin:round}.al.s{fill:#7fd7ff}.ab{font:bold 60px "Malgun Gothic";fill:#15120f;text-anchor:middle}.an1{display:flex;padding:8px 0;border-top:1px solid #2a241e}.an1 img{width:36px;height:36px;border-radius:50%;border:2px solid #6b6257;margin:2px 10px 0 4px;flex:none}.an1.big img{width:44px;height:44px;margin-left:0;border-color:#ffc861}.an1 .tx{flex:1 1 0%;width:0}.an1 b{color:#ffe9b8;font-size:15px}.an1 .md{font-size:13px;color:#d9cfbf;line-height:1.55;margin-top:2px}.an1 .ch1{color:#f0b25e}.ascr{margin-top:5px;font-size:13.5px;line-height:1.5}.ascr b{color:#ffc861;margin-right:4px}.ascr.later{color:#968a78}.ascr.later b{color:#8fb4ff}
.chip.nw{background:#3a2a17;color:#fff}
.guide p{margin:5px 0}
.guide .k{color:#fff;font-weight:bold}
.guide ul{margin:4px 0;padding-left:18px}
.guide li{margin:4px 0}
.notes{white-space:pre-wrap;font-size:12px;color:#bcb09e;max-height:420px;overflow:auto}
.hero{text-align:center;padding:60px 20px;color:#968a78}
.impwrap{padding:0 16px 8px}
.impbox{display:flex}
.impbox input{flex:1 1 0%;background:#100e0c;color:#fff;border:1px solid #40372d;border-radius:7px;padding:6px 9px;font-family:"Malgun Gothic";font-size:13px;margin-right:6px}
.btn.go{background:#b06a22;border-color:#b06a22;color:#fff;font-weight:bold}
.btn.bf{border-color:#2e7d4f;color:#9be3b5}
.c-blue{color:#79afff}.c-yellow{color:#f2c94c}.c-green{color:#6ed791}.c-red{color:#ff8278}.c-purple{color:#c896ff}
.znav{display:flex;align-items:center;margin-bottom:10px}
.znav .btn{margin:0 4px 0 0}
.zsel{flex:1 1 auto;min-width:0;margin:0 4px 0 0}
.zt{font-size:22px;font-weight:bold;color:#f6efe3;margin:2px 0 2px}
.zh{font-size:13px;font-weight:bold;color:#bcb09e;margin:14px 0 6px}
.zp{font-size:14px;line-height:1.75;color:#efe7da}
.zp .arr,.zr .arr{color:#a09482;font-size:11px;margin:0 3px}
.zrs{border:1px solid #342d25;border-radius:8px;overflow:hidden}
.zr{display:flex;align-items:flex-start;padding:8px 10px;border-top:1px solid #2c2620;font-size:13px;line-height:1.6;color:#e8e0d2}
.zr:first-child{border-top:0}
.zr .kt{flex:0 0 auto;margin-right:8px}
.ztips{margin:0;padding-left:18px;font-size:13px;line-height:1.7;color:#e8e0d2}
.ztips li{margin-bottom:4px}
.zver{font-size:11px;color:#857a6a;border:1px solid #40372d;border-radius:8px;padding:0 6px;margin-left:4px}
.mapbox{background:#100e0c;border:1px solid #322b23;border-radius:8px;overflow:hidden;line-height:0}
.mapbox img{width:100%;height:auto}
.mtool{margin:8px 0 2px}
.mtool .btn{margin:0 4px 4px 0}
.ovrow{display:flex;flex-wrap:wrap;align-items:center;margin:12px 0 6px;padding-top:10px;border-top:1px solid #322b23}
.ovrow .btn{margin:0 4px 4px 0}
.ovrow select{margin:0 8px 4px 0}
.ovrow .sub{margin:0 4px 4px 4px}
.btn.imp.on{background:#45311a;color:#fff}
.impmsg{padding:6px 10px;border-radius:7px;background:#12301f;color:#9be3b5;font-size:13px}
.impmsg.bad{background:#3d1717;color:#fecaca}
.pricev{max-width:1250px}
.pnm{font-size:19px;font-weight:bold;margin-top:4px}
.c-u{color:#e8a24d}.c-r{color:#f2d04b}.c-m{color:#8fb4ff}.c-g{color:#5ec8b4}
.pbig{font-size:26px;font-weight:bold;color:#6ed791;margin:8px 0 4px}.pbig.dim{color:#c8cdd7}.pbig.bad{color:#ff8c82;font-size:17px}
.pmods{margin:6px 0 0;padding-left:18px;font-size:13px;color:#d9cfbf}.pmods li.off{color:#706657}
.pmods .t{font-size:11px;padding:0 5px;border-radius:4px;background:#2a241e;color:#968a78;margin-right:4px}
.psum{margin-top:10px;font-size:15px}.psum b{color:#6ed791}
.pbadge{font-size:11px;background:#12301f;color:#9be3b5;border-radius:8px;padding:1px 7px;margin-left:4px}
.cmpv{max-width:1500px;margin:0 auto}
.cmprow{display:flex;gap:8px;align-items:center;flex-wrap:wrap;margin-top:6px}
.cmptbl{width:100%;border-collapse:collapse;font-size:13px;margin-top:8px}.gqgrid{display:flex;flex-wrap:wrap;margin:6px -6px 0}.gq{width:31.6%;margin:6px;box-sizing:border-box;vertical-align:top;background:#1b1712;border:1px solid #3a3229;border-radius:10px;padding:10px 12px;font-size:13px}.gq.good{border-color:#2f6b3f}.gq.mid{border-color:#8a6a2a}.gq.bad{border-color:#9a3a2a}.gqh{display:flex;justify-content:space-between;align-items:center;margin-bottom:6px}.gqh b{font-size:15px;color:#f0c27e}.gqb{padding:1px 9px;border-radius:10px;background:#2a241d;font-weight:700}.gq.good .gqb{background:#1f4a2c;color:#9fe0b0}.gq.mid .gqb{background:#4a3a1a;color:#ffd27a}.gq.bad .gqb{background:#4a1f1a;color:#ff9b8a}.gqn{font-weight:700;font-size:14px}.gqn.r-UNIQUE{color:#d9893b}.gqn.r-RARE{color:#e8d36a}.gqn.r-MAGIC{color:#8aa8ff}.gqs{color:#9a8f80;font-size:12px;margin-bottom:4px}.gql{color:#9a8f80;font-size:12px;margin:8px 0 2px}.gq ul{margin:0;padding:0;list-style:none}.gq li{padding:2px 0}.gq li.ok{color:#9fe0b0}.gq li.no{color:#ff9b8a}.gq ul.rest li{color:#857b6c;font-size:12px}.gqnote{color:#c8b48a;font-size:12px;margin-top:6px}.gqstat{margin-top:8px}.gqstat b.good,.gqstat.good{color:#9fe0b0}.gqstat b.bad{color:#ff9b8a}.gqtodo{margin:4px 0 0 18px;padding:0}.gqtodo li{padding:2px 0}.gqtop{display:flex;flex-wrap:wrap;align-items:center;margin-top:6px}.gqtop .gqstat{margin:0 18px 0 0}.gqfirst{color:#ffd27a;margin-right:6px}.gqwrap{display:flex;flex-wrap:wrap;align-items:flex-start;margin-top:10px}.invbox{margin:0 14px 10px 0}.invh{color:#f0c27e;font-weight:700;margin:0 0 6px 2px}.inv{position:relative;width:447px;height:297px;border:1px solid #3a3229;border-radius:8px;background:#17130f;background-image:radial-gradient(ellipse at center,#2a231b 0%,#120f0c 75%)}.invs{position:absolute;display:block;background:#0b0907;border:2px solid #3a3229;border-radius:3px;box-sizing:border-box;text-decoration:none;cursor:pointer}.invs:hover{border-color:#8a7a60}.invs.ok{border-color:#3f9a55}.invs.mid{border-color:#c08a2a}.invs.bad{border-color:#c0402a}.invs.tg{border-color:#4a3f30}.invs.uq{border-color:#a8652a}.invs.sel{box-shadow:0 0 0 3px #f0c27e}.inva{position:absolute;left:4px;top:4px;right:4px;bottom:4px;background-repeat:no-repeat;background-position:center center;background-size:contain}.invs.ghost .inva{opacity:.22}.invb{position:absolute;right:2px;bottom:2px;font-size:11px;font-weight:700;padding:0 4px;border-radius:6px;background:rgba(0,0,0,.8);color:#fff}.invs.ok .invb{color:#9fe0b0}.invs.mid .invb{color:#ffd27a}.invs.bad .invb{color:#ff9b8a}.invt{position:absolute;left:3px;right:3px;top:35%;font-size:11px;color:#c8b48a;text-align:center}.gqdbox{width:440px}.gqcols{display:flex;margin:6px 0 8px;border:1px solid #3a3229;border-radius:6px;background:#15110d}.gqc{width:50%;padding:6px 8px;font-size:12px;line-height:1.5}.gqc+.gqc{border-left:1px solid #3a3229}.gqch{color:#f0c27e;font-weight:700;margin-bottom:3px}.gqc .m{color:#d9cfbf}.gqc .hit{color:#9fe0b0}.gqc .no{color:#ff9b8a}.gqc .bs{color:#857b6c}.gqwrap .w2,.gqwrap .w3,.gqwrap.ws2 .w1,.gqwrap.ws3 .w1{display:none}.gqwrap.ws2 .w2,.gqwrap.ws3 .w3{display:block}.wsbar{display:flex;align-items:center;margin-top:10px}.wsb{display:inline-block;width:30px;line-height:24px;text-align:center;margin-left:6px;border:1px solid #5a4a35;border-radius:5px;color:#c8b48a;text-decoration:none;font-weight:700}.wsb.on{background:#b8732a;border-color:#f0c27e;color:#fff}.wsbar .sub{margin-left:12px}.gsum{margin-top:4px;padding-top:8px;border-top:1px solid #3a3229}.gql2{color:#f0c27e;font-weight:700;font-size:14px;margin:0 0 6px 2px}.gql3{color:#d9cfbf;margin:8px 0 4px 2px}.gchs{display:flex;flex-wrap:wrap}.gch{margin:0 8px 6px 0;padding:4px 10px;border-radius:12px;background:#1b1712;border:1px solid #3a3229}.gch.good b{color:#9fe0b0}.gch.mid b{color:#ffd27a}.gch.bad b{color:#ff9b8a}.gch.bad{border-color:#6a2a20}ul.gmiss{margin:0;padding:0 0 0 2px;list-style:none;columns:2}ul.gmiss li{padding:3px 0}ul.gmiss b{color:#ff9b8a;font-weight:600}.gslot{display:inline-block;margin:0 3px;padding:0 7px;border:1px solid #5a4a35;border-radius:9px;color:#f0c27e;text-decoration:none;font-size:12px}.gslot:hover{background:#3a2f22}.gqhint{color:#ffd27a;font-size:12px;margin:0 0 4px 2px}.gqd{display:none;background:#1b1712;border:1px solid #3a3229;border-radius:10px;padding:12px 14px;font-size:13px}.gqd.on{display:block;border-color:#f0c27e}.gqb.ok{background:#1f4a2c;color:#9fe0b0}.gqb.mid{background:#4a3a1a;color:#ffd27a}.gqb.bad{background:#4a1f1a;color:#ff9b8a}.gqpair{display:flex;margin:4px 0 6px}.gqvs{width:100%;border-collapse:collapse;margin:4px 0 4px;background:#15110d;border:1px solid #3a3229;font-size:12px}.gqvs th{color:#9a8f80;font-weight:400;text-align:left;padding:3px 8px;border-bottom:1px solid #3a3229}.gqvs td{padding:3px 8px;vertical-align:top}.gqvs td b{color:#f0e6d6;font-size:14px}.gqvs .gqvl{color:#f0c27e;font-weight:700;white-space:nowrap}.gqvs td.up{color:#6fcf7f;font-weight:700;white-space:nowrap}.gqvs td.dn{color:#ff7b6b;font-weight:700;white-space:nowrap}.gqvs .gqvsub td{color:#9a8f80;font-size:11px;padding-top:0}.gqvn{color:#9a8f80;font-size:11px;margin:0 0 6px}.gqwrap .gqdbox{width:100%;flex:0 0 100%;margin-top:4px}.gqd.on{display:flex}.gqx1{flex:0 0 380px;width:380px;margin-right:14px}.gqx2{-ms-flex:2 1 0%;flex:2 1 0%;min-width:0;margin-right:14px}.gqx2 .gqcols{margin-top:0}.gqx3{-ms-flex:1 1 0%;flex:1 1 0%;min-width:0}.gqx3 .gql{margin-top:0}.myld{margin-top:8px;font-size:12px}.myld .good{color:#6fcf7f}.gdchips{display:flex;flex-wrap:wrap;gap:8px;margin:8px 0}.gdchip{background:#15110d;border:1px solid #3a3229;border-radius:8px;padding:6px 10px;min-width:110px}.gdchip b{font-size:16px;color:#f0e6d6}.gdchip.bad{border-color:#c0402a}.gdchip.bad b{color:#ff7b6b}.gdchip.mid{border-color:#c08a2a}.gdchip.good{border-color:#3f9a55}.gdtodo{margin:6px 0 0 18px;padding:0}.gdtodo li{margin:0 0 8px;font-size:13px}.gdtodo li b{color:#f0e6d6}.gdtbl td,.gdtbl th{vertical-align:top;text-align:left}.gdadd{display:inline-block;color:#6fcf7f;margin-right:8px}.gdrem{display:inline-block;color:#ff7b6b;margin-right:8px}.gdstar{color:#f0c27e;white-space:nowrap}.gdtree{display:flex;gap:12px;margin-top:8px}.gdcol{flex:1;background:#15110d;border:1px solid #3a3229;border-radius:6px;padding:6px 8px;font-size:12px;line-height:1.6}.gdn{color:#6fcf7f}.gdn.rm{color:#ff7b6b}.gdk{display:inline-block;min-width:34px;color:#9a8f80;font-size:11px}.gdn.key .gdk,.gdn.asc .gdk{color:#f0c27e}.gdslot{border:1px solid #3a3229;border-radius:8px;padding:8px 10px;margin:8px 0;background:#1b1712}.gdsh{margin-bottom:4px}.gdsh b{color:#f0c27e;font-size:14px}.gdlv{font-size:12px;margin:0 6px}.gdlv.s3{color:#ff7b6b}.gdlv.s2{color:#f0a04a}.gdlv.s1{color:#c8b48a}.gdmiss{margin:4px 0;padding-left:4px;list-style:none;font-size:12px}.gdmiss .no{color:#ff7b6b}.gdmiss .low{color:#f0c27e}.gdtip{font-size:12px;background:#2a2116;border-left:3px solid #f0c27e;padding:5px 8px;margin-top:4px}.gdtip b{color:#f0c27e;margin-right:6px}.gdv .gdsl{width:auto;display:block;background:#17130f;border:1px solid #3a3229;border-radius:10px;padding:8px;margin:10px 0}.gdv .gdsl.gbad{border-color:#7a2f22}.gdv .gdsl.gmid{border-color:#7a5a22}.gdv .gdslh{display:flex;align-items:center;gap:8px;margin-bottom:6px}.gdv .gdslh .gdt{color:#f0c27e;font-weight:700;font-size:15px}.gdv .gdtag{font-size:11px;border-radius:10px;padding:1px 8px}.gdv .gdtag.gbad{background:#4a1d16;color:#ff9b8a}.gdv .gdtag.gmid{background:#4a3a16;color:#ffd27a}.gdv .gdpair{display:flex;gap:8px;align-items:flex-start}.gdv .gdpair .gdvs{align-self:center;color:#f0c27e;font-size:20px;font-weight:700}.gdv .gdit{flex:1 1 0;width:47.5%;background:#050403;border:1px solid #4a3f30;border-radius:3px;overflow:hidden;min-width:0}.gdv .gdit .gdwho{font-size:11px;color:#9a8f80;padding:2px 6px;background:#15110d;border-bottom:1px solid #2a241d}.gdv .gdit .gdhd{text-align:center;padding:5px 4px;border-bottom:1px solid #4a3f30}.gdv .gdit.unique .gdhd{background:#2c1a0e;color:#d9893b}.gdv .gdit.rare .gdhd{background:#2c280e;color:#e8d36a}.gdv .gdit.magic .gdhd{background:#161a33;color:#8aa8ff}.gdv .gdit.normal .gdhd{background:#222;color:#ddd}.gdv .gdn1{font-size:14px;font-weight:700}.gdv .gdn2{font-size:12px}.gdv .gdbd{padding:6px 8px;text-align:center}.gdv .gdart{float:right;width:56px;height:90px;margin:0 0 4px 6px;background-size:contain;background-repeat:no-repeat;background-position:center}.gdv .gdprops{color:#8f8f8f;font-size:12px}.gdv .gdpp b{color:#fff;margin-left:5px;font-weight:400}.gdv .gdpp.dps b{color:#ffd27a;font-weight:700}.gdv .gdsep{clear:both;height:1px;margin:5px 12px;background:#5a4a30}.gdv .gdmd{color:#8888ff;font-size:12px;line-height:1.5;margin:1px 0}.gdv .gdmd.rune{color:#b4b4ff}.gdv .gdmd.imp{color:#a3a3ff}.gdv .gdmd.frac{color:#a29162}.gdv .gdmd.des{color:#c27ad4}.gdv .gdmd.craft{color:#7ad4d4}.gdv .gdmd.key{background:#1d2a1a;border-radius:3px;outline:1px solid #3f7a4a}.gdv .gdmd.miss{background:#2a1512;border-radius:3px;outline:1px solid #7a2f22}.gdv .gdmd i{font-style:normal;font-size:10px;color:#0d1a0f;background:#9fe0b0;border-radius:6px;padding:0 4px;margin-left:5px}.gdv .gdmd i.no{background:#ff9b8a;color:#2a0d08}.gdv .gdcorr{color:#d20000;font-size:12px}.gdv .gdit.empty{display:flex;flex-direction:column}.gdv .gdnohave{padding:30px 0;text-align:center;color:#ff9b8a}.gdv .gdadv{color:#d9cfbf;display:flex;gap:8px;margin-top:6px}.gdv .gdadv .gda1,.gdv .gdadv .gda2{flex:1;border-radius:6px;padding:6px 9px;font-size:12px;line-height:1.55}.gdv .gdadv .gda1{background:#2a1512;border:1px solid #5a261d}.gdv .gdadv .gda2{background:#132517;border:1px solid #2c5a36}.gdv .gdadv .gdlb{font-weight:700;margin-bottom:2px}.gdv .gdadv .gda1 .gdlb{color:#ff9b8a}.gdv .gdadv .gda2 .gdlb{color:#9fe0b0}.gdv .gdadv ul{margin:0;padding-left:16px}.gdv .gdadv b{color:#ffd27a}.gqone{display:flex;align-items:center;width:50%}.gqart{position:relative;display:inline-block;width:56px;height:56px;margin-right:8px;flex-shrink:0;left:auto;top:auto;background-color:#0b0907;border:1px solid #3a3229;border-radius:4px}.gqd ul{margin:0;padding:0;list-style:none}.gqd li{padding:2px 0}.gqd li.ok{color:#9fe0b0}.gqd li.low{color:#ffd27a}.gqd li.no{color:#ff9b8a}.gqd ul.rest li{color:#857b6c;font-size:12px}.gqleg{margin-top:8px}.gqlg{display:inline-block;width:10px;height:10px;border:2px solid;border-radius:2px;margin:0 4px 0 8px;vertical-align:middle}.gqlg.ok{border-color:#3f9a55}.gqlg.mid{border-color:#c08a2a}.gqlg.bad{border-color:#c0402a}.upd3{display:flex;flex-wrap:wrap;align-items:center;margin-top:8px}.stp{margin-right:16px}.stp b{display:inline-block;width:20px;height:20px;line-height:20px;text-align:center;border-radius:50%;background:#b8732a;color:#fff;margin-right:6px;font-size:12px}.chg{display:flex;flex-wrap:wrap;margin-top:6px}.chgi{display:flex;align-items:center;width:48%;margin:4px 1% 4px 0;padding:6px;background:#1b1712;border:1px solid #3a3229;border-radius:8px;text-decoration:none;color:#e8dcc8}.chga{position:relative;display:inline-block;width:52px;height:52px;flex-shrink:0;left:auto;top:auto;background-color:#0b0907;border:1px solid #3a3229;border-radius:4px}.chgx{margin:0 6px;color:#f0c27e;font-weight:700}.chgt{margin-left:10px;font-size:13px}.chgt .pl{color:#9fe0b0;font-size:12px}.chgt .mi{color:#857b6c;font-size:12px}
.cmptbl th,.cmptbl td{padding:6px 8px;border-bottom:1px solid #322b23;text-align:right}
.cmptbl th:first-child,.cmptbl td:first-child{text-align:left}
.cmptbl th{color:#968a78;font-weight:600;font-size:12px}
.cmptbl tr.cur td{background:#2b2219}
.cmptbl a{color:#f0b25e;text-decoration:none}
.cmptbl td.good,.rep td.good{color:#4ade80;font-weight:700}.cmptbl td.bad,.rep td.bad{color:#f87171;font-weight:700}.rep td.mid{color:#facc15;font-weight:700}
.rep h1{font-size:18px;margin:6px 0 2px}.rep h2{font-size:15px;margin:0 0 10px}
.rep .head{display:flex;gap:12px;margin:12px 0}.rep .who{flex:1;background:#1b1814;border:1px solid #322b23;border-radius:10px;padding:12px 14px}
.rep .who b{font-size:15px}.rep .who .tag{display:block;margin:0;padding:0;font-size:12px;color:#968a78}
.rep .warn{list-style:none;margin:0;padding:0}.rep .warn li{padding:7px 11px;border-radius:7px;margin:5px 0;font-size:13px}
.rep .warn .bad{background:#3d1717;color:#fecaca}.rep .warn .mid{background:#2f2a12;color:#f4e6a8}.rep .warn .good{background:#12301f;color:#9be3b5}
.rep table{width:100%;border-collapse:collapse;font-size:13px}
.rep th,.rep td{padding:6px 9px;border-bottom:1px solid #322b23;text-align:right;vertical-align:top}
.rep th:first-child,.rep td:first-child{text-align:left}.rep thead th{font-size:12px;color:#968a78}
.rep tr.sec td{background:#2a241e;font-weight:700;text-align:left}
.rep .dot{width:8px;height:8px;margin:0 6px 0 0}.rep .dot.good{background:#4ade80}.rep .dot.mid{background:#facc15}.rep .dot.bad{background:#f87171}
.rep .diffneg{color:#f87171}.rep .diffpos{color:#4ade80}
.rep .grid2{display:flex;gap:14px}.rep .grid2>div{flex:1}
.rep .slot{width:auto;display:flex;gap:12px;padding:10px 0;border-bottom:1px solid #322b23}.rep .slot>div{flex:1}.rep .slot>div:first-child{flex:0 0 90px}
.rep .slot .lbl{font-weight:700}
.rep .item .nm{font-weight:700}.rep .item .bs{font-size:12px;color:#968a78}
.rep .item.UNIQUE .nm{color:#e8a24d}.rep .item.RARE .nm{color:#f2d04b}.rep .item.MAGIC .nm{color:#8fb4ff}
.rep .item ul{margin:5px 0 0;padding-left:16px;font-size:12.5px;color:#d9cfbf}
.rep .t{font-size:11px;padding:0 5px;border-radius:4px;background:#2a241e;color:#968a78;margin-right:4px}
.rep .corr{font-size:11px;color:#f87171;margin-left:6px}
.rep .empty{color:#968a78;font-size:13px}
.rep .chips{display:flex;flex-wrap:wrap;gap:5px}.rep .chip{margin:0}
.rep .chip.key{outline:2px solid #e8a04a}.rep .chip.asc{outline:2px dashed #e8a24d}.rep .chip.miss{background:#3d1717;color:#fecaca}
.rep .pcol h3{font-size:14px;margin:0 0 8px}.rep .pgrid{display:flex;gap:16px}.rep .pgrid>div{flex:1}
.rep .legend{font-size:12px;color:#968a78;margin-top:10px}
.rep .sk{padding:8px 0;border-bottom:1px solid #322b23}.rep .sk .an{font-weight:700}.rep .sk .an.miss{color:#f87171}
.rep .sk .an .main{font-size:11px;background:#b06a22;color:#fff;border-radius:4px;padding:1px 6px;margin-left:6px}
.rep .note{background:none;padding:0;margin:6px 0 0;color:#968a78;font-size:12.5px}
.chtype{display:inline-block;margin-top:4px;font-size:12px;color:#e0b870;border:1px solid #6a5634;border-radius:5px;padding:1px 7px;text-decoration:none}.chtype:hover{background:#2a2218}.chsel{background:#1b1814;color:#d9cfbf;border:1px solid #40372d;border-radius:6px;padding:2px 4px;font-family:"Malgun Gothic";font-size:13px;max-width:340px;margin-top:2px}
body.chaton #main{right:440px}
.btn.ask{background:#45311a;border-color:#b06a22;color:#fff;font-weight:bold}
.btn.ask.on{background:#b06a22}
@media (max-width:1100px){ body.chaton #main{right:0} }
.segs{display:inline-block;margin-left:12px;border:1px solid #40372d;border-radius:7px;overflow:hidden;white-space:nowrap}
.seg{display:inline-block;padding:5px 14px;color:#bcb09e;font-size:13px;background:#1b1814}
.seg.on{background:#45311a;color:#fff;font-weight:bold}
.tov{position:absolute;left:12px;top:12px;max-width:560px;background:rgba(18,22,29,.92);border:1px solid #3a3229;border-radius:10px;padding:10px 12px}
.tasc{margin-top:8px;padding-top:7px;border-top:1px solid #3a3229;font-size:13px;line-height:1.6}.tasc .h{color:#ffc861;font-size:14px}.tasc .tph{display:block;margin-top:5px;color:#8fb4ff;font-size:12.5px}.tasc .tph.on{color:#f0b25e}.tasc .ts b{color:#ffc861;margin-right:6px}.tasc .ts.later{color:#a69b8a}.tasc .ts.later b{color:#8fb4ff}.tasc .pk{background:#ffc861;color:#15120f;border-radius:8px;padding:0 6px;font-weight:bold;font-size:12px}#ascov{position:absolute;left:0;top:0;width:0;height:0;pointer-events:none}#ascov svg{display:block}
.tov .lg{font-size:12px;color:#bcb09e;margin-top:4px}
.dot{display:inline-block;width:10px;height:10px;border-radius:50%;margin:0 4px 0 10px;vertical-align:-1px}
.dot.a{background:#e2bd63;margin-left:0}.dot.w{background:#f0b25e}.dot.k{background:#ffb347}.dot.n{background:#5e5244}.dot.st{background:#7fd7ff}.dot.jw{background:#e0873a;transform:rotate(45deg);border-radius:1px}.dot.dc{background:#4fd1c5}.dot.an{background:#ff7ad9}.dot.w1{background:transparent;border:2px solid #ff9b5e}.dot.w2{background:transparent;border:2px solid #5ec8ff}.dot.w3{background:transparent;border:2px solid #c792ff}
.tl2{margin-top:6px;font-size:12px;color:#bcb09e}
.ttip{position:absolute;display:none;max-width:300px;background:#1b1814;border:1px solid #4c4236;border-radius:8px;padding:8px 10px;font-size:12px;color:#fff;pointer-events:none;box-shadow:0 4px 14px rgba(0,0,0,.5)}
.hero b{display:block;font-size:20px;color:#efe7da;margin-bottom:8px}
/* 좁은 창: 한 줄로 쌓기 */
@media (max-width:1100px){
 #main{display:block;overflow-y:auto;padding:12px 10px 0}
 .col,.col.w2{overflow:visible;padding:0;width:auto}
 .hud .ctl{margin-left:0;text-align:left;width:100%}
 .rates{margin-left:-8px;width:100%}
 .hud>div{margin-right:18px}
}
@media (max-width:560px){ .slot{width:100%} .hud .char .lvl{font-size:26px} .hud .zone .zn{font-size:19px} .tab{padding:9px 12px} }
@media (min-width:1500px){ html,body{font-size:15px} .sk .an{font-size:16px} }
'@

$PanelJs = @'
function pad(n){return n<10?'0'+n:''+n}
function fmt(s){var h=Math.floor(s/3600),m=Math.floor(s%3600/60),x=s%60;return (h>0?h+':'+pad(m):m)+':'+pad(x)}
function tick(){var els=document.querySelectorAll('[data-since]');var now=new Date().getTime();for(var i=0;i<els.length;i++){var s=parseFloat(els[i].getAttribute('data-since'));var b=parseFloat(els[i].getAttribute('data-base')||'0');var cp=parseFloat(els[i].getAttribute('data-cap')||'0');var e=(now-s)/1000;if(cp>0&&e>cp)e=cp;els[i].innerHTML=fmt(Math.max(0,Math.floor(e+b)))}var c=document.getElementById('cool');if(c){var r=Math.ceil((parseFloat(c.getAttribute('data-until'))-now)/1000);if(r>0){c.className='cool wait';c.innerHTML='다음 확인: '+(r>=60?Math.floor(r/60)+'분 '+r%60+'초':r+'초')+' 뒤'}else{c.className='cool';c.innerHTML='다음 확인: 바로 가능 · 5분 안에 '+c.getAttribute('data-left')+'번 더'}}}
function layout(){var t=document.getElementById('top'),m=document.getElementById('main'),c=document.getElementById('chat');if(t&&m){m.style.top=t.offsetHeight+'px'}if(t&&c){c.style.top=t.offsetHeight+'px'}}
var seq=0;
function go(u){seq++;document.title='cmd|'+seq+'|'+u;}
document.onclick=function(e){e=e||window.event;var t=e.target||e.srcElement;while(t&&t.tagName!='A'){t=t.parentNode}if(!t)return true;var h=t.getAttribute('href')||'';var g=h.match(/^javascript:(gq|gws)\((\d+)\)$/);if(g&&window.gq){if(g[1]=='gws'){gws(g[2])}else{gq(g[2])};if(e.preventDefault){e.preventDefault()}e.returnValue=false;return false}var m=h.match(/^javascript:go\('(.*)'\)$/);if(m){go(m[1]);if(e.preventDefault){e.preventDefault()}e.returnValue=false;return false}return true};
setInterval(tick,1000);
function tipEl(t){while(t&&t.getAttribute){if(t.getAttribute('data-tip'))return t;t=t.parentNode}return null}
var tipCur=null;
function tipPos(e){var b=document.getElementById('tipbox');if(!b)return;var w=document.documentElement.clientWidth,h=document.documentElement.clientHeight;var x=e.clientX+16,y=e.clientY+18;if(x+b.offsetWidth>w-6){x=Math.max(6,e.clientX-b.offsetWidth-12)}if(y+b.offsetHeight>h-6){y=Math.max(6,e.clientY-b.offsetHeight-12)}b.style.left=x+'px';b.style.top=y+'px'}
document.addEventListener('mouseover',function(e){if(!document.body)return;var t=tipEl(e.target);var b=document.getElementById('tipbox');if(!b){b=document.createElement('div');b.id='tipbox';document.body.appendChild(b)}if(!t){b.style.display='none';tipCur=null;return}if(t!==tipCur||b.style.display!='block'){tipCur=t;b.innerHTML=t.getAttribute('data-tip');b.style.display='block'}tipPos(e)});
document.addEventListener('mousemove',function(e){if(tipCur){tipPos(e)}});
window.onload=function(){layout();tick()};
window.onresize=layout;
'@

function To-Ms([datetime]$t) { ([DateTimeOffset]$t).ToUnixTimeMilliseconds() }
function Fmt-Span([timespan]$s) {
    if ($s.TotalSeconds -lt 0) { $s = [timespan]::Zero }
    if ($s.TotalHours -ge 1) { '{0}:{1:00}:{2:00}' -f [int][Math]::Floor($s.TotalHours), $s.Minutes, $s.Seconds } else { '{0}:{1:00}' -f $s.Minutes, $s.Seconds }
}
# ? 버튼을 누르면 자세한 설명이 열림 (평소에는 짧게)
$script:HelpOpen = @{}
function Help-Btn([string]$id) { $c = 'qbtn'; if ($script:HelpOpen.ContainsKey($id)) { $c += ' on' }; "<a class=""$c"" href=""javascript:go('app://help/$id')"" title=""자세히 보기"">?</a>" }
function Help-Box([string]$id, [string]$html) { if ($script:HelpOpen.ContainsKey($id)) { "<div class=""helpbox"">$html</div>" } else { '' } }
function Card([string]$title, [string]$right, [string]$body) {
    $r = ''; if ($right) { $r = "<span class=""r"">$right</span>" }
    "<div class=""card""><div class=""ch""><span class=""t"">$title</span>$r</div>$body</div>"
}

# 이번 캐릭터 캠페인 시작 위치 (G1_1 마지막 진입)
function Test-Mine($v) { $null -eq $v.Char -or $v.Char -eq $script:Cfg.Char }
function Get-RunStart { for ($i = $script:Visits.Count - 1; $i -ge 0; $i--) { if ($script:Visits[$i].Id -eq 'G1_1' -and (Test-Mine $script:Visits[$i])) { return $i } }; -1 }

# 방문 기록 → 지역별 머문 시간 (다음 지역으로 넘어갈 때까지)
# 실제 플레이 시간: 지역을 옮긴 사이 시간을 더하되, 한 번에 15분 넘는 빈 시간(자리 비움·게임 끔)은 15분까지만
$PlayCap = [timespan]::FromMinutes(15)
function Get-VisitDurations([int]$from) {
    $list = @()
    for ($i = [Math]::Max(0, $from); $i -lt $script:Visits.Count; $i++) {
        $v = $script:Visits[$i]
        if (-not (Test-Mine $v)) { continue }
        $end = Get-Date; $live = $true
        if ($i + 1 -lt $script:Visits.Count) { $end = $script:Visits[$i + 1].Time; $live = $false }
        $du = $end - $v.Time; if ($du -gt $PlayCap) { $du = $PlayCap }; if ($du.Ticks -lt 0) { $du = [timespan]::Zero }
        $list += [pscustomobject]@{ Id = $v.Id; Level = $v.Level; Time = $v.Time; Dur = $du; Live = $live }
    }
    $list
}

function Render-Top {
    $lv = Get-CurLevel
    $who = '캐릭터 감지 전 · 게임에서 레벨이 오르면 표시돼요 · <a href="javascript:go(''app://char/__type'')">이름 직접 적기</a>'
    if ($script:Char.Name) { $who = "$(Esc $script:Char.Name) · $(Esc $script:Char.Class)" }
    if ($script:Chars.Count -ge 1) {
        $all = @($script:Chars.Values | Where-Object { $_.Level } | Sort-Object { $_.Seen } -Descending)
        $mine = @($all | Where-Object { (Test-MyChar $_.Name) -or $_.Name -eq $script:Cfg.Char })
        $others = @(); if ($script:Cfg.ShowOthers) { $others = @($all | Where-Object { -not ((Test-MyChar $_.Name) -or $_.Name -eq $script:Cfg.Char) } | Select-Object -First 20) }
        $opt = { param($c) $sel = ''; if ($c.Name -eq $script:Cfg.Char) { $sel = ' selected' }; "<option value=""$(Esc $c.Name)""$sel>$(Esc $c.Name)$(if ($c.Class) { ' · ' + (Esc $c.Class) }) · Lv $($c.Level) · $($c.Seen.Month)/$($c.Seen.Day)</option>" }
        $opts = '<optgroup label="내 캐릭터">' + (($mine | ForEach-Object { & $opt $_ }) -join '') + '</optgroup>'
        if ($others.Count) { $opts += '<optgroup label="다른 사람 (파티원 등) · 고르면 내 캐릭터로 추가">' + (($others | ForEach-Object { & $opt $_ }) -join '') + '</optgroup>' }
        $tools = ''
        if ($script:Cfg.ShowOthers) { $tools += '<option value="__others">다른 사람 이름 숨기기</option>' } else { $tools += '<option value="__others">내 캐릭터가 목록에 없으면 → 다른 이름도 보기</option>' }
        if ($mine.Count -gt 1) { $tools += '<option value="__forget">지금 캐릭터는 내 캐릭터가 아님 (목록에서 빼기)</option>' } elseif ($script:Cfg.Char) { $tools += '<option value="__forget">지금 캐릭터는 내 캐릭터가 아님 → 다른 이름에서 내 캐릭터 고르기</option>' }
        $tools += '<option value="__type">내 캐릭터가 목록에 없으면 → 이름 직접 적기</option>'
        $opts += "<optgroup label=""설정"">$tools</optgroup>"
        $who = "<select class=""chsel"" title=""캐릭터 바꾸기 · 내 캐릭터가 레벨업하면 자동으로 그 캐릭터로 바뀌어요"" onchange=""go('app://char/'+encodeURIComponent(this.value))"">$opts</select><br><a class=""chtype"" href=""javascript:go('app://char/__type')"" title=""게임 기록에 레벨업이 없으면 캐릭터 이름을 몰라요. 이름과 레벨을 적으면 그 캐릭터로 바뀌어요"">내 캐릭터가 안 보이면 → 이름 직접 적기</a>"
        $lf = $null; try { $lf = Get-Item -LiteralPath $script:Cfg.LogPath -ErrorAction Stop } catch {}
        if ($lf) { $ago = Format-Ago $lf.LastWriteTime; $who += " <a class=""chtype"" href=""javascript:go('app://logpick')"" title=""지금 읽는 게임 기록: $(Esc $lf.FullName) · 지역이나 레벨이 안 바뀌면 게임 설치 폴더 logs 안의 KakaoClient.txt(카카오) 또는 Client.txt를 골라 주세요"">게임 기록 파일 바꾸기 (마지막 기록 $(Esc $ago))</a>" }
    }
    $lvTxt = '–'; if ($lv) { $lvTxt = "Lv $lv" }
    $manual = ''; if ($script:ManualLevel -gt 0) { $manual = ' <span class="mid" style="font-size:13px">미리보기</span>' }

    # 현재 지역 + 레벨 적정도
    $zone = '<div class="lbl">현재 지역</div><div class="zn">–</div><div class="sub">게임에서 지역을 이동하면 표시돼요</div>'
    if ($script:Area) {
        $a = $script:Area
        $pills = ''
        if ($a.Act) { $an = "액트 $($a.Act)"; if ($a.Kind -eq 'cruel') { $an = "잔혹 액트 $($a.Act)" }; $pills += "<span class=""pill"">$an</span>" }
        $pills += "<span class=""pill"">몬스터 Lv $($script:AreaLevel)</span><span class=""pill"">머문 시간 <span data-since=""$(To-Ms $script:AreaSince)""></span></span>"
        $fit = ''
        if ($lv -and $script:AreaLevel -and -not $a.IsTown -and $a.Kind -ne 'hideout') {
            $diff = $lv - $script:AreaLevel
            $pos = ([Math]::Max(-6, [Math]::Min(6, $diff)) + 6) / 12 * 100
            if ($diff -le -3) { $msg = "<span class=""bad"">지역보다 $(-$diff)레벨 낮음 · 위험해요, 한두 레벨 올리고 가세요</span>" }
            elseif ($diff -le 1) { $msg = '<span class="ok">레벨 적당 · 경험치 효율 최고 구간</span>' }
            elseif ($diff -le 4) { $msg = "<span class=""mid"">지역보다 $($diff)레벨 높음 · 몹 다 잡지 말고 진행</span>" }
            else { $msg = "<span class=""hot"">지역보다 $($diff)레벨 높음 · 경험치 손해, 다음 지역으로</span>" }
            $fit = '<div class="gwrap"><div class="gauge"><span style="width:29.2%;background:#7f1d1d"></span><span style="width:33.3%;background:#166534"></span><span style="width:25%;background:#854d0e"></span><span style="width:12.5%;background:#9a3412"></span></div>' +
                   "<div class=""gmark"" style=""left:$([Math]::Round($pos,1))%""></div></div><div class=""fit"">$msg</div>"
        }
        $zone = "<div class=""lbl"">현재 지역</div><div class=""zn"">$(Esc $a.Name)</div><div>$pills</div>$fit"
    }

    # 시간
    $time = '<div class="lbl">캠페인 시간</div><div class="tm">–</div><div class="sub">새 캐릭터로 시작하면 실제 플레이한 시간만 재요</div>'
    $rs = Get-RunStart
    if ($rs -ge 0) {
        $durs = @(Get-VisitDurations $rs); $sum = 0.0; $camp = $null; $liveT = Get-Date; $actT = $null
        if ($script:Area -and $script:Area.Act) { foreach ($d in $durs) { if ($d.Id -match "^G$($script:Area.Act)_") { $actT = $d.Time; break } } }
        $actSum = 0.0; $actLive = $false
        foreach ($d in $durs) {
            if ($null -eq $camp -and $d.Id -match '^Map') { $camp = $sum }
            if ($d.Live) { $liveT = $d.Time; if ($actT) { $actLive = $true } } else { $sum += $d.Dur.TotalSeconds; if ($actT -and $d.Time -ge $actT) { $actSum += $d.Dur.TotalSeconds } }
        }
        $cap = [int]$PlayCap.TotalSeconds; $liveMs = To-Ms $liveT
        $tm = "<div class=""tm"" data-since=""$liveMs"" data-base=""$([int]$sum)"" data-cap=""$cap""></div>"
        if ($null -ne $camp) {
            $cs = [timespan]::FromSeconds($camp); $ct = '{0}:{1:00}:{2:00}' -f [int][Math]::Floor($cs.TotalHours), $cs.Minutes, $cs.Seconds
            $time = "<div class=""lbl"">플레이 시간</div>$tm<div class=""sub"">캠페인 완료 $ct · 사망 $(Get-Deaths)회</div>"
        } else {
            $actNow = ''; if ($actT) { $actNow = "액트 $($script:Area.Act) <span data-since=""$liveMs"" data-base=""$([int]$actSum)"" data-cap=""$cap""></span> · " }
            $time = "<div class=""lbl"">캠페인 시간</div>$tm<div class=""sub"">$($actNow)사망 $(Get-Deaths)회</div>"
        }
    }

    $pin = 'btn'; if ($script:Cfg.TopMost) { $pin += ' on' }
    $fillTxt = '모니터 꽉 채우기'; if ($script:IsFilled) { $fillTxt = '창 모드로' }
    $askC = 'btn ask'; if ($script:Cfg.ChatOpen) { $askC += ' on' }
    $gearC = 'btn gear'; if ($script:Cfg.Tab -eq 'settings') { $gearC += ' on' }
    $askBtn = ''; if (Test-Path -LiteralPath $ClaudeExe) { $askBtn = "<a class=""$askC"" href=""javascript:go('app://chat/toggle')"">질문하기</a>" }
    $updBtn = ''; $nv = Get-NewVersion; if ($nv) { $updBtn = "<a class=""btn upd"" href=""javascript:go('app://update')"">새 버전 v$(Esc $nv) 업데이트</a>" }
    $verTxt = ''; $vv = Get-ShownVersion; if ($vv) { $verTxt = " <span>$vv</span>" }
    $ctl = "<div class=""brand"">POEEUNE$verTxt<a class=""$gearC"" href=""javascript:go('app://tab/settings')"" title=""설정 (단축키)""><span class=""gi"">⚙</span> 설정</a></div>$updBtn$askBtn<a class=""btn"" href=""javascript:go('app://fill')"">$fillTxt</a><a class=""$pin"" href=""javascript:go('app://topmost')"">항상 위</a><a class=""btn"" href=""javascript:go('app://reload')"">새로고침</a>"

    $tabA = 'tab'; $tabB = 'tab'; $tabC = 'tab'; $tabD = 'tab'; $tabE = 'tab'; if ($script:Cfg.Tab -eq 'build') { $tabB += ' on' } elseif ($script:Cfg.Tab -eq 'price') { $tabC += ' on' } elseif ($script:Cfg.Tab -eq 'loot') { $tabD += ' on' } elseif ($script:Cfg.Tab -eq 'end') { $tabE += ' on' } elseif ($script:Cfg.Tab -ne 'settings') { $tabA += ' on' }
    $ldBadge = ''; $lt = @($script:Loot | Where-Object { $_.T.Date -eq (Get-Date).Date }); if ($lt.Count) { $ls = Get-LootSum $lt; if ($ls.Div -gt 0) { $ldBadge = " <span class=""pbadge"">≈ $(Format-Amt $ls.Div) 신성</span>" } else { $ldBadge = " <span class=""pbadge"">$($lt.Count)개</span>" } }
    $pcBadge = ''; if ($script:PC -and $script:PC.Result -and $script:PC.Result.Amt) { $pcBadge = " <span class=""pbadge"">$(Format-Amt $script:PC.Result.Amt) $(Esc (Get-CurText $script:PC.Result.Cur))</span>" }
    $extra = ''; if ($script:Cfg.Tab -eq 'build') { $extra = Render-BuildTop }
    "<div id=""top""><div class=""hud""><div class=""char""><div class=""lbl"">캐릭터</div><div class=""lvl"">$lvTxt$manual</div><div class=""who"">$who</div></div>" +
    "<div class=""zone"">$zone</div><div class=""time"">$time</div><div class=""ctl"">$ctl</div></div>" +
    "<div class=""tabs""><a class=""$tabA"" href=""javascript:go('app://tab/act')"">액트 가이드</a><a class=""$tabE"" href=""javascript:go('app://tab/end')"">엔드게임 가이드</a><a class=""$tabB"" href=""javascript:go('app://tab/build')"">빌드 가이드</a><a class=""$tabC"" href=""javascript:go('app://tab/price')"">시세 확인$pcBadge</a><a class=""$tabD"" href=""javascript:go('app://tab/loot')"">오늘 획득$ldBadge</a>$(Render-Rates)</div>$(Render-HelperBar)$(Render-MechBar)$extra</div>"
}

# 빌드별 주얼 추천 (POEEUNE가 고른 것. 빌드 원작자 추천이 아님). 키 = 빌드 링크에 들어 있는 글자
# 옵션 이름은 거래소 검색 이름 그대로. 근거: poe2db 1.0 주얼 옵션 목록 + 빌드 파일의 주요 패시브
$JewelPick = @{
    'prozureofficial-4985/Prozuuuuu' = @{
        Best = '루비'
        Rows = @(
            ,@('앞', '철퇴 사용 시 피해 #% 증가', '9~12%', '이 빌드 공격이 전부 철퇴라 다 적용돼요')
            ,@('앞', '공격 피해 #% 증가 (또는 근접 피해 / 일반 물리 피해)', '8~12%', '셋 다 똑같이 적용돼요. 싼 것으로')
            ,@('뒤', '철퇴의 기절 축적 #% 증가', '16~24%', '강력 기절 상태의 적에게 더 세지는 패시브가 많아요 (두개골 타쇄자, 과열의 일격)')
            ,@('뒤', '함성 재사용 대기시간 회복 속도 #% 증가', '8~12%', '지옥불 함성을 더 자주. 생존이 부족하면 생명력 흡수량 #% 증가로')
        )
        Alt = '2순위 에메랄드: 공격 속도 #% 증가 (2~4%) · 공격 피해 #% 증가 · 희귀 및 고유 적 명중 시 피해 #% 증가 (12~18%)'
        Avoid = '주얼에는 생명력 최대치가 안 붙어요. 치명타 피해 보너스는 이 빌드에 효과가 적고, 격노 관련 옵션은 격노 III(격노가 최대치가 아닐 때 공격 속도 증가)과 맞지 않을 수 있어요.'
    }
}
# 주얼 카드: 이 단계에서 찍는 주얼 칸, 빌드 파일에 적힌 주얼, 빈 칸 안내
function Render-JewelCard($g, $p, $prev) {
    if (-not $p -or -not @($p.Nodes).Count) { return '' }
    $lay = $null; try { $lay = Get-TreeLayout $p.TreeVersion } catch {}; if (-not $lay) { return '' }
    $sk = @(@($p.Nodes) | ForEach-Object { [string]$_ } | Where-Object { $lay.Nodes.ContainsKey($_) -and $lay.Nodes[$_]['isJewelSocket'] } | Select-Object -Unique)
    if (-not $sk.Count) { return '' }
    $old = @(); if ($prev -and $prev.Pob -and $prev.Pob -ne $p) { $old = @(@($prev.Pob.Nodes) | ForEach-Object { [string]$_ }) }
    $rows = ''; $empty = 0; $new = 0
    foreach ($id in $sk) {
        $tag = ''; if ($old.Count -and $old -notcontains $id) { $tag = '<span class="tag new">이번 단계에서 새로 찍음</span>'; $new++ }
        $jw = $null; if ($p.Sockets -and $p.Sockets.ContainsKey($id)) { $jw = $p.Sockets[$id] }; if (-not $jw -and $p.Sockets -and $p.Sockets.ContainsKey([int]$id)) { $jw = $p.Sockets[[int]$id] }
        if ($jw) {
            $nm = $jw.Name; if (-not $nm) { $nm = $jw.Base }; $nm = Tr $nm
            $md = @($jw.Mods | Select-Object -First 5 | ForEach-Object { "<span title=""$(Esc $_.Text)"">$(Esc (Tr-GearMod $_.Text))</span>" }) -join '<br>'
            $rows += "<div class=""slot""><div class=""in $($jw.Rarity)""><div class=""sl"">주얼 칸$tag</div><div class=""nm"">$(Esc $nm)</div><div class=""md"">$md</div></div></div>"
        } else { $empty++; $rows += "<div class=""slot""><div class=""in""><div class=""sl"">주얼 칸$tag</div><div class=""nm"" style=""color:#968a78"">빈 칸</div></div></div>" }
    }
    $tip = '<div class="sub" style="line-height:1.7;margin-top:6px">· 칸 위치는 [패시브 트리] 보기에서 주얼 표시로 보여요.'
    if ($empty) {
        $tip += '<br>· <b>이 빌드 파일에는 넣을 주얼이 적혀 있지 않아요.</b> 칸만 찍혀 있어요.'
        if ($g.Link -match '^https?://') { $tip += "<br>· 원작자가 실제로 낀 주얼은 <a href=""$(Esc $g.Link)"">원작자 캐릭터 페이지</a>에서 볼 수 있어요." }
    }
    $tip += '</div>'
    $jp = $null; foreach ($k in $JewelPick.Keys) { if ([string]$g.Link -like "*$k*") { $jp = $JewelPick[$k]; break } }
    if ($jp) {
        $tr = ($jp.Rows | ForEach-Object { "<tr><td style=""color:#968a78;padding:3px 8px 3px 0;white-space:nowrap"">$($_[0]) 옵션</td><td style=""padding:3px 8px 3px 0""><b style=""color:#f0c27e"">$(Esc $_[1])</b> <span style=""color:#968a78"">$(Esc $_[2])</span><br><span class=""sub"">$(Esc $_[3])</span></td></tr>" }) -join ''
        $tip += "<div style=""margin-top:10px;border-top:1px solid #40372d;padding-top:8px""><div style=""font-weight:bold;color:#e8a04a"">POEEUNE 추천 · $(Esc $jp.Best) 주얼 <span class=""sub"" style=""font-weight:normal"">(빌드 원작자 추천이 아니에요)</span></div><table style=""margin-top:4px"">$tr</table><div class=""sub"" style=""line-height:1.7;margin-top:4px"">· 옵션 4개가 다 맞으면 비싸요. 2~3개만 맞아도 충분해요.<br>· $(Esc $jp.Alt)<br>· $(Esc $jp.Avoid)</div></div>"
    }
    $right = "$($sk.Count)칸"; if ($new) { $right += " · 새로 $($new)칸" }
    Card '주얼' $right "<div class=""gear"">$rows</div>$tip"
}

# ---------------------------------------------------------------- 엔드게임 탭 (엔드게임안내.txt를 읽어 보여 줌)
$EndFile = Join-Path $PanelDir '엔드게임안내.txt'
function Fmt-End([string]$s) { [regex]::Replace((Format-P2W $s), '\*\*(.+?)\*\*', '<b>$1</b>') }
# 요새 퀘스트 위치 지도 (엔드게임안내.txt의 [요새지도] 줄 자리). 장소 좌표: PoExile 아틀라스 지도의 게임 자료 값 → X=(동+12700)*0.0725, Y=(11900-북)*0.0587+30
function Get-FortMap {
    $sb = New-Object Text.StringBuilder
    $txt = { param($x, $y, $t, $size, $fill, $anchor) "<text x=""$x"" y=""$y"" font-size=""$size"" font-weight=""bold"" text-anchor=""$anchor"" fill=""#000"" stroke=""#0d0b09"" stroke-width=""6"" stroke-linejoin=""round"">$t</text><text x=""$x"" y=""$y"" font-size=""$size"" font-weight=""bold"" text-anchor=""$anchor"" fill=""$fill"">$t</text>" }
    [void]$sb.Append('<div style="position:relative;overflow:hidden;width:100%;padding-bottom:80.2%;margin:8px 0"><svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1060 850" preserveAspectRatio="xMidYMid meet" style="position:absolute;left:0;top:0;width:100%;height:100%;overflow:hidden;background:#0f0e0c;border-radius:6px">')
    # 성벽 안 네 구역: 앞마당 · 서쪽 · 가운데 · 동쪽
    foreach ($r in @(@('466,825 280,675 846,224 1033,371', '#232b1c'), @('31,481 218,330 460,522 272,675', '#1f2a2c'), @('229,327 411,173 675,389 493,538', '#2b2233'), @('414,167 600,18 845,213 660,362', '#1f2a2c'))) { [void]$sb.Append("<polygon points=""$($r[0])"" fill=""$($r[1])"" stroke=""#8a5a3c"" stroke-width=""9"" stroke-linejoin=""round""/><polygon points=""$($r[0])"" fill=""none"" stroke=""#3a2418"" stroke-width=""3"" stroke-dasharray=""7,7""/>") }
    foreach ($z in @(@(890, 400, '앞마당'), @(225, 560, '서쪽 구역'), @(540, 325, '안쪽 성벽'), @(690, 190, '동쪽 구역'))) { [void]$sb.Append("<text x=""$($z[0])"" y=""$($z[1])"" font-size=""20"" text-anchor=""middle"" fill=""#7d7364"">$($z[2])</text>") }
    # 가는 길
    foreach ($p in @(@('M921,728 L811,707 L760,604 L606,480', '#f0c27e'), @('M606,480 L396,612 L158,446', '#6fb7ff'), @('M606,480 L770,309 L555,128', '#6fb7ff'), @('M606,480 Q440,470 352,326 L426,269 L486,383', '#d79bff'))) { [void]$sb.Append("<path d=""$($p[0])"" fill=""none"" stroke=""#0d0b09"" stroke-width=""9""/><path d=""$($p[0])"" fill=""none"" stroke=""$($p[1])"" stroke-width=""4"" stroke-dasharray=""12,8""/>") }
    # 시작 쪽
    [void]$sb.Append('<rect x="905" y="713" width="32" height="32" fill="#f0c27e" stroke="#0d0b09" stroke-width="3"/><circle cx="811" cy="707" r="11" fill="#f0c27e" stroke="#0d0b09" stroke-width="3"/>')
    [void]$sb.Append((& $txt 921 776 '지구라트 피난처' 25 '#ffffff' 'middle') + (& $txt 921 802 '시작하는 곳' 20 '#a89c8a' 'middle') + (& $txt 790 716 '선도자 탑' 22 '#d9cfbf' 'end'))
    # 번호 · 이름 (번호가 2개면 두 번 가는 곳)
    foreach ($m in @(
        @(760, 604, '1', '#f0c27e', '고대 관문', '성벽으로 들어가는 문', 792, 606, 'start'),
        @(396, 612, '3', '#6fb7ff', '서쪽 관문', '', 426, 628, 'start'),
        @(158, 446, '4', '#6fb7ff', '서쪽 수수께끼 석실', '지오너 백작', 158, 496, 'middle'),
        @(770, 309, '5', '#6fb7ff', '동쪽 관문', '', 802, 317, 'start'),
        @(555, 128, '6', '#6fb7ff', '동쪽 수수께끼 석실', '도리아니', 587, 126, 'start'),
        @(352, 326, '8', '#d79bff', '가부장의 전당', '', 345, 374, 'middle'),
        @(426, 269, '9', '#d79bff', '가모장의 전당', '', 426, 237, 'middle'),
        @(486, 383, '10', '#d79bff', '기원의 탑', '신성의 중재자', 518, 384, 'start'))) {
        [void]$sb.Append("<circle cx=""$($m[0])"" cy=""$($m[1])"" r=""22"" fill=""$($m[3])"" stroke=""#0d0b09"" stroke-width=""4""/><text x=""$($m[0])"" y=""$($m[1] + 9)"" font-size=""25"" font-weight=""bold"" text-anchor=""middle"" fill=""#17120d"">$($m[2])</text>")
        [void]$sb.Append((& $txt $m[6] $m[7] $m[4] 25 '#ffffff' $m[8])); if ($m[5]) { [void]$sb.Append((& $txt $m[6] ($m[7] + 25) $m[5] 20 $m[3] $m[8])) }
    }
    [void]$sb.Append('<circle cx="588" cy="480" r="22" fill="#f0c27e" stroke="#0d0b09" stroke-width="4"/><text x="588" y="489" font-size="25" font-weight="bold" text-anchor="middle" fill="#17120d">2</text><circle cx="630" cy="480" r="22" fill="#ff7a66" stroke="#0d0b09" stroke-width="4"/><text x="630" y="489" font-size="25" font-weight="bold" text-anchor="middle" fill="#17120d">7</text>')
    [void]$sb.Append((& $txt 609 530 '불타는 거석' 25 '#ffffff' 'middle') + (& $txt 609 555 '재의 중재자' 20 '#ff9a88' 'middle'))
    [void]$sb.Append('<text x="24" y="40" font-size="20" fill="#a89c8a">위쪽 = 북쪽 (게임 아틀라스 화면과 같은 방향)</text></svg></div>')
    $sb.ToString()
}
function Render-End {
    if (-not (Test-Path -LiteralPath $EndFile)) { return '<div class="col"><div class="hero"><b>엔드게임안내.txt 파일이 없어요</b>프로그램 폴더에 엔드게임안내.txt가 있어야 해요.</div></div>' }
    $lines = @([IO.File]::ReadAllLines($EndFile, [Text.Encoding]::UTF8)) + @('[끝]')
    $cols = New-Object Collections.ArrayList; $col = New-Object Text.StringBuilder; $b = New-Object Text.StringBuilder
    $title = $null; $right = ''; $inTbl = $false; $inOv = $false
    foreach ($raw in $lines) {
        $l = $raw.TrimEnd()
        if ($l -match '^#\s') { continue }
        if ($l -eq '[오버레이]') { $inOv = $true }; if ($inOv) { if ($l -eq '[오버레이끝]') { $inOv = $false }; continue }
        $isRow = $l -match '^\|'
        if ($inTbl -and -not $isRow) { [void]$b.Append('</table>'); $inTbl = $false }
        if ($l -match '^## (.+)$' -or $l -eq '[열]' -or $l -eq '[끝]') {
            $hd = $null; if ($l -match '^## (.+)$') { $hd = $Matches[1] }
            if ($null -ne $title) { [void]$col.Append((Card (Fmt-End $title) (Fmt-End $right) $b.ToString())) }
            $title = $null; $right = ''; [void]$b.Clear()
            if ($null -eq $hd) { if ($col.Length) { [void]$cols.Add($col.ToString()) }; $col = New-Object Text.StringBuilder; continue }
            $tp = $hd -split '\s*\|\s*', 2; $title = $tp[0]; if ($tp.Count -gt 1) { $right = $tp[1] }
            continue
        }
        if (-not $l.Trim()) { continue }
        if ($isRow) {
            $cells = @($l.Trim().Trim('|') -split '\|' | ForEach-Object { $_.Trim() })
            $tag = 'td'; if (-not $inTbl) { [void]$b.Append('<table class="egt">'); $inTbl = $true; $tag = 'th' }
            [void]$b.Append('<tr>' + (($cells | ForEach-Object { "<$tag>$(Fmt-End $_)</$tag>" }) -join '') + '</tr>'); continue
        }
        if ($l -match '^### (.+)$') { $hd = $Matches[1]; $ic = ''; foreach ($mk in $Mech.Keys) { if ($hd -match ("^\{@\w+\." + $Mech[$mk][0] + "\}")) { $ic = Get-MechImgTag $mk 44 } }; [void]$b.Append("<div class=""egh"">$ic$(Fmt-End $hd)</div>"); continue }
        if ($l -eq '[요새지도]') { [void]$b.Append((Get-FortMap)); continue }
        if ($l -match '^- (.+)$') { [void]$b.Append("<div class=""egl"">· $(Fmt-End $Matches[1])</div>"); continue }
        if ($l -match '^! (.+)$') { [void]$b.Append("<div class=""egw"">⚠ $(Fmt-End $Matches[1])</div>"); continue }
        if ($l -match '^@ (.+)$') { [void]$b.Append("<div class=""sub"" style=""margin-top:6px;line-height:1.6"">$(Fmt-End $Matches[1])</div>"); continue }
        if ($l -match '^src: (.+)$') { $sp = $Matches[1] -split '\s*\|\s*', 2; if ($sp.Count -gt 1 -and $sp[1] -match '^https?://') { [void]$b.Append("<div class=""egl"">· <a href=""$(Esc $sp[1])"">$(Esc $sp[0])</a></div>") } else { [void]$b.Append("<div class=""egl"">· $(Esc $sp[0])</div>") }; continue }
        [void]$b.Append("<div class=""egl"">$(Fmt-End $l)</div>")
    }
    $btn = '<div style="margin:0 0 10px"><a class="btn" href="javascript:go(''app://atlas'')">아틀라스 패시브 트리 보기 (그림)</a></div>'
    $h = ''; $i = 0; foreach ($c in $cols) { if ($i -eq 0) { $c = $btn + (Render-EndPlan) + $c }; $h += "<div class=""col"" id=""c$i"">$c</div>"; $i++ }
    $h
}

# ---------------------------------------------------------------- 기믹 (엔드게임 오버레이 · 엔드게임 탭 그림)
# 키 = 이름, 그림 번호(아틀라스 트리 아이콘 시트), 색, 게임 위 창 두 줄(POEEUNE가 게임 설명을 줄인 글), 지도에서 말하면 그 기믹이 있다는 NPC(게임 자료의 기믹 퀘스트 NPC)
$Mech = [ordered]@{
    abyss      = @('심연', 79, '#62d36a', '땅의 틈 주변 약해진 몬스터를 잡으면 틈이 닫혀요', '다 닫으면 구덩이에서 심연 몬스터와 보상이 나와요', @('도사리는 생물', '구덩이의 군주'))
    ritual     = @('의식', 0, '#ff7a66', '제단 원 안에서 몬스터를 잡고 의식을 켜요', '쌓인 공물 점수로 제단에서 보상을 사요', @('이퍼', '젤리나'))
    expedition = @('탐험', 72, '#e8b35a', '폭발물을 설치해 땅속 보물과 몬스터를 파내요', '터뜨린 유적의 속성이 나오는 몬스터·상자에 붙어요', @('대닉', '로그', '마코루', '그위넨'))
    breach     = @('균열', 8, '#c08cff', '보라색 균열을 건드리면 열려요. 안의 몬스터를 잡을수록 오래 열려요', '충분히 잡으면 센 몬스터가 나오고, 다 잡으면 닫혀요', @('아일리트', '제쉬트의 총사령관 브룬'))
    delirium   = @('환영', 24, '#d6dde8', '거울을 지나가면 안개가 퍼져요. 안개 안에 있어야 유지돼요', '안개 속 희귀·고유 몬스터가 환영 악마를 불러내요', @('장로 매덕스'))
    temple     = @('사원', 62, '#7fe07f', '바알 등대를 켜면 앗지리의 사원에 들어갈 수 있어요', '사원의 방은 들어갈 때마다 일부가 무너져요', @())
    conq       = @('정복자', -1, '#f0c27e', '바릭과 함께 요새를 세우고 성을 공성하는 이번 리그 콘텐츠예요', '성은 경비병을 다 잡아야 공격할 수 있어요', @('바릭', '여명의 법관 알테아'))
}
$AtlasFile = Join-Path $PanelDir '아틀라스트리.json'; $AtlasImg = Join-Path $PanelDir '아틀라스그림.jpg'
$script:AtlasJs = $null; $script:AtlasImgB64 = $null; $script:AtlasSprite = $null; $script:MechIconB64 = @{}; $script:AView = ''; $script:MechSeen = @()
function Get-AtlasSprite { if (-not $script:AtlasSprite -and (Test-Path -LiteralPath $AtlasImg)) { try { $script:AtlasSprite = [Drawing.Image]::FromStream((New-Object IO.MemoryStream (, [IO.File]::ReadAllBytes($AtlasImg)))) } catch {} }; $script:AtlasSprite }
function Get-MechIcon([int]$i, [int]$px) {
    $sp = Get-AtlasSprite; if (-not $sp -or $i -lt 0) { return $null }
    $b = New-Object Drawing.Bitmap($px, $px); $g = [Drawing.Graphics]::FromImage($b); $g.InterpolationMode = 'HighQualityBicubic'; $g.SmoothingMode = 'AntiAlias'
    $pa = New-Object Drawing.Drawing2D.GraphicsPath; $pa.AddEllipse(0, 0, $px - 1, $px - 1); $g.SetClip($pa)
    $g.DrawImage($sp, (New-Object Drawing.Rectangle 0, 0, $px, $px), (New-Object Drawing.Rectangle (($i % 10) * 48), ([Math]::Floor($i / 10) * 48), 48, 48), 'Pixel'); $g.ResetClip()
    $pn = New-Object Drawing.Pen([Drawing.Color]::FromArgb(255, 150, 120, 70), 2); $g.DrawEllipse($pn, 1, 1, $px - 3, $px - 3); $pn.Dispose(); $pa.Dispose(); $g.Dispose(); $b
}
function Get-MechImgTag([string]$key, [int]$px) {
    if (-not $Mech.Contains($key)) { return '' }; $i = [int]$Mech[$key][1]; if ($i -lt 0) { return '' }
    if (-not $script:MechIconB64.ContainsKey($key)) { $b = Get-MechIcon $i 64; if (-not $b) { return '' }; $ms = New-Object IO.MemoryStream; $b.Save($ms, [Drawing.Imaging.ImageFormat]::Png); $b.Dispose(); $script:MechIconB64[$key] = [Convert]::ToBase64String($ms.ToArray()) }
    "<img class=""mico"" style=""width:$($px)px;height:$($px)px"" src=""data:image/png;base64,$($script:MechIconB64[$key])"" alt="""">"
}
# 지도 안에서 기믹 NPC가 말하면 그 기믹이 있다고 봄 (게임 로그 글만 읽음)
function Scan-Mech($parts) {
    if (-not $script:Area -or $script:Area.Id -notmatch '^(Map|Conquerors_)') { return $false }
    $st = 0; for ($i = $parts.Count - 1; $i -ge 0; $i--) { if ($parts[$i].IndexOf('Generating level', [StringComparison]::Ordinal) -ge 0) { $st = $i + 1; break } }
    $l = @($script:MechSeen); $ch = $false
    for ($i = $st; $i -lt $parts.Count; $i++) {
        $pl = $parts[$i]; if ($pl.IndexOf('[INFO Client', [StringComparison]::Ordinal) -lt 0) { continue }
        foreach ($mk in $Mech.Keys) { if ($l -contains $mk) { continue }; foreach ($sp in $Mech[$mk][5]) { if ($pl.IndexOf("] $($sp): ", [StringComparison]::Ordinal) -ge 0) { $l += $mk; $ch = $true; break } } }
    }
    if ($ch) { Set-MechSeen $l }
    $ch
}
# 이 지도에 있는 기믹 (패널에서 직접 체크하거나 NPC 대사로 앎). 같은 지도(지역+시드)에 다시 들어오면 그대로
$script:MechBySeed = @{}
function Set-MechSeen($list) {
    $script:MechSeen = @($list | Select-Object -Unique)
    if ($script:Area) { if ($script:MechBySeed.Count -gt 300) { $script:MechBySeed.Clear() }; $script:MechBySeed["$($script:Area.Id)|$($script:AreaSeed)"] = @($script:MechSeen) }
}
function Test-EndMap { [bool]($script:Area -and $script:Area.Id -match '^(Map|Conquerors_)' -and $script:Area.Id -notmatch '(?i)hideout') }
function Get-MapTitle {
    $id = $script:Area.Id; $nm = (Get-AreaInfo $id).Name
    if ($script:Ko -and $script:Ko.ContainsKey('maps') -and $script:Ko['maps'].ContainsKey($id) -and $script:Ko['maps'][$id][0]) { $nm = [string]$script:Ko['maps'][$id][0] }
    if ($script:AreaLevel -ge 65 -and $id -match '^Map[A-Z]') { $nm += " · $($script:AreaLevel - 64)등급" }
    $nm
}
# 패널 위쪽 줄: 지금 지도의 기믹 체크 버튼
function Render-MechBar {
    if (-not (Test-EndMap) -or $script:Cfg.Tab -ne 'act') { return '' }
    $h = "<div class=""mbar""><span>지금 지도 <b>$(Esc (Get-MapTitle))</b> · 게임 오른쪽 '지도 콘텐츠'에 보이는 기믹을 눌러 주세요</span>"
    foreach ($k in 'abyss', 'ritual', 'expedition', 'breach', 'delirium', 'temple') { $c = 'mb'; if ($script:MechSeen -contains $k) { $c += ' on' }; $h += "<a class=""$c"" href=""javascript:go('app://mech/$k')"">$(Get-MechImgTag $k 26)$($Mech[$k][0])</a>" }
    if ($script:MechSeen.Count) { $h += "<a class=""btn"" href=""javascript:go('app://mech/clear')"">지우기</a>" }
    $h += "<span class=""sub"">누르면 게임 위 안내 창에 설명이 떠요 · 게임 안에서 <b>$(Key-Label (Get-Key 'scan'))</b> 한 번 누르면 저절로 체크</span>"
    if (Test-ScanMsg) { $h += "<div class=""mscan"">$(Esc $script:ScanMsg)</div>" }
    for ($i = 0; $i -lt $script:ScanPending.Count; $i++) {
        $h += "<div class=""mpend""><img src=""data:image/png;base64,$($script:ScanPending[$i].B64)"" alt=""""><span>이 아이콘은 무엇인가요? 한 번만 알려 주면 다음부터 저절로 알아봐요</span>"
        foreach ($k in $ScanLabels.Keys) { $h += "<a class=""mb"" href=""javascript:go('app://scanlab/$($i):$k')"">$(if ($Mech.Contains($k)) { Get-MechImgTag $k 22 })$($ScanLabels[$k])</a>" }
        $h += '</div>'
    }
    $h + '</div>'
}$P2ScanCs = @'
using System; using System.Drawing; using System.Drawing.Imaging; using System.Runtime.InteropServices;
// 지도 콘텐츠 읽기 도우미: 사용자가 키를 한 번 누를 때 한 번만 쓰임 (자동 반복 없음)
public static class P2Scan {
    [StructLayout(LayoutKind.Sequential)] struct RECT { public int L, T, R, B; }
    [StructLayout(LayoutKind.Sequential)] struct PT { public int X, Y; }
    [DllImport("user32.dll")] static extern bool GetClientRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] static extern bool ClientToScreen(IntPtr h, ref PT p);
    // 게임 창 안쪽(화면 좌표): x, y, 너비, 높이
    public static int[] ClientRect(IntPtr h) { RECT r; GetClientRect(h, out r); PT p = new PT(); ClientToScreen(h, ref p); return new int[] { p.X, p.Y, r.R - r.L, r.B - r.T }; }
    static float[] Gray(Bitmap b) {
        int w = b.Width, h = b.Height; float[] g = new float[w * h];
        BitmapData d = b.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
        try { byte[] px = new byte[d.Stride * h]; Marshal.Copy(d.Scan0, px, 0, px.Length);
            for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) { int i = y * d.Stride + x * 4; g[y * w + x] = (px[i] + px[i + 1] + px[i + 2]) / 3f; } }
        finally { b.UnlockBits(d); }
        return g;
    }
    // 글자 그림(tpl)이 hay 안 어디에 가장 비슷하게 있는지 (정규화 상관). 돌려줌: x, y, 점수(×1000)
    public static int[] FindLabel(Bitmap hay, Bitmap tpl) {
        int W = hay.Width, H = hay.Height, w = tpl.Width, h = tpl.Height; if (w > W || h > H) return new int[] { -1, -1, 0 };
        float[] a = Gray(hay), t = Gray(tpl); int n = w * h; double tm = 0; for (int i = 0; i < n; i++) tm += t[i]; tm /= n;
        double tv = 0; float[] tc = new float[n]; for (int i = 0; i < n; i++) { tc[i] = (float)(t[i] - tm); tv += tc[i] * tc[i]; } if (tv < 1) return new int[] { -1, -1, 0 };
        double[] s1 = new double[(W + 1) * (H + 1)], s2 = new double[(W + 1) * (H + 1)];
        for (int y = 0; y < H; y++) { double r1 = 0, r2 = 0; for (int x = 0; x < W; x++) { double v = a[y * W + x]; r1 += v; r2 += v * v; s1[(y + 1) * (W + 1) + x + 1] = s1[y * (W + 1) + x + 1] + r1; s2[(y + 1) * (W + 1) + x + 1] = s2[y * (W + 1) + x + 1] + r2; } }
        double best = -2; int bx = -1, by = -1;
        for (int y = 0; y + h <= H; y++) for (int x = 0; x + w <= W; x++) {
            int i0 = y * (W + 1) + x, i1 = y * (W + 1) + x + w, i2 = (y + h) * (W + 1) + x, i3 = (y + h) * (W + 1) + x + w;
            double sm = s1[i3] - s1[i1] - s1[i2] + s1[i0], sq = s2[i3] - s2[i1] - s2[i2] + s2[i0]; double hv = sq - sm * sm / n; if (hv < 50) continue;
            double num = 0; for (int yy = 0; yy < h; yy++) { int ro = (y + yy) * W + x, to = yy * w; for (int xx = 0; xx < w; xx++) num += tc[to + xx] * a[ro + xx]; }
            double c = num / Math.Sqrt(tv * hv); if (c > best) { best = c; bx = x; by = y; }
        }
        return new int[] { bx, by, (int)(best * 1000) };
    }
    // 24×24 아이콘 → RGB 배열 (원 안쪽만 비교에 씀)
    public static int[] Rgb(Bitmap b) {
        int[] r = new int[b.Width * b.Height * 3]; int k = 0;
        for (int y = 0; y < b.Height; y++) for (int x = 0; x < b.Width; x++) { Color c = b.GetPixel(x, y); r[k++] = c.R; r[k++] = c.G; r[k++] = c.B; }
        return r;
    }
    // 두 아이콘의 차이 (원 안쪽 픽셀 평균 차이). 작을수록 같음
    public static double Diff(int[] p, int[] q, int size) {
        double s = 0; int n = 0; double c = (size - 1) / 2.0, rr = (size / 2.0) * (size / 2.0);
        for (int y = 0; y < size; y++) for (int x = 0; x < size; x++) { if ((x - c) * (x - c) + (y - c) * (y - c) > rr) continue; int i = (y * size + x) * 3; s += Math.Abs(p[i] - q[i]) + Math.Abs(p[i + 1] - q[i + 1]) + Math.Abs(p[i + 2] - q[i + 2]); n += 3; }
        return n > 0 ? s / n : 999;
    }
    // 가운데가 거의 단색이면 빈 칸
    public static double CenterStd(int[] p, int size) {
        double s = 0, q = 0; int n = 0; int a = size / 4, b = size - size / 4;
        for (int y = a; y < b; y++) for (int x = a; x < b; x++) { int i = (y * size + x) * 3; double v = (p[i] + p[i + 1] + p[i + 2]) / 3.0; s += v; q += v * v; n++; }
        double m = s / n; return Math.Sqrt(Math.Max(0, q / n - m * m));
    }
}

'@
# ---------------------------------------------------------------- 지도 콘텐츠 읽기 (단축키 한 번 = 화면 오른쪽 칸 한 번 찍기)
# 게임 오른쪽 '지도 콘텐츠' 줄의 아이콘을 기준 그림과 맞춰 봄. 키를 누를 때만 한 번 읽고, 자동으로 반복하지 않음.
$ScanShipFile = Join-Path $PanelDir '지도콘텐츠기준.json'
$script:ScanRefs = $null; $script:ScanTpl = $null; $script:ScanGeo = $null; $script:ScanPending = New-Object Collections.ArrayList; $script:ScanMsg = ''; $script:ScanMsgAt = $null; $script:ScanFound = @()
$ScanLabels = [ordered]@{ abyss = '심연'; ritual = '의식'; expedition = '탐험'; breach = '균열'; delirium = '환영'; temple = '사원'; boss = '지도 보스'; other = '그 밖 (무시)' }
function Get-ScanUserFile { Join-Path $DataDir '지도콘텐츠_내가알려준것.json' }
function Load-ScanRefs {
    if ($script:ScanRefs) { return }
    $ser = New-Object System.Web.Script.Serialization.JavaScriptSerializer; $ser.MaxJsonLength = [int]::MaxValue
    $script:ScanRefs = New-Object Collections.ArrayList
    foreach ($f in $ScanShipFile, (Get-ScanUserFile)) {
        if (-not (Test-Path -LiteralPath $f)) { continue }
        try {
            $j = $ser.DeserializeObject([IO.File]::ReadAllText($f, [Text.Encoding]::UTF8))
            if ($j['tpl'] -and -not $script:ScanTpl) { $script:ScanTpl = [Drawing.Image]::FromStream((New-Object IO.MemoryStream (, [Convert]::FromBase64String([string]$j['tpl'])))); $script:ScanGeo = $j['geo'] }
            foreach ($r in @($j['refs'])) { $bm = [Drawing.Bitmap]::FromStream((New-Object IO.MemoryStream (, [Convert]::FromBase64String([string]$r[1])))); [void]$script:ScanRefs.Add(@([string]$r[0], [P2Scan]::Rgb($bm), [string]$r[1])); $bm.Dispose() }
        } catch {}
    }
}
function Resize-Bmp($src, [int]$x, [int]$y, [int]$w, [int]$h, [int]$ow, [int]$oh) {
    $o = New-Object Drawing.Bitmap($ow, $oh, [Drawing.Imaging.PixelFormat]::Format32bppArgb); $g = [Drawing.Graphics]::FromImage($o); $g.InterpolationMode = 'HighQualityBicubic'; $g.PixelOffsetMode = 'HighQuality'
    $g.DrawImage($src, (New-Object Drawing.Rectangle 0, 0, $ow, $oh), (New-Object Drawing.Rectangle $x, $y, $w, $h), 'Pixel'); $g.Dispose(); $o
}
function To-B64Png($bm) { $ms = New-Object IO.MemoryStream; $bm.Save($ms, [Drawing.Imaging.ImageFormat]::Png); [Convert]::ToBase64String($ms.ToArray()) }
# strip = 게임 창 오른쪽 띠 그림, s = 게임 창 높이 / 1080. 돌려줌: @{ Ok; Icons = @(@{ Label; Diff; B64 }) ; Score }
function Read-MapContent($strip, [double]$s) {
    Load-ScanRefs
    if (-not $script:ScanTpl) { return @{ Ok = $false; Why = '기준 파일(지도콘텐츠기준.json)이 없어요' } }
    $tw = [Math]::Max(8, [int][Math]::Round($script:ScanTpl.Width * $s)); $th = [Math]::Max(4, [int][Math]::Round($script:ScanTpl.Height * $s))
    $tp = Resize-Bmp $script:ScanTpl 0 0 $script:ScanTpl.Width $script:ScanTpl.Height $tw $th
    $lw = [Math]::Min($strip.Width, [int](150 * $s)); $hay = Resize-Bmp $strip ($strip.Width - $lw) 0 $lw $strip.Height $lw $strip.Height   # 글자는 오른쪽 끝 가까이에만 있음
    $f = [P2Scan]::FindLabel($hay, $tp); $tp.Dispose(); $hay.Dispose()
    if ($f[0] -lt 0 -or $f[2] -lt 550) { return @{ Ok = $false; Why = "'지도 콘텐츠' 글자를 못 찾았어요"; Score = $f[2] } }
    $geo = $script:ScanGeo; $cy = $f[1] + $th / 2.0 + [double]$geo['dy'] * $s; $r = [double]$geo['r'] * $s; $side = [int][Math]::Round(2 * 0.8 * $r)
    $icons = @()
    for ($k = 0; $k -lt 16; $k++) {
        $cx = ($strip.Width - $lw) + $f[0] + $tw - [double]$geo['lr'] * $s - $k * [double]$geo['sp'] * $s   # 아이콘은 글자 오른쪽 끝에 맞춰 줄 섬
        $x0 = [int][Math]::Round($cx - $side / 2.0); $y0 = [int][Math]::Round($cy - $side / 2.0)
        if ($x0 -lt 0 -or $y0 -lt 0 -or $y0 + $side -gt $strip.Height) { break }
        $ic = Resize-Bmp $strip $x0 $y0 $side $side 24 24; $px = [P2Scan]::Rgb($ic)
        if ([P2Scan]::CenterStd($px, 24) -lt 14) { $ic.Dispose(); break }
        $best = $null; $bd = 999.0
        foreach ($rf in $script:ScanRefs) { $d = [P2Scan]::Diff($px, $rf[1], 24); if ($d -lt $bd) { $bd = $d; $best = $rf[0] } }
        $lab = $null; if ($bd -lt 30) { $lab = $best }
        $icons += @{ Label = $lab; Diff = [Math]::Round($bd, 1); B64 = (To-B64Png $ic) }; $ic.Dispose()
    }
    @{ Ok = $true; Icons = $icons; Score = $f[2] }
}

$script:ScanHits = 0; $script:ScanDone = ''
function Ensure-Scan { if (-not ('P2Scan' -as [type])) { Add-Type -TypeDefinition $P2ScanCs -ReferencedAssemblies System.Drawing } }
# 단축키를 누를 때 한 번: 게임 창 오른쪽 띠만 한 번 찍어서 읽음
function Invoke-MapScan {
    $lg = Join-Path $DataDir '지도캐시\지도콘텐츠기록.txt'; $a = "$((Get-Date).ToString('HH:mm:ss')) area=$($script:Area.Id) seed=$($script:AreaSeed)"
    try { Invoke-MapScanCore } catch { $script:ScanMsg = "읽기 오류: $($_.Exception.Message)"; $script:ScanMsgAt = Get-Date; $a += " ERR line $($_.InvocationInfo.ScriptLineNumber): $($_.Exception.Message)" }
    try { [IO.File]::AppendAllText($lg, "$a | $($script:ScanMsg)`r`n", (New-Object Text.UTF8Encoding $true)) } catch {}
}
function Invoke-MapScanCore {
    $script:ScanMsgAt = Get-Date
    if (-not (Test-EndMap)) { $script:ScanMsg = '지도 안에서 누르면 오른쪽 지도 콘텐츠를 읽어요'; return }
    try { Ensure-Scan } catch { $script:ScanMsg = '읽기 도구를 준비하지 못했어요'; return }
    if ($env:PANEL_SCANFILE) {
        # 시험용: 저장해 둔 스크린샷에서 읽기 (실제 화면은 찍지 않음)
        $src = [Drawing.Image]::FromFile($env:PANEL_SCANFILE); $sc = $src.Height / 1080.0; if ($env:PANEL_SCANSCALE) { $sc = [double]$env:PANEL_SCANSCALE }
        $sw = [Math]::Min($src.Width, [int](700 * $sc)); $strip = Resize-Bmp $src ($src.Width - $sw) 0 $sw $src.Height $sw $src.Height; $src.Dispose()
    } else {
        $p = @(Get-Process -Name 'PathOfExile*' -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero })
        if (-not $p.Count) { $script:ScanMsg = '게임 창을 못 찾았어요'; return }
        $rc = [P2Scan]::ClientRect($p[0].MainWindowHandle); if ($rc[2] -lt 400 -or $rc[3] -lt 300) { $script:ScanMsg = '게임 창이 너무 작아요'; return }
        $sc = $rc[3] / 1080.0; $sw = [Math]::Min($rc[2], [int](700 * $sc)); $sy = [int]($rc[3] * 0.08); $sh = [int]($rc[3] * 0.78)
        # 우리 창이 찍히지 않게 잠깐 숨김
        $hid = @(); foreach ($o in $script:Ov, $script:BOv, $script:PcOv) { if ($o -and $o.Visible) { $o.Hide(); $hid += $o } }
        $strip = New-Object Drawing.Bitmap($sw, $sh)
        try { if ($hid.Count) { [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 80 }; $g = [Drawing.Graphics]::FromImage($strip); $g.CopyFromScreen($rc[0] + $rc[2] - $sw, $rc[1] + $sy, 0, 0, $strip.Size); $g.Dispose() }
        catch { $script:ScanMsg = '화면을 읽지 못했어요'; $strip.Dispose(); foreach ($o in $hid) { $o.Show() }; return }
        foreach ($o in $hid) { $o.Show() }
    }
    try { $strip.Save((Join-Path $DataDir '지도콘텐츠_마지막.png'), [Drawing.Imaging.ImageFormat]::Png) } catch {}
    $res = $null; try { $res = Read-MapContent $strip $sc } catch { $res = @{ Ok = $false; Why = "읽다가 문제가 생겼어요 ($($_.Exception.Message))" } }
    $strip.Dispose()
    if (-not $res.Ok) { $script:ScanMsg = "$($res.Why) · 지도 화면(메뉴·창을 닫은 상태)에서 다시 눌러 주세요"; return }
    $script:ScanDone = "$($script:Area.Id)|$($script:AreaSeed)"
    $found = @(); $script:ScanPending.Clear()
    foreach ($ic in $res.Icons) { if ($ic.Label) { $found += $ic.Label } else { [void]$script:ScanPending.Add($ic) } }
    $mech = @($found | Where-Object { $Mech.Contains($_) }); if ($mech.Count) { Set-MechSeen (@($script:MechSeen) + $mech) }
    $script:ScanFound = $found
    $nm = @($found | Where-Object { $_ -ne 'other' } | ForEach-Object { $ScanLabels[$_] }); $tx = "지도 콘텐츠 $(@($res.Icons).Count)개 읽음"
    if ($nm.Count) { $tx += ': ' + ($nm -join ' · ') }
    if ($script:ScanPending.Count) { $tx += " · 모르는 아이콘 $($script:ScanPending.Count)개 (패널에서 한 번만 알려 주세요)" }
    if (-not @($res.Icons).Count) { $tx = '지도 콘텐츠 아이콘이 없어요' }
    $script:ScanMsg = $tx
}
# 모르는 아이콘에 이름 붙이기 → 다음부터 저절로 앎 (내 설정 폴더에 저장)
function Add-ScanRef([int]$i, [string]$lab) {
    if ($i -lt 0 -or $i -ge $script:ScanPending.Count -or -not $ScanLabels.Contains($lab)) { return }
    $ic = $script:ScanPending[$i]; Ensure-Scan; Load-ScanRefs
    $ser = New-Object System.Web.Script.Serialization.JavaScriptSerializer; $ser.MaxJsonLength = [int]::MaxValue
    $uf = Get-ScanUserFile; $refs = New-Object Collections.ArrayList
    if (Test-Path -LiteralPath $uf) { try { foreach ($r in @($ser.DeserializeObject([IO.File]::ReadAllText($uf, [Text.Encoding]::UTF8))['refs'])) { [void]$refs.Add(@([string]$r[0], [string]$r[1])) } } catch {} }
    [void]$refs.Add(@($lab, $ic.B64))
    try { [IO.File]::WriteAllText($uf, $ser.Serialize(@{ v = 1; refs = $refs.ToArray() }), (New-Object Text.UTF8Encoding $false)) } catch {}
    $bm = [Drawing.Bitmap]::FromStream((New-Object IO.MemoryStream (, [Convert]::FromBase64String($ic.B64)))); [void]$script:ScanRefs.Add(@($lab, [P2Scan]::Rgb($bm), $ic.B64)); $bm.Dispose()
    $script:ScanPending.RemoveAt($i)
    if ($Mech.Contains($lab) -and (Test-EndMap)) { Set-MechSeen (@($script:MechSeen) + $lab) }
    $script:ScanMsg = "기억했어요: $($ScanLabels[$lab]) · 다음부터 저절로 알아봐요"; $script:ScanMsgAt = Get-Date
}
function Test-ScanMsg { [bool]($script:ScanMsg -and $script:ScanMsgAt -and ((Get-Date) - $script:ScanMsgAt).TotalSeconds -lt 12) }
function Get-HideoutOvRows {
    $rows = New-Object Collections.ArrayList
    [void]$rows.Add(@('title', '은신처'))
    [void]$rows.Add(@('dim', '지도에 들어가면 지도 이름 · 등급 · 보스 · 기믹이 여기에 나와요'))
    [void]$rows.Add(@('head', '기믹 그림'))
    [void]$rows.Add(@('icons', 'abyss,ritual,expedition,breach,delirium,temple'))
    [void]$rows.Add(@('dim', '쉬움: 심연·의식·탐험 · 어려움: 균열·환영'))
    [void]$rows.Add(@('dim', '처음엔 기믹 하나만 골라 그 트리 포인트를 모아요 (outputlag)'))
    if (Test-ScanMsg) { [void]$rows.Add(@('warn', $script:ScanMsg)) }
    [void]$rows.Add(@('dim', '자세한 설명은 POEEUNE [엔드게임] 탭'))
    , $rows
}
# F3으로 켰는데 이 지역에 보여 줄 안내가 없으면, 켜졌다는 표시를 5초만 보여 줌
function Test-OvToast { [bool]($script:OvToast -and $script:OvToastAt -and ((Get-Date) - $script:OvToastAt).TotalSeconds -lt 5) }# 게임 위 안내 창: 엔드게임 지도
function Get-EndOvRows {
    $rows = New-Object Collections.ArrayList; $id = $script:Area.Id
    $nm = (Get-AreaInfo $id).Name; $mi = $null
    if ($script:Ko -and $script:Ko.ContainsKey('maps') -and $script:Ko['maps'].ContainsKey($id)) { $mi = $script:Ko['maps'][$id]; if ($mi[0]) { $nm = [string]$mi[0] } }
    $tr = ''; if ($script:AreaLevel -ge 65 -and $id -match '^Map[A-Z]') { $tr = " · $($script:AreaLevel - 64)등급" }
    [void]$rows.Add(@('title', "$nm$tr"))
    $sub = @(); if ($mi) { if ($mi[1]) { $sub += "보스 $($mi[1])" }; if ($mi[2]) { $sub += "환경 $($mi[2])" } }; if ($sub.Count) { [void]$rows.Add(@('dim', ($sub -join ' · '))) }
    $sp = $null
    if ($id -match '^MapPrecursorTower') { $sp = @('선도자 탑', '끝 보스를 잡으면 선도자 봉화가 켜져 주변 지도가 드러나요', '서판과 아틀라스 패시브 포인트를 받아요') }
    elseif ($id -match 'Monolith') { $sp = @('불타는 거석', '성채 3곳에서 모은 위기 조각으로 도전하는 곳이에요', '') }
    elseif ($id -match 'Citadel') { $sp = @('성채', '철·구리·돌의 성채를 완료해 위기 조각 3개를 모아요', '다 모으면 불타는 거석에 도전할 수 있어요') }
    elseif ($id -match '^MapUberBoss_') { $sp = @('최종 보스 지역', '기믹·엔드게임의 큰 보스가 있는 곳이에요', '') }
    elseif ($id -match '^MapUnique') { $sp = @('고유 지도', '특별한 보상이 있는 지도예요', '') }
    elseif ($id -match '^Conquerors_') { $sp = @('정복자 요새', '이번 리그 콘텐츠예요', '경비병을 다 잡아야 성을 공격할 수 있어요') }
    if ($sp) { [void]$rows.Add(@('head', $sp[0])); [void]$rows.Add(@('text', $sp[1])); if ($sp[2]) { [void]$rows.Add(@('text', $sp[2])) } }
    foreach ($k in $script:MechSeen) { $m = $Mech[$k]; [void]$rows.Add(@('mech', $k, "$($m[0]) 있음", $m[3], $m[4])) }
    $scanned = $script:ScanDone -eq "$id|$($script:AreaSeed)"
    if (-not $script:MechSeen.Count) {
        if ($scanned) { [void]$rows.Add(@('head', '이 지도엔 기믹이 없어요')); [void]$rows.Add(@('text', '지도 보스만 잡으면 돼요')) }
        else { [void]$rows.Add(@('warn', "$(Key-Label (Get-Key 'scan')) 한 번 누르면 이 지도 기믹을 읽어요")); [void]$rows.Add(@('dim', '게임 오른쪽 위 지도 콘텐츠 아이콘을 읽어서 여기 알려 줘요')) }
    }
    if ((Test-ScanMsg) -and -not ($scanned -and $script:ScanMsg -like '지도 콘텐츠*')) { [void]$rows.Add(@('warn', $script:ScanMsg)) }
    if (Test-EndArea) { Add-EndStepRows $rows $false }
    [void]$rows.Add(@('dim', '자세한 설명은 POEEUNE [엔드게임] 탭'))
    , $rows
}
# ---------------------------------------------------------------- 엔드게임 순서 (엔드게임안내.txt의 [오버레이] 칸) → 게임 위 엔드게임 창 + 엔드게임 탭 체크 목록
# 액트 안내 창과 켜기/끄기 · 위치 · 너비를 따로 기억함 (설정 이름 앞에 E)
$script:EndPlan = $null; $script:EndPlanAt = $null; $script:EndSeenKey = ''; $script:EndReachKey = ''; $script:EndReach = $false
function Get-EndPlan {
    $t = $null; if (Test-Path -LiteralPath $EndFile) { $t = (Get-Item -LiteralPath $EndFile).LastWriteTime.Ticks }
    if ($script:EndPlan -and $script:EndPlanAt -eq $t) { return $script:EndPlan }
    $steps = @(); $tips = @(); $ph = ''; $side = $false; $in = $false
    if ($t) {
        foreach ($raw in [IO.File]::ReadAllLines($EndFile, [Text.Encoding]::UTF8)) {
            $l = $raw.Trim()
            if ($l -eq '[오버레이]') { $in = $true; continue }; if ($l -eq '[오버레이끝]') { break }
            if (-not $in) { continue }
            if ($l -match '^=(=?)\s*(.+)$') { $side = [bool]$Matches[1]; $ph = $Matches[2]; continue }
            if ($l -match '^~\s*(.+)$') { $tips += $Matches[1]; continue }
            if ($l -match '^\*\s*(.+)$') {
                $c = @($Matches[1] -split '\s*\|\s*'); if ($c.Count -lt 2) { continue }
                $steps += [pscustomobject]@{ Id = "end_$($c[0])"; Phase = $ph; Side = $side; T = $c[1]; D = $(if ($c.Count -gt 2) { $c[2] } else { '' }); Areas = @($(if ($c.Count -gt 3) { $c[3] -split '[,\s]+' | Where-Object { $_ } })) }
            }
        }
    }
    $script:EndPlanAt = $t; $script:EndPlan = [pscustomobject]@{ Steps = $steps; Tips = $tips }
    $script:EndPlan
}
function Test-EndDone($st) { $script:Cfg.Checks -contains $st.Id }
# 이 캐릭터가 엔드게임에 들어간 적이 있는지 (은신처는 액트 중에도 가므로 구분)
function Test-EndReached {
    $k = "$($script:Cfg.Char)|$($script:Visits.Count)|$($script:Cfg.Checks.Count)"
    if ($k -ne $script:EndReachKey) {
        $script:EndReachKey = $k
        $script:EndReach = [bool](@($script:Cfg.Checks | Where-Object { $_ -like 'end_*' }).Count -or @($script:Visits | Where-Object { $_.Id -match '^(Map[A-Z]|G_Endgame)' -and (Test-Mine $_) }).Count)
    }
    $script:EndReach
}
function Test-EndArea {
    if (-not $script:Area) { return $false }; $id = [string]$script:Area.Id
    if ($id -match '^(Map|G_Endgame)') { return $true }
    if ($id -match '(?i)hideout') { return (Test-EndReached) }
    ($script:AreaLevel -ge 65 -and $id -notmatch '^(C_)?G\d')
}
# 지금 게임 위 안내 창이 쓰는 설정 이름: 엔드게임이면 E가 붙은 것
function Get-OvK([string]$n) { if (Test-EndArea) { "E$n" } else { $n } }
# 지금 캐릭터가 (새로 키우기 시작한 뒤로) 들어간 지역
function Get-EndVisits { $rs = Get-RunStart; $from = [datetime]::MinValue; if ($rs -ge 0) { $from = $script:Visits[$rs].Time }; @($script:Visits | Where-Object { $_.Time -ge $from -and (Test-Mine $_) }) }
function Test-EndVisited($st) { foreach ($a in $st.Areas) { if (@($script:EndIds | Where-Object { $_ -like $a }).Count) { return $true } }; $false }
# 순서 상관없이 갈 수 있는 곳: 왼쪽에 들어갔어도 오른쪽은 끝났다고 볼 수 없음
$EndNot = @{ end_ge = @('end_gw', 'end_cw'); end_ce = @('end_gw', 'end_cw'); end_hf = @('end_hm'); end_divine = @('end_hm', 'end_hf') }
$script:EndIds = @()
# 깬 뒤 나오는 대사가 있거나, 뒤 단계 장소에 들어갔으면 → 저절로 체크 (한 번만, 직접 지운 체크는 존중)
function Update-EndSeen {
    if (-not $script:Cfg.Char) { return $false }
    $n = $script:Visits.Count; $k = "$($script:Cfg.Char)|$n|$($script:EndEv.Count)"; if ($n) { $k += "|$($script:Visits[$n - 1].Time.Ticks)" }
    if ($k -eq $script:EndSeenKey) { return $false }; $script:EndSeenKey = $k
    $chg = $false; $pl = Get-EndPlan; $vs = @(Get-EndVisits); $script:EndIds = @($vs | ForEach-Object { $_.Id } | Select-Object -Unique); $got = @{}
    foreach ($o in @(@('end_vault', @('end_gw', 'end_cw', 'end_ge', 'end_ce')), @('end_halls', @('end_hm', 'end_hf')))) {   # 1.0.60에서 한 줄이던 것
        if ($script:Cfg.Checks -contains $o[0]) { $script:Cfg.Checks = @(@($script:Cfg.Checks | Where-Object { $_ -ne $o[0] }) + $o[1] | Select-Object -Unique); $chg = $true }
    }
    foreach ($e in $script:EndEv) { if ($vs -contains $e.Visit) { foreach ($x in $e.Ids) { $got[$x] = 1 } } }
    foreach ($side in $false, $true) {
        $ss = @($pl.Steps | Where-Object { $_.Side -eq $side })
        for ($i = 1; $i -lt $ss.Count; $i++) { if (Test-EndVisited $ss[$i]) { $not = @($EndNot[$ss[$i].Id]); for ($m = 0; $m -lt $i; $m++) { if ($not -notcontains $ss[$m].Id) { $got[$ss[$m].Id] = 1 } } } }
    }
    foreach ($st in $pl.Steps) {
        if (-not $got[$st.Id]) { continue }
        $q = "$($script:Cfg.Char)|$($st.Id)"; if ($script:Cfg.AutoSeen.ContainsKey($q)) { continue }
        $script:Cfg.AutoSeen[$q] = 1; $chg = $true; if (-not (Test-EndDone $st)) { $script:Cfg.Checks = @($script:Cfg.Checks) + $st.Id }
    }
    if ($chg -and -not $Test) { Save-Cfg }
    $chg
}
# 들어간 적은 있는데 깼는지 기록으로 알 수 없을 때
function Test-EndMaybe($st) { [bool]($st.Areas.Count -and (Test-EndVisited $st) -and -not ($script:Area -and @($st.Areas | Where-Object { $script:Area.Id -like $_ }).Count)) }
# 게임 위 창 줄: $Full이면 다음 할 일과 기억할 것까지 (마을·은신처), 아니면 지금 할 것만 (지도 안)
function Add-EndStepRows($rows, [bool]$Full) {
    $pl = Get-EndPlan; $main = @($pl.Steps | Where-Object { -not $_.Side }); $side = @($pl.Steps | Where-Object { $_.Side })
    if (-not $main.Count) { return }
    $left = @($main | Where-Object { -not (Test-EndDone $_) }); $sl = @($side | Where-Object { -not (Test-EndDone $_) })
    if ($left.Count) {
        $c = $left[0]; [void]$rows.Add(@('head', "지금 할 것 · $($c.Phase)")); [void]$rows.Add(@('text', "{@green.▶} $($c.T)")); if ($c.D) { [void]$rows.Add(@('dim', "    $($c.D)")) }; if (Test-EndMaybe $c) { [void]$rows.Add(@('dim', '    들어간 적 있어요. 이미 깼으면 POEEUNE에서 체크')) }
        if ($Full -and $left.Count -gt 1) { [void]$rows.Add(@('head', '그다음')); $n = 0; foreach ($x in @($left | Select-Object -Skip 1 -First 3)) { $n++; [void]$rows.Add(@('text', "$n. $($x.T)")) } }
    } else { [void]$rows.Add(@('head', '요새 퀘스트를 다 끝냈어요')); [void]$rows.Add(@('text', '15등급 지도를 돌며 아틀라스 패시브 {@yellow.75포인트}를 채워요')) }
    if (-not $Full) { return }
    if ($sl.Count) { [void]$rows.Add(@('head', "$($sl[0].Phase)")); [void]$rows.Add(@('text', "{@green.▶} $($sl[0].T)")); if ($sl[0].D) { [void]$rows.Add(@('dim', "    $($sl[0].D)")) } }
    if ($pl.Tips.Count) { [void]$rows.Add(@('head', '기억할 것')); foreach ($t in $pl.Tips) { [void]$rows.Add(@('text', "· $t")) } }
}
function Get-EndStepRows {
    $rows = New-Object Collections.ArrayList; $main = @((Get-EndPlan).Steps | Where-Object { -not $_.Side })
    [void]$rows.Add(@('title', "엔드게임 순서 · $(@($main | Where-Object { Test-EndDone $_ }).Count)/$($main.Count)"))
    Add-EndStepRows $rows $true
    if (Test-ScanMsg) { [void]$rows.Add(@('warn', $script:ScanMsg)) }
    [void]$rows.Add(@('dim', '다 한 것은 POEEUNE [엔드게임 가이드] 탭에서 체크'))
    , $rows
}
# 엔드게임 탭 맨 위: 게임 위 창 설정 + 체크 목록
function Render-EndPlan {
    $pl = Get-EndPlan; if (-not $pl.Steps.Count) { return '' }
    $b = if ($script:Cfg.EOverlay) { "<a class=""btn imp on"" href=""javascript:go('app://eov/toggle')"">게임 위 엔드게임 창 켜짐 · 누르면 끄기</a>" } else { "<a class=""btn"" href=""javascript:go('app://eov/toggle')"">게임 위 엔드게임 창 꺼짐 · 누르면 켜기</a>" }
    $po = ''; foreach ($pp in @(if ($script:Cfg.EOvXY) { , @('free', '직접 옮긴 위치') }) + @(@('tl', '왼쪽 위'), @('ml', '왼쪽 가운데'), @('tr', '오른쪽 위 (미니맵 아래)'), @('mr', '오른쪽 가운데'))) { $sel = ''; if ($script:Cfg.EOvPos -eq $pp[0]) { $sel = ' selected' }; $po += "<option value=""$($pp[0])""$sel>$($pp[1])</option>" }
    $h = "<div class=""ovrow"">$b<select onchange=""go('app://eov/pos:'+this.value)"">$po</select><span class=""sub"">너비</span><a class=""btn"" href=""javascript:go('app://eov/size:-')"">−</a><a class=""btn"" href=""javascript:go('app://eov/size:+')"">+</a></div>"
    $h += "<div class=""sub"" style=""line-height:1.6;margin:6px 0"">피난처 · 은신처 · 지도에서 떠요. 액트 안내 창과 켜기/끄기 · 위치를 따로 기억해요. 게임 안에서는 <b>$(KL 'map')</b>로 켜고 꺼요.<br>관문과 보스는 깨면 저절로 체크돼요. 가부장·가모장은 게임 기록에 안 남아서, 기원의 탑에 재료를 넣을 때 체크돼요. 다 한 줄을 직접 눌러도 돼요.</div>"
    $ph = ''; $cur = @{}; foreach ($sd in $false, $true) { $f = @($pl.Steps | Where-Object { $_.Side -eq $sd -and -not (Test-EndDone $_) }); if ($f.Count) { $cur[$f[0].Id] = 1 } }
    foreach ($st in $pl.Steps) {
        if ($st.Phase -ne $ph) { $ph = $st.Phase; $h += "<div class=""egh"">$(Esc $ph)</div>" }
        $cl = 'ege'; $mk = '☐'; if (Test-EndDone $st) { $cl += ' done'; $mk = '☑' } elseif ($cur[$st.Id]) { $cl += ' now' }
        $nw = ''; if ($cur[$st.Id]) { $nw = ' <span class="n">지금</span>' }; $ds = ''; if ($st.D) { $ds = "<div class=""sub"">$(Fmt-End $st.D)</div>" }; if (-not (Test-EndDone $st) -and (Test-EndMaybe $st)) { $ds += '<div class="sub">들어간 적 있어요. 이미 깼으면 눌러서 체크하세요</div>' }
        $h += "<a class=""$cl"" href=""javascript:go('app://check/$($st.Id)')""><span class=""k"">$mk</span>$(Fmt-End $st.T)$nw$ds</a>"
    }
    $m = @($pl.Steps | Where-Object { -not $_.Side }); Card '엔드게임 순서 체크' "$(@($m | Where-Object { Test-EndDone $_ }).Count)/$($m.Count)" $h
}
function Measure-MechRow($g, $r, [int]$iw, $fB, $fH) {
    if ($r[0] -eq 'icons') { return 64 }
    $w = $iw - 52; $h = 6 + $fH.GetHeight($g) + $g.MeasureString($r[3], $fB, $w).Height + $g.MeasureString($r[4], $fB, $w).Height + 6
    [Math]::Max(52, $h)
}
function Draw-MechRow($g, $r, [int]$x, [int]$y, [int]$iw, $fB, $fH) {
    if ($r[0] -eq 'icons') {
        $ks = @($r[1] -split ','); $cw = [Math]::Floor($iw / $ks.Count); $i2 = 0
        foreach ($k in $ks) {
            $cx = $x + $i2 * $cw; $ic = Get-MechIcon ([int]$Mech[$k][1]) 38; if ($ic) { $g.DrawImage($ic, [int]($cx + ($cw - 38) / 2), $y + 4, 38, 38); $ic.Dispose() }
            $b = New-Object Drawing.SolidBrush([Drawing.ColorTranslator]::FromHtml($Mech[$k][2])); $sf = New-Object Drawing.StringFormat; $sf.Alignment = 'Center'
            $g.DrawString($Mech[$k][0], $fB, $b, (New-Object Drawing.RectangleF([float]$cx, [float]($y + 44), [float]$cw, [float]18)), $sf); $b.Dispose(); $sf.Dispose(); $i2++
        }
        return
    }
    $tx = $x; $ic = Get-MechIcon ([int]$Mech[$r[1]][1]) 44; if ($ic) { $g.DrawImage($ic, $x, $y + 4, 44, 44); $ic.Dispose(); $tx = $x + 52 }
    $b = New-Object Drawing.SolidBrush([Drawing.ColorTranslator]::FromHtml($Mech[$r[1]][2])); $g.DrawString($r[2], $fH, $b, $tx - 2, $y + 3); $b.Dispose()
    $yy = $y + 5 + $fH.GetHeight($g); $w = $iw - ($tx - $x); $bw = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(255, 235, 225, 205))
    foreach ($ln in $r[3], $r[4]) { $sz = $g.MeasureString($ln, $fB, $w); $g.DrawString($ln, $fB, $bw, (New-Object Drawing.RectangleF([float]($tx - 2), [float]$yy, [float]($w + 2), [float]($sz.Height + 2)))); $yy += $sz.Height }
    $bw.Dispose()
}

# ---------------------------------------------------------------- 아틀라스 패시브 (빌드 가이드 안 보기) · 게임처럼 그림 트리
# 자료: 아틀라스트리.json · 아틀라스그림.jpg = POE2WAY 아틀라스 패시브 트리 자료(위치·아이콘·한글 효과)를 줄여 둔 것
function Render-Atlas {
    if (-not $script:AtlasJs -and (Test-Path -LiteralPath $AtlasFile)) { $script:AtlasJs = [IO.File]::ReadAllText($AtlasFile, [Text.Encoding]::UTF8) }
    if (-not $script:AtlasImgB64 -and (Test-Path -LiteralPath $AtlasImg)) { $script:AtlasImgB64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes($AtlasImg)) }
    if (-not $script:AtlasJs) { return '<div class="col"><div class="hero"><b>아틀라스트리.json 파일이 없어요</b>POEEUNE 업데이트를 받으면 생겨요.</div></div>' }
    $sel = [string]$script:Cfg.ATree; if ($sel -notmatch '^[a-z]+$') { $sel = 'core' }
    $av = [string]$script:AView -replace '[^0-9a-z.,\-]', ''
    @"
<div class="col" id="treecol" style="padding:0;overflow:hidden;position:relative">
<canvas id="cv" style="display:block;background:#0b0e13;border-radius:10px;cursor:grab"></canvas>
<div class="tov" id="tovb" style="max-width:600px">
 <div style="font-weight:bold;color:#fff;font-size:15px">아틀라스 패시브 트리 <span class="sub">1.0</span></div>
 <div class="segs" id="atsegs" style="margin:7px 0 6px;flex-wrap:wrap"></div>
 <div class="lg"><span class="dot k"></span>핵심 <span class="dot n" style="background:#c9a24a"></span>주요 <span class="dot ws"></span>경로석 관련 <span class="dot st"></span>시작</div>
 <div class="atr">· 빌드 파일에는 아틀라스가 없어요. <b>도는 기믹</b>에 맞춰 찍어요.</div>
 <div class="atr">· 먼저 지금 지도에 바로 쓰이는 것: <b>경로석 · 지도 보스 · 고른 기믹 하나</b></div>
 <div class="atr">· 하나 고르는 노드는 약할 때 <b>난이도 안 오르는 쪽</b> <span class="sub">(두 줄 다 outputlag)</span></div>
 <div style="margin-top:7px"><a class="btn" href="#" onclick="zoomBy(1.4);return false">확대 +</a><a class="btn" href="#" onclick="zoomBy(1/1.4);return false">축소 −</a><a class="btn" href="#" onclick="fitTree(CUR);return false">이 트리 전체</a><a class="btn" href="javascript:go('app://tab/end')">엔드게임 안내</a></div>
 <div class="sub" style="margin-top:4px">휠: 확대·축소 · 드래그: 이동 · 노드에 마우스를 올리면 효과 · 그림 자료 POE2WAY</div>
</div>
<div id="tip" class="ttip" style="max-width:340px"></div>
</div>
<script>var AT=$($script:AtlasJs);var AIMG='data:image/jpeg;base64,$($script:AtlasImgB64)';var CURK='$sel';var AV='$av';
$AtlasTreeJs
</script>
"@
}
$AtlasTreeJs = @'
var cv,ctx,W,H,sc=0.1,ox=0,oy=0,drag=null,hov=-1,saveT=null,IM=null,CUR=0,R=[26,44,64,58],ARC=[];
function nr(n){return Math.max(n[3]==0?3:(n[3]==1?5:7),R[n[3]]*sc)}
function sizeTree(){var m=document.getElementById('main'),c=document.getElementById('treecol');W=Math.max(300,c.clientWidth);H=Math.max(300,m.clientHeight-16);c.style.height=H+'px';cv.width=W;cv.height=H}
function initTree(){cv=document.getElementById('cv');if(!cv)return;ctx=cv.getContext('2d');var s='',i;
 for(i=0;i<AT.T.length;i++){if(AT.T[i][0]==CURK)CUR=i}
 for(i=0;i<AT.T.length;i++){s+='<a class="seg'+(i==CUR?' on':'')+'" href="javascript:go(\'app://atree/'+AT.T[i][0]+'\')">'+AT.T[i][1]+' <span class="sub">'+AT.T[i][6]+'</span></a>'}
 document.getElementById('atsegs').innerHTML=s;
 for(i=0;i<AT.E.length;i++){var e=AT.E[i],a=AT.N[e[0]],b=AT.N[e[1]],ok=false;if(e[4]>0){var d1=Math.sqrt((a[1]-e[2])*(a[1]-e[2])+(a[2]-e[3])*(a[2]-e[3])),d2=Math.sqrt((b[1]-e[2])*(b[1]-e[2])+(b[2]-e[3])*(b[2]-e[3]));ok=Math.abs(d1-e[4])<e[4]*0.04&&Math.abs(d2-e[4])<e[4]*0.04}ARC.push(ok)}
 IM=new Image();IM.onload=function(){draw()};IM.src=AIMG;
 sizeTree();var ok2=false;if(AV){var p=AV.split(',');if(p.length==4&&p[3]==CURK){ox=+p[0];oy=+p[1];sc=+p[2];ok2=sc>0}}if(!ok2)fitTree(CUR);else draw();
 cv.onmousedown=function(e){e=e||window.event;drag={x:e.clientX,y:e.clientY,ox:ox,oy:oy};cv.style.cursor='grabbing';return false};
 document.onmousemove=function(e){e=e||window.event;if(drag){ox=drag.ox+(e.clientX-drag.x);oy=drag.oy+(e.clientY-drag.y);draw();return false}hover(e)};
 document.onmouseup=function(){if(drag){drag=null;cv.style.cursor='grab';saveView()}};
 cv.onmousewheel=function(e){e=e||window.event;var r=cv.getBoundingClientRect();zoomAt(e.clientX-r.left,e.clientY-r.top,e.wheelDelta>0?1.2:1/1.2);if(e.preventDefault)e.preventDefault();e.returnValue=false;return false};
 window.onresize=function(){if(window.layout)layout();sizeTree();draw()}}
function fitTree(i){var t=AT.T[i],p=document.getElementById('tovb'),l=(p&&W>p.offsetWidth+500)?p.offsetWidth+24:0,w=(t[4]-t[2])+400,h=(t[5]-t[3])+700;sc=Math.min((W-l)/w,H/h);ox=l+(W-l)/2-(t[2]+t[4])/2*sc;oy=H/2-((t[3]+t[5])/2-80)*sc;draw();saveView()}
function zoomAt(px,py,f){var ns=Math.max(0.02,Math.min(1.5,sc*f));ox=px-(px-ox)*ns/sc;oy=py-(py-oy)*ns/sc;sc=ns;draw();saveView()}
function zoomBy(f){zoomAt(W/2,H/2,f)}
function saveView(){if(saveT)clearTimeout(saveT);saveT=setTimeout(function(){go('app://aview/'+Math.round(ox)+','+Math.round(oy)+','+sc.toFixed(5)+','+CURK)},600)}
function draw(){if(!ctx)return;ctx.setTransform(1,0,0,1,0,0);ctx.fillStyle='#0b0e13';ctx.fillRect(0,0,W,H);var i,e,a,b,N=AT.N;
 ctx.lineWidth=Math.max(1.5,12*sc);ctx.strokeStyle='#6b5733';
 for(i=0;i<AT.E.length;i++){e=AT.E[i];a=N[e[0]];b=N[e[1]];ctx.beginPath();
  if(ARC[i]){var a1=Math.atan2(a[2]-e[3],a[1]-e[2]),a2=Math.atan2(b[2]-e[3],b[1]-e[2]),d=a2-a1;while(d>Math.PI)d-=2*Math.PI;while(d<-Math.PI)d+=2*Math.PI;ctx.arc(e[2]*sc+ox,e[3]*sc+oy,e[4]*sc,a1,a1+d,d<0)}
  else{ctx.moveTo(a[1]*sc+ox,a[2]*sc+oy);ctx.lineTo(b[1]*sc+ox,b[2]*sc+oy)}ctx.stroke()}
 for(i=0;i<N.length;i++){var n=N[i],x=n[1]*sc+ox,y=n[2]*sc+oy,r=nr(n);if(x<-r||y<-r||x>W+r||y>H+r)continue;
  ctx.save();ctx.beginPath();ctx.arc(x,y,r,0,6.2832);ctx.closePath();
  if(IM&&IM.complete&&IM.width&&r>=5){ctx.clip();var ic=n[4];ctx.drawImage(IM,(ic%10)*48,Math.floor(ic/10)*48,48,48,x-r,y-r,2*r,2*r)}else{ctx.fillStyle=n[3]==2?'#ff9f6b':(n[3]==1?'#c9a24a':'#7a6a4a');ctx.fill()}
  ctx.restore();ctx.lineWidth=Math.max(1.2,(n[3]==2?10:(n[3]==1?8:5))*sc);
  ctx.strokeStyle=n[8]?'#7ee0a0':(n[3]==2?'#ff9f4a':(n[3]==1?'#d9b25a':(n[3]==3?'#7fd7ff':'#7a6845')));ctx.beginPath();ctx.arc(x,y,r,0,6.2832);ctx.stroke();
  if(i==hov){ctx.lineWidth=2.5;ctx.strokeStyle='#fff';ctx.beginPath();ctx.arc(x,y,r+4,0,6.2832);ctx.stroke()}}
 ctx.font='bold '+Math.round(Math.max(12,Math.min(26,150*sc)))+'px Malgun Gothic';ctx.textAlign='center';
 for(i=0;i<AT.T.length;i++){var t=AT.T[i];ctx.fillStyle=i==CUR?'#ffd27a':'#a08a64';ctx.fillText(t[1],((t[2]+t[4])/2)*sc+ox,(t[3]-110)*sc+oy)}}
function esc(s){return String(s).replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;')}
function hover(e){if(!cv)return;var r=cv.getBoundingClientRect(),mx=e.clientX-r.left,my=e.clientY-r.top,best=-1,bd=1e12,i,tp=document.getElementById('tip');
 if(mx>=0&&my>=0&&mx<=W&&my<=H){for(i=0;i<AT.N.length;i++){var n=AT.N[i],rr=nr(n)+4,dx=n[1]*sc+ox-mx,dy=n[2]*sc+oy-my,d=dx*dx+dy*dy;if(d<rr*rr&&d<bd){bd=d;best=i}}}
 if(best!=hov){hov=best;draw()}if(best<0){tp.style.display='none';return}
 var n=AT.N[best],k=['일반','주요','핵심','시작'][n[3]],h='<b style="font-size:14px">'+esc(n[6]||'시작 지점')+'</b> <span class="sub">'+k+' · '+AT.T[n[5]][1]+'</span>';
 if(n[7])h+='<div style="margin-top:3px;line-height:1.55">'+esc(n[7]).replace(/\n/g,'<br>')+'</div>';
 var c=AT.C[best];if(c){h+='<div class="sub" style="margin-top:5px">하나 고르기</div>';for(i=0;i<c.length;i++)h+='<div style="line-height:1.5">'+(i+1)+'. <b>'+esc(c[i][0])+'</b> '+esc(c[i][1]).replace(/\n/g,', ')+'</div>'}
 if(n[8])h+='<div style="color:#7ee0a0;margin-top:4px">경로석 수급 관련</div>';
 tp.innerHTML=h;tp.style.display='block';var x=mx+18,y=my+12;if(x+tp.offsetWidth>W)x=mx-tp.offsetWidth-12;if(y+tp.offsetHeight>H)y=Math.max(4,H-tp.offsetHeight-4);tp.style.left=x+'px';tp.style.top=y+'px'}
if(window.attachEvent){window.attachEvent('onload',initTree)}else{window.addEventListener('load',initTree)}
'@

# ---------------------------------------------------------------- 액트 탭
function Render-Act {
    if (-not $script:Cfg.LogPath) {
        return '<div class="col"><div class="hero"><b>게임 로그를 찾지 못했어요</b>게임을 켜면 자동으로 찾아요. 그래도 안 되면 게임 설치 폴더 안 <b>logs</b> 폴더의 KakaoClient.txt(카카오) 또는 Client.txt를 골라 주세요.<br><br><a class="btn" href="javascript:go(''app://logpick'')">로그 파일 선택</a></div></div>'
    }
    $rs = Get-RunStart
    $durs = @(Get-VisitDurations $rs)
    if ($rs -lt 0) { $durs = @($durs | Select-Object -Last 40) }

    # ---- 1단: 이번 액트 동선
    $c1 = ''
    $act = 0; if ($script:Area) { $act = $script:Area.Act }
    if ($act) {
        $agg = [ordered]@{}
        foreach ($d in $durs) {
            if ($d.Id -notmatch "^G$($act)_") { continue }
            if (-not $agg.Contains($d.Id)) { $agg[$d.Id] = [pscustomobject]@{ Id = $d.Id; Level = $d.Level; Sec = 0.0; Live = $false } }
            $agg[$d.Id].Sec += $d.Dur.TotalSeconds; if ($d.Live) { $agg[$d.Id].Live = $true }
        }
        $rows = ''
        foreach ($x in $agg.Values) {
            $ai = Get-AreaInfo $x.Id
            $cls = 'ti'; if ($x.Id -eq $script:Area.Id) { $cls += ' cur' } elseif ($ai.IsTown) { $cls += ' town' }
            $dur = Fmt-Span ([timespan]::FromSeconds($x.Sec))
            if ($x.Live) { $dur = "<span data-since=""$(To-Ms (Get-Date))"" data-base=""$([int]$x.Sec)""></span>" }
            $rows += "<div class=""$cls""><span>$(Esc $ai.Name) <span class=""sub"">Lv $($x.Level)</span></span><span class=""d"">$dur</span></div>"
        }
        if (-not $rows) { $rows = '<div class="empty">아직 기록이 없어요.</div>' }
        $c1 += Card "액트 $act · 지나온 지역" "$($agg.Count)곳 · 머문 시간" "<div class=""tl"">$rows</div>"
    } else {
        $where = '은신처나 맵에 있어요.'; if (-not $script:Area) { $where = '아직 지역 이동 기록이 없어요.' }
        $c1 += Card '이번 액트' '' "<div class=""empty"">$where 캠페인 지역에 들어가면 동선이 여기에 쌓여요.<br><br><a class=""btn"" href=""javascript:go('app://tab/end')"">엔드게임 안내 보기</a></div>"
    }

    # 액트별 시간
    if ($rs -ge 0) {
        $acts = [ordered]@{}
        foreach ($d in $durs) { if ($d.Id -match '^G(\d+)_') { $k = [string][int]$Matches[1]; if (-not $acts.Contains($k)) { $acts[$k] = 0.0 }; $acts[$k] += $d.Dur.TotalSeconds } }
        if ($acts.Count) {
            $max = ($acts.Values | Measure-Object -Maximum).Maximum; if ($max -le 0) { $max = 1 }
            $rows = ''
            foreach ($k in $acts.Keys) {
                $pct = [Math]::Round($acts[$k] / $max * 100)
                $cur = ''; if ($k -eq $act) { $cur = ' <span class="pill">진행 중</span>' }
                $rows += "<div class=""arow""><div class=""top""><span>액트 $k$cur</span><span class=""d"" style=""font-family:Consolas"">$(Fmt-Span ([timespan]::FromSeconds($acts[$k])))</span></div><div class=""bar""><span style=""width:$pct%""></span></div></div>"
            }
            $c1 += Card '액트별 걸린 시간' '마을·은신처 포함' $rows
        }
    }

    # ---- 2단: 영구 보상
    $done = @($Rewards | Where-Object { $script:Cfg.Checks -contains $_.Id }).Count
    $body = ''; $ms = @(Get-MissedRewards); $msIds = @($ms | ForEach-Object { $_.Id }); $unIds = @(Get-MissedRewards -Unsure | ForEach-Object { $_.Id })
    foreach ($a in ($Rewards | ForEach-Object { $_.Act } | Sort-Object -Unique)) {
        $items = @($Rewards | Where-Object { $_.Act -eq $a })
        $dn = @($items | Where-Object { $script:Cfg.Checks -contains $_.Id }).Count
        $gc = 'grp'; $here = ''; if ($a -eq $act) { $gc += ' cur'; $here = ' · 지금 여기' }
        $body += "<div class=""$gc""><div class=""gh""><span>액트 $a$here</span><span>$dn/$($items.Count)</span></div>"
        foreach ($r in $items) {
            $on = $script:Cfg.Checks -contains $r.Id
            $cls = 'chk'; $mark = ''; if ($on) { $cls += ' done'; $mark = '✓' }
            $kc = @{ '패시브' = 'k-sp'; '정신력' = 'k-spi'; '저항' = 'k-res'; '생명력' = 'k-life'; '선택' = 'k-ch' }[$r.Kind]; if (-not $kc) { $kc = 'k-ch' }
            $body += "<a class=""$cls"" href=""javascript:go('app://check/$($r.Id)')""><span class=""box"">$mark</span><span><span class=""kt $kc"">$(Esc $r.Kind)</span><span class=""wh"">$(Esc $r.Where)$(if ($msIds -contains $r.Id) { ' <b class="miss">⚠ 안 챙김</b>' } elseif (Test-LikelyGot $r) { ' <span class="unsure">이미 받은 것 같아요 · 맞으면 눌러 체크</span>' } elseif ($unIds -contains $r.Id) { ' <span class="unsure">받았으면 눌러 체크</span>' })</span><span class=""nm"">$(Esc $r.T)</span><span class=""rw"">$(Esc $r.R)</span>$(if (-not $on) { Format-Steps $r })</span></a>"
        }
        $body += '</div>'
    }
    $sumSp = 0; $sumSpi = 0; $gotSp = 0; $gotSpi = 0
    foreach ($r in $Rewards) {
        $on = $script:Cfg.Checks -contains $r.Id
        if ($r.Kind -eq '패시브' -and $r.R -match '\+(\d+)') { $sumSp += [int]$Matches[1]; if ($on) { $gotSp += [int]$Matches[1] } }
        if ($r.Kind -eq '정신력' -and $r.R -match '\+(\d+)') { $sumSpi += [int]$Matches[1]; if ($on) { $gotSpi += [int]$Matches[1] } }
    }
    $sumTiles = "<div class=""tiles""><div class=""tile""><div class=""v"">$gotSp<span class=""sub""> / $sumSp</span></div><div class=""k"">무기 세트 패시브 포인트</div></div><div class=""tile""><div class=""v"">$gotSpi<span class=""sub""> / $sumSpi</span></div><div class=""k"">정신력</div></div></div>"
    $pct = [Math]::Round($done / [Math]::Max(1, $Rewards.Count) * 100)
    $body = "$sumTiles<div class=""bar g"" style=""margin-bottom:14px""><span style=""width:$pct%""></span></div>$body<div class=""sub"" style=""line-height:1.7"">패시브 포인트는 받으면 저절로 체크돼요. 저항·정신력·생명력·선택 보상은 게임이 기록을 안 남겨서 대부분 직접 눌러 체크해야 해요. 1.0 정복자 시즌 기준이에요. 바뀐 게 있으면 <b>영구보상.txt</b>를 고치고 [새로고침]을 누르세요.</div>"
    $c2 = Card '놓치면 안 되는 영구 보상' "$done / $($Rewards.Count) 완료" $body

    # ---- 3단: 레벨 페이스 · 세션
    $c3 = ''
    $mine = @($script:LevelLog | Where-Object { -not $script:Char.Name -or $_.Name -eq $script:Char.Name })
    $lvRows = ''; $avgTxt = '–'
    if ($mine.Count -ge 2) {
        $spans = @()
        for ($i = $mine.Count - 1; $i -ge 1 -and $spans.Count -lt 10; $i--) {
            $a2 = $mine[$i]; $b2 = $mine[$i - 1]
            if ($a2.Level -ne $b2.Level + 1) { continue }
            $sp = $a2.Time - $b2.Time
            if ($sp.TotalHours -gt 6) { continue }   # 접속 끊긴 구간은 제외
            $spans += $sp.TotalSeconds
            $lvRows += "<div class=""lvrow""><span>Lv $($b2.Level) → $($a2.Level)</span><span class=""sub"">$($a2.Time.ToString('MM/dd HH:mm'))</span><span style=""font-family:Consolas"">$(Fmt-Span $sp)</span></div>"
        }
        if ($spans.Count) { $avgTxt = Fmt-Span ([timespan]::FromSeconds((($spans | Measure-Object -Average).Average))) }
    }
    $lastUp = '–'; if ($mine.Count) { if (((Get-Date) - $mine[-1].Time).TotalHours -lt 24) { $lastUp = "<span data-since=""$(To-Ms $mine[-1].Time)""></span>" } else { $lastUp = $mine[-1].Time.ToString('MM/dd') } }
    $sessZones = @($script:Visits | Where-Object { $_.Time -ge $script:SessionStart }).Count
    $tiles = "<div class=""tiles""><div class=""tile""><div class=""v"">$avgTxt</div><div class=""k"">레벨당 평균</div></div><div class=""tile""><div class=""v"">$lastUp</div><div class=""k"">마지막 레벨업 이후</div></div></div>"
    if (-not $lvRows) { $lvRows = '<div class="empty">레벨업 기록이 쌓이면 레벨마다 걸린 시간이 보여요.</div>' }
    $c3 += Card '레벨 페이스' '최근 10레벨' ($tiles + $lvRows)
    $c3 += Card '이번 실행' '' "<div class=""tiles""><div class=""tile""><div class=""v"" data-since=""$(To-Ms $script:SessionStart)""></div><div class=""k"">패널 켠 뒤</div></div><div class=""tile""><div class=""v"">$sessZones</div><div class=""k"">지역 이동</div></div><div class=""tile""><div class=""v"">$(Get-Deaths)</div><div class=""k"">사망</div></div></div>"
    $c3 += Card '도움말' '' ('<div class="sub" style="line-height:1.7">· 위쪽 막대는 내 레벨과 지역 레벨 차이예요. 초록 칸이 경험치 효율이 가장 좋아요.<br>· 지역 가이드·지도는 POE2WAY 액트 가이드 자료예요. 패널을 켤 때마다 새 내용이 있는지 확인해요.<br>· 지역 이름이 틀리거나 비어 있으면 지역이름.txt에 적고 [새로고침]을 누르세요.<br>· 로그: ' + (Esc $script:Cfg.LogPath) + '</div>')

    $zg = Render-ZoneGuide; if (-not ($zg -is [array])) { $zg = @([string]$zg, '') }
    if ($ms.Count) {
        $mh = ''; foreach ($r in $ms) { $mh += "<a class=""chk"" href=""javascript:go('app://check/$($r.Id)')""><span class=""box""></span><span><span class=""wh"">$($r.Act)막 $(Esc $r.Where)</span><span class=""nm"">$(Esc $r.T)</span><span class=""rw"">$(Esc $r.R)</span></span></a>" }
        $zg[0] = "<div class=""missbox""><div class=""mt"">⚠ 안 챙기고 지나온 필수 보상 $($ms.Count)개</div>$mh<div class=""sub"">이미 받은 거면 눌러서 체크하세요. 그러면 사라져요.</div></div>" + $zg[0]
    }
    "<div class=""col w11"" id=""c0"">$($zg[0])</div><div class=""col w15"" id=""cm"">$($zg[1])</div><div class=""col"" id=""c2"">$c2</div><div class=""col"" id=""c1"">$c1$c3</div>"
}

# ---------------------------------------------------------------- 지역 가이드 (POE2WAY 액트 가이드 + 지도 + 게임 위 안내)
# 자료: POE2WAY 공개 API (액트 가이드 글, 지역 지도). 받은 자료는 지도캐시 폴더에 저장해 두고 다시 씀.
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Web.Extensions
$MapDir = Join-Path $DataDir '지도캐시'
$P2W = 'https://www.poe2way.com/api'
$script:Fetch = @{}; $script:FetchFail = @{}; $script:NoMap = @{}
$script:MapCache = @{}; $script:MapImg = @{}
$script:AG = $null; $script:AGRev = ''; $script:AGRegionCount = @{}
$script:GuidePick = -1; $script:GuidePickArea = $null
$script:P2WNames = @{}
$mx = @{}
if ($script:Cfg.MapXf -and -not ($script:Cfg.MapXf -is [hashtable])) { foreach ($p in $script:Cfg.MapXf.PSObject.Properties) { $mx[$p.Name] = [string]$p.Value } }
elseif ($script:Cfg.MapXf -is [hashtable]) { $mx = $script:Cfg.MapXf }
$script:Cfg.MapXf = $mx
if ($null -eq $script:Cfg.Overlay) { $script:Cfg.Overlay = $true }
if (-not $script:Cfg.OvPos) { $script:Cfg.OvPos = 'tl' }
$script:Cfg.Remove('MapAuto')
$mpk = @{}; if ($script:Cfg.MapPick -is [hashtable]) { $mpk = $script:Cfg.MapPick } elseif ($script:Cfg.MapPick) { foreach ($p in $script:Cfg.MapPick.PSObject.Properties) { $mpk[$p.Name] = [string]$p.Value } }; $script:Cfg.MapPick = $mpk
if (-not $script:Cfg.BOvPos) { $script:Cfg.BOvPos = 'auto' }
if (-not $script:Cfg.BOvSize) { $script:Cfg.BOvSize = 400 }
if (-not $script:Cfg.OvSize) { $script:Cfg.OvSize = 420 }
if (-not $script:Cfg.OvAlpha) { $script:Cfg.OvAlpha = 0.85 }
# 엔드게임 창: 액트 안내 창과 따로 (처음엔 켜짐, 위치·너비는 액트 창 것을 물려받음)
if ($null -eq $script:Cfg.EOverlay) { $script:Cfg.EOverlay = $true }; if (-not $script:Cfg.EOvPos) { $script:Cfg.EOvPos = $script:Cfg.OvPos; $script:Cfg.EOvXY = $script:Cfg.OvXY }; if (-not $script:Cfg.EOvSize) { $script:Cfg.EOvSize = $script:Cfg.OvSize }
$script:Cfg.Remove('OvText'); if ($null -eq $script:Cfg.OvTodo) { $script:Cfg.OvTodo = $false }
if ($null -eq $script:Cfg.PriceOn) { $script:Cfg.PriceOn = $true }
if ($null -eq $script:Cfg.PricePopup) { $script:Cfg.PricePopup = $true }
if (-not $script:Cfg.TradeServer) { $script:Cfg.TradeServer = 'auto' }
if (-not $script:Cfg.TradeLeague) { $script:Cfg.TradeLeague = 'auto' }
if (-not $script:Cfg.LeagueMig) { if ([string]$script:Cfg.TradeLeague -in '', 'Standard') { $script:Cfg.TradeLeague = 'auto' }; $script:Cfg.LeagueMig = $true }

function New-Json { $s = New-Object System.Web.Script.Serialization.JavaScriptSerializer; $s.MaxJsonLength = [int]::MaxValue; $s }

function Start-Fetch([string]$url, [string]$path) {
    if ($script:Fetch.ContainsKey($path)) { return }
    if ($script:FetchFail.ContainsKey($path) -and ((Get-Date) - $script:FetchFail[$path]).TotalMinutes -lt 5) { return }
    try {
        if (-not (Test-Path -LiteralPath $MapDir)) { New-Item -ItemType Directory -Path $MapDir -Force | Out-Null }
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        $wc = New-Object Net.WebClient
        $wc.Headers['User-Agent'] = 'POEEUNE'
        $tmp = "$path.part"; if ([IO.Path]::GetFileName($path) -like 'ninja-*') { $script:NinjaStartAt = Get-Date }
        $script:Fetch[$path] = @{ Task = $wc.DownloadFileTaskAsync([Uri]$url, $tmp); Tmp = $tmp; Client = $wc; Start = (Get-Date) }
    } catch { $script:FetchFail[$path] = Get-Date }
}

# ---------------------------------------------------------------- 자동 업데이트 확인 (update-url.txt가 있을 때만)
$script:UpdCheckAt = [datetime]::MinValue; $script:UpdInfo = $null; $script:UpdInfoTime = $null
function Check-Update {
    if (-not $UpdateBase -or -not $AppVersion) { return }
    if (((Get-Date) - $script:UpdCheckAt).TotalHours -lt 3) { return }
    $script:UpdCheckAt = Get-Date
    $p = Join-Path $MapDir 'update-manifest.json'
    if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue }
    Start-Fetch "$UpdateBase/manifest.json?t=$([DateTime]::UtcNow.Ticks)" $p
}
# 오른쪽 위에 보일 버전 글
function Get-ShownVersion {
    if ($AppVersion) { return "v$(Esc $AppVersion)" }
    $p = Join-Path (Split-Path -Parent $PanelDir) '배포\POEEUNE\app\version.json'
    try { if (Test-Path -LiteralPath $p) { $v = [string](Get-Content -LiteralPath $p -Raw -Encoding UTF8 | ConvertFrom-Json).version; if ($v) { return "v$(Esc $v) <i>올린 버전</i>" } } } catch {}
    ''
}
function Get-NewVersion {
    if (-not $UpdateBase -or -not $AppVersion) { return $null }
    $p = Join-Path $MapDir 'update-manifest.json'
    if (-not (Test-Path -LiteralPath $p)) { return $null }
    try {
        $tm = (Get-Item -LiteralPath $p).LastWriteTime
        if ($script:UpdInfoTime -ne $tm) { $script:UpdInfo = Get-Content -LiteralPath $p -Raw -Encoding UTF8 | ConvertFrom-Json; $script:UpdInfoTime = $tm }
        if ([version]$script:UpdInfo.version -gt [version]$AppVersion) { return [string]$script:UpdInfo.version }
    } catch {}
    $null
}

# 다 받은 것 정리. 새로 받은 게 있으면 $true
# 시세 15종류를 차례로 받는 동안에는 다시 그리지 않고, 다 받은 뒤 한 번만 그림 (최대 30초 기다림)
function Test-FetchRedraw([bool]$got) {
    if ($got -and -not $script:FetchDirty) { $script:FetchDirty = Get-Date }
    if (-not $script:FetchDirty) { return $false }
    $busy = @($script:Fetch.Keys | Where-Object { [IO.Path]::GetFileName($_) -like 'ninja-*' }).Count
    if (($busy -or ($script:NinjaStartAt -and ((Get-Date) - $script:NinjaStartAt).TotalSeconds -lt 2.5)) -and ((Get-Date) - $script:FetchDirty).TotalSeconds -lt 30) { return $false }
    $script:FetchDirty = $null; $true
}
function Poll-Fetches {
    $got = $false
    foreach ($path in @($script:Fetch.Keys)) {
        $f = $script:Fetch[$path]
        if (-not $f.Task.IsCompleted) { if (((Get-Date) - $f.Start).TotalSeconds -gt 60) { try { $f.Client.CancelAsync() } catch {} }; continue }
        $script:Fetch.Remove($path)
        try { $f.Client.Dispose() } catch {}
        $ok = (-not $f.Task.IsFaulted -and -not $f.Task.IsCanceled -and (Test-Path -LiteralPath $f.Tmp) -and (Get-Item -LiteralPath $f.Tmp).Length -gt 20)
        if ($ok) {
            Move-Item -LiteralPath $f.Tmp -Destination $path -Force
            $got = $true
            if ([IO.Path]::GetDirectoryName($path) -eq $ItemArtDir) { try { Complete-ItemArt $path } catch {}; continue }
            $name = [IO.Path]::GetFileName($path)
            if ($name -eq 'act-guide.rev.json') {
                $rev = ''; try { $rev = [string]((New-Json).DeserializeObject([IO.File]::ReadAllText($path, [Text.Encoding]::UTF8))['contentRevision']) } catch {}
                if ($rev -and ($rev -ne $script:AGRev -or -not $script:AG)) { Start-Fetch "$P2W/act-guide?locale=ko&rev=$rev" (Join-Path $MapDir 'act-guide.json') }
            } elseif ($name -eq 'act-guide.json') { $script:AG = Load-ActGuide; $script:AGFail = $false }
            elseif ($name -eq 'map-index.json') { Load-P2WNames }
            elseif ($name -eq 'site-search-ko.json') { Load-P2WSearch; $script:Guide = Get-GuideData $script:Cfg.Target }
        } else {
            try { Remove-Item -LiteralPath $f.Tmp -Force -ErrorAction SilentlyContinue } catch {}
            $script:FetchFail[$path] = Get-Date
            if ([IO.Path]::GetDirectoryName($path) -eq $ItemArtDir) { $script:ArtBusy.Remove([IO.Path]::GetFileNameWithoutExtension($path)); continue }
            $name = [IO.Path]::GetFileName($path)
            if ($name -like 'act-guide*' -and -not $script:AG) { $script:AGFail = $true }
            if ($name -match '^(.+)\.json$' -and $name -notlike 'act-guide*' -and $name -ne 'map-index.json') { $script:NoMap[$Matches[1]] = 1 }
        }
    }
    $got
}
function Wait-Fetches([int]$sec = 40) { $t0 = Get-Date; while ($script:Fetch.Count -and ((Get-Date) - $t0).TotalSeconds -lt $sec) { Start-Sleep -Milliseconds 150; [void](Poll-Fetches) } }

# 꼭 알아야 할 옆길은 더 자세한 글로 바꿔 보여줌 (지역ID = 선택 보상 글). 패널과 게임 위 창에 같이 나옴
$ExtraNotes = @{
    'G3_8' = @('옆길 {@yellow.녹아내린 금고} (추천 · 리그마다 한 번): {@red.제련 장인 메크툴} 처치 → {@purple.카마사의 망치}를 마을 오즈월드에게 → {@green.재련 작업대 해금 · 미가공 스킬 젬 (11레벨) · 숙련공의 오브}')
}
function Load-ActGuide {
    $f = Join-Path $MapDir 'act-guide.json'
    if (-not (Test-Path -LiteralPath $f)) { return $null }
    try {
        $j = (New-Json).DeserializeObject([IO.File]::ReadAllText($f, [Text.Encoding]::UTF8))
        $script:AGRev = [string]$j['contentRevision']
        $list = New-Object Collections.ArrayList
        foreach ($a in $j['acts']) {
            $at = ''; if ($a['translations'] -and $a['translations']['ko']) { $at = [string]$a['translations']['ko']['title'] }; if (-not $at) { $at = [string]$a['title'] }
            foreach ($c in $a['chapters']) {
                $ko = @{}; if ($c['translations'] -and $c['translations']['ko']) { $ko = $c['translations']['ko'] }
                $title = [string]$ko['title']; if (-not $title) { $title = [string]$c['title'] }
                $notes = @()
                $tn = $c['typed_notes']
                $purpose = ''
                if ($tn -and $tn['items']) {
                    $purpose = [string]$ko['typed.purpose']; if (-not $purpose) { $purpose = [string]$tn['purpose'] }
                    foreach ($it in $tn['items']) { $b = [string]$ko["typed.$($it['id'])"]; if (-not $b) { $b = [string]$it['body'] }; $notes += [pscustomobject]@{ Kind = [string]$it['kind']; Body = $b; Ver = [string]$it['version'] } }
                } else {
                    foreach ($ln in ([string]$ko['notes'] -split "`n")) { $ln = $ln.Trim(); if ($ln) { $k = 'tip'; if ($ln -match '^\((선택|Optional)\)\s*') { $k = 'optional'; $ln = $ln.Substring($Matches[0].Length) } elseif ($ln -match '^\((Tip|팁)\)\s*') { $ln = $ln.Substring($Matches[0].Length) }; $notes += [pscustomobject]@{ Kind = $k; Body = $ln; Ver = '' } } }
                }
                if (-not $purpose) { $purpose = [string]$ko['purpose'] }; if (-not $purpose) { $purpose = [string]$c['purpose'] }
                $rw = [string]$ko['rewards']; if (-not $rw) { $rw = [string]$c['rewards'] }
                $regs = @($c['region_ids'] | Where-Object { $_ })
                foreach ($r in $regs) { if ($ExtraNotes[$r]) { foreach ($x in $ExtraNotes[$r]) { $notes = @([pscustomobject]@{ Kind = 'optional'; Body = $x; Ver = '' }) + @($notes | Where-Object { $_.Body -notmatch '보스처치는 리그마다' }) } } }
                [void]$list.Add([pscustomobject]@{ Id = $c['id']; Act = [int]$a['act_number']; ActTitle = $at; Title = $title; Regions = $regs; Purpose = $purpose; Notes = $notes; Rewards = $rw; Idx = $list.Count })
            }
        }
        $script:AGRegionCount = @{}
        foreach ($c in $list) { foreach ($r in $c.Regions) { if ($script:AGRegionCount.ContainsKey($r)) { $script:AGRegionCount[$r]++ } else { $script:AGRegionCount[$r] = 1 } } }
        , $list.ToArray()
    } catch { $null }
}
function Load-P2WNames {
    $f = Join-Path $MapDir 'map-index.json'
    if (-not (Test-Path -LiteralPath $f)) { return }
    try { $j = (New-Json).DeserializeObject([IO.File]::ReadAllText($f, [Text.Encoding]::UTF8)); foreach ($a in $j['areas']) { $n = [string]$a['name']['ko']; if ($n) { $script:P2WNames[[string]$a['areaId']] = $n } } } catch {}
}
function Load-P2WSearch {
    $f = Join-Path $MapDir 'site-search-ko.json'
    if (-not (Test-Path -LiteralPath $f)) { return }
    try { $j = (New-Json).DeserializeObject([IO.File]::ReadAllText($f, [Text.Encoding]::UTF8)); $h = @{}; foreach ($e in $j['entries']) { $ko = [string]$e[1]; $en = [string]$e[2]; if ($ko -and $en -and $ko -ne $en) { $lk = $en.ToLower(); if (-not $h.ContainsKey($lk)) { $h[$lk] = $ko } } }; $script:P2WSearch = $h } catch {}
}
function Init-ZoneGuide {
    $script:AG = Load-ActGuide
    Load-P2WNames
    Load-P2WSearch
    $ss = Join-Path $MapDir 'site-search-ko.json'
    if (-not (Test-Path -LiteralPath $ss) -or ((Get-Date) - (Get-Item -LiteralPath $ss).LastWriteTime).TotalHours -gt 20) { Start-Fetch "$P2W/site-search?locale=ko" $ss }
    Start-Fetch "$P2W/act-guide/revision" (Join-Path $MapDir 'act-guide.rev.json')
    $mi = Join-Path $MapDir 'map-index.json'
    if (-not (Test-Path -LiteralPath $mi) -or ((Get-Date) - (Get-Item -LiteralPath $mi).LastWriteTime).TotalDays -gt 3) { Start-Fetch "$P2W/map-layouts" $mi }
}

# 지금 지역에 맞는 액트 가이드 단계
function Get-GuideChapter {
    if (-not $script:AG) { return $null }
    $aid = ''; if ($script:Area) { $aid = $script:Area.Id }
    if ($script:GuidePick -ge 0 -and $script:GuidePickArea -eq $aid) { return $script:AG[[Math]::Min($script:GuidePick, $script:AG.Count - 1)] }
    $script:GuidePick = -1
    if (-not $aid) { return $null }
    $cand = @($script:AG | Where-Object { $_.Regions -contains $aid })
    if (-not $cand.Count) { return $null }
    if ($cand.Count -eq 1) { return $cand[0] }
    # 같은 지역을 여러 번 들르는 경우: 이번 회차에 지나온 (가이드에 한 번만 나오는) 지역 중 가장 뒤 단계의 다음 것
    $rs = Get-RunStart; $seen = @{}
    for ($i = [Math]::Max(0, $rs); $i -lt $script:Visits.Count; $i++) { $v = $script:Visits[$i]; if (Test-Mine $v) { $seen[$v.Id] = 1 } }
    $p = -1
    foreach ($c in $script:AG) {
        if ($c.Regions -contains $aid -or -not $c.Regions.Count) { continue }
        $r = $c.Regions[0]
        if ($r -match '_town$' -or -not $seen.ContainsKey($r) -or $script:AGRegionCount[$r] -ne 1) { continue }
        if ($c.Idx -gt $p) { $p = $c.Idx }
    }
    foreach ($c in $cand) { if ($c.Idx -gt $p) { return $c } }
    $cand[-1]
}

# POE2WAY 글의 색 표시 {@blue.글자} → 색 글자
function Format-P2W([string]$t) {
    $h = Esc $t
    $h = [regex]::Replace($h, '\{@(\w+)\.([^{}]*)\}', { param($m) "<span class=""c-$($m.Groups[1].Value)"">$($m.Groups[2].Value)</span>" })
    $h = [regex]::Replace($h, '\{#[\w\-]+\.([^{}]*)\}', { param($m) "<span class=""c-red"">$($m.Groups[1].Value)</span>" })
    ($h -replace "`r?`n", '<br>') -replace '▶', '<span class="arr">▶</span>'
}
function Strip-P2W([string]$t) { [regex]::Replace([regex]::Replace($t, '\{@\w+\.([^{}]*)\}', '$1'), '\{#[\w\-]+\.([^{}]*)\}', '$1') }

# ---- 지도
function Get-MapData([string]$aid) {
    if (-not $aid) { return $null }
    if ($script:MapCache.ContainsKey($aid)) { return $script:MapCache[$aid] }
    $f = Join-Path $MapDir "$aid.json"
    if (-not (Test-Path -LiteralPath $f)) { if (-not $script:NoMap.ContainsKey($aid)) { Start-Fetch "$P2W/map-layouts/$aid" $f }; return $null }
    try {
        $j = (New-Json).DeserializeObject([IO.File]::ReadAllText($f, [Text.Encoding]::UTF8))
        $m = $j['map']; if (-not $m) { $m = $j }
        $svg = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String(([string]$m['image']['svg'] -split ',', 2)[1]))
        $gp = New-Object Drawing.Drawing2D.GraphicsPath([Drawing.Drawing2D.FillMode]::Alternate)
        foreach ($pm in [regex]::Matches($svg, ' d="([^"]+)"')) {
            foreach ($sub in ($pm.Groups[1].Value -split '[Mm]')) {
                $n = $sub.Split([char[]]'LlZz, ', [StringSplitOptions]::RemoveEmptyEntries)
                if ($n.Count -lt 6) { continue }
                $pts = New-Object 'Drawing.PointF[]' ([int][Math]::Floor($n.Count / 2))
                for ($i = 0; $i -lt $pts.Length; $i++) { $pts[$i] = New-Object Drawing.PointF([float]$n[2 * $i], [float]$n[2 * $i + 1]) }
                $gp.AddPolygon($pts)
            }
        }
        $b = @($m['image']['bounds'] | ForEach-Object { [double]$_ })
        $objs = @(foreach ($o in $m['objects']) {
            $lab = ''; if ($o['labels']) { $lab = [string]$o['labels']['ko'] }
            $dest = ''; $destName = ''; if ($o['destination']) { $dest = [string]$o['destination']['areaId']; if ($o['destination']['names']) { $destName = [string]$o['destination']['names']['ko'] } }
            [pscustomobject]@{ Kind = [string]$o['kind']; X = [double]$o['x']; Y = [double]$o['y']; Label = $lab; Dest = $dest; DestName = $destName }
        })
        $icons = @{}
        foreach ($k in @($m['icons'].Keys)) { try { $bytes = [Convert]::FromBase64String(([string]$m['icons'][$k] -split ',', 2)[1]); $icons[$k] = [Drawing.Image]::FromStream((New-Object IO.MemoryStream(, $bytes))) } catch {} }
        $nm = ''; if ($m['name']) { $nm = [string]$m['name']['ko'] }
        $md = [pscustomobject]@{ Id = $aid; Name = $nm; Bounds = $b; Path = $gp; Objs = $objs; Icons = $icons }
        $script:MapCache[$aid] = $md
        $md
    } catch { $script:NoMap[$aid] = 1; $null }
}
function Get-MapXf([string]$aid) {
    $r = 0; $fx = $false; $fy = $false
    if ($aid -and $script:Cfg.MapXf.ContainsKey($aid)) { $p = ([string]$script:Cfg.MapXf[$aid]) -split ','; $r = [int]$p[0]; $fx = ($p[1] -eq '1'); $fy = ($p[2] -eq '1') }
    [pscustomobject]@{ Rot = $r; FX = $fx; FY = $fy; Key = "$r,$([int]$fx),$([int]$fy)" }
}
function Draw-Label($g, [string]$t, $font, [float]$x, [float]$y, $color, [float]$outline = 3.5) {
    $gp = New-Object Drawing.Drawing2D.GraphicsPath
    $gp.AddString($t, $font.FontFamily, [int]$font.Style, [float]($font.SizeInPoints * 96 / 72), (New-Object Drawing.PointF($x, $y)), [Drawing.StringFormat]::GenericTypographic)
    $pen = New-Object Drawing.Pen([Drawing.Color]::FromArgb(235, 6, 8, 10), $outline); $pen.LineJoin = [Drawing.Drawing2D.LineJoin]::Round
    $g.DrawPath($pen, $gp); $br = New-Object Drawing.SolidBrush($color); $g.FillPath($br, $gp)
    $pen.Dispose(); $br.Dispose(); $gp.Dispose()
}
# 지도 그림 (패널: 어두운 배경 / 게임 위: 투명 배경)
function Draw-Map($md, [int]$W, [int]$H, $xf, $hiDest, [bool]$overlay) {
    $b = $md.Bounds; $cx = ($b[0] + $b[2]) / 2; $cy = ($b[1] + $b[3]) / 2
    $bw = $b[2] - $b[0]; $bh = $b[3] - $b[1]
    $rad = $xf.Rot * [Math]::PI / 180; $c = [Math]::Abs([Math]::Cos($rad)); $s = [Math]::Abs([Math]::Sin($rad))
    $tw = $bw * $c + $bh * $s; $th = $bw * $s + $bh * $c
    if ($H -le 0) { $H = [int][Math]::Max($W * 0.55, [Math]::Min($W * 1.25, $W * $th / $tw)) }
    $pad = [int]($W * 0.035) + 6
    $sc = [Math]::Min(($W - 2 * $pad) / $tw, ($H - 2 * $pad) / $th)
    $bmp = New-Object Drawing.Bitmap($W, $H, [Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [Drawing.Drawing2D.SmoothingMode]::AntiAlias; $g.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.TextRenderingHint = [Drawing.Text.TextRenderingHint]::AntiAlias
    if ($overlay) { $g.Clear([Drawing.Color]::Transparent) } else { $g.Clear([Drawing.Color]::FromArgb(255, 18, 15, 12)) }
    $mt = New-Object Drawing.Drawing2D.Matrix
    $mt.Translate($W / 2, $H / 2); $mt.Rotate($xf.Rot)
    $sx = $sc; if ($xf.FX) { $sx = -$sc }; $sy = $sc; if ($xf.FY) { $sy = -$sc }
    $mt.Scale($sx, $sy); $mt.Translate(-$cx, -$cy)
    $g.Transform = $mt
    if ($overlay) { $fill = [Drawing.Color]::FromArgb(160, 50, 42, 34); $line = [Drawing.Color]::FromArgb(240, 226, 192, 140) } else { $fill = [Drawing.Color]::FromArgb(255, 47, 40, 33); $line = [Drawing.Color]::FromArgb(255, 205, 175, 130) }
    $br = New-Object Drawing.SolidBrush($fill); $g.FillPath($br, $md.Path); $br.Dispose()
    $pen = New-Object Drawing.Pen($line, [float](1.6 / $sc)); $g.DrawPath($pen, $md.Path); $pen.Dispose()
    $g.ResetTransform()
    $k = $W / 760.0; if ($overlay) { $k = [Math]::Max(0.75, $W / 520.0) }; $fs = 12; if ($overlay) { $fs = 10 }
    $font = New-Object Drawing.Font('Malgun Gothic', [float]($fs * $k), [Drawing.FontStyle]::Bold)
    $order = @{ checkpoint = 0; object = 1; portal = 2; transition = 3; waypoint = 4; boss = 5 }
    $objs = @($md.Objs | Sort-Object { $order[$_.Kind] })
    $labels = New-Object Collections.ArrayList
    foreach ($o in $objs) {
        $pt = [Drawing.PointF[]]@((New-Object Drawing.PointF([float]$o.X, [float]$o.Y))); $mt.TransformPoints($pt); $x = $pt[0].X; $y = $pt[0].Y
        $sz = 28 * $k; if ($o.Kind -eq 'checkpoint') { $sz = 16 * $k } elseif ($o.Kind -in 'object', 'portal') { $sz = 20 * $k }
        $hi = ($o.Kind -eq 'transition' -and $o.Dest -and $hiDest -contains $o.Dest)
        if ($hi) { $hp = New-Object Drawing.Pen([Drawing.Color]::FromArgb(255, 242, 201, 76), [float](3 * $k)); $r = 18 * $k; $g.DrawEllipse($hp, [float]($x - $r), [float]($y - $r), [float](2 * $r), [float](2 * $r)); $hp.Dispose() }
        $ic = $md.Icons[$o.Kind]
        if ($ic) { $g.DrawImage($ic, [float]($x - $sz / 2), [float]($y - $sz / 2), [float]$sz, [float]$sz) }
        else { $dot = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(255, 220, 220, 220)); $g.FillEllipse($dot, [float]($x - 4), [float]($y - 4), 8, 8); $dot.Dispose() }
        $t = ''; $col = [Drawing.Color]::FromArgb(255, 235, 235, 235)
        if ($o.Kind -eq 'transition' -and $o.DestName) { $t = $o.DestName; if ($hi) { $t = "▶ $t"; $col = [Drawing.Color]::FromArgb(255, 242, 201, 76) } }
        elseif ($o.Kind -eq 'boss' -and $o.Label) { $t = $o.Label; $col = [Drawing.Color]::FromArgb(255, 255, 140, 120) }
        elseif ($o.Kind -eq 'waypoint') { $t = '웨이포인트'; $col = [Drawing.Color]::FromArgb(255, 140, 200, 255) }
        if ($t) { [void]$labels.Add(@($t, $x, $y, $sz, $col)) }
    }
    $placed = New-Object Collections.ArrayList
    foreach ($l in $labels) {
        $ms = $g.MeasureString($l[0], $font, 1000, [Drawing.StringFormat]::GenericTypographic)
        $half = $l[3] / 2 + 3
        $cands = @(@(($l[1] + $half), ($l[2] - $ms.Height / 2)), @(($l[1] - $half - $ms.Width), ($l[2] - $ms.Height / 2)), @(($l[1] - $ms.Width / 2), ($l[2] + $half)), @(($l[1] - $ms.Width / 2), ($l[2] - $half - $ms.Height)))
        $best = $null
        foreach ($cd in $cands) {
            $lx = [Math]::Max(2, [Math]::Min($W - $ms.Width - 2, $cd[0])); $ly = [Math]::Max(2, [Math]::Min($H - $ms.Height - 2, $cd[1]))
            $rc = New-Object Drawing.RectangleF([float]$lx, [float]$ly, [float]$ms.Width, [float]$ms.Height)
            $hit = $false; foreach ($pr in $placed) { if ($pr.IntersectsWith($rc)) { $hit = $true; break } }
            if (-not $best) { $best = $rc }
            if (-not $hit) { $best = $rc; break }
        }
        [void]$placed.Add($best)
        Draw-Label $g $l[0] $font $best.X $best.Y $l[4] ([float](3.5 * $k))
    }
    $font.Dispose(); $g.Dispose(); $mt.Dispose()
    $bmp
}
function Get-MapPng([string]$aid, $hiDest) {
    $md = Get-MapData $aid; if (-not $md) { return $null }
    $xf = Get-MapXf $aid
    $key = "$aid|$($xf.Key)|$($hiDest -join '+')"
    if ($script:MapImg.ContainsKey($key)) { return $script:MapImg[$key] }
    $bmp = Draw-Map $md 760 0 $xf $hiDest $false
    $ms = New-Object IO.MemoryStream; $bmp.Save($ms, [Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
    $b64 = [Convert]::ToBase64String($ms.ToArray()); $ms.Dispose()
    if ($script:MapImg.Count -gt 30) { $script:MapImg.Clear() }
    $script:MapImg[$key] = $b64
    $b64
}
# ---- 지도 버전 (지역마다 생김새가 몇 가지로 정해져 있음. 그림: Exile-UI, MIT)
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$VarZip = Join-Path $PanelDir 'map-variants.zip'; $script:MV = @{}; $script:MVBytes = @{}; $script:VarImg = @{}
# 그림 속 표시 설명 (지역마다 다른 것만)
$VarNote = @{
    'G1_2' = '초록 선 = 다리나 길 모양'; 'G1_8' = '흰 네모 = 입구 방, 회색 = 옆방, 주황 점선 = 지역 끝, 점1 = 보스 방, 점2 = 보스 방이 될 수 있는 다른 곳'; 'G1_13_1' = '주황 선 = 길, 점1 = 오두막과 류트'
    'G1_15' = '층마다 그림이 따로 있어요. hole = 구멍'; 'G2_5_2' = '점1 = 체크포인트, 점2 = 보스 방. 지형이 많이 바뀌는 곳'; 'G2_6' = '체크포인트가 입구의 어느 쪽에 있는지로 구분해요'; 'G2_8' = '점1 = 장인의 오브, 점2 = 편지, 점3 = 독수리(바리아), 점4 = 출구'
    'G3_1' = '점1 = 의식, 점2 = 목매단 나무(반지), 점3 = 아자크 야영지, 점4 = 출구'; 'G3_2_1' = '점1 = 아자크 습지대, 점2 = 키메랄 습지대, 점3 = 마틀란 수로'; 'G3_3' = '월드맵에서 다음 지역이 왼쪽(west)인지 오른쪽(east)인지로 구분. 점1 = 야영지(장갑), 점2 = 무덤(허리띠)'
    'G3_8' = '점1 = 녹아내린 금고(있을 수 있는 곳), 점2 = 다음 구역. 지형이 많이 바뀌는 곳'; 'G3_11' = '점1 = 바로 가는 길, 점2 = 오물의 여왕, 점3 = 다른 길, 점4 = 돌아가는 길. 주황 = 매번 바뀌는 곳'; 'G3_12' = '첫째 그림 = 1층, 둘째 그림 = 2층'; 'G3_16' = '점1 = 피의 제물, 점2 = 출구. 주황 = 매번 바뀌는 곳'
    'G4_4_1' = '점1~3 = 시험, 점4 = 고요의 방, 점5 = 출구'; 'G4_4_2' = '점1~3 = 시험, 점4 = 야마, 점5 = 출구'; 'G4_5_1' = '점1 = 감옥 입구, 점2 = 잠긴 문. 지형이 많이 바뀌는 곳'; 'G4_8B' = '점1 = 로란디스, 점2 = 다음 구역'
    'P1_4' = '점1 = 룬 상인, 점2 = 울븐홀드, 점3 = 홀튼 영지'; 'P1_6' = '점1 = 다음 층, 점2 = 보스 방 입구'; 'P2_6' = '점1 = 기둥 7개, 점2 = 출구'; 'P3_3' = '점1 = 울부짖는 동굴, 점2 = 크리아 봉우리'; 'P3_5' = '점1 = 이름 없는 예언자, 점2 = 출구'
}
$VarFloors = @('G1_15', 'G3_8')   # 다음 층/구역 그림이 이어지는 지역: 이어진 그림을 같이 보여줌
function Init-MapVar {
    if (-not (Test-Path -LiteralPath $VarZip)) { return }
    try {
        $z = [IO.Compression.ZipFile]::OpenRead($VarZip)
        try { foreach ($en in $z.Entries) { if ($en.Name -match '^(.+)~([\d_]+)\.png$') { $zn = $Matches[1]; if (-not $script:MV[$zn]) { $script:MV[$zn] = New-Object Collections.ArrayList }; [void]$script:MV[$zn].Add($Matches[2]) } } } finally { $z.Dispose() }
        if (-not ('P2Map' -as [type])) { Add-Type -TypeDefinition ([IO.File]::ReadAllText((Join-Path $PanelDir 'p2map.cs'), [Text.Encoding]::UTF8)) -ReferencedAssemblies System.Drawing }
    } catch { $script:MV = @{} }
}
function Get-VarBytes([string]$zone) {
    $zone = $zone.ToUpper(); if ($script:MVBytes.ContainsKey($zone)) { return $script:MVBytes[$zone] }
    $h = @{}; $z = [IO.Compression.ZipFile]::OpenRead($VarZip)
    try { foreach ($n in $script:MV[$zone]) { $st = $z.GetEntry("$zone~$n.png").Open(); $ms = New-Object IO.MemoryStream; $st.CopyTo($ms); $st.Dispose(); $h[$n] = $ms.ToArray(); $ms.Dispose() } } finally { $z.Dispose() }
    if ($script:MVBytes.Count -gt 6) { $script:MVBytes.Clear() }; $script:MVBytes[$zone] = $h; $h
}
function Get-VarKids([string]$zone, [string]$n) { $l = $script:MV[$zone.ToUpper()]; if ($n -eq '') { @($l | Where-Object { $_ -notmatch '_' }) } else { @($l | Where-Object { $_ -match "^$($n)_\d+$" }) } }
function Get-VarLeaves([string]$zone) { @($script:MV[$zone.ToUpper()] | Where-Object { -not @(Get-VarKids $zone $_).Count } | Sort-Object { ($_ -split '_' | ForEach-Object { '{0:d3}' -f [int]$_ }) -join '_' }) }
# 이 지역에서 보여줄 그림: Show(이름들), How(hand 직접 고름 / none 아직 안 고름 / one 1가지뿐 / preview 다른 지역 미리보기)
function Get-VarState([string]$zone) {
    if (-not $zone -or -not $script:MV.ContainsKey($zone.ToUpper())) { return $null }
    $here = $script:Area -and $script:Area.Id -eq $zone; $k = "$zone|$($script:AreaSeed)"; $how = 'preview'; $n = ''; $leaves = @(Get-VarLeaves $zone)
    if ($here) { $p = [string]$script:Cfg.MapPick[$k]; if ($p -like 'm:*' -and $leaves -contains $p.Substring(2)) { $n = $p.Substring(2); $how = 'hand' } else { $how = 'none' } }
    $show = @(); if ($n -eq '' -and $leaves.Count -eq 1) { $n = $leaves[0]; if ($here) { $how = 'one' } }
    if ($n) { $kd = @(Get-VarKids $zone $n); $show = @(if ($kd.Count) { $kd } else { $n }) } else { $show = @(Get-VarKids $zone ''); while ($show.Count -eq 1 -and @(Get-VarKids $zone $show[0]).Count) { $show = @(Get-VarKids $zone $show[0]) } }
    if ($n -and $show.Count -eq 1 -and $VarFloors -contains $zone.ToUpper()) { $ps = $show[0] -split '_'; $show = @(for ($i = 1; $i -lt $ps.Count; $i++) { ($ps[0..$i]) -join '_' }) }
    $idx = [array]::IndexOf($leaves, $(if ($show.Count) { $show[-1] } else { '' }))
    [pscustomobject]@{ Zone = $zone; Key = $k; Name = $n; Show = @($show); How = $how; Leaves = $leaves; Index = $idx; Here = $here }
}
# 자료를 만든 사람이 "정확한 지도"로 그린 지역. 나머지는 예시 모양이라 실제와 다를 수 있음 (G1_6은 자료에는 정확하다고 돼 있지만 1.0에서 실제 지도와 안 맞아서 뺌)
$VarExact = @('G1_2', 'G1_5', 'G1_8', 'G1_13_1', 'G1_13_2', 'G1_14', 'G1_15', 'G2_2', 'G2_4_3', 'G2_5_2', 'G2_6', 'G3_3', 'G3_8', 'G3_11', 'G3_16', 'G4_5_1', 'G4_11_2')
function Get-VarTitle($vs) {
    if (-not $vs) { return '' }
    $no = if ($vs.Index -ge 0 -and $vs.Leaves.Count -gt 1) { "$($vs.Index + 1)/$($vs.Leaves.Count)" } else { '' }
    $w = if ($VarExact -contains $vs.Zone.ToUpper()) { '지도 버전' } else { '예시 모양' }
    switch ($vs.How) {
        'hand' { "$w $no · 직접 고름" }
        'one'  { '예시 모양 1가지 · 실제와 다를 수 있어요' }
        default { if ($vs.Here) { "$w $($vs.Leaves.Count)가지 · 비슷한 그림의 번호를 누르세요" } else { "$w $($vs.Leaves.Count)가지" } }
    }
}
function Set-VarPick($vs, [string]$n) {
    if ($n) { $script:Cfg.MapPick[$vs.Key] = "m:$n" } else { $script:Cfg.MapPick.Remove($vs.Key) }
    while ($script:Cfg.MapPick.Count -gt 60) { $script:Cfg.MapPick.Remove(@($script:Cfg.MapPick.Keys)[0]) }
}
function Get-VarSkin([string]$zone, [string]$n, [int]$size, [bool]$solid) {
    $k = "$zone|$n|$size|$solid"; if ($script:VarImg.ContainsKey($k)) { return $script:VarImg[$k] }
    $ms = New-Object IO.MemoryStream(, [byte[]](Get-VarBytes $zone)[$n]); $b = New-Object Drawing.Bitmap $ms; $o = [P2Map]::Skin($b, $size, $solid); $b.Dispose(); $ms.Dispose()
    if ($script:VarImg.Count -gt 60) { $script:VarImg.Clear() }; $script:VarImg[$k] = $o; $o
}
# 버전 그림들을 한 장으로. 여러 개면 번호를 붙여 나란히
function Draw-Variants($vs, [int]$W, [bool]$overlay) {
    $c = $vs.Show.Count; $cols = if ($c -le 1) { 1 } elseif ($c -le 4) { 2 } else { 3 }; $cell = [int][Math]::Floor($W / $cols); $rows = [int][Math]::Ceiling($c / $cols)
    $bmp = New-Object Drawing.Bitmap($W, ($rows * $cell), [Drawing.Imaging.PixelFormat]::Format32bppArgb); $g = [Drawing.Graphics]::FromImage($bmp); $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = [Drawing.Text.TextRenderingHint]::AntiAlias
    if ($overlay) { $g.Clear([Drawing.Color]::Transparent) } else { $g.Clear([Drawing.Color]::FromArgb(255, 18, 15, 12)) }
    $ft = New-Object Drawing.Font('Malgun Gothic', 10, [Drawing.FontStyle]::Bold)
    for ($i = 0; $i -lt $c; $i++) {
        $x = ($i % $cols) * $cell; $y = [int][Math]::Floor($i / $cols) * $cell; $n = $vs.Show[$i]
        $g.DrawImage((Get-VarSkin $vs.Zone $n $cell (-not $overlay)), $x, $y, $cell, $cell)
        if ($c -gt 1) { $lb = if ($VarFloors -contains $vs.Zone.ToUpper() -and $vs.Name) { "$($i + 1)번째 층" } else { $in = @(for ($q = 0; $q -lt $vs.Leaves.Count; $q++) { if ($vs.Leaves[$q] -eq $n -or $vs.Leaves[$q] -like "$($n)_*") { $q + 1 } }); if ($in.Count -gt 1) { "$($in[0])~$($in[-1])" } else { "$($in[0])" } }; Draw-Label $g $lb $ft ($x + 8) ($y + 6) ([Drawing.Color]::FromArgb(255, 242, 201, 76)) }
    }
    $ft.Dispose(); $g.Dispose(); $bmp
}
function Render-VarBox($vs) {
    $pc = { param($b) $ms = New-Object IO.MemoryStream; $b.Save($ms, [Drawing.Imaging.ImageFormat]::Png); $r = [Convert]::ToBase64String($ms.ToArray()); $ms.Dispose(); $r }
    $big = Draw-Variants $vs 620 $false; $h = "<div class=""vt"">$(Esc (Get-VarTitle $vs))</div><div class=""mapbox""><img src=""data:image/png;base64,$(& $pc $big)"" alt=""""></div>"; $big.Dispose()
    if ($vs.Leaves.Count -gt 1) {
        $h += '<div class="vths">'
        if ($vs.Here) { $c = if ($vs.How -ne 'hand') { ' on' } else { '' }; $h += "<a class=""btn vauto$c"" href=""javascript:go('app://mv/auto')"">모두 보기</a>" }
        for ($i = 0; $i -lt $vs.Leaves.Count; $i++) { $n = $vs.Leaves[$i]; $c = if ($vs.Name -eq $n) { ' on' } else { '' }; $im = "<img src=""data:image/png;base64,$(& $pc (Get-VarSkin $vs.Zone $n 110 $true))"">"; $h += if ($vs.Here) { "<a class=""vth$c"" href=""javascript:go('app://mv/pick:$n')"">$im<b>$($i + 1)</b></a>" } else { "<span class=""vth"">$im<b>$($i + 1)</b></span>" } }
        $h += '</div>'
    }
    $nt = $VarNote[$vs.Zone.ToUpper()]; if ($nt) { $nt = "<br><b>이 지역</b> $(Esc $nt)" }
    $h + "<div class=""sub"">보라 네모 = 입구 · 점 찍힌 네모 = 가야 할 곳 · 노랑/초록 네모 = 둘 중 한 곳 · 금색 해골 = 보스 · 은색 해골 = 안 잡아도 되는 보스 · 주황 문 = 다른 지역$nt<br>$(if ($VarExact -contains $vs.Zone.ToUpper()) { '이 지역은 정해진 모양 중 하나로 나와요. 새 시즌에 새 모양이 추가됐을 수도 있어요.' } else { '이 지역 그림은 정확한 지도가 아니라 <b>예시 모양</b>이에요. 실제 지형은 다를 수 있고, 뒤집히거나 돌아가 있을 수도 있어요.' }) 그림: Exile-UI (MIT)</div>"
}
# 지금 보여줄 단계 · 지도 지역 · 다음 목적지
function Get-ZoneView {
    $ch = Get-GuideChapter
    $aid = ''; if ($script:Area) { $aid = $script:Area.Id }
    if (-not $ch) { return [pscustomobject]@{ Ch = $null; MapId = $aid; Next = $null; Hi = @() } }
    $mapId = $ch.Regions[0]; if ($ch.Regions -contains $aid) { $mapId = $aid }
    $nx = $null; if ($ch.Idx + 1 -lt $script:AG.Count) { $nx = $script:AG[$ch.Idx + 1] }
    $hi = @(); if ($nx) { $hi = @($nx.Regions) }
    if ($nx -and $nx.Regions -contains $mapId -and $ch.Idx + 2 -lt $script:AG.Count) { $hi = @($script:AG[$ch.Idx + 2].Regions) }
    [pscustomobject]@{ Ch = $ch; MapId = $mapId; Next = $nx; Hi = $hi }
}
$NoteKinds = @{ optional = @('선택', 'k-ch'); league = @('리그 보상', 'k-spi'); required = @('필수', 'k-life'); important = @('중요', 'k-life'); tip = @('팁', 'k-sp'); info = @('정보', 'k-sp') }
function Render-ZoneGuide {
    if (-not $script:AG) {
        $msg = 'POE2WAY 액트 가이드를 받는 중이에요…'
        if ($script:AGFail) { $msg = 'POE2WAY 액트 가이드를 받지 못했어요. 인터넷 연결을 확인하고 [새로고침]을 눌러 주세요.' }
        return Card '지역 가이드' 'POE2WAY' "<div class=""empty"">$msg</div>"
    }
    $zv = Get-ZoneView; $ch = $zv.Ch
    $aid = ''; if ($script:Area) { $aid = $script:Area.Id }
    # 단계 고르기 (액트별 묶음)
    $opts = ''; $lastAct = -1
    foreach ($c in $script:AG) {
        if ($c.Act -ne $lastAct) { if ($lastAct -ge 0) { $opts += '</optgroup>' }; $opts += "<optgroup label=""$(Esc $c.ActTitle)"">"; $lastAct = $c.Act }
        $sel = ''; if ($ch -and $c.Idx -eq $ch.Idx) { $sel = ' selected' }
        $opts += "<option value=""$($c.Idx)""$sel>$(Esc $c.Title)</option>"
    }
    $opts += '</optgroup>'
    if (-not $ch) { $opts = "<option value="""" selected>— 단계 고르기 —</option>" + $opts }
    $nav = "<div class=""znav""><a class=""btn"" href=""javascript:go('app://guide/prev')"">◀</a><select class=""zsel"" onchange=""if(this.value!=='')go('app://guide/'+this.value)"">$opts</select><a class=""btn"" href=""javascript:go('app://guide/next')"">▶</a>"
    if ($script:GuidePick -ge 0) { $nav += "<a class=""btn go"" href=""javascript:go('app://guide/auto')"">지금 지역으로</a>" }
    $nav += '</div>'
    if (-not $ch) {
        $where = '아직 들어간 캠페인 지역이 없어요.'; if ($script:Area) { $where = "<b>$(Esc $script:Area.Name)</b>은(는) 캠페인 지역이 아니에요."; if ($script:Area.Id -match '^G\d+_') { $where = "<b>$(Esc $script:Area.Name)</b>은(는) 가이드에 내용이 없는 지역이에요. 다음 지역으로 가면 할 일과 지도가 자동으로 나와요." } }
        $hb = Help-Box 'zone' '<ul><li>캠페인 지역에 들어가면 그 지역의 <b>할 일과 지도</b>가 자동으로 나와요.</li><li>마을·은신처·맵(경로석)은 액트 가이드에 없어서 비어 있어요.</li><li>위 <b>◀ ▶</b> 버튼이나 목록으로 다른 단계를 미리 볼 수 있어요.</li><li>지역 정보는 게임 로그 파일을 읽어서 알아내요. 게임 조작은 하지 않아요.</li></ul>'
        return Card '지역 가이드' 'POE2WAY' "$nav<div class=""empty"">$where $(Help-Btn 'zone')</div>$hb"
    }
    $n = $ch.Idx + 1
    $head = "<div class=""zt"">$(Esc $ch.Title)</div><div class=""sub"">$(Esc $ch.ActTitle) · $($n)번째 단계"
    if ($zv.Next) { $head += " · 다음: <b class=""c-yellow"">$(Esc $zv.Next.Title)</b>" }
    $head += '</div>'
    $body = "$nav$head<div class=""zh"">목적</div><div class=""zp"">$(Format-P2W $ch.Purpose)</div>"
    $rows = ''
    if ($ch.Rewards) { foreach ($ln in ($ch.Rewards -split "`n")) { if ($ln.Trim()) { $rows += "<div class=""zr""><span class=""kt k-res"">보상</span><span>$(Format-P2W $ln.Trim())</span></div>" } } }
    foreach ($pr in @(Get-ZonePrep $zv)) { $rows += "<div class=""zr"" style=""background:#33270f""><span class=""kt k-life"">꼭 챙기기</span><span>$(Format-P2W $pr.St.T) → <b class=""c-yellow"">$(Esc $pr.R.Where)</b> 보상: <b class=""c-green"">$(Esc $pr.Gain)</b></span></div>" }
    foreach ($nt in $ch.Notes) { if ($nt.Kind -in 'tip', 'info') { continue }; $kd = $NoteKinds[$nt.Kind]; if (-not $kd) { $kd = @($nt.Kind, 'k-ch') }; $rows += "<div class=""zr""><span class=""kt $($kd[1])"">$($kd[0])</span><span>$(Format-P2W $nt.Body)</span></div>" }
    if ($rows) { $body += "<div class=""zh"">보상 · 할 일</div><div class=""zrs"">$rows</div>" }
    $tips = ''
    foreach ($nt in $ch.Notes) { if ($nt.Kind -notin 'tip', 'info') { continue }; $v = ''; if ($nt.Ver) { $v = " <span class=""zver"">$(Esc $nt.Ver)</span>" }; $tips += "<li>$(Format-P2W $nt.Body)$v</li>" }
    if ($tips) { $body += "<div class=""zh"">공략 팁</div><ul class=""ztips"">$tips</ul>" }
    # 지도: 버전 그림이 있으면 그것을, 없으면 POE2WAY 예시 지도
    $vs = Get-VarState $zv.MapId; $png = $null
    if (-not $vs) { $png = Get-MapPng $zv.MapId $zv.Hi }
    $xf = Get-MapXf $zv.MapId
    $mapHtml = ''
    if ($vs) { try { $mapHtml = Render-VarBox $vs } catch { $mapHtml = '<div class="empty">지도 버전 그림을 그리지 못했어요.</div>' } }
    elseif ($png) {
        $tb = "<div class=""mtool""><a class=""btn"" href=""javascript:go('app://mapxf/fx')"">좌우 반전</a><a class=""btn"" href=""javascript:go('app://mapxf/fy')"">상하 반전</a><a class=""btn"" href=""javascript:go('app://mapxf/rl')"">↺ 90°</a><a class=""btn"" href=""javascript:go('app://mapxf/rr')"">↻ 90°</a>"
        if ($xf.Key -ne '0,0,0') { $tb += "<a class=""btn"" href=""javascript:go('app://mapxf/reset')"">초기화</a>" }
        $tb += "<span class=""sub"" style=""margin-left:6px"">이 지역은 버전 자료가 아직 없어서 예시 지도 1장만 있어요. 실제 지형과 다를 수 있어요.</span></div>"
        $mapHtml = "<div class=""mapbox""><img src=""data:image/png;base64,$png"" alt=""""></div>$tb"
    } elseif ($script:NoMap.ContainsKey($zv.MapId)) { $mapHtml = '<div class="empty">이 지역은 POE2WAY 지도가 없어요.</div>' }
    else { $mapHtml = '<div class="empty">지도를 받는 중이에요…</div>' }
    # 게임 위 안내
    $on = [bool]$script:Cfg.Overlay
    $ovBtn = if ($on) { "<a class=""btn imp on"" href=""javascript:go('app://ov/toggle')"">게임 위 액트 안내 켜짐 · 누르면 끄기</a>" } else { "<a class=""btn"" href=""javascript:go('app://ov/toggle')"">게임 위 액트 안내 꺼짐 · 누르면 켜기</a>" }
    $posOpts = ''; foreach ($pp in @(if ($script:Cfg.OvXY) { , @('free', '직접 옮긴 위치') }) + @(@('tl', '왼쪽 위'), @('ml', '왼쪽 가운데'), @('tr', '오른쪽 위 (미니맵 아래)'), @('mr', '오른쪽 가운데'))) { $sel = ''; if ($script:Cfg.OvPos -eq $pp[0]) { $sel = ' selected' }; $posOpts += "<option value=""$($pp[0])""$sel>$($pp[1])</option>" }
    $mvC = 'btn'; $mvT = '위치 옮기기'; if ($script:MoveMode) { $mvC = 'btn imp on'; $mvT = '옮기는 중 · 누르면 고정' }; $mvBtn = "<a class=""$mvC"" href=""javascript:go('app://ov/move')"">$mvT</a><span class=""keyhint""><b>$(KL 'move')</b></span>"
    $txtBtn = if ($script:Cfg.OvTodo) { '할 일 숨기기' } else { '할 일도 보이기' }
    $ov = "<div class=""ovrow"">$ovBtn$mvBtn<select onchange=""go('app://ov/pos:'+this.value)"">$posOpts</select>" +
          "<span class=""sub"">너비</span><a class=""btn"" href=""javascript:go('app://ov/size:-')"">−</a><a class=""btn"" href=""javascript:go('app://ov/size:+')"">+</a>" +
          "<span class=""sub"">밝기 $([int]([double]$script:Cfg.OvAlpha * 100))%</span><a class=""btn"" href=""javascript:go('app://ov/alpha:-')"">−</a><a class=""btn"" href=""javascript:go('app://ov/alpha:+')"">+</a>" +
          "<a class=""btn"" href=""javascript:go('app://ov/text')"">$txtBtn</a>$(Help-Btn 'ov')</div>" +
          (Help-Box 'ov' ('<ul><li>게임 화면 위에 지금 지역의 <b>꼭 챙길 보상과 길 찾는 팁</b>을 띄워요. 지도 그림은 이 화면에서만 보여요. 마우스는 안내 창을 그대로 통과해서 게임 조작을 막지 않아요.</li><li>게임 화면 설정이 <b>창 모드 전체 화면</b>이어야 보여요 (전체 화면 모드에서는 안 보여요).</li><li>게임 안 단축키 (오른쪽 위 ⚙ 설정에서 바꿀 수 있어요)<br><b>' + (KL 'map') + '</b> 안내 켜기/끄기 · <b>' + (KL 'move') + '</b> 위치 옮기기 (누르고 마우스로 끌기, 다시 누르면 고정) · <b>' + (KL 'up') + ' / ' + (KL 'down') + '</b> 밝기 (시세 창도 같이) · <b>' + (KL 'hide') + '</b> 잠깐 숨기기</li></ul>'))
    $card1 = Card '지역 가이드' "POE2WAY · $n / $($script:AG.Count)" $body
    $card2 = Card "지도 · $(Esc (Get-AreaInfo $zv.MapId).Name)" '참고용' "$mapHtml$ov"
    , @($card1, $card2)
}

# ---- 게임 위 안내 창 (마우스가 통과하는 투명 창)
$OverlayCs = @'
using System; using System.Drawing; using System.Runtime.InteropServices; using System.Windows.Forms;
public class P2Overlay : Form {
    [DllImport("user32.dll")] static extern bool UpdateLayeredWindow(IntPtr hwnd, IntPtr hdcDst, ref PT pptDst, ref SZ psize, IntPtr hdcSrc, ref PT pprSrc, int crKey, ref BF pblend, int dwFlags);
    [DllImport("user32.dll")] static extern IntPtr GetDC(IntPtr h);
    [DllImport("user32.dll")] static extern int ReleaseDC(IntPtr h, IntPtr dc);
    [DllImport("gdi32.dll")] static extern IntPtr CreateCompatibleDC(IntPtr dc);
    [DllImport("gdi32.dll")] static extern bool DeleteDC(IntPtr dc);
    [DllImport("gdi32.dll")] static extern IntPtr SelectObject(IntPtr dc, IntPtr o);
    [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr o);
    [DllImport("user32.dll")] static extern bool RegisterHotKey(IntPtr h, int id, int mods, int vk);
    [DllImport("user32.dll")] static extern bool UnregisterHotKey(IntPtr h, int id);
    [StructLayout(LayoutKind.Sequential)] struct PT { public int x, y; }
    [StructLayout(LayoutKind.Sequential)] struct SZ { public int cx, cy; }
    [StructLayout(LayoutKind.Sequential, Pack = 1)] struct BF { public byte op, flags, alpha, fmt; }
    public int HotkeyHits = 0;
    public P2Overlay() { FormBorderStyle = FormBorderStyle.None; ShowInTaskbar = false; StartPosition = FormStartPosition.Manual; TopMost = true; }
    protected override CreateParams CreateParams { get { CreateParams cp = base.CreateParams; cp.ExStyle |= 0x80000 | 0x80 | 0x8000000 | 0x8; if (!movable) cp.ExStyle |= 0x20; return cp; } }
    protected override bool ShowWithoutActivation { get { return true; } }
    public Rectangle LastRect;
    // 위치 옮기기: 켜져 있는 동안만 마우스로 끌 수 있음
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, int flags);
    bool movable = false; Point grab; Point home; public bool Dragging = false; public int Drops = 0;
    public static Func<Point> MouseAt = delegate { return Cursor.Position; };   // 화면 기준 마우스 위치 (창이 움직여도 흔들리지 않음)
    public void SetMovable(bool on) { if (movable == on) return; movable = on; if (!on) { Dragging = false; Capture = false; } Cursor = on ? Cursors.SizeAll : Cursors.Default; UpdateStyles(); }
    protected override void OnMouseDown(MouseEventArgs e) { if (movable && e.Button == MouseButtons.Left) { grab = MouseAt(); home = LastRect.Location; Dragging = true; } base.OnMouseDown(e); }
    protected override void OnMouseMove(MouseEventArgs e) {
        if (Dragging) { Point p = MouseAt(); LastRect.X = home.X + p.X - grab.X; LastRect.Y = home.Y + p.Y - grab.Y; SetWindowPos(Handle, IntPtr.Zero, LastRect.X, LastRect.Y, 0, 0, 0x15); }
        base.OnMouseMove(e);
    }
    protected override void OnMouseUp(MouseEventArgs e) { if (Dragging) { Dragging = false; if (LastRect.Location != home) Drops++; } base.OnMouseUp(e); }
    protected override void OnMouseCaptureChanged(EventArgs e) { if (Dragging && !Capture) { Dragging = false; if (LastRect.Location != home) Drops++; } base.OnMouseCaptureChanged(e); }
    public void SetBitmap(Bitmap bmp, byte opacity, int x, int y) { LastRect = new Rectangle(x, y, bmp.Width, bmp.Height);
        IntPtr sdc = GetDC(IntPtr.Zero), mdc = CreateCompatibleDC(sdc), hb = IntPtr.Zero, old = IntPtr.Zero;
        try {
            hb = bmp.GetHbitmap(Color.FromArgb(0)); old = SelectObject(mdc, hb);
            SZ sz = new SZ(); sz.cx = bmp.Width; sz.cy = bmp.Height; PT src = new PT(); PT dst = new PT(); dst.x = x; dst.y = y;
            BF bf = new BF(); bf.op = 0; bf.flags = 0; bf.alpha = opacity; bf.fmt = 1;
            UpdateLayeredWindow(Handle, sdc, ref dst, ref sz, mdc, ref src, 0, ref bf, 2);
        } finally { ReleaseDC(IntPtr.Zero, sdc); if (hb != IntPtr.Zero) { SelectObject(mdc, old); DeleteObject(hb); } DeleteDC(mdc); }
    }
    public bool RegisterKey(int mods, int vk) { return RegisterHotKey(Handle, 7, mods, vk); }
    public void TestHotkey() { Message m = Message.Create(Handle, 0x0312, (IntPtr)7, IntPtr.Zero); WndProc(ref m); }
    public int PriceHits = 0;
    public bool RegisterKeyId(int id, int mods, int vk) { return RegisterHotKey(Handle, id, mods, vk); }
    public void UnregisterKeyId(int id) { UnregisterHotKey(Handle, id); }
    public void TestHotkeyId(int id) { Message m = Message.Create(Handle, 0x0312, (IntPtr)id, IntPtr.Zero); WndProc(ref m); }
    public int[] Hits = new int[16]; public int FailMask = 0;
    protected override void WndProc(ref Message m) { if (m.Msg == 0x0021) { m.Result = (IntPtr)3; return; } if (m.Msg == 0x0312) { int id = (int)m.WParam; if (id >= 0 && id < 16) Hits[id]++; if (id == 14) FailMask = (int)m.LParam.ToInt64(); if (id == 8) PriceHits++; else if (id == 7) HotkeyHits++; } base.WndProc(ref m); }
    protected override void OnHandleDestroyed(EventArgs e) { for (int i = 5; i < 14; i++) UnregisterHotKey(Handle, i); base.OnHandleDestroyed(e); }
}
'@
function Init-Overlay {
    try {
        if (-not ('P2Overlay' -as [type])) { Add-Type -TypeDefinition $OverlayCs -ReferencedAssemblies System.Windows.Forms, System.Drawing }
        $script:Ov = New-Object P2Overlay
        [void]$script:Ov.Handle
        $k = Parse-Key (Get-Key 'hide'); $script:OvKeyOk = $script:Ov.RegisterKeyId(7, $k.Mods, $k.Vk); if (-not $script:OvKeyOk) { $script:KeyFail['hide'] = 1 }
        $script:OvHits = 0; $script:OvHidden = $false; $script:OvKey = ''
    } catch { $script:Ov = $null; $script:OvErr = [string]$_.Exception.Message }
}
function Get-GameScreen {
    if ($env:PANEL_OVTEST) { return [Windows.Forms.Screen]::PrimaryScreen }
    if ($script:GameScrAt -and ((Get-Date) - $script:GameScrAt).TotalSeconds -lt 5) { return $script:GameScr }
    $script:GameScrAt = Get-Date; $script:GameScr = $null
    $script:GameOn = $false
    try { $p = @(Get-Process -Name 'PathOfExile*' -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero }); if ($p.Count) { $script:GameScr = [Windows.Forms.Screen]::FromHandle($p[0].MainWindowHandle); $script:GameOn = $true } } catch {}
    if (-not $script:GameScr) {
        # 게임이 꺼져 있어도 지도를 켜 두면 미리 볼 수 있게: 패널이 없는 모니터, 모니터가 1개면 그 모니터
        $ps = $null; try { $ps = [Windows.Forms.Screen]::FromControl($form) } catch {}
        $script:GameScr = [Windows.Forms.Screen]::AllScreens | Where-Object { -not $ps -or $_.DeviceName -ne $ps.DeviceName } | Select-Object -First 1
        if (-not $script:GameScr) { $script:GameScr = [Windows.Forms.Screen]::PrimaryScreen }
    }
    $script:GameScr
}
# 이 지역에서 받는 놓치면 안 되는 보상
$script:ZNCache = @{}
# 지역 아이디 → 부를 수 있는 이름들 (띄어쓰기 없이). 5·6막은 액트 가이드 제목에서 찾음
function Get-ZoneNames([string]$id) {
    if (-not $id) { return @() }
    $ck = "$id|$(@($script:AG).Count)|$($script:AreaNames.Count)"; if ($script:ZNCache.ContainsKey($ck)) { return $script:ZNCache[$ck] }
    $n = @(); if ($script:AreaNames.ContainsKey($id)) { $n += $script:AreaNames[$id] }
    if ($script:P2WNames -and $script:P2WNames.ContainsKey($id)) { $n += $script:P2WNames[$id] }
    foreach ($c in @($script:AG)) { if ($c -and $c.Regions -contains $id) { $n += $c.Title } }
    $n = @($n | ForEach-Object { ([string]$_) -replace '\s', '' } | Where-Object { $_ } | Select-Object -Unique); $script:ZNCache[$ck] = $n; $n
}
# 안 챙기고 지나온 필수 보상. 게임이 받은 기록을 남기는 패시브 포인트만 "안 챙김"이라고 말함.
# -Unsure: 들렀다 나왔지만 받았는지 기록으로 알 수 없는 보상 (저항·정신력·생명력·선택) → 경고하지 않고 직접 확인하라고만 함
# 아예 안 들른 지역은 그 막을 이 컴퓨터에서 제대로 했을 때만 (6곳 이상 기록) 말함
# 이번 캐릭터의 시작(강둑)이 로그에 없으면 앞부분을 모르는 것이므로 아무 말도 하지 않음
function Get-MissedRewards([switch]$Unsure) {
    if (-not $script:Rewards -or -not $script:Area -or $script:Area.Id -notmatch '^G(\d+)_') { return @() }
    $act = [int]$Matches[1]; $open = @($script:Rewards | Where-Object { $_.Act -le $act -and $script:Cfg.Checks -notcontains $_.Id -and (($_.Kind -ne '패시브') -eq [bool]$Unsure) }); if (-not $open.Count) { return @() }
    $rs = Get-RunStart; if ($rs -lt 0) { return @() }
    $cur = @(Get-ZoneNames $script:Area.Id); $been = @{}; $ids = @{}; $acts = @{}
    for ($i = $rs; $i -lt $script:Visits.Count; $i++) { $v = $script:Visits[$i]; if ($v.Id -match '^G(\d+)_' -and (Test-Mine $v)) { $va = [int]$Matches[1]; if (-not $ids[$v.Id] -and $v.Id -notmatch '_town$') { $acts[$va] = 1 + [int]$acts[$va] }; $ids[$v.Id] = 1 } }
    foreach ($id in $ids.Keys) { foreach ($n in @(Get-ZoneNames $id)) { $been[$n] = 1 } }
    @($open | Where-Object { $w = $_.Where -replace '\s', ''; $cur -notcontains $w -and -not @($_.Steps | Where-Object { $_.Zones -contains $script:Area.Id }).Count -and ($been.ContainsKey($w) -or (-not $Unsure -and $_.Act -lt $act -and $acts[$_.Act] -ge 6)) })
}
# 게임이 기록을 안 남기는 "마을에 가져다주는" 선택 보상: 줍는 곳에 90초 넘게 있다가 마을에서 15초 넘게 있었으면 받은 것으로 짐작.
# 짐작일 뿐이라 체크는 대신 하지 않고, 안내를 "이미 받은 것 같아요"로 낮추기만 함
function Test-LikelyGot($r) {
    if ($r.Kind -ne '선택' -or $script:Cfg.Checks -contains $r.Id) { return $false }
    $w = $r.Where -replace '\s', ''; $n = @($r.Steps).Count; if ($n -lt 2 -or $r.Steps[$n - 1].Zones -notcontains '마을') { return $false }
    $z = @($r.Steps | Where-Object { ($_.Where -replace '\s', '') -eq $w } | ForEach-Object { $_.Zones }); if (-not $z.Count) { return $false }
    $rs = Get-RunStart; if ($rs -lt 0) { return $false }
    $in = 0
    foreach ($d in @(Get-VisitDurations $rs)) {
        if ($z -contains $d.Id) { $in += $d.Dur.TotalSeconds }
        elseif ($d.Id -eq "G$($r.Act)_town" -and $in -ge 90 -and $d.Dur.TotalSeconds -ge 15 -and -not $d.Live) { return $true }
    }
    $false
}
# 다른 곳에서 받는 보상인데 이 지역에서 먼저 챙겨야 하는 것 (영구보상.txt 의 "순서" 줄)
function Get-ZonePrep($zv) {
    if (-not $zv -or -not $script:Rewards) { return @() }
    $own = @(Get-ZoneRewards $zv | ForEach-Object { $_.Id }); $out = @()
    foreach ($r in $script:Rewards) { if ($own -contains $r.Id -or $script:Cfg.Checks -contains $r.Id -or (Test-LikelyGot $r)) { continue }; foreach ($st in $r.Steps) { if ($zv.MapId -and $st.Zones -contains $zv.MapId) { $out += [pscustomobject]@{ R = $r; St = $st; Gain = (Get-ShortGain $r) } } } }
    $out
}
function Get-ShortGain($r) { $g = [string]$r.R -replace '^택1[^:]*:\s*', '' -replace '^(가르침|문신) 택1: ', '' -replace ', 그리고.*$', ''; if ($r.Kind -eq '선택' -and $g -match ' (/|또는) ') { $g = '선택 보상' }; $g }
# 체크리스트의 번호 붙은 순서. 지금 있는 지역의 순서는 밝게
function Format-Steps($r) {
    $h = ''; $n = 0; $aid = ''; if ($script:Area) { $aid = $script:Area.Id }
    foreach ($st in $r.Steps) { $n++; $c = 'st'; if ($aid -and $st.Zones -contains $aid) { $c += ' now' }; $h += "<span class=""$c""><i>$n</i><b>$(Esc $st.Where)</b> $(Format-P2W $st.T)</span>" }
    $h
}
function Get-ZoneRewards($zv) {
    if (-not $zv -or -not $script:Rewards) { return @() }
    $names = @(); foreach ($rid in @($zv.MapId) + @(if ($zv.Ch) { $zv.Ch.Regions })) { if ($rid -and $script:AreaNames.ContainsKey($rid)) { $names += $script:AreaNames[$rid] } }
    if ($zv.Ch) { $names += $zv.Ch.Title }
    $norm = @($names | ForEach-Object { ($_ -replace '\s', '') })
    @($script:Rewards | Where-Object { $norm -contains ($_.Where -replace '\s', '') })
}
# 색 표시가 있는 글을 줄바꿈하며 그림. 쓴 높이를 돌려줌
function Draw-Rich($g, [string]$text, $font, [float]$x, [float]$y, [float]$w, [bool]$draw = $true) {
    $text = [regex]::Replace($text, '\{#[\w\-]+\.([^{}]*)\}', '{@red.$1}')
    $cols = @{ blue = [Drawing.Color]::FromArgb(255, 120, 175, 255); yellow = [Drawing.Color]::FromArgb(255, 242, 201, 76); green = [Drawing.Color]::FromArgb(255, 110, 215, 145); red = [Drawing.Color]::FromArgb(255, 255, 130, 120); purple = [Drawing.Color]::FromArgb(255, 200, 150, 255) }
    $white = [Drawing.Color]::FromArgb(255, 232, 234, 238)
    $sf = New-Object Drawing.StringFormat([Drawing.StringFormat]::GenericTypographic); $sf.FormatFlags = $sf.FormatFlags -bor [Drawing.StringFormatFlags]::MeasureTrailingSpaces
    $lh = $font.GetHeight($g) * 1.12
    $cx = $x; $cy = $y
    foreach ($line in ($text -split "`r?`n")) {
        $segs = @(); $pos = 0
        foreach ($m in [regex]::Matches($line, '\{@(\w+)\.([^{}]*)\}')) { if ($m.Index -gt $pos) { $segs += , @($line.Substring($pos, $m.Index - $pos), $white) }; $c = $cols[$m.Groups[1].Value]; if (-not $c) { $c = $white }; $segs += , @($m.Groups[2].Value, $c); $pos = $m.Index + $m.Length }
        if ($pos -lt $line.Length) { $segs += , @($line.Substring($pos), $white) }
        $cx = $x
        foreach ($sg in $segs) {
            foreach ($wd in [regex]::Split($sg[0], '(?<=\s)')) {
                if (-not $wd) { continue }
                $ww = $g.MeasureString($wd, $font, 2000, $sf).Width
                if ($cx + $ww -gt $x + $w -and $cx -gt $x) { $cx = $x; $cy += $lh }
                if ($draw) { $br = New-Object Drawing.SolidBrush($sg[1]); $g.DrawString($wd, $font, $br, $cx, $cy, $sf); $br.Dispose() }
                $cx += $ww
            }
        }
        $cy += $lh
    }
    $sf.Dispose()
    $cy - $y
}
# 길 찾기 팁 (길찾기팁.txt: 지역ID | 글). 없는 지역은 POE2WAY 공략 팁 중 길에 관한 것만
$TipFile = Join-Path $PanelDir '길찾기팁.txt'
function Load-Tips {
    $h = @{}; if (-not (Test-Path -LiteralPath $TipFile)) { return $h }
    foreach ($l in [IO.File]::ReadAllLines($TipFile, [Text.Encoding]::UTF8)) { if ($l -match '^\s*([A-Za-z]\w+)\s*\|\s*(.+?)\s*$') { $z = $Matches[1].ToUpper(); if (-not $h[$z]) { $h[$z] = New-Object Collections.ArrayList }; [void]$h[$z].Add($Matches[2]) } }
    $h
}
$script:Tips = Load-Tips
function Get-ZoneTips($zv) {
    $ids = @($zv.MapId); if ($zv.Ch -and $zv.Ch.Regions -contains $zv.MapId) { $ids += @($zv.Ch.Regions) }
    foreach ($z in $ids) { if ($z -and $script:Tips[$z.ToUpper()]) { return @($script:Tips[$z.ToUpper()] | Select-Object -First 3) } }
    if ($zv.Ch) { @($zv.Ch.Notes | Where-Object { $_.Kind -in 'tip', 'info' -and $_.Body -match '따라|방향|입구|반대|맞은편|벽|위치|미니맵|표시' } | ForEach-Object { $_.Body } | Select-Object -First 3) }
}
# 게임 위 안내 창에 쓸 글: 꼭 챙길 보상 · 길 찾기 · 있으면 챙기기
function Get-OvRows($zv) {
    $rows = New-Object Collections.ArrayList
    if (Test-EndArea) { if (Test-EndMap) { return , (Get-EndOvRows) } else { return , (Get-EndStepRows) } }   # 엔드게임: 피난처·은신처는 순서, 지도는 지도 정보 + 지금 할 것
    if ($script:Area -and $script:Area.Id -match '(?i)hideout' -and ($zv.MapId -eq $script:Area.Id -or -not $zv.Ch)) { return , (Get-HideoutOvRows) }   # 은신처
    if ($script:Area -and $zv.MapId -eq $script:Area.Id -and $script:Area.Id -match '^(Map|Conquerors_)' -and $script:Area.Id -notmatch '(?i)hideout') { return , (Get-EndOvRows) }   # 엔드게임 지도: 지도 정보 + 기믹 그림
    if ($zv.MapId -match '^G(\d+)_town$') {   # 마을: 이번 막의 꼭 챙길 보상 목록
        $act = [int]$Matches[1]; $rw = @($script:Rewards | Where-Object { $_.Act -eq $act })
        if ($rw.Count) {
            $left = @($rw | Where-Object { $script:Cfg.Checks -notcontains $_.Id })
            [void]$rows.Add(@('title', "$($act)막 꼭 챙길 보상"))
            $ms = @(Get-MissedRewards); $old = @($ms | Where-Object { $_.Act -lt $act }); $skip = @($ms | Where-Object { $_.Act -eq $act } | ForEach-Object { $_.Id })
            if ($ms.Count) { [void]$rows.Add(@('warn', "⚠ 안 챙기고 지나온 보상 $($ms.Count)개")); foreach ($r in $ms) { $an = ''; if ($r.Act -lt $act) { $an = "$($r.Act)막 " }; [void]$rows.Add(@('text', "{@red.$an$($r.Where)} {@green.$(Clean-Rich ($r.R -replace '무기 세트 패시브 포인트', '패시브'))}")); $ls = @($r.Steps); if ($ls.Count) { [void]$rows.Add(@('dim', "   → $($ls[-1].Where): $(Plain-Rich $ls[-1].T)")) } } }
            $un = @(Get-MissedRewards -Unsure); $skip += @($un | ForEach-Object { $_.Id })
            $left = @($left | Where-Object { $skip -notcontains $_.Id }); if ($left.Count) { [void]$rows.Add(@('head', '앞으로 챙길 보상')) }
            foreach ($r in $left) { $rt = @($r.Steps | ForEach-Object { $_.Where } | Select-Object -Unique) -join ' → '; if (-not $rt) { $rt = $r.Where }; [void]$rows.Add(@('text', "{@yellow.$rt} {@green.$(Clean-Rich ($r.R -replace '무기 세트 패시브 포인트', '패시브'))}")); $ls = @($r.Steps); if ($ls.Count -and @($ls | Where-Object { $_.T -match '\{@purple' }).Count) { [void]$rows.Add(@('dim', "   → $($ls[-1].Where): $(Plain-Rich $ls[-1].T)")) } }
            if (@($rw | Where-Object { $script:Cfg.Checks -contains $_.Id }).Count) { [void]$rows.Add(@('dim', "✔ 받음: $((@($rw | Where-Object { $script:Cfg.Checks -contains $_.Id }) | ForEach-Object { $_.Where }) -join ', ')")) }
            $un = @($un | Where-Object { $_.Act -eq $act }); if ($un.Count) { [void]$rows.Add(@('dim', '들른 곳 · 아직 안 했으면 (했으면 POEEUNE에서 체크)')); foreach ($r in $un) { $ls = @($r.Steps); $tx = $r.T; if ($ls.Count) { $tx = $ls[-1].T }; [void]$rows.Add(@('text', "{@yellow.$($r.Where)} $tx")) } }
        }
        return , $rows
    }
    $tips = @(Get-ZoneTips $zv); $rw = @(Get-ZoneRewards $zv); $prep = @(Get-ZonePrep $zv)
    $ms = @(); if ($script:Area -and $zv.MapId -eq $script:Area.Id) { $ms = @(Get-MissedRewards) }   # 다른 단계를 미리 보는 중이면 안 보임
    if (-not $zv.Ch -and -not $tips.Count -and -not $ms.Count -and -not $prep.Count) { return , $rows }
    [void]$rows.Add(@('title', $(if ($zv.Ch) { $zv.Ch.Title } else { (Get-AreaInfo $zv.MapId).Name })))
    if ($zv.Next) { [void]$rows.Add(@('dim', "다음 ▶ $($zv.Next.Title)")) }
    if ($script:Cfg.OvTodo -and $zv.Ch) { [void]$rows.Add(@('head', '할 일')); [void]$rows.Add(@('text', $zv.Ch.Purpose.Trim())) }
    $need = @(); if ($zv.Ch) { if (-not $rw.Count -and $zv.Ch.Rewards -match '\{@green') { $need += @($zv.Ch.Rewards -split "`n" | Where-Object { $_.Trim() }) }; $need += @($zv.Ch.Notes | Where-Object { $_.Kind -eq 'required' -and $_.Body -notmatch '보상 항목 참고' -and -not ($rw.Count -and $_.Body -match '\{@green') } | ForEach-Object { $_.Body }) }
    $lk = @($rw | Where-Object { Test-LikelyGot $_ }); $rw = @($rw | Where-Object { $lk -notcontains $_ })
    if ($rw.Count -or ($need.Count -and -not $lk.Count)) {
        if (@($rw | Where-Object { $_.Kind -eq '패시브' -and $script:Cfg.Checks -notcontains $_.Id }).Count) { [void]$rows.Add(@('warn', '★ 이 지역 필수 보상 · 아직 안 챙겼어요')) } else { [void]$rows.Add(@('head', '★ 꼭 챙길 보상')) }
        foreach ($r in $rw) { if ($script:Cfg.Checks -contains $r.Id) { [void]$rows.Add(@('dim', "✔ 받음 · $($r.T)")) } else { [void]$rows.Add(@('text', "{@yellow.$(Clean-Rich $r.T)} → {@green.$(Clean-Rich $r.R)}")) } }
        foreach ($n in $need) { [void]$rows.Add(@('text', $n.Trim())) }
    }
    foreach ($r in $lk) { [void]$rows.Add(@('dim', "✔ $($r.Where) 보상은 이미 받은 것 같아요 (받았으면 POEEUNE에서 체크)")); [void]$rows.Add(@('dim', "   안 받았으면: $(Clean-Rich $r.T)")) }
    if ($prep.Count) {
        [void]$rows.Add(@('warn', '★ 여기서 꼭 챙기기'))
        foreach ($pr in $prep) { [void]$rows.Add(@('text', "$($pr.St.T)")); [void]$rows.Add(@('dim', "   → $($pr.R.Where) 보상: $(Clean-Rich $pr.Gain)")) }
    }
    if ($ms.Count) {
        [void]$rows.Add(@('warn', "⚠ 안 챙기고 지나온 보상 $($ms.Count)개"))
        foreach ($r in @($ms | Select-Object -First 4)) { $an = ''; if ($r.Act -lt $script:Area.Act) { $an = "$($r.Act)막 " }; [void]$rows.Add(@('text', "{@red.$an$($r.Where)} {@green.$(Clean-Rich ($r.R -replace '무기 세트 패시브 포인트', '패시브' -replace '(.{26}).+', '$1…'))}")) }
        if ($ms.Count -gt 4) { [void]$rows.Add(@('dim', "그 밖에 $($ms.Count - 4)개 더 (마을에서 전부 보여요)")) }
    }
    if ($tips.Count) { [void]$rows.Add(@('head', '길 찾기')); foreach ($t in $tips) { [void]$rows.Add(@('text', "· $t")) } }
    $imp = @(); if ($zv.Ch) { $imp = @($zv.Ch.Notes | Where-Object { $_.Kind -eq 'important' } | ForEach-Object { $_.Body }) }
    if ($imp.Count) { [void]$rows.Add(@('head', '주의')); foreach ($t in $imp) { [void]$rows.Add(@('text', "· $($t.Trim())")) } }
    $ex = @()
    if ($zv.Ch) {
        # 선택 보상은 전부, 팁·정보는 보상(초록)이 적힌 것만. 길 찾기에 이미 나온 글은 빼기
        $ex += @($zv.Ch.Notes | Where-Object { ($_.Kind -eq 'optional' -or ($_.Kind -in 'tip', 'info' -and $_.Body -match '\{@green')) -and $tips -notcontains $_.Body } | ForEach-Object { $_.Body } | Where-Object { $nb = $_; -not @(@($rw) + @($lk) | Where-Object { $nb.Contains($_.R) }).Count })
        $ex += @($zv.Ch.Notes | Where-Object { $_.Kind -eq 'league' } | ForEach-Object { "시즌 보상 $($_.Body)" })
    }
    if ($ex.Count) { [void]$rows.Add(@('head', '있으면 챙기기')); foreach ($t in $ex) { [void]$rows.Add(@('text', "· $($t.Trim())")) } }
    if (-not $rw.Count -and -not $lk.Count -and -not $need.Count -and -not $prep.Count -and -not $tips.Count -and -not $ex.Count -and -not $imp.Count) { [void]$rows.Add(@('dim', '이 지역은 모아 둔 보상·길 정보가 아직 없어요')) }
    , $rows
}
# ---- 게임 위 빌드 가이드 (지금 레벨 단계의 스킬 · 장비 · 새로 찍을 패시브)
$script:BOv = $null; $script:BOvKey = ''
function Clean-Rich([string]$t) { $t -replace '[{}]', '' }
function Get-BuildOvRows {
    $rows = New-Object Collections.ArrayList   # @(종류, 글)
    $g = $script:Guide
    if (-not $script:Cfg.Target -or -not $g -or -not $g.Stages.Count) { [void]$rows.Add(@('title', '빌드 가이드')); [void]$rows.Add(@('text', '패널의 [빌드 가이드] 탭에서 따라할 빌드를 골라 주세요.')); return , $rows }
    $lv = Get-CurLevel; $si = Select-Stage $g $lv; $v = Get-StageView $g $si; $p = $v.Pob
    $prev = $null; if ($si -gt 0) { $prev = Get-StageView $g ($si - 1) }
    $hasPrev = $prev -and $prev.Pob -and $prev.Pob -ne $p
    [void]$rows.Add(@('title', "빌드 · $($v.Stage.Title)"))
    if ($si + 1 -lt $g.Stages.Count) {
        $nx = $g.Stages[$si + 1]; $w = ''
        if ($nx.Range -and $lv) { $gap = $nx.Range[0] - $lv; if ($gap -gt 0) { $w = " ($($gap)레벨 남음)" } else { $w = ' (지금 넘어가도 돼요)' } }
        [void]$rows.Add(@('dim', "내 레벨 $lv · 다음 ▶ $($nx.Title)$w"))
    } else { [void]$rows.Add(@('dim', "내 레벨 $lv · 마지막 단계")) }
    $plan = Get-AscPlan $g
    if ($plan -and $plan.Phases.Count) {
        [void]$rows.Add(@('head', "전직 · $($plan.Ko)")); $ad = (Get-AscData)[$plan.Id]; $ps = $plan.Pos[$si]; $ap = $plan.Phases[(Get-AscPhaseIndex $plan $ps)]
        if ($ap.From -eq $ps -and $ap.From -ne $plan.Phases[0].From) { [void]$rows.Add(@('warn', '이 단계에서 전직을 다시 찍어요')) }
        foreach ($as in $ap.Steps) {
            $nm = (@($as.Nodes) | ForEach-Object { Clean-Rich (Get-AscNodeName $ad $_) }) -join ' → '; if ($as.Free.Count) { $nm += ' (' + ((@($as.Free) | ForEach-Object { Clean-Rich (Get-AscNodeName $ad $_) }) -join ', ') + ')' }
            if ($as.At -le $ps) { [void]$rows.Add(@('text', "{@yellow.$($as.No)차} $nm")) } else { [void]$rows.Add(@('dim', "$($as.No)차 $nm ($(Get-StageWhen $g $as.At))")) }
        }
    }
    if ($p -and $p.Skills.Count) {
        [void]$rows.Add(@('head', '스킬 · 서포트'))
        $pn = @(); if ($hasPrev) { $pn = @($prev.Pob.Skills | ForEach-Object { $_.Active -replace ' \(Lv \d+~\)$', '' }) }
        $cn = @($p.Skills | ForEach-Object { $_.Active -replace ' \(Lv \d+~\)$', '' })
        foreach ($k in $p.Skills) {
            $nw = ''; if ($pn.Count -and $pn -notcontains ($k.Active -replace ' \(Lv \d+~\)$', '')) { $nw = ' {@green.새로 추가}' }
            $sp = ''; if ($k.Supports.Count) { $sp = ' : ' + (Clean-Rich ($k.Supports -join ' · ')) }
            [void]$rows.Add(@('text', "{@yellow.$(Clean-Rich $k.Active)}$nw$sp"))
        }
        $gone = @($pn | Where-Object { $cn -notcontains $_ }); if ($gone.Count) { [void]$rows.Add(@('dim', "이번 단계에서 뺌: $($gone -join ', ')")) }
    }
    $gear = @($v.Items | Where-Object { $_.Slot -notmatch '^(Flask|Charm)' } | Sort-Object { $ix = [array]::IndexOf($SlotOrder, $_.Slot); if ($ix -lt 0) { 99 } else { $ix } })
    $gl = @(Get-GearLines $g $v)
    if ($gl.Count) {
        $gg = Get-GearGuide $g; [void]$rows.Add(@('head', "장비 · $($gg.Dir) (힘 위주)")); foreach ($x in $gl) { $n = ''; if ($x.N) { $n = " $(Clean-Rich $x.N) ·" }; [void]$rows.Add(@('text', "{@blue.$($x.L)}$n {@green.$($x.W)}")) }
    } elseif ($gear.Count) {
        [void]$rows.Add(@('head', '장비')); $parts = @()
        foreach ($it in $gear) {
            $nm = Tr-ItemName $it.Item; if (-not $nm) { continue }
            $lb = $it.Slot; if ($SlotKoShort.ContainsKey($it.Slot)) { $lb = $SlotKoShort[$it.Slot] }
            $nm = Clean-Rich $nm; if ($it.Item.Rarity -eq 'UNIQUE') { $nm = "{@yellow.$nm}" }
            $mod = ''; if ($it.Slot -match '^Weapon') { $mm = @($it.Item.Mods | Where-Object { $_.Tag -notin 'enchant', 'rune' } | Select-Object -First 2 | ForEach-Object { Clean-Rich (Tr-GearMod $_.Text) }); if ($mm.Count) { $mod = " ($($mm -join ', '))" } }
            $parts += "{@blue.$lb} $nm$mod"
        }
        [void]$rows.Add(@('text', ($parts -join '  ·  ')))
    }
    if ($p -and $p.Nodes.Count) {
        $old = @{}; if ($hasPrev) { foreach ($n in $prev.Pob.Nodes) { $old[$n] = 1 } }
        $tn = $null; try { $tn = Get-TreeNodes $p.TreeVersion } catch {}
        $names = @(); if ($tn) { $names = @($p.Nodes | Where-Object { -not $old.ContainsKey($_) } | ForEach-Object { Get-NodeInfo $tn $_ } | Where-Object { $_ -and $_.Kind -ne 'small' } | Sort-Object { @{ key = 0; asc = 1; not = 2 }[$_.Kind] } | ForEach-Object { Clean-Rich $_.Name } | Select-Object -Unique -First 14) }
        if ($names.Count) { $hd = '주요 패시브'; if ($hasPrev) { $hd = '이번 단계에 새로 찍을 주요 패시브' }; [void]$rows.Add(@('head', $hd)); [void]$rows.Add(@('text', ($names -join ' · '))) }
    }
    if ($v.Stage.Lines -and $v.Stage.Lines.Count) { [void]$rows.Add(@('head', '메모')); foreach ($l in @($v.Stage.Lines | Select-Object -First 5)) { [void]$rows.Add(@('text', (Clean-Rich ($l.Trim() -replace '^[-*]\s+', '· ')))) } }
    , $rows
}
function Draw-BuildBitmap([int]$W, [int]$maxH) { Draw-RowsBitmap (Get-BuildOvRows) $W $maxH }
# 게임 위 글 창: rows = @(종류, 글) 목록. title 제목 / head 소제목 / dim 흐린 글 / text 본문
function Draw-RowsBitmap($rows, [int]$W, [int]$maxH) {
    if (-not $script:GameOn -and -not $env:PANEL_OVTEST) { [void]$rows.Add(@('dim', '미리보기 · 게임이 꺼져 있어요')) }
    $fT = New-Object Drawing.Font('Malgun Gothic', 11.5, [Drawing.FontStyle]::Bold); $fB = New-Object Drawing.Font('Malgun Gothic', 9.5); $fH = New-Object Drawing.Font('Malgun Gothic', 9, [Drawing.FontStyle]::Bold)
    $pad = 12; $iw = $W - 2 * $pad - 4
    $col = @{ title = [Drawing.Color]::FromArgb(255, 240, 168, 78); head = [Drawing.Color]::FromArgb(255, 214, 150, 70); dim = [Drawing.Color]::FromArgb(255, 196, 180, 156); warn = [Drawing.Color]::FromArgb(255, 255, 110, 90) }
    $tmp = New-Object Drawing.Bitmap(4, 4); $tg = [Drawing.Graphics]::FromImage($tmp)
    $hs = @(); $H = $pad
    foreach ($r in $rows) { switch ($r[0]) { { $_ -in 'mech', 'icons' } { $h1 = Measure-MechRow $tg $r $iw $fB $fH } 'title' { $h1 = $fT.GetHeight($tg) + 4 } { $_ -in 'head', 'warn' } { $h1 = $fH.GetHeight($tg) + 11 } 'dim' { $h1 = $tg.MeasureString($r[1], $fB, $iw).Height + 1 } default { $h1 = (Draw-Rich $tg $r[1] $fB 0 0 $iw $false) + 2 } }; $hs += $h1; $H += $h1 }
    $H += $pad; $tg.Dispose(); $tmp.Dispose(); $H = [int][Math]::Min($maxH, [Math]::Ceiling($H))
    $bmp = New-Object Drawing.Bitmap($W, $H, [Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [Drawing.Graphics]::FromImage($bmp); $g.TextRenderingHint = [Drawing.Text.TextRenderingHint]::AntiAliasGridFit; $g.Clear([Drawing.Color]::Transparent)
    $bg = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(205, 14, 11, 8)); $g.FillRectangle($bg, 0, 0, $W, $H); $bg.Dispose()
    $ab = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(255, 214, 140, 50)); $g.FillRectangle($ab, 0, 0, 3, $H); $ab.Dispose()
    $y = $pad; $x = $pad + 2
    for ($i = 0; $i -lt $rows.Count; $i++) {
        $r = $rows[$i]; if ($y + $hs[$i] -gt $H) { break }
        if ($r[0] -eq 'text') { [void](Draw-Rich $g $r[1] $fB $x $y $iw $true) }
        elseif ($r[0] -in 'mech', 'icons') { Draw-MechRow $g $r $x $y $iw $fB $fH }
        else {
            $b = New-Object Drawing.SolidBrush($col[$r[0]])
            if ($r[0] -in 'head', 'warn') { $lp = New-Object Drawing.Pen([Drawing.Color]::FromArgb(110, 214, 140, 50), 1); $g.DrawLine($lp, $x, $y + 5, $x + $iw, $y + 5); $lp.Dispose(); $g.DrawString($r[1], $fH, $b, $x - 2, $y + 8) }
            elseif ($r[0] -eq 'title') { $g.DrawString($r[1], $fT, $b, $x - 2, $y) }
            else { $g.DrawString($r[1], $fB, $b, (New-Object Drawing.RectangleF([float]($x - 2), [float]$y, [float]($iw + 4), [float]($hs[$i] + 2)))) }
            $b.Dispose()
        }
        $y += $hs[$i]
    }
    $fT.Dispose(); $fB.Dispose(); $fH.Dispose(); $g.Dispose()
    $bmp
}
# 위치: 자동이면 지도 반대쪽
# ---- 게임 위 창 위치 옮기기 (F7이나 패널 버튼: 켜져 있는 동안만 마우스로 끌 수 있고, 끌고 나서 30초 뒤 저절로 고정)
$script:MoveMode = $false; $script:MoveUntil = Get-Date; $script:OvDrops = 0; $script:BOvDrops = 0
function Set-MoveMode([bool]$on) {
    if (-not $script:Ov) { return }
    if ($on) { $script:OvHidden = $false; $ok = Get-OvK 'Overlay'; if (-not $script:Cfg[$ok] -and -not $script:Cfg.BOverlay) { $script:Cfg[$ok] = $true }; $script:MoveUntil = (Get-Date).AddSeconds(30) }
    $script:MoveMode = $on; Update-Overlay -Force
    foreach ($o in $script:Ov, $script:BOv) { if ($o) { $o.SetMovable($on) } }
}
function Step-Move {
    if (-not $script:MoveMode) { return }
    $b = (Get-GameScreen).Bounds; $hit = $false
    foreach ($w in @(@($script:Ov, (Get-OvK 'OvPos'), (Get-OvK 'OvXY'), 'OvDrops'), @($script:BOv, 'BOvPos', 'BOvXY', 'BOvDrops'))) {
        $o = $w[0]; if (-not $o) { continue }
        if ($o.Dragging) { $script:MoveUntil = (Get-Date).AddSeconds(30) }
        $seen = Get-Variable -Scope Script -Name $w[3] -ValueOnly
        if ($o.Drops -ne $seen) {
            Set-Variable -Scope Script -Name $w[3] -Value $o.Drops; $hit = $true; $r = $o.LastRect
            $fx = [Math]::Max(0.0, [Math]::Min(0.98, ($r.X - $b.Left) / $b.Width)); $fy = [Math]::Max(0.0, [Math]::Min(0.97, ($r.Y - $b.Top) / $b.Height))
            $script:Cfg[$w[1]] = 'free'; $script:Cfg[$w[2]] = [string]::Format([Globalization.CultureInfo]::InvariantCulture, '{0:0.0000},{1:0.0000}', $fx, $fy)
        }
    }
    if ($hit) { $script:MoveUntil = (Get-Date).AddSeconds(30); Save-Cfg; Update-Overlay -Force; Update-View }
    if ((Get-Date) -gt $script:MoveUntil) { Set-MoveMode $false; Update-View }
}
# 직접 옮긴 위치 (화면 크기에 대한 비율로 저장) → 화면 밖으로 나가지 않게 맞춘 좌표
function Get-FreeXY([string]$xy, $a, $bmp) {
    $p = $xy -split ','; $x = $a.Left + 16; $y = $a.Top + 80
    if ($p.Count -eq 2) { $ci = [Globalization.CultureInfo]::InvariantCulture; $x = $a.Left + [int]([double]::Parse($p[0], $ci) * $a.Width); $y = $a.Top + [int]([double]::Parse($p[1], $ci) * $a.Height) }
    $x = [Math]::Max($a.Left, [Math]::Min($x, $a.Right - $bmp.Width)); $y = [Math]::Max($a.Top, [Math]::Min($y, $a.Bottom - $bmp.Height)); $x; $y
}
# 옮기기 중이면 하늘색 테두리와 안내 줄을 붙임
function Add-MoveFrame($bmp) {
    if (-not $script:MoveMode) { return $bmp }
    $o = New-Object Drawing.Bitmap($bmp.Width, ($bmp.Height + 28), [Drawing.Imaging.PixelFormat]::Format32bppArgb); $g = [Drawing.Graphics]::FromImage($o); $g.TextRenderingHint = [Drawing.Text.TextRenderingHint]::AntiAliasGridFit; $g.Clear([Drawing.Color]::FromArgb(255, 14, 11, 8)); $g.DrawImage($bmp, 0, 0, $bmp.Width, $bmp.Height)
    $c = [Drawing.Color]::FromArgb(255, 80, 200, 255); $b = New-Object Drawing.SolidBrush($c); $g.FillRectangle($b, 0, $bmp.Height, $o.Width, 28); $b.Dispose(); $p = New-Object Drawing.Pen($c, 3); $g.DrawRectangle($p, 1, 1, $o.Width - 3, $o.Height - 3); $p.Dispose()
    $ft = New-Object Drawing.Font('Malgun Gothic', 9.5, [Drawing.FontStyle]::Bold); $g.DrawString("마우스로 끌어서 옮기기 · $(Key-Label (Get-Key 'move')) 누르면 고정", $ft, [Drawing.Brushes]::Black, 8, $bmp.Height + 5); $ft.Dispose(); $g.Dispose(); $bmp.Dispose(); $o
}
function Get-BOvPos { $p = [string]$script:Cfg.BOvPos; if ($p -in 'free',  'tl', 'ml', 'tr', 'mr') { return $p }; if ([string]$script:Cfg.OvPos -in 'tr', 'mr') { 'ml' } else { 'mr' } }
function Update-BuildOverlay([switch]$Force) {
    try {
        $gs = $null; if ($script:Cfg.BOverlay -and -not $script:OvHidden) { $gs = Get-GameScreen }
        if (-not $gs) { if ($script:BOv -and $script:BOv.Visible) { $script:BOv.Hide() }; $script:BOvKey = ''; return }
        if (-not $script:BOv) { $script:BOv = New-Object P2Overlay; [void]$script:BOv.Handle }
        $key = "$($script:Cfg.Target)|$(Get-CurLevel)|$($script:StageOverride)|$($script:GameOn)|$($script:Cfg.OvAlpha)|$(Get-BOvPos)|$($script:Cfg.BOvXY)|$($script:MoveMode)|$($script:Cfg.BOvSize)|$($gs.Bounds)"
        if (-not $Force -and $key -eq $script:BOvKey -and $script:BOv.Visible) { return }
        $a = $gs.Bounds; $m = 16
        if ($script:BOv.Dragging) { return }; $bmp = Add-MoveFrame (Draw-BuildBitmap ([int]$script:Cfg.BOvSize) ([int]($a.Height * 0.85)))
        $bp = Get-BOvPos
        $x = $a.Left + $m; if ($bp -in 'tr', 'mr') { $x = $a.Right - $bmp.Width - $m }
        if ($bp -eq 'tl') { $y = $a.Top + [int]($a.Height * 0.08) } elseif ($bp -eq 'tr') { $y = $a.Top + [int]($a.Height * 0.30) } else { $y = $a.Top + [int](($a.Height - $bmp.Height) / 2) }
        if ($y + $bmp.Height -gt $a.Bottom) { $y = [Math]::Max($a.Top, $a.Bottom - $bmp.Height) }
        if ($bp -eq 'free') { $x, $y = Get-FreeXY $script:Cfg.BOvXY $a $bmp }
        $script:BOv.SetMovable([bool]$script:MoveMode)
        if (-not $script:BOv.Visible) { $script:BOv.Show() }
        $script:BOv.SetBitmap($bmp, (Get-OvAlphaByte), $x, $y); $bmp.Dispose(); $script:BOvKey = $key
    } catch {}
}
function Render-BOvBar {
    $btn = if ($script:Cfg.BOverlay) { "<a class=""btn imp on"" href=""javascript:go('app://bov/toggle')"">게임 위 빌드 가이드 켜짐 · 누르면 끄기</a>" } else { "<a class=""btn"" href=""javascript:go('app://bov/toggle')"">게임 위 빌드 가이드 꺼짐 · 누르면 켜기</a>" }
    $cur = [string]$script:Cfg.BOvPos; $po = ''
    foreach ($pp in @(if ($script:Cfg.BOvXY) { , @('free', '직접 옮긴 위치') }) + @(@('auto', '위치 자동 (안내 창 반대쪽)'), @('tl', '왼쪽 위'), @('ml', '왼쪽 가운데'), @('tr', '오른쪽 위 (미니맵 아래)'), @('mr', '오른쪽 가운데'))) { $sel = ''; if ($cur -eq $pp[0]) { $sel = ' selected' }; $po += "<option value=""$($pp[0])""$sel>$($pp[1])</option>" }
    "<div class=""bovrow"">$btn<span class=""keyhint"">게임 안 단축키 <b>$(KL 'build')</b></span><select class=""zsel"" onchange=""go('app://bov/pos:'+this.value)"">$po</select><span class=""sub"">너비</span><a class=""btn"" href=""javascript:go('app://bov/size:-')"">−</a><a class=""btn"" href=""javascript:go('app://bov/size:+')"">+</a></div>"
}
function Update-Overlay([switch]$Force) {
    if (-not $script:Ov) { return }
    Update-BuildOverlay -Force:$Force
    try {
        $kP = Get-OvK 'OvPos'; $kXY = Get-OvK 'OvXY'; $isEnd = $kP -ne 'OvPos'; $want = [bool]$script:Cfg[(Get-OvK 'Overlay')] -and -not $script:OvHidden
        $gs = $null; if ($want) { $gs = Get-GameScreen; if (-not $gs) { $want = $false } }
        $zv = $null; if ($want) { $zv = Get-ZoneView; if (-not $zv.MapId -and -not $isEnd) { $want = $false } }
        if (-not $want) { if ($script:Ov.Visible) { $script:Ov.Hide() }; $script:OvKey = ''; return }
        $W = [int]$script:Cfg[(Get-OvK 'OvSize')]; $chI = -1; if ($zv.Ch) { $chI = $zv.Ch.Idx }
        $key = "$($script:Cfg.Char)|$($script:Area.Id)|$($zv.MapId)|$chI|$($script:MechSeen -join '+')|$($script:AreaLevel)|$(Test-OvToast)|$(Test-ScanMsg)|$($script:ScanMsgAt)|$($script:ScanDone)|$($script:ScanPending.Count)|$($script:Cfg.Checks -join ",")|$($script:GameOn)|$W|$($script:Cfg.OvAlpha)|$isEnd|$($script:EndPlanAt)|$($script:Cfg[$kP])|$($script:Cfg[$kXY])|$($script:MoveMode)|$($script:Cfg.OvTodo)|$($gs.Bounds)"
        if (-not $Force -and $key -eq $script:OvKey -and $script:Ov.Visible) { return }
        $rows = Get-OvRows $zv; if (-not $rows.Count -and -not $script:MoveMode -and (Test-OvToast)) { [void]$rows.Add(@('title', '게임 위 안내 켜짐')); [void]$rows.Add(@('dim', '이 지역은 보여 줄 안내가 없어요. 캠페인 지역 · 은신처 · 지도에 들어가면 나와요')) }; if (-not $rows.Count -and $script:MoveMode) { [void]$rows.Add(@('title', '게임 위 안내 창')); [void]$rows.Add(@('dim', '보상과 길 찾기 팁이 여기에 나와요')) }
        if (-not $rows.Count) { if ($script:Ov.Visible) { $script:Ov.Hide() }; return }
        $a = $gs.Bounds; $m = 16; if ($script:Ov.Dragging) { return }; $bmp = Add-MoveFrame (Draw-RowsBitmap $rows $W ([int]($a.Height * 0.8)))
        switch ($script:Cfg[$kP]) {
            'free' { $x, $y = Get-FreeXY $script:Cfg[$kXY] $a $bmp }
            'ml' { $x = $a.Left + $m; $y = $a.Top + [int](($a.Height - $bmp.Height) / 2) }
            'tr' { $x = $a.Right - $bmp.Width - $m; $y = $a.Top + [int]($a.Height * 0.30) }
            'mr' { $x = $a.Right - $bmp.Width - $m; $y = $a.Top + [int](($a.Height - $bmp.Height) / 2) }
            default { $x = $a.Left + $m; $y = $a.Top + [int]($a.Height * 0.08) }
        }
        if ($y + $bmp.Height -gt $a.Bottom) { $y = [Math]::Max($a.Top, $a.Bottom - $bmp.Height) }
        if (-not $script:Ov.Visible) { $script:Ov.Show() }
        $script:Ov.SetBitmap($bmp, [byte][Math]::Round([Math]::Max(0.2, [Math]::Min(1.0, [double]$script:Cfg.OvAlpha)) * 255), $x, $y)
        $bmp.Dispose(); $script:OvKey = $key
    } catch {}
}

# ---------------------------------------------------------------- 거래소 시세 확인
# 게임에서 아이템에 마우스를 올리고 Ctrl+C를 누르면(게임이 아이템 글을 클립보드에 복사함) 패널이 그 글을 읽어 거래소에서 찾아봄.
# 패널은 게임에 키를 보내지 않음. 거래소 공개 API만 쓰고, 계정 로그인/세션 정보는 쓰지 않음.
Add-Type -AssemblyName System.Net.Http
if (-not ('P2Clip' -as [type])) { Add-Type @"
using System; using System.Runtime.InteropServices;
public static class P2Clip {
    [DllImport("user32.dll")] public static extern uint GetClipboardSequenceNumber();
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
    [DllImport("user32.dll")] static extern uint MapVirtualKey(uint code, uint type);
    public static uint ForegroundPid() { uint p = 0; GetWindowThreadProcessId(GetForegroundWindow(), out p); return p; }
    static void Key(byte vk, bool up) { keybd_event(vk, (byte)MapVirtualKey(vk, 0), up ? 2u : 0u, UIntPtr.Zero); }
    // 게임이 아이템 글을 복사하도록 Ctrl+C 한 번 (게임 기본 기능, 키 한 번 = 동작 한 번)
    public static void CopyKey() { Key(0x11, false); Key(0x43, false); Key(0x43, true); Key(0x11, true); }
}
"@ }
# 게임이 관리자 권한으로 켜져 있는지 (그러면 윈도우가 일반 권한 프로그램의 단축키/Ctrl+C를 막음)
if (-not ('P2Adm' -as [type])) { Add-Type @"
using System; using System.Runtime.InteropServices;
public static class P2Adm {
    [DllImport("kernel32.dll", SetLastError = true)] static extern IntPtr OpenProcess(uint a, bool b, uint p);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
    [DllImport("advapi32.dll", SetLastError = true)] static extern bool OpenProcessToken(IntPtr h, uint a, out IntPtr t);
    [DllImport("advapi32.dll")] static extern bool GetTokenInformation(IntPtr t, int c, out int v, int l, out int r);
    public static bool IsElevated(uint pid) {
        IntPtr h = OpenProcess(0x1000, false, pid); if (h == IntPtr.Zero) return Marshal.GetLastWin32Error() == 5;
        try { IntPtr t; if (!OpenProcessToken(h, 8, out t)) return Marshal.GetLastWin32Error() == 5; try { int v, r; return GetTokenInformation(t, 20, out v, 4, out r) && v != 0; } finally { CloseHandle(t); } } finally { CloseHandle(h); }
    }
}
"@ }
# 관리자 허용 창([예]/[아니요])은 답할 때까지 부른 쪽을 멈추게 함 → 패널이 안 멈추게 따로 부름
if (-not ('P2Run' -as [type])) { Add-Type @"
using System; using System.Diagnostics; using System.Threading;
public class P2Run {
    public volatile bool Done; public volatile string Err = "";
    public P2Run(string file, string args, string verb, IntPtr owner) {
        Thread t = new Thread(delegate() {
            try {
                ProcessStartInfo p = new ProcessStartInfo(file, args); p.UseShellExecute = true; p.Verb = verb; p.WindowStyle = ProcessWindowStyle.Hidden;
                if (owner != IntPtr.Zero) { p.ErrorDialog = true; p.ErrorDialogParentHandle = owner; }
                using (Process x = Process.Start(p)) { }
            } catch (Exception e) { Err = e.Message; if (Err == "") Err = "?"; }
            Done = true;
        });
        t.SetApartmentState(ApartmentState.STA); t.IsBackground = true; t.Start();
    }
}
"@ }
$script:HelperRun = $null; $script:HelperRedraw = $false
$script:SelfElev = [P2Adm]::IsElevated([uint32]$PID); $script:GameElev = $false
$HelperFile = Join-Path $PanelDir 'keyhelper.ps1'; $HelperCfg = Join-Path $DataDir 'keyhelper.txt'
$script:HelperEvt = $null; $script:HelperBeat = 0; $script:HelperAt = $null; $script:HelperUp = $false; $script:HelperTried = $false; $script:HelperStart = $null; $script:HelperMsg = ''; $script:HelperText = ''; $script:HelperFail = -1; $script:NeedHelper = $false
$script:F2On = $false; $script:F2Fail = $false; $script:F2Hits = 0; $script:LootHits = 0; $script:LootNext = $null; $script:F2At = $null; $script:ClipBefore = $null; $script:ClipBeforeKind = ''
$script:GamePids = @(); $script:GamePidsAt = (Get-Date).AddYears(-1)
$script:PC = $null; $script:PCHist = New-Object Collections.ArrayList; $script:TD = @{}; $script:ClipSeq = [P2Clip]::GetClipboardSequenceNumber()
$script:Http = $null; $script:PcCoolAt = Get-Date; $script:PcCool = ''; $script:F2Closed = $null; $script:PcDoneAt = Get-Date; $script:PcDoneCur = $null; $script:PcShown = $null; $script:PcOv = $null; $script:PcOvUntil = Get-Date; $script:KoRev = $null
$TradeUA = 'POEEUNE/1.0'

function Get-TradeServer {
    switch ([string]$script:Cfg.TradeServer) { 'kakao' { return 'kakao' } 'intl' { return 'intl' } }
    if ([string]$script:Cfg.LogPath -match 'Kakao|Daum') { 'kakao' } else { 'intl' }
}
function Get-TradeHost([string]$srv) { if ($srv -eq 'kakao') { 'https://poe.kakaogames.com' } else { 'https://www.pathofexile.com' } }
# 거래소 리그 목록 (30분마다 새로 받음). 자동이면 새 시즌 리그가 열렸을 때 그 리그를 씀
$script:LeagueCache = $null; $script:LeagueCacheKey = ''
function Get-LeagueList {
    $p = Join-Path $MapDir 'trade-leagues.json'
    if (-not (Test-Path -LiteralPath $p) -or ((Get-Date) - (Get-Item -LiteralPath $p).LastWriteTime).TotalMinutes -gt 30) { Start-Fetch 'https://poe.kakaogames.com/api/trade2/data/leagues' $p }
    if (-not (Test-Path -LiteralPath $p)) { return @() }
    $key = (Get-Item -LiteralPath $p).LastWriteTime.Ticks
    if ($key -ne $script:LeagueCacheKey) {
        $l = @(); try { foreach ($e in (New-Json).DeserializeObject([IO.File]::ReadAllText($p, [Text.Encoding]::UTF8))['result']) { if ([string]$e['realm'] -in '', 'poe2') { $l += [pscustomobject]@{ Id = [string]$e['id']; Text = [string]$e['text'] } } } } catch {}
        $script:LeagueCache = $l; $script:LeagueCacheKey = $key
    }
    @($script:LeagueCache)
}
function Get-NewLeague { @(Get-LeagueList | Where-Object { $_.Id -notmatch '^(Standard|Hardcore)$' -and $_.Id -notmatch 'Hardcore|HC|SSF|Solo|Ruthless' }) | Select-Object -First 1 }
function Get-TradeLeague {
    $l = ([string]$script:Cfg.TradeLeague).Trim()
    if (-not $l -or $l -eq 'auto') { $n = Get-NewLeague; if ($n) { return $n.Id }; return 'Standard' }
    $l
}
function Get-ServerName([string]$srv) { if ($srv -eq 'kakao') { '카카오' } else { '국제' } }

# 거래소 기본 자료(옵션 목록·아이템 종류·화폐 이름)를 받아 둠. lang: ko=카카오 자료, en=국제 자료
function Get-TradeFile([string]$lang, [string]$kind) { Join-Path $MapDir "trade-$kind-$lang.json" }
function Prefetch-TradeData {
    foreach ($lang in @('ko', 'en')) {
        $h = 'https://www.pathofexile.com'; if ($lang -eq 'ko') { $h = 'https://poe.kakaogames.com' }
        foreach ($k in 'stats', 'items', 'static') {
            $p = Get-TradeFile $lang $k
            if (-not (Test-Path -LiteralPath $p) -or ((Get-Date) - (Get-Item -LiteralPath $p).LastWriteTime).TotalHours -gt 24) { Start-Fetch "$h/api/trade2/data/$k" $p }
        }
    }
}
function Read-TradeJson([string]$lang, [string]$kind) {
    $p = Get-TradeFile $lang $kind
    if (-not (Test-Path -LiteralPath $p)) {
        $h = 'https://www.pathofexile.com'; if ($lang -eq 'ko') { $h = 'https://poe.kakaogames.com' }
        if (-not (Test-Path -LiteralPath $MapDir)) { New-Item -ItemType Directory -Path $MapDir -Force | Out-Null }
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        $wc = New-Object Net.WebClient; $wc.Headers['User-Agent'] = $TradeUA; $wc.Encoding = [Text.Encoding]::UTF8
        try { [IO.File]::WriteAllText($p, $wc.DownloadString("$h/api/trade2/data/$kind"), (New-Object Text.UTF8Encoding($false))) } finally { $wc.Dispose() }
    }
    (New-Json).DeserializeObject([IO.File]::ReadAllText($p, [Text.Encoding]::UTF8))
}
function Get-TplNums([string]$s, [string]$tpl) {
    $nx = @([regex]::Matches($s, '[+-]?\d+(?:\.\d+)?') | ForEach-Object { [double]$_.Value })
    if (-not $tpl) { return $nx }
    $tk = @([regex]::Matches($tpl, '[+-]?(?:\d+(?:\.\d+)?|#)') | ForEach-Object { $_.Value })
    if ($tk.Count -ne $nx.Count) { return $nx }
    $o = @(); for ($q = 0; $q -lt $tk.Count; $q++) { if ($tk[$q] -match '#') { $o += $nx[$q] } }
    if (-not $o.Count) { return $nx }; return $o
}
function Get-StatTpl([string]$id) { $sid = Get-StatId $id; foreach ($d in @($script:TD.Values)) { if ($d.ById -and $d.ById.ContainsKey($sid)) { return [string]$d.ById[$sid] } }; '' }
function Get-StatKey([string]$s) { ([regex]::Replace($s.Trim(), '[+-]?(?:\d+(?:\.\d+)?|#)', '#')) -replace '\s+', ' ' }
function Get-TradeData([string]$lang) {
    if ($script:TD.ContainsKey($lang)) { return $script:TD[$lang] }
    $stats = @{}; $byId = @{}
    foreach ($g in (Read-TradeJson $lang 'stats')['result']) {
        foreach ($e in $g['entries']) {
            $t = [string]$e['text']; if (-not $t -or $e['option']) { continue }
            foreach ($ln in ($t -split "`n")) {
                $k = Get-StatKey $ln; if (-not $stats.ContainsKey($k)) { $stats[$k] = New-Object Collections.ArrayList }; [void]$stats[$k].Add(@{ Id = [string]$e['id']; Type = [string]$e['type']; Tpl = $ln })
                $sid = Get-StatId ([string]$e['id']); if (-not $byId.ContainsKey($sid)) { $byId[$sid] = $ln }
                if ($k -match '^(.*?)\s*\((특정|Local)\)$') { $k2 = $Matches[1]; if (-not $stats.ContainsKey($k2)) { $stats[$k2] = New-Object Collections.ArrayList }; [void]$stats[$k2].Add(@{ Id = [string]$e['id']; Type = [string]$e['type']; Local = $true; Tpl = $ln }) }
                break
            }
        }
    }
    $bases = New-Object Collections.ArrayList; $uniq = @{}
    foreach ($g in (Read-TradeJson $lang 'items')['result']) { foreach ($e in $g['entries']) { if ($e['name']) { $uniq[[string]$e['name']] = [string]$e['type'] } elseif ($e['type']) { [void]$bases.Add([string]$e['type']) } } }
    $bases = @($bases | Select-Object -Unique | Sort-Object { -$_.Length })
    $cur = @{}; $curByText = @{}
    foreach ($g in (Read-TradeJson $lang 'static')['result']) { foreach ($e in $g['entries']) { if ($e['id'] -and $e['text']) { $cur[[string]$e['id']] = [string]$e['text']; if (-not $curByText.ContainsKey([string]$e['text'])) { $curByText[[string]$e['text']] = [string]$e['id'] } } } }
    $d = @{ Stats = $stats; Bases = $bases; Uniq = $uniq; Cur = $cur; CurByText = $curByText; ById = $byId }
    $script:TD[$lang] = $d
    $d
}

# ---- 아이템 글 읽기 (한국어/영어 게임 둘 다)
$StatPrefFile = Join-Path $PanelDir '시세옵션번호.json'
$script:StatPref = $null
function Get-StatPref([string]$cat, [string]$k) {
    if ($null -eq $script:StatPref) { $script:StatPref = @{}; try { if (Test-Path -LiteralPath $StatPrefFile) { $script:StatPref = (New-Json).DeserializeObject([IO.File]::ReadAllText($StatPrefFile, [Text.Encoding]::UTF8)) } } catch {} }
    foreach ($c in @($cat, ($cat -replace '\..*$', ''))) { if ($c -and $script:StatPref.ContainsKey($c) -and $script:StatPref[$c].ContainsKey($k)) { return [string]$script:StatPref[$c][$k] } }
    $null
}
$ModHeads = [ordered]@{ '고정|Implicit' = 'implicit'; '인챈트|Enchant' = 'enchant'; '타락|Corrupt' = 'enchant'; '룬|Rune' = 'rune'; '분열|Fractured' = 'fractured'; '훼손|Desecrated' = 'desecrated'; '제작|Crafted' = 'crafted' }
function Parse-ItemText([string]$text) {
    if (-not $text) { return $null }
    $lines = @($text -split "`r?`n" | ForEach-Object { $_.Trim() })
    if ($lines.Count -lt 3) { return $null }
    if ($lines[0] -notmatch '^(아이템 종류|Item Class):\s*(.+)$') { return $null }
    $it = [ordered]@{ Lang = 'en'; Class = $Matches[2]; Rarity = ''; RarityText = ''; Name = ''; Base = ''; Ilvl = 0; Quality = 0; Stack = 0; GemLevel = 0; Corrupted = $false; Unid = $false; Dps = 0.0; PDps = 0.0; Aps = 0.0; Ar = 0; Ev = 0; Es = 0; Mods = @(); Raw = $text }
    if ($Matches[1] -eq '아이템 종류') { $it.Lang = 'ko' }
    $i = 1
    if ($lines[1] -match '^(아이템 희귀도|Rarity):\s*(.+)$') {
        $it.RarityText = $Matches[2]
        $it.Rarity = @{ '일반' = 'normal'; 'Normal' = 'normal'; '마법' = 'magic'; 'Magic' = 'magic'; '희귀' = 'rare'; 'Rare' = 'rare'; '고유' = 'unique'; 'Unique' = 'unique'; '화폐' = 'currency'; 'Currency' = 'currency'; '젬' = 'gem'; 'Gem' = 'gem' }[$it.RarityText]
        if (-not $it.Rarity) { $it.Rarity = 'other' }
        $i = 2
    }
    $names = @(); while ($i -lt $lines.Count -and $lines[$i] -ne '--------') { if ($lines[$i]) { $names += $lines[$i] }; $i++ }
    if ($names.Count) { $it.Name = $names[0] }; if ($names.Count -gt 1) { $it.Base = $names[1] }
    $td = $null; try { $td = Get-TradeData $it.Lang } catch {}
    $mods = @(); $dm = 0.0; $pdm = 0.0; $aps = 0.0; $htyp = ''; $miss = 0; $htier = 0; $pcat = $null
    for (; $i -lt $lines.Count; $i++) {
        $l = $lines[$i]; if ($l -eq '--------') { $htyp = ''; $htier = 0 }; if (-not $l -or $l -eq '--------') { continue }
        # 옵션 자세히 보기로 복사한 글: { 접두어 속성 … } 줄이 따로 있고, 숫자 뒤에 (50-59) 같은 범위가 붙음
        if ($l.StartsWith('{')) { $htier = 0; if ($l -match '(등급|Tier):\s*(\d+)') { $htier = [int]$Matches[2] }; $htyp = ''; foreach ($hk in $ModHeads.Keys) { if ($l -match $hk) { $htyp = $ModHeads[$hk]; break } }; continue }
        $roll = $null; $rgm = [regex]::Match($l, '(\d+(?:\.\d+)?)\((\d+(?:\.\d+)?)-(\d+(?:\.\d+)?)\)'); if ($rgm.Success) { $rlo = [double]$rgm.Groups[2].Value; $rhi = [double]$rgm.Groups[3].Value; if ($rhi -lt $rlo) { $rsw = $rlo; $rlo = $rhi; $rhi = $rsw }; if ($rhi -gt $rlo) { $roll = [Math]::Max(0.0, [Math]::Min(1.0, ([double]$rgm.Groups[1].Value - $rlo) / ($rhi - $rlo))) } }
        $l = ([regex]::Replace($l, '(?<=\d)\s*\([+\-]?\d[\d\s\.,+\-–—~]*\)', '') -replace '\s+[—–]\s+[^\d]*$', '').Trim()
        if ($l -match '^(아이템 레벨|Item Level):\s*(\d+)') { $it.Ilvl = [int]$Matches[2]; continue }
        if ($l -match '^(품질|퀄리티|Quality)[^:]*:\s*\+?(\d+)') { $it.Quality = [int]$Matches[2]; continue }
        if ($l -match '^(중첩 개수|Stack Size):\s*([\d,\.]+)') { $it.Stack = [int](($Matches[2]) -replace '[,\.]', ''); continue }
        if ($it.Rarity -eq 'gem' -and $l -match '^(레벨|Level):\s*(\d+)') { $it.GemLevel = [int]$Matches[2]; continue }
        if ($l -match '^(타락|Corrupted)$') { $it.Corrupted = $true; continue }
        if ($l -match '^(미확인|Unidentified)$') { $it.Unid = $true; continue }
        if ($l -match '^([^:]*)(피해|Damage):\s*(.+)$') { $dtx = $Matches[3]; $isPhys = [regex]::IsMatch($Matches[1], '물리|Physical'); foreach ($mm in [regex]::Matches($dtx, '(\d+)\s*[-~–]\s*(\d+)')) { $av = ([double]$mm.Groups[1].Value + [double]$mm.Groups[2].Value) / 2; $dm += $av; if ($isPhys) { $pdm += $av } }; continue }
        if ($l -match '^(초당 공격 횟수|Attacks per Second):\s*([\d\.]+)') { $aps = [double]$Matches[2]; continue }
        if ($l -match '^(방어도|Armour):\s*([\d,]+)') { $it.Ar = [int]($Matches[2] -replace ',', ''); continue }
        if ($l -match '^(회피[^:]*|Evasion[^:]*):\s*([\d,]+)') { $it.Ev = [int]($Matches[2] -replace ',', ''); continue }
        if ($l -match '^(에너지 보호막|Energy Shield):\s*([\d,]+)') { $it.Es = [int]($Matches[2] -replace ',', ''); continue }
        if (-not $td) { continue }
        $typ = ''
        if ($l -match '^(.*?)\s*\((implicit|enchant|rune|fractured|crafted|desecrated|augmented)\)$') { $l = $Matches[1]; $typ = $Matches[2] }
        elseif ($l -match '^(.*?)\s*\((고정|인챈트|룬|분열|분열됨|제작|제작됨|훼손|훼손됨)\)$') { $l = $Matches[1]; $typ = @{ '고정' = 'implicit'; '인챈트' = 'enchant'; '룬' = 'rune'; '분열' = 'fractured'; '분열됨' = 'fractured'; '제작' = 'crafted'; '제작됨' = 'crafted'; '훼손' = 'desecrated'; '훼손됨' = 'desecrated' }[$Matches[2]] }
        if ($typ -eq 'augmented') { continue }
        if (-not $typ) { $typ = $htyp }
        $k = Get-StatKey $l; $neg = $false
        if (-not $td.Stats.ContainsKey($k)) {
            # "15% 감소"는 거래소에 "증가" 쪽으로만 있음
            $k2 = $k -replace '감소$', '증가' -replace '\breduced\b', 'increased'; if ($k2 -ne $k -and $td.Stats.ContainsKey($k2)) { $k = $k2; $neg = $true } else { $miss++; continue }
        }
        $cands = @($td.Stats[$k]); $loc = ($it.Ar -gt 0 -or $it.Ev -gt 0 -or $it.Es -gt 0 -or $dm -gt 0)
        $cands = @($cands | Where-Object { [bool]$_.Local -eq $loc }) + @($cands | Where-Object { [bool]$_.Local -ne $loc })
        if (@($cands | ForEach-Object { Get-StatId $_.Id } | Select-Object -Unique).Count -gt 1) {
            if ($null -eq $pcat) { $pcat = ''; try { $pcat = [string](Get-PriceCat ([pscustomobject]@{ Class = $it.Class; Base = $it.Base })) } catch {} }
            $pref = Get-StatPref $pcat $k
            if ($pref) { $cands = @($cands | Where-Object { (Get-StatId $_.Id) -eq $pref }) + @($cands | Where-Object { (Get-StatId $_.Id) -ne $pref }) }
        }
        $pick = $null
        foreach ($want in @($typ, 'explicit', 'implicit', 'fractured', 'desecrated', 'enchant', 'rune')) { if (-not $want) { continue }; $pick = @($cands | Where-Object { $_.Type -eq $want }) | Select-Object -First 1; if ($pick) { break } }
        if (-not $pick) { $pick = $cands[0] }
        $nums = @(Get-TplNums $l ([string]$pick.Tpl))
        $v = $null; if ($nums.Count) { $v = ($nums | Measure-Object -Average).Average; if ($neg) { $v = -$v } }
        $tp = $pick.Type; if ($typ -in 'rune', 'enchant' -and $tp -ne $typ) { $tp = $typ }
        $dup = $null; if ($nums.Count -eq 1 -and [string]$pick.Tpl -notmatch '\d') { $dup = @($mods | Where-Object { $_.Id -eq $pick.Id -and $_.Type -eq $tp -and $_.N1 }) | Select-Object -First 1 }
        if ($dup) {
            $dup.Value = [double]$dup.Value + [double]$v; $dup.Text = [regex]::Replace($dup.Text, '\d+(?:\.\d+)?', [string][Math]::Abs([double]$dup.Value), 1)
            if ($null -ne $roll -and $null -ne $dup.Roll) { $dup.Roll = ([double]$dup.Roll + [double]$roll) / 2 }
            if ($htier -gt 0 -and ($dup.Tier -eq 0 -or $htier -lt $dup.Tier)) { $dup.Tier = $htier }
            continue
        }
        $mods += [pscustomobject]@{ Text = $l; Id = $pick.Id; Type = $tp; Value = $v; Tier = $htier; Roll = $roll; Local = [bool]$pick.Local; N1 = ($nums.Count -eq 1) }
    }
    $it.Mods = $mods; $it.Dps = [Math]::Round($dm * $aps, 1); $it.PDps = [Math]::Round($pdm * $aps, 1); $it.Aps = $aps
    # 마법 아이템은 이름 안에서 기본 종류를 찾음
    if ($it.Rarity -eq 'magic' -and $td) { foreach ($b in $td.Bases) { if ($it.Name.Contains($b)) { $it.Base = [string]$b; break } } }
    if ($it.Rarity -in 'normal', 'currency', 'gem', 'other' -and -not $it.Base) { $it.Base = $it.Name }
    if ($it.Rarity -eq 'rare' -and $it.Unid -and -not $it.Base) { $it.Base = $it.Name }
    [pscustomobject]$it
}

# 한국어 이름 → 영어 이름 (국제 서버로 찾을 때)
function Get-EnName([string]$ko) {
    if (-not $ko -or -not $script:Ko) { return $ko }
    if (-not $script:KoRev) { $script:KoRev = @{}; foreach ($k in $script:Ko['names'].Keys) { $v = [string]$script:Ko['names'][$k]; if ($v -and -not $script:KoRev.ContainsKey($v)) { $script:KoRev[$v] = $k } } }
    if ($script:KoRev.ContainsKey($ko)) { return $script:KoRev[$ko] }
    $ko
}

# ---- 화폐 시세 (poe.ninja 공개 시세, 리그별로 30분마다 새로 받음). Ex = 그 화폐 1개가 엑잘티드 오브 몇 개인지
$script:NinjaVal = $null; $script:NinjaKey = ''; $script:CurIcons = @{}
$NinjaTypes = @('Currency', 'Ritual', 'Fragments', 'Essences', 'Runes', 'SoulCores', 'Idols', 'Abyss', 'Expedition', 'Delirium', 'Breach', 'UncutGems', 'LineageSupportGems', 'Verisium', 'Forgemarks')   # Forgemarks = 가죽·철·금·혈액병 같은 리그 재료
function Get-Ninja {
    $lg = Get-TradeLeague
    $base = Join-Path $MapDir ('ninja-' + ($lg -replace '[^\w]', '_'))
    $p = "$base.json"
    $fi = $null; if (Test-Path -LiteralPath $p) { $fi = Get-Item -LiteralPath $p }
    if (-not $fi -or ((Get-Date) - $fi.LastWriteTime).TotalMinutes -gt 30) { Start-Fetch "https://poe.ninja/poe2/api/economy/exchange/current/overview?league=$([uri]::EscapeDataString($lg))&type=Currency" $p }
    if (-not $fi -or ((Get-Date) - $fi.LastWriteTime).TotalHours -gt 6) { $script:NinjaPath = $p; return $null }   # 오래된 시세는 쓰지 않음
    # 징조·에센스·룬 같은 다른 교환 품목: 한 번에 하나씩만 새로 받음
    $files = @(@{ P = $p; F = $fi })
    $started = $false
    foreach ($ty in @($NinjaTypes | Select-Object -Skip 1)) {
        $q = "$base-$ty.json"; $f2 = $null; if (Test-Path -LiteralPath $q) { $f2 = Get-Item -LiteralPath $q }
        if (-not $started -and (-not $f2 -or ((Get-Date) - $f2.LastWriteTime).TotalMinutes -gt 30) -and -not $script:Fetch.ContainsKey($q)) { Start-Fetch "https://poe.ninja/poe2/api/economy/exchange/current/overview?league=$([uri]::EscapeDataString($lg))&type=$ty" $q; $started = $true }
        if ($f2 -and ((Get-Date) - $f2.LastWriteTime).TotalHours -le 6) { $files += @{ P = $q; F = $f2 } }
    }
    $key = (@($files | ForEach-Object { "$($_.P)|$($_.F.LastWriteTime.Ticks)" }) -join ';')
    if ($key -ne $script:NinjaKey) {
        $script:NinjaKey = $key; $script:NinjaVal = $null
        $ex = @{}
        foreach ($fx in $files) {
            try {
                $j = (New-Json).DeserializeObject([IO.File]::ReadAllText($fx.P, [Text.Encoding]::UTF8))
                $pv = @{}; foreach ($e in $j['lines']) { if ([double]$e['primaryValue'] -gt 0) { $pv[[string]$e['id']] = [double]$e['primaryValue'] } }
                $mul = 0.0; if ([string]$j['core']['primary'] -eq 'divine') { try { $mul = [double]$j['core']['rates']['exalted'] } catch {} }
                if ($mul -le 0 -and $pv['exalted']) { $mul = 1.0 / $pv['exalted'] }
                if ($mul -gt 0) { foreach ($k in $pv.Keys) { if (-not $ex.ContainsKey($k)) { $ex[$k] = $pv[$k] * $mul } } }
            } catch {}
        }
        if ($ex.Count) { $ex['exalted'] = 1.0; $script:NinjaVal = @{ Ex = $ex; At = $fi.LastWriteTime } }
    }
    $script:NinjaVal
}
function Get-ExValue([string]$cur) { if ($cur -eq 'exalted') { return 1.0 }; $n = Get-Ninja; if ($n -and $n.Ex.ContainsKey($cur)) { return [double]$n.Ex[$cur] }; $null }
$CurIconSrc = @{
    divine  = '/gen/image/WzI1LDE0LHsiZiI6IjJESXRlbXMvQ3VycmVuY3kvQ3VycmVuY3lNb2RWYWx1ZXMiLCJzY2FsZSI6MSwicmVhbG0iOiJwb2UyIn1d/2986e220b3/CurrencyModValues.png'
    exalted = '/gen/image/WzI1LDE0LHsiZiI6IjJESXRlbXMvQ3VycmVuY3kvQ3VycmVuY3lBZGRNb2RUb1JhcmUiLCJzY2FsZSI6MSwicmVhbG0iOiJwb2UyIn1d/ad7c366789/CurrencyAddModToRare.png'
    chaos   = '/gen/image/WzI1LDE0LHsiZiI6IjJESXRlbXMvQ3VycmVuY3kvQ3VycmVuY3lSZXJvbGxSYXJlIiwic2NhbGUiOjEsInJlYWxtIjoicG9lMiJ9XQ/c0ca392a78/CurrencyRerollRare.png'
    mirror  = '/gen/image/WzI1LDE0LHsiZiI6IjJESXRlbXMvQ3VycmVuY3kvQ3VycmVuY3lEdXBsaWNhdGUiLCJzY2FsZSI6MSwicmVhbG0iOiJwb2UyIn1d/26bc31680e/CurrencyDuplicate.png'
}
function Get-CurIcon([string]$id) {
    if ($script:CurIcons.ContainsKey($id)) { return $script:CurIcons[$id] }
    $p = Join-Path $MapDir "cur-$id.png"
    if (-not (Test-Path -LiteralPath $p)) { Start-Fetch "https://web.poecdn.com$($CurIconSrc[$id])" $p; return '' }
    $h = ''; try { $h = '<img src="data:image/png;base64,' + [Convert]::ToBase64String([IO.File]::ReadAllBytes($p)) + '" alt="">' } catch {}
    $script:CurIcons[$id] = $h
    $h
}
# 맨 위 탭 줄 오른쪽 빈칸에 나오는 화폐 시세
function Render-Rates {
    $n = Get-Ninja
    if (-not $n) { $w = '화폐 시세 받는 중…'; if ($script:NinjaPath -and $script:FetchFail.ContainsKey($script:NinjaPath)) { $w = '화폐 시세를 못 받았어요 (잠시 뒤 다시 받아요)' }; return "<div class=""rates""><span class=""rsrc"">$w</span></div>" }
    $ix = Get-CurIcon 'exalted'; $o = '<div class="rates">'
    foreach ($c in @(@('divine', '신성', '신성한 오브'), @('chaos', '카오스', '카오스 오브'), @('mirror', '거울', '칼란드라의 거울'))) {
        if (-not $n.Ex.ContainsKey($c[0])) { continue }
        $full = $c[2]   # Get-CurText는 거래소 자료를 통째로 읽어서(2초) 여기서는 안 씀
        $o += "<span class=""rate"" title=""$(Esc $full) 1개 = 엑잘티드 오브 $(Format-Amt $n.Ex[$c[0]])개"">$(Get-CurIcon $c[0])<span class=""rk"">$($c[1]) 1개</span><span class=""req"">=</span><b>$(Format-Amt $n.Ex[$c[0]])</b>$ix<span class=""rk"">엑잘</span></span>"
    }
    $o + "<span class=""rsrc"">poe.ninja<br>$($n.At.ToString('HH:mm')) 기준</span></div>"
}

# ---- 검색 조건 만들기
$CatByKind = @{ 'Two Hand Sword' = 'weapon.twosword'; 'One Hand Sword' = 'weapon.onesword'; 'Two Hand Axe' = 'weapon.twoaxe'; 'One Hand Axe' = 'weapon.oneaxe'; 'Two Hand Mace' = 'weapon.twomace'; 'One Hand Mace' = 'weapon.onemace'; 'Dagger' = 'weapon.dagger'; 'Claw' = 'weapon.claw'; 'Flail' = 'weapon.flail'; 'Spear' = 'weapon.spear'; 'Wand' = 'weapon.wand'; 'Sceptre' = 'weapon.sceptre'; 'Bow' = 'weapon.bow'; 'Crossbow' = 'weapon.crossbow'; 'Talisman' = 'weapon.talisman'; 'Focus' = 'armour.focus'; 'Helmet' = 'armour.helmet'; 'Body Armour' = 'armour.chest'; 'Gloves' = 'armour.gloves'; 'Boots' = 'armour.boots' }
$CatByClass = @(@('^(반지|Rings?)$', 'accessory.ring'), @('^(목걸이|Amulets?)$', 'accessory.amulet'), @('^(허리띠|벨트|Belts?)$', 'accessory.belt'), @('^(장화|신발|Boots)$', 'armour.boots'), @('^(장갑|Gloves)$', 'armour.gloves'), @('^(투구|Helmets?)$', 'armour.helmet'), @('^(갑옷|BodyArmours?)$', 'armour.chest'), @('^(화살통|Quivers?)$', 'armour.quiver'), @('^(버클러|Bucklers?)$', 'armour.buckler'), @('^(방패|Shields?)$', 'armour.shield'), @('^(집중구|Foci|Focus)$', 'armour.focus'),
    @('^(양손검|TwoHandSwords?)$', 'weapon.twosword'), @('^(한손검|OneHandSwords?)$', 'weapon.onesword'), @('^(양손도끼|TwoHandAxes?)$', 'weapon.twoaxe'), @('^(한손도끼|OneHandAxes?)$', 'weapon.oneaxe'), @('^(양손철퇴|TwoHandMaces?)$', 'weapon.twomace'), @('^(한손철퇴|OneHandMaces?)$', 'weapon.onemace'), @('^(육척봉|Quarterstaves|Quarterstaff)$', 'weapon.warstaff'), @('^(지팡이|Staves|Staff)$', 'weapon.staff'), @('^(석궁|Crossbows?)$', 'weapon.crossbow'), @('^(활|Bows?)$', 'weapon.bow'), @('^(창|Spears?)$', 'weapon.spear'), @('^(단검|Daggers?)$', 'weapon.dagger'), @('^(마법봉|Wands?)$', 'weapon.wand'), @('^(셉터|Sceptres?)$', 'weapon.sceptre'), @('^(도리깨|Flails?)$', 'weapon.flail'), @('^(클로|Claws?)$', 'weapon.claw'), @('^(부적|Talismans?)$', 'weapon.talisman'), @('^(주얼|Jewels?)$', 'jewel'))
# 거래소의 아이템 종류 (모르면 빈 글자 → 기본 템 이름으로만 찾음)
function Get-PriceCat($it) {
    $c = ([string]$it.Class) -replace '\s', ''
    foreach ($r in $CatByClass) { if ($c -match $r[0]) { return $r[1] } }
    foreach ($nm in @([string]$it.Base, (([string]$it.Base) -replace '^(룬숙련|우수한)\s+', ''))) {
        $hit = $null; foreach ($b in (Get-BaseData)['b']) { if ($b[0] -eq $nm) { $hit = $b; break } }
        if (-not $hit) { continue }
        if ($hit[1] -eq 'Staff') { if ($nm -match '육척봉') { return 'weapon.warstaff' }; return 'weapon.staff' }
        if ($hit[1] -eq 'Shield') { if ($nm -match '버클러') { return 'armour.buckler' }; return 'armour.shield' }
        return [string]$CatByKind[[string]$hit[1]]
    }
    ''
}
function Get-StatId([string]$id) { if ($id -match '(stat_\d+)') { $Matches[1] } else { $id } }
# 초당 피해에 이미 들어간 무기 옵션 (따로 비교하면 같은 걸 두 번 세게 됨)
function Test-DpsMod([string]$t) { $t -match '피해 \d+\s*[~-]\s*\d+ 추가$|^물리 피해 \d+% 증가$|^공격 속도 \d+% 증가$|^Adds \d+ to \d+ .*Damage$|^\d+% increased (Physical Damage|Attack Speed)$' }
function Test-DpsItem($it) { $it.Dps -gt 0 -and (Get-PriceCat $it) -match '^weapon\.(?!wand|sceptre|staff$)' }
# ---- 핵심 옵션 판단: 실제 매물로 배운 "이 옵션이 있으면 값이 얼마나 오르나" 표(POE2WAY 옵션 모델) + 표에 없을 때 쓰는 기본 규칙
$PriceWFile = Join-Path $PanelDir '시세옵션가중치.json'
$script:PriceW = $null
function Get-PriceW { if ($null -eq $script:PriceW) { $script:PriceW = @{}; try { if (Test-Path -LiteralPath $PriceWFile) { $script:PriceW = (New-Json).DeserializeObject([IO.File]::ReadAllText($PriceWFile, [Text.Encoding]::UTF8)) } } catch {} }; $script:PriceW }
# 표에 없는 종류·옵션용 (일반적으로 값을 올린다고 알려진 옵션, 제 판단)
$PriceCoreRx = @(
    @('스킬 레벨|Level of all', 1.6), @('^이동 속도|Movement Speed', 1.3), @('^정신력 \+|to Spirit', 1.0), @('모든 원소 저항|all Elemental Resistances', 0.7),
    @('공격 속도 .*증가|increased Attack Speed', 0.7), @('물리 피해 .*증가$|increased Physical Damage', 0.7), @('원소 피해 .*증가$|(화염|냉기|번개) 피해 .*증가$|increased (Elemental|Fire|Cold|Lightning) Damage', 0.7), @('치명타|Critical', 0.5), @('생명력 최대치|maximum Life', 0.5),
    @('에너지 보호막 최대치|maximum Energy Shield', 0.5), @('카오스 저항|Chaos Resistance', 0.5), @('주문 피해 .*증가|increased Spell Damage', 0.5), @('피해 .* 추가$|^Adds ', 0.4), @('(화염|냉기|번개) 저항|(Fire|Cold|Lightning) Resistance', 0.3))
function Get-ModScore([string]$cat, $m) {
    $w = Get-PriceW; $e = $null
    if ($w -and $w['cats'] -and $cat) {
        $cc = $w['cats'][$cat]
        if ($cc) { $e = $cc[[string]$m.Id]; if (-not $e -and [string]$m.Id -match '(stat_\d+)$') { $sn = $Matches[1]; foreach ($k in @($cc.Keys)) { if ($k.EndsWith(".$sn") -and $k -notmatch '^(pseudo|rune|enchant)') { $e = $cc[$k]; break } } } }
    }
    $rw = 0.0; foreach ($r in $PriceCoreRx) { if ($m.Text -match $r[0]) { $rw = [double]$r[1]; break } }
    if ($e) {
        $p = [double]$e[0]; $pe = [double]$e[1]; $kn = @($e[2]); $ef = 0.0; $mx = 0.0; for ($q = 1; $q -lt $kn.Count; $q += 2) { if ([double]$kn[$q] -gt $mx) { $mx = [double]$kn[$q] } }
        if ($kn.Count -ge 2 -and $null -ne $m.Value) {
            $v = [Math]::Abs([double]$m.Value); $n = [int]($kn.Count / 2)
            if ($v -le [double]$kn[0]) { $ef = [double]$kn[1] } elseif ($v -ge [double]$kn[2 * $n - 2]) { $ef = [double]$kn[2 * $n - 1] }
            else { for ($i = 0; $i -lt $n - 1; $i++) { $a = [double]$kn[2 * $i]; $b = [double]$kn[2 * $i + 2]; if ($v -ge $a -and $v -le $b) { $f = 0; if ($b -gt $a) { $f = ($v - $a) / ($b - $a) }; $ef = [double]$kn[2 * $i + 1] + $f * ([double]$kn[2 * $i + 3] - [double]$kn[2 * $i + 1]); break } } }
        }
        $sh = $p / ($p + 50); return [pscustomobject]@{ S = ($pe + $ef) * $sh; I = [Math]::Max($pe * $sh, $rw) * $(if ($m.Tier -gt 0) { @(1, 1, 0.9, 0.75, 0.6, 0.45)[[Math]::Min(5, [int]$m.Tier)] } else { 1 }); Src = 'model' }
    }
    $s = 0.0; foreach ($r in $PriceCoreRx) { if ($m.Text -match $r[0]) { $s = [double]$r[1]; break } }
    # 등급(1이 가장 좋음)이 낮으면 덜 쳐 줌
    if ($s -gt 0 -and $m.Tier -gt 0) { $s *= @(1, 1, 0.9, 0.75, 0.6, 0.45)[[Math]::Min(5, [int]$m.Tier)] }
    elseif ($s -gt 0 -and $null -ne $m.Roll) { $s *= (0.5 + 0.5 * [double]$m.Roll) }
    $im = 0.0; foreach ($r in $PriceCoreRx) { if ($m.Text -match $r[0]) { $im = [double]$r[1]; break } }
    [pscustomobject]@{ S = $s; I = $im; Src = 'rule' }
}# 희귀·마법 아이템을 어떤 조건으로 찾을지: 값을 올리는 핵심 옵션만 꼭 맞추고, 값에 영향이 적은 옵션은 뺌
# Step 0 = 핵심 옵션 수치 90% 이상, 1 = 80% 이상, 2 = 가장 덜 중요한 핵심 옵션 하나를 빼고
function Get-PricePlan($it, [int]$step, [int]$tight = 0) {
    $cat = Get-PriceCat $it
    $use = @($it.Mods | Where-Object { $_.Type -notin 'rune', 'enchant', 'implicit' }); if (-not $use.Count) { $use = @($it.Mods | Where-Object { $_.Type -notin 'rune', 'enchant' }) }
    $dpsItem = Test-DpsItem $it; if ($dpsItem) { $use = @($use | Where-Object { -not (Test-DpsMod $_.Text) }) }
    $defMods = @(); if ($cat -match '^armour\.' -and ($it.Ar -gt 0 -or $it.Ev -gt 0 -or $it.Es -gt 0)) { $defMods = @($use | Where-Object { $_.Local -and $_.Text -match '방어도|회피|에너지 보호막|Armour|Evasion|Energy Shield' }) }
    $def = [ordered]@{}; $defW = @()
    if ($defMods.Count) {
        $use = @($use | Where-Object { $defMods -notcontains $_ }); $k = @(0.85, 0.8, 0.75)[[Math]::Min(2, $step)]; if ($tight -ge 1) { $k = @(0.95, 1.0)[[Math]::Min(2, $tight) - 1] }
        foreach ($dd in @(@('ar', $it.Ar, '방어도'), @('ev', $it.Ev, '회피'), @('es', $it.Es, '에너지 보호막'))) { if ($dd[1] -gt 0) { $mn = [int][Math]::Floor($dd[1] * $k); $def[$dd[0]] = @{ min = $mn }; $defW += "$($dd[2]) $mn 이상" } }
    }
    $seen = @{}; $use = @($use | Where-Object { -not $seen.ContainsKey($_.Id) -and ($seen[$_.Id] = 1) })
    # I = 이 옵션이 값을 얼마나 올릴 수 있나(중요도), S = 내 수치가 보통 매물보다 좋은가
    $sc = @{}; $im = @{}; foreach ($m in $use) { $g = Get-ModScore $cat $m; $sc[$m.Text] = $g.S; $im[$m.Text] = $g.I }
    $dirTxt = ''
    if ($dpsItem -and $cat -match '^weapon\.(bow|crossbow|twomace)$' -and $it.Dps -gt 0 -and [double]$it.PDps -ge 0.6 * $it.Dps) {
        foreach ($m in $use) { if ($m.Text -match '원소 피해 .*증가|(화염|냉기|번개) 피해 .*증가|increased (Elemental|Fire|Cold|Lightning) Damage') { $im[$m.Text] = 0.4 * [double]$im[$m.Text]; $sc[$m.Text] = 0.4 * [double]$sc[$m.Text]; $dirTxt = ' · 물리 위주 무기라 원소 피해 옵션은 덜 중요하게 봄' } }
    }
    $kf = @(0.85, 0.8, 0.75)[[Math]::Min(2, $step)]; if ($tight -ge 1) { $kf = @(0.95, 1.0)[[Math]::Min(2, $tight) - 1] }
    # 거래소 합계로 묶는 옵션 (저항은 어느 원소든 합이 중요, 생명력·능력치도 합)
    $ps = [ordered]@{}; $pm = @{}; $merged = @()
    foreach ($m in $use) {
        if ($null -eq $m.Value -or $m.Value -le 0) { continue }
        $tx = [string]$m.Text; $v = [double]$m.Value; $hit = $false
        if ($tx -match '^모든 원소 저항 \+|to all Elemental Resistances') { $ps['pseudo.pseudo_total_elemental_resistance'] += 3 * $v; $hit = $true; $pm['pseudo.pseudo_total_elemental_resistance'] += @($m) }
        elseif ($tx -match '^((화염|냉기|번개|카오스)(,| 및 )?\s*)+저항 \+\d+(\.\d+)?%$|^\+?\d+% to (Fire|Cold|Lightning|Chaos)( and (Fire|Cold|Lightning|Chaos))? Resistances?$') {
            $ne = ([regex]::Matches($tx, '화염|냉기|번개|Fire|Cold|Lightning')).Count; $nc = ([regex]::Matches($tx, '카오스|Chaos')).Count
            if ($ne) { $ps['pseudo.pseudo_total_elemental_resistance'] += $ne * $v; $pm['pseudo.pseudo_total_elemental_resistance'] += @($m) }
            if ($nc) { $ps['pseudo.pseudo_total_chaos_resistance'] += $v; $pm['pseudo.pseudo_total_chaos_resistance'] += @($m) }
            $hit = $true
        }
        elseif ($tx -match '^생명력 최대치 \+\d+$|^\+\d+ to maximum Life$') { $ps['pseudo.pseudo_total_life'] += $v; $pm['pseudo.pseudo_total_life'] += @($m); $hit = $true }
        elseif ($tx -match '^모든 능력치 \+|to all Attributes') { $ps['pseudo.pseudo_total_attributes'] += 3 * $v; $pm['pseudo.pseudo_total_attributes'] += @($m); $hit = $true }
        elseif ($tx -match '^(힘|민첩|지능)( 및 (힘|민첩|지능))? \+\d+$|^\+\d+ to (Strength|Dexterity|Intelligence)( and (Strength|Dexterity|Intelligence))?$') { $na = ([regex]::Matches($tx, '힘|민첩|지능|Strength|Dexterity|Intelligence')).Count; $ps['pseudo.pseudo_total_attributes'] += $na * $v; $pm['pseudo.pseudo_total_attributes'] += @($m); $hit = $true }
        if ($hit) { $merged += $m }
    }
    $fl = @()   # @{ F = 거래소 조건; W = 중요도; Txt; Mods }
    $pname = @{ 'pseudo.pseudo_total_elemental_resistance' = '원소 저항 합'; 'pseudo.pseudo_total_chaos_resistance' = '카오스 저항 합'; 'pseudo.pseudo_total_life' = '생명력 합'; 'pseudo.pseudo_total_attributes' = '능력치 합' }
    $pbase = @{ 'pseudo.pseudo_total_elemental_resistance' = 0.5; 'pseudo.pseudo_total_chaos_resistance' = 0.45; 'pseudo.pseudo_total_life' = 0.5; 'pseudo.pseudo_total_attributes' = 0.2 }
    foreach ($pk in @($ps.Keys)) {
        $w = $pbase[$pk]; foreach ($m in @($pm[$pk])) { if ($im[$m.Text] -gt $w) { $w = $im[$m.Text] } }
        # 합이 클수록 더 중요 (저항 합 80% 넘으면 아주 좋은 것)
        if ($pk -like '*elemental*') { $w += [Math]::Min(0.6, $ps[$pk] / 150) } elseif ($pk -like '*life') { $w += [Math]::Min(0.5, $ps[$pk] / 300) }
        $mn = [Math]::Floor($ps[$pk] * $kf)
        $fl += @{ F = @{ id = $pk; value = @{ min = $mn } }; W = $w; Txt = "$($pname[$pk]) $mn 이상"; Mods = @($pm[$pk]) }
    }
    foreach ($m in $use) {
        if ($merged -contains $m) { continue }
        $w = [double]$im[$m.Text] + 0.3 * [Math]::Max(0.0, [double]$sc[$m.Text])
        # 표가 틀리게 잡은 것 바로잡기 (형 확인: 허리띠는 방어도·저항·생명력이 값을 정하고 마나는 상관없음)
        if ($cat -like 'accessory.*' -and $m.Text -match '^(방어도|회피|에너지 보호막 최대치) \+\d+$|^\+\d+ to (Armour|Evasion Rating|maximum Energy Shield)$') { $w = [Math]::Max($w, 0.45) }
        if ($cat -notmatch 'wand|staff|focus|sceptre' -and $m.Text -match '^마나 최대치 \+|to maximum Mana$') { $w = [Math]::Min($w, 0.1) }
        if ($m.Text -match '^기절 한계치|^시야 반경|Stun Threshold|Light Radius') { $w = [Math]::Min($w, 0.1) }
        if ($w -lt 0.15 -or $sc[$m.Text] -le -1.5) { continue }   # 값에 거의 영향 없는 옵션
        $f = @{ id = $m.Id }; $mt = $m.Text -replace '\s*\([^)]*\)', ''; $tw = $mt
        if ($null -ne $m.Value -and $m.Value -ne 0) {
            $ng = $m.Value -lt 0; $mn = [Math]::Abs([double]$m.Value)
            if ($mn -le 5) { if ($step -ge 2 -and $mn -gt 1 -and $m.Text -notmatch '스킬 레벨|Level of all') { $mn = $mn - 1 } }
            else { $mn = [Math]::Floor($mn * $kf * 10) / 10 }
            if ($ng) { $f.value = @{ max = -$mn } } else { $f.value = @{ min = $mn } }; $tw = "$mt ($mn 이상)"
        }
        $fl += @{ F = $f; W = $w; Txt = $tw; Mods = @($m) }
    }
    $fl = @($fl | Sort-Object { $_.W } -Descending | Select-Object -First 6)
    $weak = -not @($fl | Where-Object { $_.W -ge 0.45 }).Count
    $nm = @(2, 2, 1)[[Math]::Min(2, $step)]; if ($step -eq 0) { $nm = $fl.Count }
    $mustL = @($fl | Select-Object -First $nm); $restL = @($fl | Select-Object -Skip $nm)
    $need = 0; if ($restL.Count) { if ($step -le 1) { $need = [Math]::Max(1, $restL.Count - 1) } else { $need = [Math]::Max(1, [int][Math]::Ceiling($restL.Count / 2)) } }
    $must = @($mustL | ForEach-Object { $_.F }); $rest = @($restL | ForEach-Object { $_.F })
    $core = @($fl | ForEach-Object { $_.Mods } | ForEach-Object { $_ }); $drop = $null
    $words = @($mustL | ForEach-Object { $_.Txt }); if ($restL.Count) { $words += "그 밖에 $(@($restL | ForEach-Object { $_.Txt }) -join ', ') 중 $($need)개 이상" }
    $dps = 0.0
    $dk = 'dps'
    if ($dpsItem) {
        $kd = @(0.9, 0.85, 0.8)[[Math]::Min(2, $step)]; if ($tight -ge 1) { $kd = @(0.95, 1.0)[[Math]::Min(2, $tight) - 1] }; $pd = [double]$it.PDps; $ed = [double]$it.Dps - $pd
        if ($pd -ge 0.6 * $it.Dps) { $dk = 'pdps'; $dps = [Math]::Floor($pd * $kd); $words = @("물리 초당 피해 $([int]$dps) 이상(공격 속도 포함)") + $words }
        elseif ($ed -ge 0.6 * $it.Dps) { $dk = 'edps'; $dps = [Math]::Floor($ed * $kd); $words = @("원소 초당 피해 $([int]$dps) 이상(공격 속도 포함)") + $words }
        else { $dps = [Math]::Floor($it.Dps * $kd); $words = @("초당 피해 $([int]$dps) 이상(공격 속도 포함)") + $words }
    }
    if ($defW.Count) { $words = @($defW) + $words }
    $wtxt = '값을 올리는 핵심 옵션이 없어서 같은 종류의 싼 매물과 비교'; if ($words.Count) { $wtxt = '핵심 옵션: ' + ($words -join ' · ') }
    $left = @($use | Where-Object { $core -notcontains $_ }).Count; if ($left) { $wtxt += " · 값에 영향이 적은 옵션 $($left)개는 뺌" }
    if ($drop) { $wtxt += " · 매물이 적어 '$($drop.Text)'도 빼고 찾음" }
    $wtxt += $dirTxt
    $ilv = 0; if ($tight -ge 1 -and [int]$it.Ilvl -ge 75) { $ilv = [Math]::Min([int]$it.Ilvl, 82) }
    if ($tight -ge 1) { $wtxt += " · 비슷한 매물이 많아 수치를 더 가깝게(내 수치의 $([int]($kf * 100))% 이상)$(if ($ilv) { ", 아이템 레벨 $ilv 이상" }) 맞춤" }
    @{ Cat = $cat; Must = $must; Rest = $rest; Need = $need; Dps = $dps; DpsKey = $dk; Def = $def; Ilvl = $ilv; Words = $wtxt; Core = $core; Drop = $drop; Weak = $weak; Score = $sc; Imp = $im }
}
# 고유 아이템: 수치가 잘 나온 옵션(범위의 60% 이상)은 비슷한 수치끼리 비교
function Get-UniquePlan($it, [int]$step) {
    if ($step -ge 1) { return @{ Must = @(); Words = ''; NoCorr = ($step -ge 2) } }
    $good = @($it.Mods | Where-Object { $null -ne $_.Roll -and $_.Roll -ge 0.6 -and $null -ne $_.Value -and $_.Value -ne 0 -and $_.Type -notin 'rune', 'enchant', 'implicit' } | Sort-Object Roll -Descending | Select-Object -First 3)
    $must = @(); $words = @()
    foreach ($m in $good) { $mn = [Math]::Floor([Math]::Abs([double]$m.Value) * 0.95 * 10) / 10; if ($m.Value -lt 0) { $must += @{ id = $m.Id; value = @{ max = -$mn } } } else { $must += @{ id = $m.Id; value = @{ min = $mn } } }; $words += "$($m.Text) ($mn 이상)" }
    $w = ''; if ($words.Count) { $w = '수치가 잘 나온 옵션: ' + ($words -join ' · ') }
    @{ Must = $must; Words = $w }
}
function New-TradeQuery($it, [string]$srv, $plan) {
    $nm = $it.Name; $bs = $it.Base
    if ($srv -eq 'intl' -and $it.Lang -eq 'ko') { $nm = Get-EnName $nm; $bs = Get-EnName $bs }
    if ($srv -eq 'kakao' -and $it.Lang -eq 'en') { $nm = Tr $nm; $bs = Tr $bs }
    $nm = [string]$nm; $bs = [string]$bs   # 포장된 글자는 거래소 요청 글로 못 바꿈
    $q = [ordered]@{ status = @{ option = 'available' } }
    $filters = [ordered]@{}
    $stats = @(@{ type = 'and'; filters = @() })
    switch ($it.Rarity) {
        'unique' { if ($it.Unid) { $q.type = $nm } else { $q.name = $nm; if ($bs) { $q.type = $bs } }; $filters.type_filters = @{ filters = @{ rarity = @{ option = 'unique' } } }; if ($plan -and @($plan.Must).Count -and -not $it.Unid) { $stats = @(@{ type = 'and'; filters = @($plan.Must) }) } }
        'gem' {
            $q.type = $nm
            $mf = [ordered]@{}; if ($it.GemLevel) { $mf.gem_level = @{ min = $it.GemLevel } }
            if ($mf.Count) { $filters.misc_filters = @{ filters = $mf } }
            if ($it.Quality) { $filters.type_filters = @{ filters = @{ quality = @{ min = $it.Quality } } } }
        }
        { $_ -in 'rare', 'magic' } {
            $tf = @{ rarity = @{ option = 'nonunique' } }
            if ($plan -and $plan.Cat -and -not $it.Unid) { $tf.category = @{ option = $plan.Cat } } elseif ($bs) { $q.type = $bs }
            if ($plan -and $plan.Ilvl -and -not $it.Unid) { $tf.ilvl = @{ min = [int]$plan.Ilvl } }
            $filters.type_filters = @{ filters = $tf }
            if ($plan -and -not $it.Unid) {
                $stats = @(@{ type = 'and'; filters = @($plan.Must) })
                if ($plan.Need -gt 0) { $stats += @{ type = 'count'; value = @{ min = $plan.Need }; filters = @($plan.Rest) } }
                if ($plan.Dps) { $dkey = 'dps'; if ($plan.DpsKey) { $dkey = [string]$plan.DpsKey }; $filters.equipment_filters = @{ filters = @{ $dkey = @{ min = $plan.Dps } } } }
                if ($plan.Def -and $plan.Def.Count) { if (-not $filters.equipment_filters) { $filters.equipment_filters = @{ filters = @{} } }; foreach ($dk in @($plan.Def.Keys)) { $filters.equipment_filters.filters[$dk] = $plan.Def[$dk] } }
            }
        }
        default {
            if ($bs) { $q.type = $bs }
            if ($it.Ilvl -and $it.Rarity -eq 'normal' -and $it.Mods.Count -eq 0) { $filters.type_filters = @{ filters = @{ ilvl = @{ min = $it.Ilvl } } } }
        }
    }
    if ($it.Corrupted -and $it.Rarity -in 'unique', 'gem' -and -not ($plan -and $plan.NoCorr)) { if (-not $filters.misc_filters) { $filters.misc_filters = @{ filters = [ordered]@{} } }; $filters.misc_filters.filters.corrupted = @{ option = 'true' } }
    elseif (-not $it.Corrupted -and $it.Rarity -in 'unique', 'rare', 'magic') { if (-not $filters.misc_filters) { $filters.misc_filters = @{ filters = [ordered]@{} } }; $filters.misc_filters.filters.corrupted = @{ option = 'false' } }
    $q.stats = $stats
    if ($filters.Count) { $q.filters = $filters }
    @{ query = $q; sort = @{ price = 'asc' } }
}
# 화폐는 교환소 시세로 봄
function Get-CurrencyId($it) {
    $td = $null; try { $td = Get-TradeData $it.Lang } catch { return $null }
    if ($td.CurByText.ContainsKey($it.Name)) { return $td.CurByText[$it.Name] }
    $null
}

# ---- 진행 (UI를 멈추지 않도록 한 단계씩)
function Get-Http {
    if (-not $script:Http) {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        $script:Http = New-Object Net.Http.HttpClient; $script:Http.Timeout = [TimeSpan]::FromSeconds(20)
        [void]$script:Http.DefaultRequestHeaders.UserAgent.ParseAdd($TradeUA)
    }
    $script:Http
}
# ---- 거래소 요청 제한 (예: 10초에 5번 · 1분에 15번 · 5분에 30번). 응답에 적혀 오는 제한과 지금까지 쓴 횟수를 그대로 따름
$script:RL = @{}
function Get-RL([string]$n) {
    if (-not $script:RL.ContainsKey($n)) {
        $r = @(@(5, 10), @(15, 60), @(30, 300)); if ($n -eq 'exchange') { $r = @(@(5, 15), @(10, 90), @(30, 300)) } elseif ($n -eq 'fetch') { $r = @(@(12, 4), @(16, 12), @(50, 300)) }
        $script:RL[$n] = @{ Rules = $r; T = (New-Object Collections.ArrayList); Block = [datetime]::MinValue }
    }
    $script:RL[$n]
}
function Add-RL([string]$n) { [void](Get-RL $n).T.Add((Get-Date)) }
function Get-RLReady([string]$n) {
    $o = Get-RL $n; $now = Get-Date; $at = $now.AddSeconds(-1); if ($o.Block -gt $at) { $at = $o.Block }
    $mxp = 0; foreach ($r in $o.Rules) { if ($r[1] -gt $mxp) { $mxp = $r[1] } }
    for ($i = $o.T.Count - 1; $i -ge 0; $i--) { if (($now - $o.T[$i]).TotalSeconds -ge $mxp) { $o.T.RemoveAt($i) } }
    foreach ($r in $o.Rules) {
        $mx = [Math]::Max(1, $r[0] - 1)   # 한 번은 남겨 둠 (막히면 1분~30분 못 씀)
        $in = @($o.T | Where-Object { ($now - $_).TotalSeconds -lt $r[1] } | Sort-Object)
        if ($in.Count -ge $mx) { $t = $in[$in.Count - $mx].AddSeconds($r[1] + 1); if ($t -gt $at) { $at = $t } }
    }
    $at
}
function Get-TradeReady([string]$kind) {
    if ($kind -eq 'exchange') { return (Get-RLReady 'exchange') }
    $a = Get-RLReady 'search'; $b = Get-RLReady 'fetch'; if ($b -gt $a) { $b } else { $a }
}
# 5분 안에 더 찾을 수 있는 횟수
function Get-TradeLeft { $o = Get-RL 'search'; $now = Get-Date; $left = 99; foreach ($r in $o.Rules) { if ($r[1] -gt 60 -and $r[1] -le 300) { $left = [Math]::Min($left, [Math]::Max(0, $r[0] - 1 - @($o.T | Where-Object { ($now - $_).TotalSeconds -lt $r[1] }).Count)) } }; $left }
function Format-Wait([double]$s) { $s = [int][Math]::Ceiling($s); if ($s -ge 60) { "$([int][Math]::Floor($s / 60))분 $($s % 60)초" } else { "$($s)초" } }
function Get-CoolText {
    $k = 'search'; if ($script:PC -and $script:PC.Cooling) { $k = $script:PC.Kind }
    $w = ((Get-TradeReady $k) - (Get-Date)).TotalSeconds
    if ($w -gt 0.2) { "다음 확인: $(Format-Wait $w) 뒤" } else { "다음 확인: 바로 가능 · 5분 안에 $(Get-TradeLeft)번 더" }
}
function Read-RateLimit($resp, [string]$n) {
    try {
        $o = Get-RL $n; $now = Get-Date; $vals = $null; $sts = $null
        if ($resp.Headers.TryGetValues('X-Rate-Limit-Ip', [ref]$vals) -and $resp.Headers.TryGetValues('X-Rate-Limit-Ip-State', [ref]$sts)) {
            $lim = @((@($vals) -join ',') -split ','); $st = @((@($sts) -join ',') -split ','); $rules = @(); $prev = 0
            for ($k = 0; $k -lt [Math]::Min($lim.Count, $st.Count); $k++) {
                $a = $lim[$k] -split ':'; $b = $st[$k] -split ':'; $per = [int]$a[1]
                $rules += , @([int]$a[0], $per)
                # 다른 곳(브라우저 거래소 등)에서 쓴 횟수까지 맞춤
                $c = @($o.T | Where-Object { ($now - $_).TotalSeconds -lt $per }).Count
                for (; $c -lt [int]$b[0]; $c++) { [void]$o.T.Add($now.AddSeconds(-$prev)) }
                if ([int]$b[2] -gt 0) { $o.Block = $now.AddSeconds([int]$b[2] + 1) }
                $prev = $per
            }
            if ($rules.Count) { $o.Rules = $rules }
        }
        if ($resp.Headers.RetryAfter -and $resp.Headers.RetryAfter.Delta) { $t = $now.AddSeconds($resp.Headers.RetryAfter.Delta.TotalSeconds + 1); if ($t -gt $o.Block) { $o.Block = $t } }
    } catch {}
}

$script:PCMemo = @{}   # 방금 확인한 아이템은 5분 동안 다시 찾지 않고 바로 보여 줌
function Start-PriceCheck([string]$text) {
    $loot = ($script:LootNext -and ((Get-Date) - $script:LootNext).TotalSeconds -lt 3)
    $srv = Get-TradeServer; $lg = Get-TradeLeague; $key = "$srv|$lg|$text"
    $old = $script:PC
    if ($old -and $old.Key -eq $key -and $old.Stage -notin 'done', 'error') {   # 같은 아이템을 찾는 중에 또 누름
        if ($loot) { $old.Loot = $true; $script:LootNext = $null }
        Show-PricePopup; return $true
    }
    $mm = $script:PCMemo[$key]
    if (-not $loot -and $old -and $old.Key -eq $key -and $script:PcOv -and $script:PcOv.Visible -and [object]::ReferenceEquals($script:PcShown, $old)) { Hide-PricePopup; return $true }   # 같은 아이템에서 한 번 더 = 끄기
    if ($mm -and ((Get-Date) - $mm.DoneAt).TotalSeconds -lt 300) {
        $mm.Started = Get-Date; $mm.Memo = $true; $mm.Msg = $mm.BaseMsg
        if ($loot) { $script:LootNext = $null; Add-Loot $mm.Result; $mm.Msg = "오늘 획득에 기록 · $($mm.BaseMsg)" }
        $script:PC = $mm; Show-PricePopup; return $true
    }
    $it = $null; try { $it = Parse-ItemText $text } catch {}
    if (-not $it) { return $false }
    if (-not $Test) { try { [IO.File]::WriteAllText((Join-Path $MapDir $(if ($it.Rarity -in 'rare', 'magic' -and -not $it.Mods.Count) { '못읽은아이템.txt' } else { '마지막아이템.txt' })), $text, (New-Object Text.UTF8Encoding($false))) } catch {} }   # 잘못 읽었을 때 원인을 찾기 위해 내 컴퓨터에만 남김
    $pc = @{ Item = $it; Key = $key; Srv = $srv; Host = (Get-TradeHost $srv); League = $lg; Stage = 'wait'; Task = $null; Try = 0; Started = (Get-Date); Msg = '거래소에서 찾는 중…'; Result = $null; Kind = 'search'; Url = ''; Plan = $null }
    if ("$($it.Class) $($it.RarityText)" -match '퀘스트|Quest') { $q = Get-QuestUse $it.Name; $pc.Kind = 'quest'; $pc.Stage = 'done'; $pc.Msg = $q.Msg; $pc.Quest = $q.Rows; $script:LootNext = $null; $script:PC = $pc; Show-PricePopup; return $true }
    $cid = $null; if ($it.Rarity -eq 'currency' -or ($it.Rarity -eq 'other' -and $it.Stack)) { $cid = Get-CurrencyId $it }
    if ($cid) { $pc.Kind = 'exchange'; $pc.CurId = $cid }
    if ($loot) { $pc.Loot = $true; $pc.Msg = '오늘 획득에 기록하는 중… 거래소에서 찾는 중'; $script:LootNext = $null }
    elseif ($it.Rarity -in 'rare', 'magic' -and -not $it.Mods.Count -and -not $it.Unid) { $pc.Stage = 'error'; $pc.Msg = '이 아이템의 옵션 글을 알아보지 못했어요' }
    if ($it.Rarity -in 'rare', 'magic') { $pc.Plan = Get-PricePlan $it 0 } elseif ($it.Rarity -eq 'unique') { $pc.Plan = Get-UniquePlan $it 0 }
    $script:PC = $pc
    if ($cid -and $null -ne (Get-ExValue $cid)) { Finish-NinjaPrice $pc $cid }   # 화폐는 정리된 시세가 있으면 바로
    Show-PricePopup
    $true
}
function Send-TradeRequest($pc) {
    $h = Get-Http; $lg = [uri]::EscapeDataString($pc.League)
    if ($pc.Kind -eq 'exchange') {
        [string[]]$have = @(@('exalted', 'divine', 'chaos') | Where-Object { $_ -ne $pc.CurId } | ForEach-Object { [string]$_ })
        $pc.Have = $have
        $body = (New-Json).Serialize(@{ query = @{ status = @{ option = 'available' }; have = $have; want = @($pc.CurId) }; sort = @{ have = 'asc' }; engine = 'new' })
        $pc.Url = "$($pc.Host)/trade2/exchange/poe2/$lg"
        $c = New-Object Net.Http.StringContent($body, [Text.Encoding]::UTF8, 'application/json')
        Add-RL 'exchange'; $pc.Task = $h.PostAsync("$($pc.Host)/api/trade2/exchange/poe2/$lg", $c); $pc.Stage = 'exch'
    } else {
        if ($pc.Item.Rarity -in 'rare', 'magic') { $pc.Plan = Get-PricePlan $pc.Item $pc.Try ([int]$pc.Tight) } elseif ($pc.Item.Rarity -eq 'unique') { $pc.Plan = Get-UniquePlan $pc.Item $pc.Try }
        $body = (New-Json).Serialize((New-TradeQuery $pc.Item $pc.Srv $pc.Plan))
        $c = New-Object Net.Http.StringContent($body, [Text.Encoding]::UTF8, 'application/json')
        Add-RL 'search'; $pc.Task = $h.PostAsync("$($pc.Host)/api/trade2/search/poe2/$lg", $c); $pc.Stage = 'search'
    }
    $pc.SentAt = Get-Date
}
function Get-Median($a) { $s = @($a | Sort-Object); if (-not $s.Count) { return $null }; $s[[int][Math]::Floor(($s.Count - 1) / 2)] }
function Format-ExText($ex) { $dv = Get-ExValue 'divine'; if ($dv -and $ex -ge $dv) { @((Format-Amt ($ex / $dv)), (Get-CurText 'divine')) } else { @((Format-Amt $ex), (Get-CurText 'exalted')) } }
function Format-ExRange($a, $b) { $x = Format-ExText $a; $y = Format-ExText $b; if ($x[1] -eq $y[1]) { "$($x[0]) ~ $($y[0]) $($y[1])" } else { "$($x[0]) $($x[1]) ~ $($y[0]) $($y[1])" } }
function Format-Amt($v) { if ($null -eq $v) { return '' }; if ($v -ge 100) { '{0:N0}' -f $v } elseif ($v -ge 10) { '{0:0.#}' -f $v } elseif ($v -ge 0.1 -or $v -eq 0) { '{0:0.##}' -f $v } else { '{0:0.####}' -f $v } }
function Get-CurText([string]$id) {
    foreach ($lang in 'ko', 'en') { if ($script:TD.ContainsKey($lang) -and $script:TD[$lang].Cur.ContainsKey($id)) { if ($lang -eq 'ko' -or (Get-TradeServer) -eq 'intl') { return $script:TD[$lang].Cur[$id] } } }
    try { $d = Get-TradeData 'ko'; if ($d.Cur.ContainsKey($id)) { return $d.Cur[$id] } } catch {}
    $id
}
function Step-PriceCheck {
    $pc = $script:PC; if (-not $pc) { return $false }
    if ($pc.Stage -in 'done', 'error') { return $false }
    if ($pc.Stage -eq 'wait') {
        if ((Get-Date) -lt (Get-TradeReady $pc.Kind)) { $pc.Msg = '잠깐 기다리는 중…'; $pc.Cooling = $true; return $false }
        $pc.Cooling = $false; $pc.Msg = '거래소에서 찾는 중…'; if ($pc.Try -ge 1) { $pc.Msg = '비슷한 매물이 적어 조건을 넓혀 다시 찾는 중…' }; if ([int]$pc.Tight -ge 1) { $pc.Msg = '비슷한 매물이 많아 조건을 좁혀 다시 찾는 중…' }
        try { Send-TradeRequest $pc } catch { $pc.Stage = 'error'; $pc.Msg = "요청 실패: $($_.Exception.Message)" }
        return $true
    }
    if (-not $pc.Task.IsCompleted) { if (((Get-Date) - $pc.SentAt).TotalSeconds -gt 30) { $pc.Stage = 'error'; $pc.Msg = '거래소 응답이 없어요. 잠시 후 다시 해 주세요.'; return $true }; return $false }
    $t = $pc.Task; $pc.Task = $null
    if ($t.IsFaulted -or $t.IsCanceled) { $pc.Stage = 'error'; $pc.Msg = '거래소에 연결하지 못했어요.'; return $true }
    if ($pc.Stage -in 'search', 'fetch', 'exch') {
        $resp = $t.Result; Read-RateLimit $resp $(@{ search = 'search'; fetch = 'fetch'; exch = 'exchange' }[$pc.Stage])
        $code = [int]$resp.StatusCode
        if ($code -eq 429) { $o = Get-RL $(@{ search = 'search'; fetch = 'fetch'; exch = 'exchange' }[$pc.Stage]); if ($o.Block -lt (Get-Date)) { $o.Block = (Get-Date).AddSeconds(60) }; $pc.Stage = 'wait'; return $true }
        $pc.Code = $code; $pc.Task = $resp.Content.ReadAsStringAsync(); $pc.Stage = $pc.Stage + '-read'; return $false
    }
    $txt = $t.Result
    $j = $null; try { $j = (New-Json).DeserializeObject($txt) } catch {}
    if ($pc.Code -ge 400 -or -not $j) {
        $em = ''; try { $em = [string]$j['error']['message'] } catch {}
        $pc.Stage = 'error'; $pc.Msg = "거래소가 요청을 받지 않았어요 ($($pc.Code)) $em"; return $true
    }
    switch ($pc.Stage) {
        'search-read' {
            $ids = @($j['result']); $pc.Total = [int]$j['total']; $pc.QueryId = [string]$j['id']
            $pc.Url = "$($pc.Host)/trade2/search/poe2/$([uri]::EscapeDataString($pc.League))/$($pc.QueryId)"
            $wide = ($pc.Item.Rarity -in 'rare', 'magic' -and $pc.Item.Mods.Count -and $pc.Try -le 1 -and (@($pc.Plan.Must).Count + @($pc.Plan.Rest).Count) -ge 2) -or ($pc.Item.Rarity -eq 'unique' -and $pc.Try -eq 0 -and $pc.Plan -and @($pc.Plan.Must).Count)
            if ([int]$pc.Tight -ge 1 -and $ids.Count -lt 8 -and $pc.Prev) { $ids = @($pc.Prev.Ids); $pc.Total = $pc.Prev.Total; $pc.QueryId = $pc.Prev.Q; $pc.Url = $pc.Prev.Url; $pc.Plan = $pc.Prev.Plan; $pc.TightDone = $true; $wide = $false }
            if ($pc.Item.Rarity -in 'rare', 'magic' -and $pc.Item.Mods.Count -and $pc.Try -eq 0 -and -not $pc.TightDone -and [int]$pc.Tight -lt 2 -and $pc.Total -gt 60 -and $pc.Plan -and (@($pc.Plan.Must).Count + @($pc.Plan.Rest).Count + [int][bool]$pc.Plan.Dps) -ge 1) { $pc.Prev = @{ Ids = $ids; Total = $pc.Total; Q = $pc.QueryId; Url = $pc.Url; Plan = $pc.Plan }; $pc.Tight = [int]$pc.Tight + 1; $pc.Stage = 'wait'; return $true }
            $uc = $pc.Item.Rarity -eq 'unique' -and $pc.Item.Corrupted -and -not $pc.Item.Unid -and $pc.Try -le 1
            if ($ids.Count -lt 3 -and ($wide -or $uc)) { $pc.Try++; if ($uc -and -not ($pc.Plan -and @($pc.Plan.Must).Count)) { $pc.Try = 2 }; $pc.Stage = 'wait'; return $true }
            $pc.Acc = New-Object Collections.ArrayList; $pc.More = @($ids | Select-Object -Skip 10 -First 10)
            $pc.NIds = $ids.Count; $pc.Rank = @{}; for ($q = 0; $q -lt $ids.Count; $q++) { $pc.Rank[[string]$ids[$q]] = $q }
            if ($ids.Count -gt 20) { $sp = @(); for ($q = 1; $q -le 10; $q++) { $sp += $ids[10 + [int][Math]::Round(($ids.Count - 11) * $q / 10)] }; $pc.More = @($sp | Select-Object -Unique) }
            if (-not $ids.Count) { Finish-PriceCheck $pc @(); return $true }
            $take = @($ids | Select-Object -First 10)
            Add-RL 'fetch'; $pc.SentAt = Get-Date
            $pc.Task = (Get-Http).GetAsync("$($pc.Host)/api/trade2/fetch/$($take -join ',')?query=$($pc.QueryId)"); $pc.Stage = 'fetch'
            return $false
        }
        'fetch-read' {
            if (-not $pc.Acc) { $pc.Acc = New-Object Collections.ArrayList }
            foreach ($r in @($j['result'])) { try { $x = Read-Listing $r; if ($x) { if ($pc.Rank) { $x | Add-Member -NotePropertyName Rank -NotePropertyValue $pc.Rank[[string]$r['id']] -Force }; [void]$pc.Acc.Add($x) } } catch {} }
            if (@($pc.More).Count -and (Get-RLReady 'fetch') -le (Get-Date)) { $nx = @($pc.More); $pc.More = @(); Add-RL 'fetch'; $pc.SentAt = Get-Date; $pc.Task = (Get-Http).GetAsync("$($pc.Host)/api/trade2/fetch/$($nx -join ',')?query=$($pc.QueryId)"); $pc.Stage = 'fetch'; return $false }
            Finish-PriceCheck $pc @($pc.Acc); return $true
        }
        'exch-read' {
            $prices = @()
            $res = $j['result']
            if ($res -is [Collections.IDictionary]) { $vals = $res.Values } else { $vals = @($res) }
            foreach ($r in $vals) { try { foreach ($o in @($r['listing']['offers'])) { $ex = [double]$o['exchange']['amount']; $im = [double]$o['item']['amount']; if ($im -gt 0) { $prices += [pscustomobject]@{ Amt = ($ex / $im); Cur = [string]$o['exchange']['currency'] } } } } catch {} }
            $pc.Total = $prices.Count
            Finish-PriceCheck $pc @($prices | Sort-Object Amt); return $true
        }
    }
    $false
}

# ---- 매물 하나 읽기: 값 + 옵션 (내 아이템과 나란히 보여 주려고)
function Clear-TradeText([string]$s) { [regex]::Replace($s, '\[(?:[^\]\|]*\|)?([^\]]*)\]', '$1') }
function Get-ModNum([string]$s) { $n = @([regex]::Matches($s, '[+-]?\d+(?:\.\d+)?') | ForEach-Object { [double]$_.Value }); if ($n.Count) { ($n | Measure-Object -Average).Average } else { $null } }
function Get-ModShort([string]$s) { $m = [regex]::Match($s, '[+-]?\d+(?:\.\d+)?(?:\s*[~–-]\s*\d+(?:\.\d+)?)?%?'); if ($m.Success) { $m.Value } else { '있음' } }
function Read-Listing($r) {
    $l = $r['listing']; $i = $r['item']; $p = $l['price']; if (-not $p -or -not $p['amount']) { return $null }
    $mods = [ordered]@{}
    foreach ($k in 'implicitMods', 'explicitMods', 'fracturedMods', 'desecratedMods', 'craftedMods') {
        foreach ($m in @($i[$k])) {
            if (-not $m) { continue }
            if ($m -is [string]) { continue }
            $id = Get-StatId ([string]$m['hash']); $tx = (Clear-TradeText ([string]$m['description'])) -replace '\s*\n\s*', ' '
            if ($id -and -not $mods.Contains($id)) {
                $tp = Get-StatTpl $id; $vs = @(Get-TplNums $tx $tp); $vl = $null; if ($vs.Count) { $vl = ($vs | Measure-Object -Average).Average }
                if ($null -ne $vl -and $tx -match '감소|reduced|fewer|less' -and $tp -notmatch '감소|reduced|fewer|less') { $vl = -$vl }
                $sh = ''; if ($tp -match '\d' -and $vs.Count) { $sh = ($vs | ForEach-Object { [string]$_ }) -join '~'; if ($tx -match '%') { $sh += '%' } }
                $mods[$id] = [pscustomobject]@{ Text = $tx; Val = $vl; Short = $sh }
            }
        }
    }
    $x = $i['extended']; $num = { param($n) $v = 0.0; try { if ($x -and $null -ne $x[$n]) { $v = [double]$x[$n] } } catch {}; $v }
    $at = $null; try { $at = [DateTimeOffset]::Parse([string]$l['indexed'], [Globalization.CultureInfo]::InvariantCulture).LocalDateTime } catch {}
    $who = ''; try { $who = [string]$l['account']['name'] } catch {}
    $cur = [string]$p['currency']; $ev = Get-ExValue $cur; $ex = $null; if ($null -ne $ev) { $ex = $ev * [double]$p['amount'] }
    $aps = 0.0; foreach ($pr in @($i['properties'])) { try { if ((Clear-TradeText ([string]$pr['name'])) -match '^(초당 공격 횟수|Attacks per Second)$') { $aps = [double]$pr['values'][0][0] } } catch {} }
    [pscustomobject]@{ Aps = $aps; Amt = [double]$p['amount']; Cur = $cur; Ex = $ex; Who = $who.GetHashCode(); At = $at; Base = (Clear-TradeText ([string]$i['typeLine'])); Mods = $mods; Dps = (& $num 'dps'); Ar = (& $num 'ar'); Ev = (& $num 'ev'); Es = (& $num 'es'); Same = 0 }
}
# ---- 시세 모델: 매물 1만여 개로 배운 값 예측. 배운 리그·날짜에서 멀어지면 덜 믿음
$ModelFile = Join-Path $PanelDir '시세모델.txt'
$ModelLeague = 'Conquerors of Wraeclast'; $ModelDate = [datetime]'2026-12-18'; $ModelDiv = 275.0
$script:PModel = $null
$ModelProps = '물리 피해', '화염 피해', '냉기 피해', '번개 피해', '카오스 피해', '원소 피해', '초당 공격 횟수', '치명타 명중 확률', '재장전 시간', '방어도', '회피', '에너지 보호막', '막기 확률', '퀄리티', '정신력', '룬 수호'
# 매물 1만여 개로 배운 값 예측 (엑잘티드 기준). 못 구하면 $null
function Get-ModelPrice($it) {
    if (-not $it -or $it.Lang -ne 'ko' -or $it.Rarity -ne 'rare' -or $it.Unid) { return $null }
    if ($null -eq $script:PModel) { $script:PModel = $false; $mcs = Join-Path $PanelDir 'p2model.cs'; if ((Test-Path -LiteralPath $ModelFile) -and (Test-Path -LiteralPath $mcs)) { if (-not ('P2PriceModel' -as [type])) { Add-Type -TypeDefinition ([IO.File]::ReadAllText($mcs, [Text.Encoding]::UTF8)) -ReferencedAssemblies System.Core }; $script:PModel = [P2PriceModel]::Load($ModelFile) } }
    if (-not $script:PModel) { return $null }
    $cat = (Get-PriceCat $it) -replace '^armour\.buckler$', 'armour.shield'; if (-not $cat -or $script:PModel.Names -notcontains "c:$cat") { return $null }
    $pn = @(); $pv = @()
    foreach ($l in ([string]$it.Raw -split "`r?`n")) { if ($l -match '^\s*([^:{]+):\s*(.+?)\s*$') { $n = $Matches[1].Trim(); $v = $Matches[2]; if ($n -match '^(품질|퀄리티)') { $n = '퀄리티' } elseif ($n -match '^회피') { $n = '회피' }; if ($ModelProps -contains $n -and $pn -notcontains $n) { $pn += $n; $pv += ($v -replace '\s*\(augmented\)', '' -replace '(?<=\d),(?=\d{3})', '') } } }
    $md = @($it.Mods | Where-Object { $_.Id -and $_.Text })
    $kd = [string[]]@($md | ForEach-Object { [string]$_.Type }); $id = [string[]]@($md | ForEach-Object { Get-StatId ([string]$_.Id) }); $tx = [string[]]@($md | ForEach-Object { [string]$_.Text })
    [Math]::Exp($script:PModel.Predict($cat, [double]$it.Ilvl, [bool]$it.Corrupted, [string[]]$pn, [string[]]$pv, $kd, $id, $tx))
}
# 섞는 비율: 시험에서 반반이 가장 좋았음. 3주까지 그대로, 8주면 0 (리그가 지나면 값이 달라져서, 제 판단)
function Get-ModelWeight([string]$league) {
    if ($league -ne $ModelLeague) { return 0.0 }
    $dy = ((Get-Date) - $ModelDate).TotalDays; 0.5 * [Math]::Max(0.0, [Math]::Min(1.0, (56 - $dy) / 35))
}
# 배울 때와 신성 값이 달라졌으면 비싼 아이템일수록 그만큼 맞춤
function Get-ModelNow($it) {
    $p = Get-ModelPrice $it; if ($null -eq $p -or $p -le 0) { return $null }
    $dv = Get-ExValue 'divine'; if ($dv -gt 0) { $p *= [Math]::Pow($dv / $ModelDiv, [Math]::Max(0.0, [Math]::Min(1.0, [Math]::Log([Math]::Max(1.0, $p)) / [Math]::Log($ModelDiv)))) }
    [double]$p
}
function Format-Ago($t) { if (-not $t) { return '' }; $m = ((Get-Date) - $t).TotalMinutes; if ($m -lt 1) { '방금' } elseif ($m -lt 60) { "$([int]$m)분 전" } elseif ($m -lt 1440) { "$([int][Math]::Floor($m / 60))시간 전" } else { "$([int][Math]::Floor($m / 1440))일 전" } }
# 내 아이템과 매물을 한 줄씩 비교. Ok: 2 비슷하거나 좋음 · 1 낮음 · 0 없음
function Get-CompareRows($it, $x) {
    $rows = @()
    if ($it.Dps -gt 0 -and $x.Dps -gt 0) { $rows += [pscustomobject]@{ Mine = "초당 피해 $([int]$it.Dps)"; His = "$([int]$x.Dps)"; Ok = $(if ($x.Dps -ge $it.Dps * 0.9) { 2 } else { 1 }); Stat = $false } }
    # 공격 속도는 초당 피해에 이미 들어 있어서 아래 옵션 줄에는 안 나옴 → 초당 공격 횟수로 따로 보여 줌
    if ($it.Aps -gt 0 -and $x.Aps -gt 0 -and $x.Dps -gt 0 -and (Test-DpsItem $it)) { $as = @($it.Mods | Where-Object { $_.Text -match '^공격 속도 (\d+)% 증가$|^(\d+)% increased Attack Speed$' } | ForEach-Object { [regex]::Match($_.Text, '\d+').Value })[0]; $rows += [pscustomobject]@{ Mine = "초당 공격 $($it.Aps.ToString('0.00'))회$(if ($as) { " (공격 속도 $as%)" })"; His = "$($x.Aps.ToString('0.00'))회"; Ok = $(if ($x.Aps -ge $it.Aps * 0.95) { 2 } else { 1 }); Stat = $false } }
    foreach ($d in @(@('방어도', $it.Ar, $x.Ar), @('회피', $it.Ev, $x.Ev), @('에너지 보호막', $it.Es, $x.Es))) { if ($d[1] -gt 0) { $rows += [pscustomobject]@{ Mine = "$($d[0]) $($d[1])"; His = $(if ($d[2] -gt 0) { "$([int]$d[2])" } else { '없음' }); Ok = $(if ($d[2] -ge $d[1] * 0.85) { 2 } elseif ($d[2] -gt 0) { 1 } else { 0 }); Stat = $false } } }
    $mine = @{}; $dw = $it.Rarity -in 'rare', 'magic' -and $x.Dps -gt 0 -and (Test-DpsItem $it)
    foreach ($m in @($it.Mods | Where-Object { $_.Type -notin 'rune', 'enchant' -and -not ($dw -and (Test-DpsMod $_.Text)) })) {
        $id = Get-StatId $m.Id; if ($mine.ContainsKey($id)) { continue }; $mine[$id] = 1
        if ($x.Mods.Contains($id)) {
            $o = $x.Mods[$id]; $ok = 2
            if ($null -ne $m.Value -and $m.Value -ne 0 -and $null -ne $o.Val) { $mv = [double]$m.Value; $ov = [double]$o.Val; if ($mv -lt 0) { $mv = -$mv; $ov = -$ov }; if ($ov -lt $mv * 0.85) { $ok = 1 } }
            $rows += [pscustomobject]@{ Mine = $m.Text; His = $(if ($o.Short) { $o.Short } else { Get-ModShort $o.Text }); Ok = $ok; Stat = $true }
        } else { $rows += [pscustomobject]@{ Mine = $m.Text; His = '없음'; Ok = 0; Stat = $true } }
    }
    $more = @($x.Mods.Keys | Where-Object { -not $mine.ContainsKey($_) } | ForEach-Object { $x.Mods[$_].Text } | Where-Object { -not ($dw -and (Test-DpsMod $_)) })
    @{ Rows = $rows; More = $more; Same = @($rows | Where-Object { $_.Stat -and $_.Ok -eq 2 }).Count; N = @($rows | Where-Object { $_.Stat }).Count }
}
function New-PriceResult($pc) {
    $it = $pc.Item
    $nm = $it.Name; if ($it.Rarity -in 'rare', 'magic' -and $it.Base -and $it.Base -ne $it.Name) { $nm = "$($it.Name) ($($it.Base))" }
    [ordered]@{ Time = Get-Date; Name = $nm; Rarity = $it.Rarity; Srv = $pc.Srv; League = $pc.League; Url = $pc.Url; Total = [int]$pc.Total; Prices = @(); Amt = $null; Cur = ''; Ex = $null; Min = $null; MinCur = ''; Loose = ($pc.Try -ge 1); Stack = $it.Stack; Kind = $pc.Kind; CurId = $pc.CurId; Ref = $null; Cmp = $null; Why = ''; Note = ''; Src = 'trade' }
}
function Complete-PriceCheck($pc, $res, [string]$msg) {
    $pc.Stage = 'done'; $pc.Result = [pscustomobject]$res; $pc.BaseMsg = $msg; $pc.Msg = $msg; $pc.DoneAt = Get-Date
    if ($script:PCMemo.Count -gt 60) { $script:PCMemo.Clear() }; $script:PCMemo[$pc.Key] = $pc
    [void]$script:PCHist.Insert(0, $pc.Result)
    while ($script:PCHist.Count -gt 40) { $script:PCHist.RemoveAt($script:PCHist.Count - 1) }
    if ($pc.Loot) { Add-Loot $pc.Result; $pc.Msg = "오늘 획득에 기록 · $($pc.Msg)" }
}
# 화폐: poe.ninja 시세
function Finish-NinjaPrice($pc, [string]$cid) {
    $n = Get-Ninja; $ex = [double]$n.Ex[$cid]; $div = [double]$n.Ex['divine']; $res = New-PriceResult $pc
    $res.Cur = 'exalted'; $res.Amt = $ex; $res.Ex = $ex
    if ($cid -eq 'exalted' -or ($div -gt 0 -and $ex -ge $div -and $cid -ne 'divine')) { $res.Cur = 'divine'; $res.Amt = $ex / $div }
    $res.Min = $res.Amt; $res.Src = 'ninja'; $pc.Url = "$($pc.Host)/trade2/exchange/poe2/$([uri]::EscapeDataString($pc.League))"; $res.Url = $pc.Url
    $msg = "1개당 약 $(Format-Amt $res.Amt) $(Get-CurText $res.Cur)"
    if ($cid -eq 'exalted') { $msg = "$(Format-Amt $div)개 = $(Get-CurText 'divine') 1개" }
    if ($pc.Item.Stack -gt 1 -and $res.Amt * $pc.Item.Stack -ge 0.1) { $res.Note = "$($pc.Item.Stack)개 모두: 약 $(Format-Amt ($res.Amt * $pc.Item.Stack)) $(Get-CurText $res.Cur)" }
    $res.Why = "게임 안 화폐 교환 시세 (poe.ninja $($n.At.ToString('HH:mm')) 기준)"
    Complete-PriceCheck $pc $res $msg
}
function Finish-PriceCheck($pc, $prices) {
    $it = $pc.Item; $res = New-PriceResult $pc; $pr = @($prices)
    if ($pc.Kind -eq 'exchange') {
        if ($pr.Count) {
            # 싼 쪽에는 낚시 매물이 많아서 한가운데 값을 씀
            # 엑잘·디바인·카오스 매물을 모두 엑잘 값으로 바꿔서 가운데 값 (한 화폐 매물만 보면 엉뚱한 값이 나옴)
            $cv = @(); foreach ($x in $pr) { $v = Get-ExValue $x.Cur; if ($null -ne $v) { $cv += [double]$x.Amt * $v } }
            if ($cv.Count -ge [Math]::Max(1, [int]($pr.Count * 0.8))) {
                $exm = Get-Median $cv; $div = Get-ExValue 'divine'
                $res.Cur = 'exalted'; $res.Amt = $exm; $res.Ex = $exm
                if ($div -and $exm -ge $div -and $pc.CurId -ne 'divine') { $res.Cur = 'divine'; $res.Amt = $exm / $div }
                $k = $res.Amt / $exm
                $res.Min = (@($cv | Where-Object { $_ -ge $exm * 0.5 }) | Measure-Object -Minimum).Minimum * $k
                $cn = @($pr | Group-Object Cur | Sort-Object Count -Descending | ForEach-Object { "$(Get-CurText $_.Name) $($_.Count)개" }) -join ' · '
                $res.Why = "거래소 교환 매물 $($cv.Count)개($cn)를 엑잘 값으로 바꾼 가운데 값"
            } else {
                $grp = @($pr | Group-Object Cur | Sort-Object Count -Descending)[0]; $vals = @($grp.Group | ForEach-Object { $_.Amt })
                $res.Cur = $grp.Name; $res.Amt = Get-Median $vals; $res.Ex = $null; $v = Get-ExValue $res.Cur; if ($null -ne $v) { $res.Ex = $v * $res.Amt }
                $res.Min = (@($vals | Where-Object { $_ -ge $res.Amt * 0.5 }) | Measure-Object -Minimum).Minimum
                $res.Why = "거래소 교환 매물 $($vals.Count)개의 가운데 값"
            }
            if ($it.Stack -gt 1) { $res.Note = "$($it.Stack)개 모두: 약 $(Format-Amt ($res.Amt * $it.Stack)) $(Get-CurText $res.Cur)" }
        }
    } elseif ($pr.Count) {
        # 같은 사람이 여러 개 올린 것은 하나로, 값이 터무니없이 싼 미끼는 뺌
        $seen = @{}; $l = @($pr | Where-Object { $k = "$($_.Who)|$($_.Amt)|$($_.Cur)"; if ($seen.ContainsKey($k)) { $false } else { $seen[$k] = 1; $true } }); $res.NRaw = @($pr).Count; $res.Dup = @($pr).Count - $l.Count; $res.Bait = 0
        $known = @($l | Where-Object { $null -ne $_.Ex }).Count -eq $l.Count
        if ($known) { $l = @($l | Sort-Object Ex); if ($l.Count -ge 5) { $md = $l[[int][Math]::Floor(($l.Count - 1) / 2)].Ex; $n0 = $l.Count; $l = @($l | Where-Object { $_.Ex -ge $md * 0.2 }); $res.Bait = $n0 - $l.Count } }
        $res.Old = 0; $fresh = @($l | Where-Object { -not $_.At -or ((Get-Date) - $_.At).TotalHours -le 72 }); if ($fresh.Count -ge 6 -and $fresh.Count -lt $l.Count) { $res.Old = $l.Count - $fresh.Count; $l = $fresh }
        $cm = @{}; for ($i = 0; $i -lt $l.Count; $i++) { $c = Get-CompareRows $it $l[$i]; $l[$i].Same = $c.Same; $cm[$i] = $c }
        $score = { param($i) $l[$i].Same * 100 + $(if ($it.Base -and $l[$i].Base.Contains([string]$it.Base)) { 50 } else { 0 }) + @($cm[$i].Rows | Where-Object { $_.Ok -eq 2 }).Count * 10 - $cm[$i].More.Count }
        $mid = [int][Math]::Floor(($l.Count - 1) / 2); $pk = $mid; if ($known -and $l.Count -ge 4) { $pk = [int][Math]::Floor(($l.Count - 1) * 0.25) }; $res.Cur = $l[$pk].Cur; $res.Amt = $l[$pk].Amt; $res.Ex = $l[$pk].Ex
        $res.Min = $l[0].Amt; $res.MinCur = $l[0].Cur; $res.Prices = $l
        if ($known -and $res.Ex -gt 0) { $cc = @($l | Group-Object Cur | Sort-Object Count -Descending)[0].Name; $cv = Get-ExValue $cc; if ($cc -ne $res.Cur -and $cv -gt 0 -and $res.Ex / $cv -ge 1) { $res.Amt = [Math]::Round($res.Ex / $cv, 1); $res.Cur = $cc } }
        # 근거로 보여 줄 매물: 그 값에 올라온 것 중 내 옵션과 가장 많이 겹치는 것
        $ri = $pk; for ($i = 0; $i -lt $l.Count; $i++) { $near = ($l[$i].Cur -eq $res.Cur -and $l[$i].Amt -eq $res.Amt) -or ($known -and $res.Ex -gt 0 -and [Math]::Abs($l[$i].Ex - $res.Ex) -le $res.Ex * 0.1); if ($near -and (& $score $i) -gt (& $score $ri)) { $ri = $i } }
        $res.Ref = $l[$ri]; $res.Cmp = $cm[$ri]
        $what = '같은 아이템'; if ($it.Rarity -in 'rare', 'magic') { $what = '핵심 옵션이 같은 매물' } elseif ($pc.Plan -and @($pc.Plan.Must).Count) { $what = '수치가 비슷한 같은 고유' }
        $lo = $l[[int][Math]::Floor(($l.Count - 1) * 0.25)]; $hi = $l[[int][Math]::Ceiling(($l.Count - 1) * 0.75)]; $res.Lo = $l[0]; $res.Hi = $l[$mid]
        if ($known -and $l.Count -ge 4) {
            $nA = [int]$pc.NIds; $rk = @($l | Where-Object { $null -ne $_.Rank } | Sort-Object Rank); $es = @($rk | ForEach-Object { [double]$_.Ex } | Sort-Object); $rk = @(for ($z = 0; $z -lt $rk.Count; $z++) { [pscustomobject]@{ Rank = $rk[$z].Rank; Ex = $es[$z] } })
            $qv = { param($q) if ($nA -gt 20 -and $rk.Count -ge 6) { $tq = $q * ($nA - 1); if ($tq -le $rk[0].Rank) { return [double]$rk[0].Ex }; for ($z = 0; $z -lt $rk.Count - 1; $z++) { $u = $rk[$z]; $v = $rk[$z + 1]; if ($tq -ge $u.Rank -and $tq -le $v.Rank) { if ($v.Rank -eq $u.Rank) { return [double]$u.Ex }; return [double]$u.Ex + ($tq - $u.Rank) / ($v.Rank - $u.Rank) * ([double]$v.Ex - [double]$u.Ex) } }; return [double]$rk[$rk.Count - 1].Ex } else { return [double]$l[[int][Math]::Round(($l.Count - 1) * $q)].Ex } }
            $q1 = & $qv 0.1; $q2 = & $qv 0.25; $q5 = & $qv 0.5; $q7 = & $qv 0.75; $q9 = & $qv 0.9
            # 같은 고유가 아주 많으면(200개 넘게) 싼 쪽 5번째~20번째 값이 실제로 팔리는 값 (그보다 비싼 건 안 팔리고 남았거나 타락 결과가 다름)
            $res.Crowd = $false; if ($it.Rarity -eq 'unique' -and [int]$res.Total -ge 200 -and $nA -gt 20 -and $rk.Count -ge 6) { $res.Crowd = $true; $res.HiFrom = $q5; $q1 = & $qv (4 / ($nA - 1)); $q2 = $q1; $q5 = & $qv (19 / ($nA - 1)); if ($q7 -lt $q5) { $q7 = $q5 } }
            if ($q5 -gt 0) {
                $res.Ex = $q5; $dv = Get-ExValue 'divine'; if ($dv -and $q5 -ge $dv) { $res.Cur = 'divine'; $res.Amt = [Math]::Round($q5 / $dv, 2) } else { $res.Cur = 'exalted'; $res.Amt = [Math]::Round($q5, $(if ($q5 -ge 10) { 1 } else { 2 })) }
                $res.QLo = $q1; $res.QHi = $q9; $res.QL = $q2; $res.QH = $q7; $res.Mid = $true
                $pk = 0; $bd = [double]::MaxValue; for ($z = 0; $z -lt $l.Count; $z++) { $dd = [Math]::Abs([double]$l[$z].Ex - $q5); if ($dd -lt $bd) { $bd = $dd; $pk = $z } }; $res.Ref = $l[$pk]; $res.Cmp = $cm[$pk]
            }
        }
        if ($known -and $l.Count -ge 4 -and $lo.Ex -gt 0 -and $hi.Ex -ge $lo.Ex * 1.15) { $res.RLo = $lo.Ex; $res.RHi = $hi.Ex }
        $spread = 1.0; if ($known -and $lo.Ex -gt 0) { $spread = $hi.Ex / $lo.Ex }
        $res.Conf = '보통'; if ($res.Total -ge 8 -and $l.Count -ge 6 -and $spread -le 2.5 -and $pc.Try -eq 0) { $res.Conf = '높음' } elseif ($res.Total -lt 4 -or $l.Count -lt 3 -or $spread -gt 5 -or ($pc.Try -ge 2 -and $it.Rarity -ne 'unique')) { $res.Conf = '낮음' }
        $res.Why = "$what $('{0:N0}' -f $res.Total)개 중 싼 $($l.Count)개를 비교한 가운데 값"
        if ($pk -ne $mid) { $res.Why = "$what $('{0:N0}' -f $res.Total)개 중 싼 $($l.Count)개를 비교 · 싼 쪽 1/4 값 (이쯤이면 팔릴 만한 값)" }
        if ($res.Mid) { $res.RLo = $null; $res.RHi = $null }
        if ($res.RLo) { $res.Why = "$what $('{0:N0}' -f $res.Total)개 중 싼 $($l.Count)개를 비교 · 앞 값은 빨리 팔릴 값(싼 쪽 1/4), 뒤 값은 보통 부르는 값(3/4 지점)" }
        if ($res.Mid) { $res.Why = "가운데 $((Format-ExText $res.Ex) -join ' ') · 비싸게 부른 매물은 $((Format-ExText $res.QHi) -join ' ')까지 · $what $('{0:N0}' -f $res.Total)개를 가격순으로 놓고 싼 쪽 10% 지점 ~ 가운데 값을 보통으로$(if ([int]$pc.NIds -lt $res.Total) { " (값 싼 쪽 $([int]$pc.NIds)개 안에서)" })" }
        if ($res.Mid -and $res.Crowd) { $res.Why = "보통 = 싼 쪽 5번째~20번째 매물 값 · 같은 매물이 $('{0:N0}' -f $res.Total)개나 있어서 이 값이면 팔려요 · 그보다 비싼 매물은 $((Format-ExText $res.HiFrom) -join ' ') ~ $((Format-ExText $res.QHi) -join ' ') (타락 결과·소켓·퀄리티가 다르거나 안 팔리고 남은 매물)" }
        if ($res.Mid -and ($res.Bait -or $res.Old)) { $res.Why += " · 미끼(너무 싼 것) $([int]$res.Bait)개, 3일 넘은 매물 $([int]$res.Old)개는 뺌" }
        if ($res.Total -lt 5) { $res.Note = '매물이 적어서 실제와 많이 다를 수 있어요' }
        if ($res.Mid) {
            $spr = 99.0; if ($res.QLo -gt 0) { $spr = $res.QHi / $res.QLo }
            $res.Conf = '보통'; if ($l.Count -ge 10 -and $res.Total -ge 10 -and $spr -le 4) { $res.Conf = '높음' } elseif ($l.Count -lt 6 -or $res.Total -lt 6 -or $spr -gt 10) { $res.Conf = '낮음' }
            if ($res.Crowd) { $res.Conf = '보통'; if ($l.Count -ge 10 -and $res.QLo -gt 0 -and $res.Ex / $res.QLo -le 3) { $res.Conf = '높음' } }
            if ($res.Conf -eq '낮음') { $res.Note = (@('비슷한 매물이 적거나 값이 제각각이라 참고만 하세요', $res.Note) | Where-Object { $_ }) -join ' · ' }
            if ($res.Total -ge 500 -and $it.Rarity -in 'rare', 'magic') { if ($res.Conf -eq '높음') { $res.Conf = '보통' }; $res.Note = (@('비슷한 매물이 아주 많아서 이 아이템만의 좋은 옵션은 덜 반영됐을 수 있어요. 좋은 옵션이 더 붙어 있으면 이 값보다 비쌀 수 있어요', $res.Note) | Where-Object { $_ }) -join ' · ' }
        }
        if ($it.Rarity -eq 'unique' -and $it.Corrupted -and $pc.Try -ge 2) { $res.Note = (@('타락한 매물이 거의 없어서 타락 안 된 것까지 넣어 비교했어요', $res.Note) | Where-Object { $_ }) -join ' · ' }
    }
    # 매물 비교 값과 모델 값을 섞음 (희귀 아이템만, 시험한 것과 같은 방식)
    if ($pc.Kind -ne 'exchange' -and $it.Rarity -eq 'rare') {
        try {
            $mw = Get-ModelWeight ([string]$pc.League); $mp = $null; if ($mw -gt 0) { $mp = Get-ModelNow $it }
            if ($mp -and $res.Ex -gt 0) {
                $cx = [double]$res.Ex; $ex = [Math]::Exp($mw * [Math]::Log($mp) + (1 - $mw) * [Math]::Log($cx)); $gap = [Math]::Max($mp / $cx, $cx / $mp)
                $res.CompEx = $cx; $res.ModelEx = $mp; $res.Model = $true; $res.Ex = $ex
                $dv = Get-ExValue 'divine'; if ($dv -and $ex -ge $dv) { $res.Cur = 'divine'; $res.Amt = [Math]::Round($ex / $dv, 2) } else { $res.Cur = 'exalted'; $res.Amt = [Math]::Round($ex, $(if ($ex -ge 10) { 1 } else { 2 })) }
                $res.QLo = $ex / 2; $res.QHi = $ex * 2
                if ($gap -gt 3) { $res.Conf = '낮음'; $res.Note = (@("두 방법의 값이 $('{0:0.#}' -f $gap)배나 달라요. 참고만 하고 비슷한 매물을 직접 확인해 보세요", (([string]$res.Note) -replace '^비슷한 매물이 적거나 값이 제각각이라 참고만 하세요( · )?', '')) | Where-Object { $_ }) -join ' · ' }
                $res.Why = "비슷한 매물 비교 $((Format-ExText $cx) -join ' ')와 옵션으로 계산한 값 $((Format-ExText $mp) -join ' ')를 반반 섞음 · 괄호는 반값~두 배. 시험에서 실제로 부른 값이 이 안에 든 건 10번 중 4번쯤 · 비교: 비슷한 매물 $('{0:N0}' -f $res.Total)개$(if ([int]$pc.NIds -lt $res.Total) { " 중 싼 쪽 $([int]$pc.NIds)개" })"
            } elseif ($mp -and -not $res.Amt) { $res.ModelEx = $mp }
        } catch { $res.ModelErr = [string]$_ }
    }
    if ($res.Amt) {
        $msg = "약 $(Format-Amt $res.Amt) $(Get-CurText $res.Cur)"; if ($pc.Kind -eq 'exchange') { $msg = "1개당 $msg" }
        if ($res.RLo -and $res.RHi) { $msg = "약 $(Format-ExRange $res.RLo $res.RHi)" }
        if ($res.Mid -and $res.QHi -gt $res.QLo * 1.1) { $x1 = Format-ExText $res.QLo; $x2 = Format-ExText $res.QHi; $msg = "약 $(Format-Amt $res.Amt) $(Get-CurText $res.Cur) (낮게 $($x1[0]) $($x1[1]) ~ 높게 $($x2[0]) $($x2[1]))"; if ($res.Ex -gt $res.QLo * 1.1) { $msg = "보통 $(Format-ExRange $res.QLo $res.Ex)" } }
        if ($res.Model) { $x1 = Format-ExText $res.QLo; $x2 = Format-ExText $res.QHi; $msg = "약 $(Format-Amt $res.Amt) $(Get-CurText $res.Cur) ($(if ($x1[1] -eq $x2[1]) { "$($x1[0]) ~ $($x2[0])" } else { Format-ExRange $res.QLo $res.QHi }))" }
    } else { $msg = '비슷한 매물이 없어요'; $res.Note = '아주 좋은 옵션이거나, 아무도 안 파는 아이템일 수 있어요'; if ($res.ModelEx) { $res.Note += " · 옵션으로만 계산하면 약 $((Format-ExText $res.ModelEx) -join ' ') (많이 틀릴 수 있어요)" } }
    if ($pc.Plan -and $pc.Plan.Weak -and -not $pc.Plan.Dps -and -not ($res.Ex -ge 2) -and $it.Rarity -in 'rare', 'magic') { $res.Note = (@('값을 올리는 옵션이 거의 없어요. 상점에 파는 게 나을 수 있어요', $res.Note) | Where-Object { $_ }) -join ' · ' }
    Complete-PriceCheck $pc $res $msg
}

# ---------------------------------------------------------------- 오늘 획득 (획득한 아이템에 F4 → 기록 + 대략 값 합계)
$LootFile = Join-Path $DataDir '오늘획득.json'
$script:Loot = New-Object Collections.ArrayList
try {
    if (Test-Path -LiteralPath $LootFile) {
        $cut = (Get-Date).Date.AddDays(-14)
        foreach ($e in @(Get-Content -LiteralPath $LootFile -Raw -Encoding UTF8 | ConvertFrom-Json)) { if ($e -and [datetime]$e.T -ge $cut) { [void]$script:Loot.Add([pscustomobject]@{ T = [datetime]$e.T; Name = [string]$e.Name; Rarity = [string]$e.Rarity; Qty = [int]$e.Qty; Amt = $(if ($null -ne $e.Amt) { [double]$e.Amt } else { $null }); Cur = [string]$e.Cur; CurId = [string]$e.CurId }) } }
    }
} catch {}
function Save-Loot { if ($Test) { return }; try { ConvertTo-Json -InputObject @($script:Loot | ForEach-Object { [ordered]@{ T = $_.T.ToString('o'); Name = $_.Name; Rarity = $_.Rarity; Qty = $_.Qty; Amt = $_.Amt; Cur = $_.Cur; CurId = $_.CurId } }) -Depth 3 | Set-Content -LiteralPath $LootFile -Encoding UTF8 } catch {} }
function Add-Loot($r) {
    $q = 1; if ($r.Stack -gt 1) { $q = [int]$r.Stack }
    [void]$script:Loot.Add([pscustomobject]@{ T = Get-Date; Name = [string]$r.Name; Rarity = [string]$r.Rarity; Qty = $q; Amt = $r.Amt; Cur = [string]$r.Cur; CurId = [string]$r.CurId })
    Save-Loot
}
# 신성한 오브 1개가 다른 화폐로 얼마인지 (오늘 확인한 시세에서)
function Get-DivRates {
    $rt = @{ divine = 1.0 }
    $n = Get-Ninja; if ($n -and $n.Ex['divine']) { foreach ($k in $n.Ex.Keys) { if ($k -ne 'divine' -and $n.Ex[$k] -gt 0) { $rt[$k] = [double]$n.Ex['divine'] / [double]$n.Ex[$k] } } }
    foreach ($h in @($script:PCHist) + @($script:Loot)) {
        if (-not $h.Amt -or -not $h.Cur) { continue }
        if ($h.CurId -eq 'divine' -and -not $rt.ContainsKey($h.Cur)) { $rt[$h.Cur] = [double]$h.Amt }                  # 신성 1개 = Amt Cur
        elseif ($h.Cur -eq 'divine' -and $h.CurId -and -not $rt.ContainsKey($h.CurId)) { $rt[$h.CurId] = 1.0 / [double]$h.Amt }  # 그 화폐 1개 = Amt 신성
    }
    $rt
}
function Get-LootSum($list) {
    $sum = @{}; $rt = Get-DivRates; $div = 0.0; $miss = 0
    foreach ($e in $list) {
        if (-not $e.Amt) { continue }
        $v = [double]$e.Amt * [Math]::Max(1, [int]$e.Qty)
        if (-not $sum.ContainsKey($e.Cur)) { $sum[$e.Cur] = 0.0 }; $sum[$e.Cur] += $v
        if ($rt.ContainsKey($e.Cur)) { $div += $v / $rt[$e.Cur] } else { $miss++ }
    }
    @{ Sum = $sum; Div = $div; Miss = $miss }
}
function Format-Sum($s) { (@($s.Sum.Keys | Sort-Object { -$s.Sum[$_] }) | ForEach-Object { "<b>$(Format-Amt $s.Sum[$_])</b> $(Esc (Get-CurText $_))" }) -join ' + ' }
function Render-Loot {
    $today = @($script:Loot | Where-Object { $_.T.Date -eq (Get-Date).Date } | Sort-Object T -Descending)
    $yest = @($script:Loot | Where-Object { $_.T.Date -eq (Get-Date).Date.AddDays(-1) })
    $o = '<div class="col setv">'
    $o += "<div class=""card""><div class=""zh"">오늘 획득 <span class=""keyhint"">얻은 아이템 위에 마우스 → <b>$(KL 'loot')</b></span>$(Help-Btn 'loot')</div>"
    $o += Help-Box 'loot' ('<ul><li>게임에서 얻은 아이템(바닥에서 주운 것, 보관함에 넣은 것) 위에 마우스를 올리고 <b>' + (KL 'loot') + '</b> → 시세를 찾아서 오늘 목록에 더해요.</li>' +
        '<li>화폐 묶음은 개수까지 계산해요 (예: 엑잘티드 오브 12개).</li>' +
        '<li>게임이 주운 아이템을 알려 주지 않아서 자동으로 세지는 못해요. 게임 메모리를 읽거나 로그인 정보를 쓰지 않기 위해서예요.</li>' +
        '<li>시세 확인 탭에서 이미 확인한 아이템은 거기서 <b>+ 오늘 획득</b>을 누르면 옮길 수 있어요.</li>' +
        '<li>날짜가 바뀌면 새로 시작하고, 지난 14일 기록은 보관해요.</li></ul>')
    $s = Get-LootSum $today
    if ($today.Count) {
        $first = ($today | Measure-Object -Property T -Minimum).Minimum; $hrs = [Math]::Max(0.25, ((Get-Date) - $first).TotalHours)
        $o += '<div class="lootsum"><div class="lbl">오늘 합계 (대략)</div>'
        if ($s.Sum.Count) { $o += "<div class=""lootbig"">$(Format-Sum $s)</div>" } else { $o += '<div class="lootbig sub">아직 값이 나온 아이템이 없어요</div>' }
        if ($s.Div -gt 0 -and ($s.Sum.Count -gt 1 -or -not $s.Sum.ContainsKey('divine'))) { $o += "<div class=""lootdiv"">신성한 오브로 환산 ≈ <b>$(Format-Amt $s.Div)</b>$(if ($s.Miss) { ' <span class=""sub"">(환산 못 한 것 제외)</span>' })</div>" }
        $o += "<div class=""sub"" style=""font-size:14px;margin-top:6px"">아이템 $($today.Count)개 · 첫 기록 $($first.ToString('HH:mm')) · 시간당 약 $(if ($s.Div -gt 0) { "$(Format-Amt ($s.Div / $hrs)) 신성한 오브" } else { '-' })</div></div>"
    } else { $o += "<div class=""hero""><b>오늘 기록한 아이템이 없어요</b>게임에서 얻은 아이템 위에 마우스를 올리고 $(KL 'loot')를 눌러 보세요.</div>" }
    if ($yest.Count) { $ys = Get-LootSum $yest; $o += "<div class=""sub"" style=""margin-top:8px"">어제: $(if ($ys.Sum.Count) { Format-Sum $ys } else { '-' }) · $($yest.Count)개</div>" }
    $o += '</div>'
    if ($today.Count) {
        $o += '<div class="card"><table class="cmptbl"><thead><tr><th>시각</th><th>아이템</th><th>개수</th><th>대략 값</th><th></th></tr></thead><tbody>'
        foreach ($e in $today) {
            $ix = $script:Loot.IndexOf($e)
            $v = '<span class="sub">값 없음</span>'; if ($e.Amt) { $v = "$(Format-Amt ($e.Amt * [Math]::Max(1, $e.Qty))) $(Esc (Get-CurText $e.Cur))" }
            $rc = @{ unique = 'c-u'; rare = 'c-r'; magic = 'c-m'; gem = 'c-g' }[$e.Rarity]
            $o += "<tr><td>$($e.T.ToString('HH:mm:ss'))</td><td class=""$rc"">$(Esc $e.Name)</td><td>$($e.Qty)</td><td>$v</td><td><a class=""btn"" href=""javascript:go('app://loot/del:$ix')"">빼기</a></td></tr>"
        }
        $o += "</tbody></table><div style=""margin-top:10px""><a class=""btn"" href=""javascript:go('app://loot/cleartoday')"">오늘 기록 모두 지우기</a></div></div>"
    }
    $o + '</div>'
}

# ---- 단축키 (설정에서 바꿀 수 있음)
$KeyDefs = [ordered]@{
    price = @{ Id = 8;  Name = '시세 확인';                 Def = 'F2' }
    map   = @{ Id = 9;  Name = '게임 위 안내 켜기/끄기 (액트·엔드게임 따로 기억)';     Def = 'F3' }
    move  = @{ Id = 5;  Name = '게임 위 창 위치 옮기기 (다시 누르면 고정)'; Def = 'F7' }
    build = @{ Id = 6;  Name = '게임 위 빌드 가이드 켜기/끄기'; Def = 'F6' }
    pop   = @{ Id = 12; Name = '게임 위 시세 창 켜기/끄기';  Def = 'Ctrl+Shift+P' }
    up    = @{ Id = 10; Name = '게임 위 창 밝게';            Def = 'Ctrl+Shift+Up' }
    down  = @{ Id = 11; Name = '게임 위 창 어둡게';          Def = 'Ctrl+Shift+Down' }
    hide  = @{ Id = 7;  Name = '안내·빌드 창 잠깐 숨기기';           Def = 'Ctrl+Shift+M' }
    loot  = @{ Id = 13; Name = '오늘 획득에 기록';           Def = 'F4' }
    scan  = @{ Id = 4;  Name = '지도 콘텐츠 읽기 (지도 안에서 한 번 누르기)'; Def = 'F9' }
}
$KeyVk = [ordered]@{}
for ($i = 1; $i -le 12; $i++) { $KeyVk["F$i"] = 0x6F + $i }
foreach ($c in [char[]]'ABCDEFGHIJKLMNOPQRSTUVWXYZ') { $KeyVk[[string]$c] = [int]$c }
for ($i = 0; $i -le 9; $i++) { $KeyVk["$i"] = 0x30 + $i }
for ($i = 0; $i -le 9; $i++) { $KeyVk["Num$i"] = 0x60 + $i }
foreach ($kv in @(@('Up', 0x26), @('Down', 0x28), @('Left', 0x25), @('Right', 0x27), @('Insert', 0x2D), @('Delete', 0x2E), @('Home', 0x24), @('End', 0x23), @('PageUp', 0x21), @('PageDown', 0x22), @('Pause', 0x13), @('ScrollLock', 0x91))) { $KeyVk[$kv[0]] = $kv[1] }
$KeyMods = @('', 'Ctrl', 'Shift', 'Alt', 'Ctrl+Shift', 'Ctrl+Alt', 'Shift+Alt', 'Ctrl+Shift+Alt')
$hk0 = $script:Cfg['Hotkeys']; if (-not ($hk0 -is [hashtable])) { $kh = @{}; if ($hk0) { foreach ($p in $hk0.PSObject.Properties) { $kh[$p.Name] = [string]$p.Value } }; $script:Cfg['Hotkeys'] = $kh }
function Get-Key([string]$n) { $v = [string]$script:Cfg['Hotkeys'][$n]; if ($v -and (Parse-Key $v)) { $v } else { $KeyDefs[$n].Def } }
# "Ctrl+Shift+Up" → @{ Mods; Vk; Mod; Key }
function Parse-Key([string]$s) {
    $parts = @($s -split '\+' | Where-Object { $_ }); if (-not $parts.Count) { return $null }
    $key = $parts[-1]; if (-not $KeyVk.Contains($key)) { return $null }
    $m = 0; $names = @()
    foreach ($p in $parts[0..($parts.Count - 2)]) { if ($parts.Count -lt 2) { break }; switch ($p) { 'Ctrl' { $m = $m -bor 2 } 'Shift' { $m = $m -bor 4 } 'Alt' { $m = $m -bor 1 } default { return $null } } }
    if ($m -band 2) { $names += 'Ctrl' }; if ($m -band 4) { $names += 'Shift' }; if ($m -band 1) { $names += 'Alt' }
    @{ Mods = (0x4000 -bor $m); Vk = $KeyVk[$key]; Mod = ($names -join '+'); Key = $key }
}
function Key-Label([string]$s) {
    $k = Parse-Key $s; if (-not $k) { return $s }
    $lab = @{ Up = '↑'; Down = '↓'; Left = '←'; Right = '→'; PageUp = 'Page Up'; PageDown = 'Page Down'; ScrollLock = 'Scroll Lock' }[$k.Key]
    if (-not $lab) { if ($k.Key -match '^Num(\d)$') { $lab = "숫자패드 $($Matches[1])" } else { $lab = $k.Key } }
    if ($k.Mod) { "$($k.Mod)+$lab" } else { $lab }
}
function KL([string]$n) { Esc (Key-Label (Get-Key $n)) }
$script:KeyFail = @{}
# 바꾼 단축키를 바로 적용 (전부 풀고 다시 잡음)
function Reset-Hotkeys {
    if (-not $script:Ov) { return }
    if ($script:HelperUp) { $script:KeyFail = @{}; $script:HelperFail = -1; Write-HelperCfg; return }
    foreach ($i in 5..13) { $script:Ov.UnregisterKeyId($i) }
    $script:F2On = $false; $script:OvKeysOn = $false; $script:KeyFail = @{}
    $k = Parse-Key (Get-Key 'hide'); $script:OvKeyOk = $script:Ov.RegisterKeyId(7, $k.Mods, $k.Vk); if (-not $script:OvKeyOk) { $script:KeyFail['hide'] = 1 }
}
function Set-Key([string]$n, [string]$s) {
    $script:KeyMsg = ''
    if (-not $KeyDefs.Contains($n)) { return }
    $k = Parse-Key $s; if (-not $k) { $script:KeyMsg = '그 키는 쓸 수 없어요.'; return }
    if (-not $k.Mod -and $k.Key -match '^[A-Z0-9]$') { $script:KeyMsg = "글자/숫자 키만 단독으로 쓰면 게임 채팅에서 그 글자가 안 써져요. Ctrl, Shift, Alt 중 하나와 같이 골라 주세요."; return }
    $norm = if ($k.Mod) { "$($k.Mod)+$($k.Key)" } else { $k.Key }
    foreach ($o in $KeyDefs.Keys) { if ($o -ne $n -and (Get-Key $o) -eq $norm) { $script:KeyMsg = "$(Key-Label $norm)은(는) 이미 [$($KeyDefs[$o].Name)]에 쓰고 있어요."; return } }
    $script:Cfg['Hotkeys'][$n] = $norm; Save-Cfg; Reset-Hotkeys
    $script:KeyMsg = "[$($KeyDefs[$n].Name)] → $(Key-Label $norm) 로 바꿨어요."
}

# ---- 단축키 도우미 (게임이 관리자 권한일 때만. keyhelper.ps1 참고)
function Write-HelperCfg {
    $l = @("hwnd=$($script:Ov.Handle.ToInt64())")
    foreach ($n in $KeyDefs.Keys) { if ($n -in 'price', 'loot' -and -not $script:Cfg.PriceOn) { continue }; $k = Parse-Key (Get-Key $n); $l += "key=$($KeyDefs[$n].Id),$($k.Mods),$($k.Vk)" }
    $s = $l -join "`r`n"; if ($s -eq $script:HelperText) { return }
    try { [IO.File]::WriteAllText($HelperCfg, $s); $script:HelperText = $s } catch {}
}
function Start-Helper {
    if ($script:HelperRun -or $script:HelperStart) { return }   # 이미 허용 창이 떠 있음
    $script:HelperTried = $true; $script:HelperMsg = ''
    if (-not $script:Ov -or -not (Test-Path -LiteralPath $HelperFile)) { $script:HelperMsg = '단축키 도우미 파일(keyhelper.ps1)을 찾지 못했어요.'; return }
    try {
        if (-not $script:HelperEvt) { $script:HelperEvt = New-Object Threading.EventWaitHandle($false, [Threading.EventResetMode]::AutoReset, "Local\POEEUNE_copy_$PID") }
        $script:HelperText = ''; Write-HelperCfg
        $script:HelperRun = New-Object P2Run('powershell.exe', "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File `"$HelperFile`" -PanelPid $PID -Config `"$HelperCfg`"", 'runas', $form.Handle)
    } catch { $script:HelperRun = $null; $script:HelperMsg = '단축키 도우미를 켜지 못했어요. 다시 눌러 주세요.' }
}
# 상태가 바뀌면 $true
function Step-Helper {
    $was = "$($script:NeedHelper)|$($script:HelperUp)|$($script:HelperMsg)|$([bool]$script:HelperRun)|$([bool]$script:HelperStart)"
    if ($script:HelperRun -and $script:HelperRun.Done) {
        if ($script:HelperRun.Err) { $script:Cfg.KeyHelper = $false; $script:HelperMsg = '허용하지 않아서 단축키를 켜지 못했어요. 다시 눌러서 [예]를 골라 주세요.' } else { $script:HelperStart = Get-Date; $script:Cfg.KeyHelper = $true }
        $script:HelperRun = $null; Save-Cfg
    }
    $script:NeedHelper = $script:GameElev -and -not $script:SelfElev
    if ($script:Ov.Hits[15] -ne $script:HelperBeat) { $script:HelperBeat = $script:Ov.Hits[15]; $script:HelperAt = Get-Date }
    $up = [bool]($script:HelperAt -and ((Get-Date) - $script:HelperAt).TotalSeconds -lt 5)
    if ($up -and -not $script:HelperUp) {
        foreach ($i in 5..13) { $script:Ov.UnregisterKeyId($i) }
        $script:F2On = $false; $script:OvKeysOn = $false; $script:F2Fail = $false; $script:KeyFail = @{}; $script:HelperUp = $true; $script:HelperStart = $null; $script:HelperMsg = ''
    } elseif (-not $up -and $script:HelperUp) { $script:HelperUp = $false; Reset-Hotkeys }
    if ($script:HelperStart -and ((Get-Date) - $script:HelperStart).TotalSeconds -gt 20) { $script:HelperStart = $null; $script:HelperMsg = '단축키 도우미가 켜지지 않았어요. 다시 눌러 주세요.' }
    if ($script:HelperUp) {
        Write-HelperCfg
        if ($script:Ov.Hits[14] -ne $script:HelperFail) { $script:HelperFail = $script:Ov.Hits[14]; $script:KeyFail = @{}; foreach ($n in $KeyDefs.Keys) { if ($script:Ov.FailMask -band (1 -shl $KeyDefs[$n].Id)) { $script:KeyFail[$n] = 1 } }; $script:F2Fail = $script:KeyFail.ContainsKey('price') }
    } elseif ($script:NeedHelper -and $script:Cfg.KeyHelper -and -not $script:HelperTried) { Start-Helper }
    $was -ne "$($script:NeedHelper)|$($script:HelperUp)|$($script:HelperMsg)|$([bool]$script:HelperRun)|$([bool]$script:HelperStart)"
}
function Render-HelperBar {
    if (-not $script:Ov -and $script:OvErr) { return "<div class=""helpbar""><b>게임 위 안내 창과 단축키를 켜지 못했어요.</b> 프로그램을 껐다 켜도 그대로면 이 글을 알려 주세요: $(Esc $script:OvErr.Substring(0, [Math]::Min(160, $script:OvErr.Length)))</div>" }
    if (-not $script:NeedHelper -or $script:HelperUp) { return '' }
    $b = '<a class="btn big" href="javascript:go(''app://helper'')">단축키 켜기</a>'; if ($script:HelperStart) { $b = '<b>켜는 중…</b>' }
    if ($script:HelperRun) { return '<div class="helpbar"><b>단축키를 켜는 중이에요.</b> 윈도우 허용 창에서 <b>[예]</b>를 눌러 주세요. 창이 안 보이면 <b>작업 표시줄에서 깜빡이는 방패 그림</b>을 눌러 주세요. 다른 기능은 지금 바로 쓸 수 있어요.</div>' }
    $m = ''; if ($script:HelperMsg) { $m = "<div class=""hm"">$(Esc $script:HelperMsg)</div>" }
    "<div class=""helpbar"">$b<b>지금은 게임 안에서 단축키가 안 먹어요.</b> 게임이 관리자 권한으로 켜져 있어서 윈도우가 막고 있어요. 버튼을 누르고 윈도우 창이 뜨면 <b>[예]</b>를 눌러 주세요.$m</div>"
}

# ---- 클립보드 지켜보기 (150ms마다)
# 시세 키: 게임 창이 앞에 있을 때만 단축키로 잡음 (다른 프로그램에서는 그 키가 원래대로 동작)
function Update-F2Key {
    if (-not $script:Ov) { return }
    if (((Get-Date) - $script:GamePidsAt).TotalSeconds -gt 3) { $script:GamePidsAt = Get-Date; $script:GamePids = @(Get-Process -Name 'PathOfExile*' -ErrorAction SilentlyContinue | ForEach-Object { [uint32]$_.Id }); $script:GameElev = [bool]@($script:GamePids | Where-Object { [P2Adm]::IsElevated($_) }).Count }
    if (Step-Helper) { $script:HelperChanged = $true }
    if ($script:HelperUp) { return }
    $game = $script:GamePids.Count -gt 0 -and ($script:GamePids -contains [P2Clip]::ForegroundPid())
    if ($env:PANEL_F2TEST -or $env:PANEL_KEYTEST -or $env:PANEL_SETTEST) { $game = $true }
    $want = [bool]$script:Cfg.PriceOn -and $game
    if ($want -and -not $script:F2On) {
        $k = Parse-Key (Get-Key 'price'); $script:F2On = $script:Ov.RegisterKeyId(8, $k.Mods, $k.Vk); $script:F2Fail = -not $script:F2On; if ($script:F2Fail) { $script:KeyFail['price'] = 1 } else { $script:KeyFail.Remove('price') }
        $k = Parse-Key (Get-Key 'loot'); if ($script:Ov.RegisterKeyId(13, $k.Mods, $k.Vk)) { $script:KeyFail.Remove('loot') } else { $script:KeyFail['loot'] = 1 }
    }
    elseif (-not $want -and $script:F2On) { $script:Ov.UnregisterKeyId(8); $script:Ov.UnregisterKeyId(13); $script:F2On = $false }
    # 게임 위 안내: F3 켜기/끄기, Ctrl+Shift+↑/↓ 밝기 (게임 화면이 앞에 있을 때만)
    if ($game -and -not $script:OvKeysOn) {
        $allOk = $true
        foreach ($n in 'map', 'up', 'down', 'pop', 'build', 'move', 'scan') { $k = Parse-Key (Get-Key $n); if ($script:Ov.RegisterKeyId($KeyDefs[$n].Id, $k.Mods, $k.Vk)) { $script:KeyFail.Remove($n) } else { $script:KeyFail[$n] = 1; $allOk = $false } }
        $script:OvKeysOn = $true; $script:OvKeysFail = -not $allOk
    } elseif (-not $game -and $script:OvKeysOn) { foreach ($i in 4, 5, 6, 9, 10, 11, 12) { $script:Ov.UnregisterKeyId($i) }; $script:OvKeysOn = $false }
}
$script:OvKeysOn = $false; $script:OvKeysFail = $false; $script:OvKeyHits = @(0, 0, 0, 0, 0, 0)
function Poll-OvKeys {
    if (-not $script:Ov) { return }
    $h = $script:Ov.Hits
    if ($h[4] -ne $script:ScanHits) { $script:ScanHits = $h[4]; Invoke-MapScan; Update-Overlay -Force; Update-View }
    if ($h[5] -ne $script:OvKeyHits[5]) { $script:OvKeyHits[5] = $h[5]; Set-MoveMode (-not $script:MoveMode); Update-View }
    Step-Move
    if ($h[6] -ne $script:OvKeyHits[4]) { $script:OvKeyHits[4] = $h[6]; $script:Cfg.BOverlay = -not $script:Cfg.BOverlay; $script:OvHidden = $false; Save-Cfg; Update-Overlay -Force; Update-View }
    if ($h[9] -ne $script:OvKeyHits[0]) { $script:OvKeyHits[0] = $h[9]; $ok = Get-OvK 'Overlay'; $script:Cfg[$ok] = -not $script:Cfg[$ok]; $script:OvHidden = $false; $script:OvToast = $(if ($script:Cfg[$ok]) { '안내 켜짐' } else { '' }); $script:OvToastAt = Get-Date; Save-Cfg; Update-Overlay -Force; Update-View }
    if ($h[12] -ne $script:OvKeyHits[3]) { $script:OvKeyHits[3] = $h[12]; $script:Cfg.PricePopup = -not $script:Cfg.PricePopup; if (-not $script:Cfg.PricePopup -and $script:PcOv) { $script:PcOv.Hide() } elseif ($script:PC) { Show-PricePopup }; Save-Cfg; Update-View }
    $d = 0
    if ($h[10] -ne $script:OvKeyHits[1]) { $script:OvKeyHits[1] = $h[10]; $d = 0.1 }
    if ($h[11] -ne $script:OvKeyHits[2]) { $script:OvKeyHits[2] = $h[11]; $d = -0.1 }
    if ($d) {
        $script:Cfg.OvAlpha = [Math]::Round([Math]::Max(0.2, [Math]::Min(1.0, [double]$script:Cfg.OvAlpha + $d)), 1)
        $ok = Get-OvK 'Overlay'; if (-not $script:Cfg[$ok] -and -not $script:Cfg.BOverlay) { $script:Cfg[$ok] = $true }; $script:OvHidden = $false
        Save-Cfg; Update-Overlay -Force; Update-View
        if ($script:PcOv -and $script:PcOv.Visible -and $script:PC) { Show-PricePopup }
    }
}
function Get-OvAlphaByte { [byte][Math]::Round([Math]::Max(0.2, [Math]::Min(1.0, [double]$script:Cfg.OvAlpha)) * 255) }
function On-F2 {
    $script:ClipBefore = $null; $script:ClipBeforeKind = 'empty'
    try {
        if ([Windows.Forms.Clipboard]::ContainsText()) { $script:ClipBefore = [Windows.Forms.Clipboard]::GetText(); $script:ClipBeforeKind = 'text' }
        elseif (@([Windows.Forms.Clipboard]::GetDataObject().GetFormats()).Count) { $script:ClipBeforeKind = 'other' }
    } catch { $script:ClipBeforeKind = 'other' }
    $script:F2At = Get-Date
    if ($env:PANEL_F2TEST) { [Windows.Forms.Clipboard]::SetText([IO.File]::ReadAllText($env:PANEL_F2TEST, [Text.Encoding]::UTF8)) }
    elseif ($script:HelperUp) { [void]$script:HelperEvt.Set() }
    else { [P2Clip]::CopyKey() }
}
# F2로 복사한 아이템 글을 읽은 뒤 클립보드를 원래대로 (글이었으면 그 글, 비어 있었으면 비움, 그림 등은 건드리지 않음)
function Restore-Clip {
    try {
        if ($script:ClipBeforeKind -eq 'text' -and $script:ClipBefore) { [Windows.Forms.Clipboard]::SetText($script:ClipBefore) }
        elseif ($script:ClipBeforeKind -eq 'empty' -or ($script:ClipBeforeKind -eq 'text' -and -not $script:ClipBefore)) { [Windows.Forms.Clipboard]::Clear() }
    } catch {}
    $script:ClipSeq = [P2Clip]::GetClipboardSequenceNumber(); $script:F2At = $null; $script:ClipBefore = $null
}
function Poll-Price {
    $changed = $false
    try { Update-F2Key } catch {}
    if ($script:HelperChanged) { $script:HelperChanged = $false; $changed = $true; $script:HelperRedraw = $true }
    if ($script:Ov -and $script:Ov.PriceHits -ne $script:F2Hits) { $script:F2Hits = $script:Ov.PriceHits; $script:LootNext = $null; try { On-F2 } catch {} }
    if ($script:Ov -and $script:Ov.Hits[13] -ne $script:LootHits) { $script:LootHits = $script:Ov.Hits[13]; $script:LootNext = Get-Date; try { On-F2 } catch {} }
    if ($script:Cfg.PriceOn) {
        $seq = [P2Clip]::GetClipboardSequenceNumber()
        if ($seq -ne $script:ClipSeq) {
            $txt = ''; $read = $false
            try { if ([Windows.Forms.Clipboard]::ContainsText()) { $txt = [Windows.Forms.Clipboard]::GetText() }; $read = $true } catch {}
            if ($read) {
                $script:ClipSeq = $seq
                if ($txt -and $txt.Length -lt 20000 -and $txt -match '^(아이템 종류|Item Class):') {
                    $fromF2 = [bool]$script:F2At
                    if (Start-PriceCheck $txt) { $changed = $true }
                    if ($fromF2) { Restore-Clip }
                }
            }
        }
        # 빈 곳에서 누르면 떠 있던 창을 닫음 (복사된 아이템이 없음)
        if ($script:F2At -and $script:PcOv -and $script:PcOv.Visible -and $script:PcShown -and $script:PcShown.Stage -in 'done', 'error' -and ((Get-Date) - $script:F2At).TotalSeconds -gt 0.5) { Hide-PricePopup; $script:F2Closed = $script:F2At }
        if ($script:F2At -and ((Get-Date) - $script:F2At).TotalSeconds -gt 1.2) {
            $closed = ($script:F2Closed -eq $script:F2At); $script:F2At = $null; $script:ClipBefore = $null; $script:LootNext = $null
            if (-not $closed) { Show-PricePopup ([pscustomobject]@{ Item = [pscustomobject]@{ Name = '아이템을 읽지 못했어요'; Base = ''; Rarity = '' }; Msg = "아이템 위에 마우스를 올리고 $(Key-Label (Get-Key 'price'))를 눌러 주세요"; Stage = 'error'; Srv = (Get-TradeServer); League = (Get-TradeLeague); Result = $null; Started = (Get-Date) }) }
        }
    }
    if ($script:PC) {
        $before = "$($script:PC.Stage)|$($script:PC.Msg)"
        [void](Step-PriceCheck)
        if ("$($script:PC.Stage)|$($script:PC.Msg)" -ne $before) { $changed = $true; Show-PricePopup }
    }
    if ($script:PC -and $script:PC.Stage -notin 'done', 'error') { $script:PcOvUntil = (Get-Date).AddSeconds(12) }
    if ($script:PcOv -and $script:PcOv.Visible) {
        if ((Get-Date) -gt $script:PcOvUntil -or (Test-PopupLeft)) { Hide-PricePopup }
        elseif (((Get-Date) - $script:PcCoolAt).TotalMilliseconds -gt 500) { $script:PcCoolAt = Get-Date; if ((Get-CoolText) -ne $script:PcCool) { Show-PricePopup $script:PcShown -Keep } }
    }
    $changed
}

# ---- 게임 위 작은 시세 창 (마우스 옆)
# 줄 목록: T 왼쪽 글 · R 오른쪽 글 · F 글꼴(t 제목, p 큰 값, b 굵게, s 작게) · C/D 왼쪽/오른쪽 색 · G 위 간격 · Line 줄 긋기
function Get-PopupRows($pc) {
    $green = '110,215,145'; $gray = '200,205,215'; $dim = '176,160,138'; $white = '239,231,218'; $red = '255,140,130'; $yel = '250,204,21'
    $it = $pc.Item; $r = $pc.Result; $rows = New-Object Collections.ArrayList
    $title = $it.Name; if ($it.Base -and $it.Base -ne $it.Name -and -not $it.Name.Contains([string]$it.Base)) { $title += " · $($it.Base)" }
    $tc = @{ unique = '232,162,77'; rare = '242,208,75'; magic = '143,180,255'; gem = '94,200,180' }[[string]$it.Rarity]; if (-not $tc) { $tc = '220,224,230' }
    [void]$rows.Add(@{ T = $title; F = 't'; C = $tc })
    $pcol = $gray; if ($pc.Stage -eq 'error') { $pcol = $red } elseif ($r -and $r.Amt) { $pcol = $green }
    [void]$rows.Add(@{ T = $pc.Msg; F = 'p'; C = $pcol; G = 3 })
    if ($pc.Quest) { foreach ($q in $pc.Quest) { [void]$rows.Add(@{ T = $q[0]; F = $q[1]; C = @{ w = $white; g = $green; d = $dim }[$q[2]]; G = 4 }) } }
    if ($pc.Cooling) {
        $w = ((Get-TradeReady $pc.Kind) - (Get-Date)).TotalSeconds
        [void]$rows.Add(@{ T = "$(Format-Wait ([Math]::Max(1, $w))) 뒤 자동으로 찾아요"; F = 'b'; C = $yel; G = 2 })
        [void]$rows.Add(@{ T = '다시 누르지 않아도 돼요 (거래소가 횟수를 제한해요)'; F = 's'; C = $dim; G = 2 })
        return , $rows
    }
    if ($r) {
        if ($r.Amt) {
            $sub = ''; if ($r.Cur -ne 'exalted' -and $r.Ex) { $sub = "≈ $(Format-Amt $r.Ex) $(Get-CurText 'exalted')" }
            if (-not $r.Model -and $r.Src -eq 'trade' -and $r.Kind -ne 'exchange' -and $r.Prices.Count -ge 3 -and -not ($r.MinCur -eq $r.Cur -and $r.Min -eq $r.Amt)) { $q = "빨리 팔려면 $(Format-Amt $r.Min) $(Get-CurText $(if ($r.MinCur) { $r.MinCur } else { $r.Cur }))"; if ($sub) { $sub += "  ·  $q" } else { $sub = $q } }
            if ($sub) { [void]$rows.Add(@{ T = $sub; F = 'b'; C = $white; G = 1 }) }
            if ($r.Lo -and $r.Hi -and $r.Conf) { $cc = @{ '높음' = $green; '보통' = $yel; '낮음' = $red }[[string]$r.Conf]; [void]$rows.Add(@{ T = $(if ($r.Model) { "매물 비교 $((Format-ExText $r.CompEx) -join ' ') · 옵션 계산 $((Format-ExText $r.ModelEx) -join ' ')" } else { "매물: 가장 싼 $(Format-Amt $r.Lo.Amt) $(Get-CurText $r.Lo.Cur) · 보통 $(Format-Amt $r.Hi.Amt) $(Get-CurText $r.Hi.Cur)" }); R = "신뢰도: $($r.Conf)"; F = 'b'; C = $white; D = $cc; G = 2 }) }
        }
        if ($r.Note) { [void]$rows.Add(@{ T = $r.Note; F = 'b'; C = $yel; G = 2 }) }
        if ($r.Why) { [void]$rows.Add(@{ T = "근거: $($r.Why)"; F = 's'; C = $gray; G = 5 }) }
        if ($pc.Plan -and $pc.Plan.Words -and $r.Amt) { [void]$rows.Add(@{ T = "찾은 조건: $($pc.Plan.Words)"; F = 's'; C = $dim; G = 1 }) }
        if ($r.Ref) {
            $x = $r.Ref; $ago = Format-Ago $x.At; if ($ago) { $ago = " ($ago 올림)" }
            [void]$rows.Add(@{ Line = $true; G = 7 })
            [void]$rows.Add(@{ T = "확인한 아이템"; R = "$(Format-Amt $x.Amt) $(Get-CurText $x.Cur)에 파는 매물"; F = 'b'; C = $white; D = $green; G = 6 })
            [void]$rows.Add(@{ T = ''; R = "$($x.Base)$ago"; F = 's'; C = $dim; D = $dim; G = 0 })
            $n = 0; foreach ($c in $r.Cmp.Rows) { $n++; if ($n -gt 9) { break }; [void]$rows.Add(@{ T = $c.Mine; R = $c.His; F = 's'; C = $white; D = @($red, $yel, $green)[$c.Ok]; G = 2 }) }
            if ($r.Cmp.More.Count) { [void]$rows.Add(@{ T = "매물에만 있음: $((@($r.Cmp.More | Select-Object -First 3) -join ', '))"; F = 's'; C = $dim; G = 3 }) }
            $ot = @($r.Prices | Where-Object { $_ -ne $x })
            if ($ot.Count) {
                [void]$rows.Add(@{ Line = $true; G = 7 })
                [void]$rows.Add(@{ T = '다른 매물'; R = $(if ($r.Cmp.N) { '옵션 겹침' } else { '' }); F = 'b'; C = $white; D = $dim; G = 5 })
                foreach ($g in @($ot | Group-Object { "$(Format-Amt $_.Amt) $(Get-CurText $_.Cur)" } | Select-Object -First 5)) {
                    $sm = @($g.Group | ForEach-Object { $_.Same } | Sort-Object); $t = ''; if ($r.Cmp.N) { $t = "$($sm[-1])/$($r.Cmp.N)개"; if ($sm[0] -ne $sm[-1]) { $t = "$($sm[0])~$($sm[-1])/$($r.Cmp.N)개" } }
                    $cnt = ''; if ($g.Count -gt 1) { $cnt = "  ×$($g.Count)" }
                    [void]$rows.Add(@{ T = "$($g.Name)$cnt"; R = $t; F = 's'; C = $gray; D = $gray; G = 2 })
                }
            }
            [void]$rows.Add(@{ T = '팔려고 올려놓은 값이에요. 실제로 팔린 값은 거래소가 안 알려줘요.'; F = 's'; C = $dim; G = 6 })
        }
    }
    if ($pc.Stage -in 'done', 'error') {
        [void]$rows.Add(@{ T = "끄기: 마우스를 옮기거나 $(Key-Label (Get-Key 'price')) 한 번 더"; F = 'b'; C = $white; G = 6 })
        [void]$rows.Add(@{ Line = $true; G = 6 })
        $cool = Get-CoolText; $mm = ''; if ($pc.Memo) { $mm = "$(Format-Ago $pc.DoneAt) 결과" }
        [void]$rows.Add(@{ T = $cool; R = $mm; F = 's'; C = $(if ($cool -match '바로') { $green } else { $yel }); D = $dim; G = 5 })
    }
    , $rows
}
function Draw-PriceBitmap($pc) {
    $rows = Get-PopupRows $pc
    $W = 340; if ($pc.Result -and $pc.Result.Ref) { $W = 430 }; $pad = 13; $in = $W - 2 * $pad
    $fonts = @{ t = (New-Object Drawing.Font('Malgun Gothic', 10.5, [Drawing.FontStyle]::Bold)); p = (New-Object Drawing.Font('Malgun Gothic', 15, [Drawing.FontStyle]::Bold)); b = (New-Object Drawing.Font('Malgun Gothic', 10, [Drawing.FontStyle]::Bold)); s = (New-Object Drawing.Font('Malgun Gothic', 9.5)) }
    $brush = { param($c) $a = $c -split ','; New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(255, [int]$a[0], [int]$a[1], [int]$a[2])) }
    $tmp = New-Object Drawing.Bitmap(4, 4); $tg = [Drawing.Graphics]::FromImage($tmp); $y = [double]$pad
    foreach ($q in $rows) {
        $y += [double]$q.G; $q.Y = $y
        if ($q.Line) { $y += 1; continue }
        $q.RW = 0; if ($q.R) { $q.RW = [Math]::Min($in * 0.62, $tg.MeasureString($q.R, $fonts[$q.F]).Width + 2) }
        $q.LW = $in; if ($q.RW) { $q.LW = $in - $q.RW - 8 }
        $h1 = 0; if ($q.T) { $h1 = $tg.MeasureString($q.T, $fonts[$q.F], [int]$q.LW).Height }; $h2 = 0; if ($q.R) { $h2 = $tg.MeasureString($q.R, $fonts[$q.F], [int][Math]::Ceiling($q.RW)).Height }
        $q.H = [Math]::Max($h1, $h2); $y += $q.H
    }
    $tg.Dispose(); $tmp.Dispose()
    $H = [int][Math]::Ceiling($y + $pad)
    $bmp = New-Object Drawing.Bitmap($W, $H, [Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [Drawing.Graphics]::FromImage($bmp); $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = [Drawing.Text.TextRenderingHint]::AntiAliasGridFit; $g.Clear([Drawing.Color]::Transparent)
    $rr = New-Object Drawing.Drawing2D.GraphicsPath; $rad = 10; $rw = $W - 1; $rh = $H - 1
    $rr.AddArc(0, 0, 2 * $rad, 2 * $rad, 180, 90); $rr.AddArc($rw - 2 * $rad, 0, 2 * $rad, 2 * $rad, 270, 90); $rr.AddArc($rw - 2 * $rad, $rh - 2 * $rad, 2 * $rad, 2 * $rad, 0, 90); $rr.AddArc(0, $rh - 2 * $rad, 2 * $rad, 2 * $rad, 90, 90); $rr.CloseFigure()
    $bg = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(242, 24, 19, 14)); $g.FillPath($bg, $rr); $bg.Dispose()
    $pen = New-Object Drawing.Pen([Drawing.Color]::FromArgb(255, 150, 105, 50), 1); $g.DrawPath($pen, $rr); $pen.Dispose(); $rr.Dispose()
    $lp = New-Object Drawing.Pen([Drawing.Color]::FromArgb(255, 70, 58, 44), 1); $far = New-Object Drawing.StringFormat; $far.Alignment = [Drawing.StringAlignment]::Far
    foreach ($q in $rows) {
        if ($q.Line) { $g.DrawLine($lp, [single]$pad, [single]$q.Y, [single]($W - $pad), [single]$q.Y); continue }
        if ($q.T) { $b = & $brush $q.C; $g.DrawString($q.T, $fonts[$q.F], $b, (New-Object Drawing.RectangleF([single]$pad, [single]$q.Y, [single]$q.LW, [single]($q.H + 2)))); $b.Dispose() }
        if ($q.R) { $b = & $brush $q.D; $g.DrawString($q.R, $fonts[$q.F], $b, (New-Object Drawing.RectangleF([single]($W - $pad - $q.RW), [single]$q.Y, [single]$q.RW, [single]($q.H + 2))), $far); $b.Dispose() }
    }
    $far.Dispose(); $lp.Dispose(); foreach ($f in $fonts.Values) { $f.Dispose() }; $g.Dispose()
    $bmp
}
function Hide-PricePopup { if ($script:PcOv) { $script:PcOv.Hide() }; $script:PcOvUntil = (Get-Date).AddSeconds(-1) }
# 결과가 나온 뒤 마우스를 아이템에서 옮기면 닫음 (잠깐은 남겨서 읽을 수 있게)
function Test-PopupLeft {
    if (-not $script:PcShown -or $script:PcShown.Stage -notin 'done', 'error' -or -not $script:PcDoneCur) { return $false }
    if (((Get-Date) - $script:PcDoneAt).TotalSeconds -lt 1.5) { return $false }
    $c = [Windows.Forms.Cursor]::Position; $dx = $c.X - $script:PcDoneCur.X; $dy = $c.Y - $script:PcDoneCur.Y
    ($dx * $dx + $dy * $dy) -gt 90 * 90
}
# 퀘스트 아이템이 어디에 쓰이는지: 영구 보상 순서 목록에서 이 아이템 이름이 나오는 곳을 찾음
function Plain-Rich([string]$t) { ($t -replace '\{@\w+\.([^}]*)\}', '$1') -replace '[{}]', '' }
function Get-QuestUse([string]$name) {
    $n = ($name -replace '\s+', ' ').Trim()
    foreach ($r in @($script:Rewards)) {
        $st = @($r.Steps); $at = -1
        for ($i = 0; $i -lt $st.Count; $i++) { if ((Plain-Rich $st[$i].T).Contains($n)) { $at = $i; break } }
        if ($at -lt 0 -and -not (Plain-Rich $r.T).Contains($n)) { continue }
        $rows = @()
        $from = [Math]::Max(0, $at + 1); if ($at -lt 0 -or $from -ge $st.Count) { $from = [Math]::Max(0, $at) }
        if ($st.Count) { for ($i = $from; $i -lt $st.Count; $i++) { $rows += , @("▶ $($st[$i].Where): $(Plain-Rich $st[$i].T)", 'b', 'w') } } else { $rows += , @("▶ $($r.Where): $(Plain-Rich $r.T)", 'b', 'w') }
        foreach ($p in @((Plain-Rich $r.R) -split ' / ')) { $rows += , @("보상: $($p.Trim())", 'b', 'g') }
        $rows += , @('거래소에서는 사고팔 수 없어요. 버리지 마세요.', 's', 'd')
        return @{ Msg = "$($r.Act)막 퀘스트 아이템"; Rows = $rows }
    }
    @{ Msg = '퀘스트 아이템'; Rows = @(, @('거래소에서는 사고팔 수 없어요. 어디에 쓰는지는 POEEUNE 목록에 아직 없어요.', 's', 'd')) }
}
function Show-PricePopup($pcShow, [switch]$Keep) {
    if (-not $pcShow) { $pcShow = $script:PC }
    if (-not $pcShow) { return }
    if (-not $script:Cfg.PricePopup) {
        # 시세 창을 꺼 둔 채 시세 키를 누르면 아무 반응이 없어 고장처럼 보임 → 한 번만 꺼져 있다고 알려 줌
        if ($script:F2At -and $script:PcOffHint -ne $script:F2At) {
            $script:PcOffHint = $script:F2At
            $hint = [pscustomobject]@{ Item = [pscustomobject]@{ Name = '게임 위 시세 창이 꺼져 있어요'; Base = ''; Rarity = '' }; Msg = "$(Key-Label (Get-Key 'pop'))를 누르면 다시 켜져요 (시세는 패널 시세 탭에도 나와요)"; Stage = 'error'; Srv = (Get-TradeServer); League = (Get-TradeLeague); Result = $null; Started = (Get-Date) }
            $script:Cfg.PricePopup = $true; try { Show-PricePopup $hint } finally { $script:Cfg.PricePopup = $false }
        }
        return
    }
    try {
        if (-not $script:PcOv) { if (-not ('P2Overlay' -as [type])) { return }; $script:PcOv = New-Object P2Overlay; [void]$script:PcOv.Handle }
        $bmp = Draw-PriceBitmap $pcShow
        $new = -not ($script:PcPos -and $pcShow.Started -eq $script:PcPosAt)
        if ($new) { $script:PcCur = [Windows.Forms.Cursor]::Position; $script:PcPosAt = $pcShow.Started }
        # 창 크기가 바뀌어도 마우스를 누른 자리를 기준으로 놓음 (아이템 설명을 가리지 않게 왼쪽)
        $cur = $script:PcCur; $scr = [Windows.Forms.Screen]::FromPoint($cur).Bounds
        $x = $cur.X - $bmp.Width - 28; if ($x -lt $scr.Left + 4) { $x = $cur.X + 28 }
        $y = $cur.Y - [int]($bmp.Height / 2); $y = [Math]::Max($scr.Top + 4, [Math]::Min($y, $scr.Bottom - $bmp.Height - 4))
        $script:PcPos = New-Object Drawing.Point($x, $y)
        if (-not $script:PcOv.Visible) { $script:PcOv.Show() }
        $script:PcOv.SetBitmap($bmp, (Get-OvAlphaByte), $x, $y); $bmp.Dispose()
        $script:PcShown = $pcShow; $script:PcCool = Get-CoolText
        if (-not $Keep) {
            $sec = 8; if (($pcShow.Result -and $pcShow.Result.Ref) -or $pcShow.Kind -eq 'quest') { $sec = 15 }; $script:PcOvUntil = (Get-Date).AddSeconds($sec)
            $script:PcDoneAt = Get-Date; $script:PcDoneCur = [Windows.Forms.Cursor]::Position
        }
    } catch {}
}

# ---- 패널 [시세 확인] 탭
# ---------------------------------------------------------------- 설정 (톱니바퀴)
function Render-Settings {
    $o = '<div class="col setv"><div class="card"><div class="sett">⚙ 설정 <span>단축키</span></div>'
    $o += "<div class=""setsub"">게임 창이 앞에 있을 때만 동작해요. 다른 프로그램을 쓸 때는 그 키가 원래대로 동작해요. (<b>안내·빌드 창 잠깐 숨기기</b>만 항상 동작)</div>"
    if ($script:KeyMsg) { $cls = 'setmsg'; if ($script:KeyMsg -notmatch '바꿨어요|돌렸어요') { $cls += ' bad' }; $o += "<div class=""$cls"">$(Esc $script:KeyMsg)</div>" }
    foreach ($n in $KeyDefs.Keys) {
        $k = Parse-Key (Get-Key $n)
        $mo = ''; foreach ($m in $KeyMods) { $sel = ''; if ($m -eq $k.Mod) { $sel = ' selected' }; $lab = '(없음)'; if ($m) { $lab = $m }; $mo += "<option value=""$m""$sel>$lab</option>" }
        $ko = ''; foreach ($kk in $KeyVk.Keys) { $sel = ''; if ($kk -eq $k.Key) { $sel = ' selected' }; $ko += "<option value=""$kk""$sel>$(Esc (Key-Label $kk))</option>" }
        $js = "go('app://key/set:$($n):'+(document.getElementById('m_$n').value?document.getElementById('m_$n').value+'+':'')+document.getElementById('k_$n').value)"
        $def = ''; if ((Get-Key $n) -ne $KeyDefs[$n].Def) { $def = "<a class=""btn kdef"" href=""javascript:go('app://key/def:$n')"">기본값 $(Esc (Key-Label $KeyDefs[$n].Def))</a>" }
        $fail = ''; if ($script:KeyFail.ContainsKey($n)) { $fail = '<div class="kfail">다른 프로그램이 이 키를 쓰고 있어서 못 잡았어요. 다른 키로 바꿔 주세요.</div>' }
        $o += "<div class=""keyrow""><div class=""kn"">$($KeyDefs[$n].Name)</div><div class=""kchip"">$(KL $n)</div>" +
              "<select class=""ks"" id=""m_$n"" onchange=""$js"">$mo</select><span class=""kplus"">+</span><select class=""ks"" id=""k_$n"" onchange=""$js"">$ko</select>$def$fail</div>"
    }
    $back = 'act'; if ($script:PrevTab) { $back = $script:PrevTab }
    $o += "<div class=""setbtns""><a class=""btn big"" href=""javascript:go('app://tab/$back')"">◀ 돌아가기</a><a class=""btn big"" href=""javascript:go('app://key/reset')"">모두 기본값으로</a></div></div></div>"
    $o
}

function Render-Price {
    $srv = Get-TradeServer; $auto = -not $script:Cfg.TradeServer -or $script:Cfg.TradeServer -eq 'auto'
    $o = '<div class="col pricev" id="cp">'
    $onC = 'btn'; $onT = '시세 확인 켜기'; if ($script:Cfg.PriceOn) { $onC = 'btn on'; $onT = '시세 확인 켜짐' }
    $ppC = 'btn'; $ppT = '게임 위 시세 창 켜짐'; if (-not $script:Cfg.PricePopup) { $ppT = '게임 위 시세 창 켜기' } else { $ppC = 'btn on' }
    $o += "<div class=""card""><div class=""zh"">시세 확인 <span class=""keyhint"">게임에서 아이템 위에 마우스 → <b>$(KL 'price')</b></span>$(Help-Btn 'price')</div>"
    $o += Help-Box 'price' ('<ul><li>게임에서 아이템 위에 마우스를 올리고 <b>' + (KL 'price') + '</b> → 마우스 옆에 대략적인 값이 떠요. 장착한 아이템, 보관함 아이템 모두 돼요. Ctrl+C로 직접 복사해도 돼요.</li>' +
        '<li><b>값을 정하는 방법</b>: 아이템 옵션 중 <b>값을 올리는 핵심 옵션</b>만 골라(최대 4개) 그 옵션이 비슷한 매물을 찾고, 싼 쪽 20개를 모아 그중 싼 쪽 1/4 값을 보여 줘요 (부르는 값은 높게 걸린 게 많아서). 즉시 구매 매물과 직접 거래 매물을 모두 봐요. 아이템 희귀도·정확도처럼 값에 영향이 적은 옵션은 빼요. 무기는 초당 피해도 맞춰요.</li><li><b>핵심 옵션 판단</b>: 실제 거래소 매물로 "이 옵션이 있으면 값이 얼마나 오르나"를 배운 표(POE2WAY 옵션 모델, 이전 버전 매물 기준)를 쓰고, 표에 없으면 기본 규칙과 옵션 등급을 봐요. 매물이 적으면 핵심 옵션 수치를 낮추고, 그래도 적으면 가장 덜 중요한 핵심 옵션을 빼고 다시 찾아요.</li><li><b>매물·신뢰도</b>: 비교한 매물 중 가장 싼 값과 보통(가운데) 값이에요. 타락한 고유는 타락 매물이 거의 없으면 타락 안 된 것까지 넣어 비교해요. 매물이 많고 값이 고르면 높음, 적거나 들쭉날쭉하면 낮음이에요.</li><li>팔려고 <b>올려놓은 값</b>이에요. 실제로 팔린 값은 거래소가 알려 주지 않아요.</li><li><b>창 끄기</b>: 값이 나온 뒤 마우스를 옮기면 닫혀요. ' + (KL 'price') + '를 한 번 더 눌러도 바로 닫혀요.</li>' +
        '<li>' + (KL 'price') + '는 게임 창이 앞에 있을 때만 이 프로그램이 써요. 누르면 게임의 아이템 복사(Ctrl+C)를 한 번 대신 눌러 주고, 클립보드는 원래 내용으로 돌려놔요.</li>' +
        '<li>거래소 공개 검색만 써요 (로그인 정보 안 씀). 거래소가 <b>10초에 5번, 1분에 15번, 5분에 30번</b>까지만 찾게 해 줘요. 넘으면 남은 시간이 나오고, 시간이 되면 자동으로 찾아요. 방금 확인한 아이템과 화폐는 횟수를 쓰지 않아요.</li><li>화폐 시세는 poe.ninja에서 30분마다 받아와요.</li>' +
        '<li>카카오와 국제 거래소는 매물이 같아요. 서버는 아이템 이름 언어와 [거래소에서 보기] 주소만 달라져요.</li>' +
        '<li>리그를 <b>자동</b>으로 두면 새 시즌 리그가 열리는 대로 그 리그 시세로 바뀌어요.</li>' +
        '<li>게임 안 단축키 (오른쪽 위 ⚙ 설정에서 바꿀 수 있어요): <b>' + (KL 'price') + '</b> 시세 · <b>' + (KL 'pop') + '</b> 시세 창 켜기/끄기 · <b>' + (KL 'up') + ' / ' + (KL 'down') + '</b> 밝기 (게임 위 창 모두)</li></ul>')
    $o += "<div class=""cmprow""><a class=""$onC"" href=""javascript:go('app://price/toggle')"">$onT</a><a class=""$ppC"" href=""javascript:go('app://price/popup')"">$ppT</a>"
    $o += '<span class="sub" style="margin-left:10px">거래소</span><select class="zsel" onchange="go(''app://price/srv:''+this.value)">'
    foreach ($op in @(@('auto', "자동 (카카오 클라이언트면 카카오) → 지금: $(Get-ServerName $srv)"), @('kakao', '카카오 (poe.kakaogames.com)'), @('intl', '국제 (pathofexile.com)'))) { $sel = ''; if (($auto -and $op[0] -eq 'auto') -or (-not $auto -and $script:Cfg.TradeServer -eq $op[0])) { $sel = ' selected' }; $o += "<option value=""$($op[0])""$sel>$(Esc $op[1])</option>" }
    $o += '</select><span class="sub" style="margin-left:10px">리그</span><select class="zsel" onchange="if(this.value==''__custom''){var v=prompt(''리그 이름 (거래소 주소에 나오는 이름)'','''');if(v)go(''app://price/league:''+encodeURIComponent(v))}else go(''app://price/league:''+encodeURIComponent(this.value))">'
    $lg = Get-TradeLeague; $lgAuto = (-not $script:Cfg.TradeLeague -or $script:Cfg.TradeLeague -eq 'auto')
    $nl = Get-NewLeague; $autoT = '자동 (새 시즌 리그가 열리면 그 리그) → 지금: '; if ($nl) { $autoT += "$($nl.Text) ($($nl.Id))" } else { $autoT += '스탠다드 (새 리그 아직 없음)' }
    $sel = ''; if ($lgAuto) { $sel = ' selected' }; $o += "<option value=""auto""$sel>$(Esc $autoT)</option>"
    $lgs = @(Get-LeagueList); if (-not $lgs.Count) { $lgs = @([pscustomobject]@{ Id = 'Standard'; Text = '스탠다드' }, [pscustomobject]@{ Id = 'Hardcore'; Text = '하드코어' }) }
    if (-not $lgAuto -and -not ($lgs | Where-Object { $_.Id -eq $lg })) { $lgs += [pscustomobject]@{ Id = $lg; Text = $lg } }
    foreach ($l in $lgs) { $sel = ''; if (-not $lgAuto -and $l.Id -eq $lg) { $sel = ' selected' }; $t = $l.Text; if ($t -ne $l.Id) { $t += " ($($l.Id))" }; $o += "<option value=""$(Esc $l.Id)""$sel>$(Esc $t)</option>" }
    $o += '<option value="__custom">직접 입력…</option></select></div>'
    $o += "<div class=""cmprow"" style=""margin-top:8px""><span class=""sub"">게임 위 창 밝기 <b>$([int]([double]$script:Cfg.OvAlpha * 100))%</b></span><a class=""btn"" href=""javascript:go('app://ov/alpha:-')"">−</a><a class=""btn"" href=""javascript:go('app://ov/alpha:+')"">+</a></div>"
    $o += "<div><span id=""cool"" class=""cool"" data-until=""$(To-Ms (Get-TradeReady 'search'))"" data-left=""$(Get-TradeLeft)"">$(Esc (Get-CoolText))</span></div>"
    if ($script:F2Fail) { $o += '<div class="impmsg bad" style="margin-top:8px">다른 프로그램이 ' + (KL 'price') + ' 키를 쓰고 있어서 단축키를 못 잡았어요. ⚙ 설정에서 다른 키로 바꾸거나 Ctrl+C로 복사해 주세요.</div>' }
    $o += '</div>'

    # 제작법 보기: 만들고 싶은 아이템 글을 복사해 두고 버튼 → 그 아이템의 제작 안내
    $o += "<div class=""card""><div class=""zh"">제작법 보기 <span class=""sub"">만들고 싶은 아이템을 복사하면 좋은 아이템 만드는 법을 알려 드려요</span></div>"
    $o += '<div class="sub">게임 아이템 위에서 Ctrl+C(또는 다른 곳의 아이템 글을 복사) → 아래 버튼. 접두/접미 빈 자리, 붙이면 좋은 옵션, 성공 확률, 화폐 비용이 나와요. 일반(흰색) 기본템도 돼요.</div>'
    $o += '<div class="cmprow" style="margin-top:6px"><a class="btn go" href="javascript:go(''app://craft/clip'')">복사한 아이템으로 제작법 보기</a>'
    if ($script:CraftIt) { $o += '<a class="btn" href="javascript:go(''app://craft/clear'')">닫기</a>' }
    $o += '</div>'
    if ($script:CraftMsg) { $o += "<div class=""impmsg bad"" style=""margin-top:6px"">$(Esc $script:CraftMsg)</div>" }
    $o += '</div>'
    if ($script:CraftIt) {
        $ci = $script:CraftIt; $rc = @{ unique = 'c-u'; rare = 'c-r'; magic = 'c-m' }[$ci.Rarity]
        $cr = ''; try { $cr = Render-Craft $ci } catch { $cr = "<div class=""card""><div class=""note"">제작 안내를 만들지 못했어요: $(Esc $_.Exception.Message)</div></div>" }
        if (-not $cr) { $cr = '<div class="card"><div class="note">이 아이템 종류는 제작 자료가 없어요 (장비·장신구·무기만 돼요).</div></div>' }
        $o += "<div class=""pnm $rc"" style=""margin:4px 0 0 4px"">$(Esc $ci.Name)</div>" + $cr
    }

    $pc = $script:PC
    if ($pc) {
        $it = $pc.Item; $r = $pc.Result
        $rc = @{ unique = 'c-u'; rare = 'c-r'; magic = 'c-m'; gem = 'c-g' }[$it.Rarity]
        $o += '<div class="card"><div class="zh">방금 확인한 아이템</div>'
        $o += "<div class=""pnm $rc"">$(Esc $it.Name)</div>"; if ($it.Base -and $it.Base -ne $it.Name) { $o += "<div class=""sub"">$(Esc $it.Base)$(if ($it.Ilvl) { " · 아이템 레벨 $($it.Ilvl)" })</div>" }
        $cls = 'pbig'; if ($pc.Stage -eq 'error') { $cls += ' bad' } elseif ($pc.Stage -ne 'done' -or -not $r.Amt) { $cls += ' dim' }
        $o += "<div class=""$cls"">$(Esc $pc.Msg)</div>"
        if ($r -and $r.Amt) {
            $ln = ''; if ($r.Cur -ne 'exalted' -and $r.Ex) { $ln = "≈ $(Format-Amt $r.Ex) $(Get-CurText 'exalted')" }
            if (-not $r.Model -and $r.Src -eq 'trade' -and $r.Kind -ne 'exchange' -and @($r.Prices).Count -ge 3 -and -not ($r.MinCur -eq $r.Cur -and $r.Min -eq $r.Amt)) { if ($ln) { $ln += ' · ' }; $ln += "빨리 팔려면 $(Format-Amt $r.Min) $(Get-CurText $(if ($r.MinCur) { $r.MinCur } else { $r.Cur }))" }
            if ($ln) { $o += "<div class=""pwhy"">$(Esc $ln)</div>" }
            if ($r.Lo -and $r.Hi -and $r.Conf) { $cc = @{ '높음' = 'good'; '보통' = 'mid'; '낮음' = 'bad' }[[string]$r.Conf]; $o += "<div class=""pwhy"">$(if ($r.Model) { Esc "매물 비교 $((Format-ExText $r.CompEx) -join ' ') · 옵션 계산 $((Format-ExText $r.ModelEx) -join ' ')" } else { "매물: 가장 싼 $(Format-Amt $r.Lo.Amt) $(Esc (Get-CurText $r.Lo.Cur)) · 보통 $(Format-Amt $r.Hi.Amt) $(Esc (Get-CurText $r.Hi.Cur))" }) · 신뢰도 <b class=""$cc"">$(Esc $r.Conf)</b></div>" }
        }
        if ($r -and $r.Note) { $o += "<div class=""pwhy y"">$(Esc $r.Note)</div>" }
        if ($r -and $r.Why) { $o += "<div class=""sub"" style=""font-size:13px"">근거: $(Esc $r.Why)$(if ($pc.Plan -and $pc.Plan.Words) { "<br>찾은 조건: $(Esc $pc.Plan.Words)" })</div>" }
        if ($r -and $r.Ref) {
            $x = $r.Ref
            $o += "<table class=""cmptbl cmp2""><thead><tr><th>확인한 아이템</th><th><b>$(Format-Amt $x.Amt) $(Esc (Get-CurText $x.Cur))</b>에 파는 매물<br>$(Esc $x.Base) · $(Format-Ago $x.At)</th></tr></thead><tbody>"
            foreach ($c in $r.Cmp.Rows) { $o += "<tr><td>$(Esc $c.Mine)</td><td class=""g$($c.Ok)"">$(Esc $c.His)</td></tr>" }
            foreach ($m in $r.Cmp.More) { $o += "<tr><td class=""sub"">(내 아이템에 없음)</td><td class=""sub"">$(Esc $m)</td></tr>" }
            $o += '</tbody></table>'
            $o += "<table class=""cmptbl"" style=""margin-top:12px""><thead><tr><th>비교한 매물</th><th>값</th><th>엑잘로</th><th>내 옵션과 겹침</th><th>올린 때</th></tr></thead><tbody>"
            foreach ($p in $r.Prices) { $o += "<tr$(if ($p -eq $x) { ' class="cur"' })><td>$(Esc $p.Base)</td><td>$(Format-Amt $p.Amt) $(Esc (Get-CurText $p.Cur))</td><td>$(if ($null -ne $p.Ex) { Format-Amt $p.Ex } else { '-' })</td><td>$(if ($r.Cmp.N) { "$($p.Same) / $($r.Cmp.N)" } else { '-' })</td><td>$(Format-Ago $p.At)</td></tr>" }
            $o += '</tbody></table><div class="sub" style="margin-top:6px">팔려고 올려놓은 값이에요. 실제로 팔린 값은 거래소가 알려 주지 않아요.</div>'
        }
        if ($it.Mods.Count -and -not ($r -and $r.Ref)) {
            $o += '<div class="zh" style="margin-top:12px">찾을 때 쓴 옵션</div><ul class="pmods">'
            $n = 0; foreach ($m in $it.Mods) { $n++; $use = ($m.Type -ne 'rune' -and $m.Type -ne 'enchant' -and ($n -le 8)); if ($pc.Plan -and $pc.Plan.Core) { $use = (@($pc.Plan.Core | Where-Object { $_.Text -eq $m.Text }).Count -gt 0) }; $tg = @{ implicit = '고정'; rune = '룬'; enchant = '인챈트'; fractured = '분열'; desecrated = '훼손'; crafted = '제작' }[$m.Type]; $liC = ''; if (-not $use) { $liC = ' class="off"' }; $tgH = ''; if ($tg) { $tgH = '<span class="t">' + $tg + '</span>' }; $o += "<li$liC>$tgH$(Esc $m.Text)</li>" }
            $o += '</ul>'
        }
        if ($pc.Url) { $o += "<div style=""margin-top:10px""><a class=""btn go"" href=""javascript:go('app://price/open')"">거래소에서 보기</a></div>" }
        $o += '</div>'
        if ($it.Rarity -in 'rare', 'magic' -and -not $it.Corrupted -and -not $it.Unid) { try { $o += Render-Craft $it } catch { $o += "<div class=""card""><div class=""zh"">제작 안내</div><div class=""note"">제작 안내를 만들지 못했어요: $(Esc $_.Exception.Message)</div></div>" } }
    } else {
        $o += '<div class="hero"><b>아직 확인한 아이템이 없어요</b>게임에서 아이템에 마우스를 올리고 ' + (KL 'price') + '를 눌러 보세요.</div>'
    }

    if ($script:PCHist.Count) {
        $o += '<div class="card"><div class="zh">확인한 아이템 목록 <span class="sub">(보관함 아이템에 하나씩 F2를 누르면 여기 쌓이고 합계가 나와요)</span></div><table class="cmptbl"><thead><tr><th>시각</th><th>아이템</th><th>대략 값</th><th>최저</th><th>매물</th><th></th></tr></thead><tbody>'
        $sum = @{}
        foreach ($h in $script:PCHist) {
            $v = '<span class="sub">없음</span>'; $mn = ''
            if ($h.Amt) {
                $q = 1; if ($h.Kind -eq 'exchange' -and $h.Stack -gt 1) { $q = $h.Stack }
                $v = "$(Format-Amt ($h.Amt * $q)) $(Esc (Get-CurText $h.Cur))"; if ($q -gt 1) { $v += " <span class=""sub"">($($q)개)</span>" }
                $mc = $h.MinCur; if (-not $mc) { $mc = $h.Cur }; $mn = "$(Format-Amt ($h.Min * $q)) $(Esc (Get-CurText $mc))"
                if (-not $sum.ContainsKey($h.Cur)) { $sum[$h.Cur] = 0.0 }; $sum[$h.Cur] += $h.Amt * $q
            }
            $rc = @{ unique = 'c-u'; rare = 'c-r'; magic = 'c-m'; gem = 'c-g' }[$h.Rarity]
            $hi = $script:PCHist.IndexOf($h)
            $o += "<tr><td>$($h.Time.ToString('HH:mm:ss'))</td><td class=""$rc"">$(Esc $h.Name)</td><td>$v</td><td>$mn</td><td>$(if ($h.Src -eq 'ninja') { '-' } else { $h.Total })</td><td><a class=""btn"" href=""javascript:go('app://loot/addhist:$hi')"">+ 오늘 획득</a></td></tr>"
        }
        $o += '</tbody></table>'
        if ($sum.Count) { $o += '<div class="psum">합계 (대략): ' + ((@($sum.Keys | Sort-Object { -$sum[$_] }) | ForEach-Object { "<b>$(Format-Amt $sum[$_])</b> $(Esc (Get-CurText $_))" }) -join ' + ') + '</div>' }
        $o += "<div style=""margin-top:8px""><a class=""btn"" href=""javascript:go('app://price/clear')"">목록 비우기</a></div></div>"
    }
    $o + '</div>'
}

# ---------------------------------------------------------------- 제작 안내 (시세 확인 탭, F2로 확인한 희귀/마법 장비)
# 제작자료.json = poe2db 한국어판의 아이템 종류별 옵션 표 (접두/접미, 옵션 레벨, 나올 가중치, 한글 글). 배포\제작자료만들기.ps1로 다시 만듦
$CraftFile = Join-Path $PanelDir '제작자료.json'
$script:CraftD = $null; $script:CraftRxC = @{}; $script:CraftPg = @{}
function Get-CraftData {
    if ($null -eq $script:CraftD) { $script:CraftD = @{}; try { if (Test-Path -LiteralPath $CraftFile) { $script:CraftD = (New-Json).DeserializeObject([IO.File]::ReadAllText($CraftFile, [Text.Encoding]::UTF8)) } } catch {} }
    $script:CraftD
}
$CraftPageByCat = @{ 'armour.buckler' = 'Bucklers'; 'armour.focus' = 'Foci'; 'armour.quiver' = 'Quivers'; 'accessory.amulet' = 'Amulets'; 'accessory.ring' = 'Rings'; 'accessory.belt' = 'Belts'
    'weapon.onemace' = 'One_Hand_Maces'; 'weapon.twomace' = 'Two_Hand_Maces'; 'weapon.warstaff' = 'Quarterstaves'; 'weapon.bow' = 'Bows'; 'weapon.crossbow' = 'Crossbows'; 'weapon.spear' = 'Spears'; 'weapon.sceptre' = 'Sceptres'
    'weapon.wand' = 'Wands'; 'weapon.staff' = 'Staves'; 'weapon.talisman' = 'Talismans'; 'weapon.claw' = 'Claws'; 'weapon.dagger' = 'Daggers'; 'weapon.onesword' = 'One_Hand_Swords'; 'weapon.twosword' = 'Two_Hand_Swords'
    'weapon.oneaxe' = 'One_Hand_Axes'; 'weapon.twoaxe' = 'Two_Hand_Axes'; 'weapon.flail' = 'Flails' }
$CraftSlotByCat = @{ 'armour.gloves' = 'Gloves'; 'armour.helmet' = 'Helmet'; 'armour.chest' = 'Body Armour'; 'armour.boots' = 'Boots'; 'accessory.amulet' = 'Amulet'; 'accessory.ring' = 'Ring'; 'accessory.belt' = 'Belt'; 'armour.shield' = 'Weapon 2'; 'armour.buckler' = 'Weapon 2'; 'armour.focus' = 'Weapon 2'; 'armour.quiver' = 'Weapon 2' }
$CraftCur = [ordered]@{ 'exalted' = '엑잘티드 오브'; 'greater-exalted-orb' = '상위 엑잘티드 오브'; 'perfect-exalted-orb' = '완벽한 엑잘티드 오브'; 'chaos' = '카오스 오브'; 'regal' = '제왕의 오브'
    'omen-of-sinistral-exaltation' = '좌측 찬미의 징조'; 'omen-of-dextral-exaltation' = '우측 찬미의 징조'; 'omen-of-whittling' = '절사의 징조'; 'omen-of-sinistral-erasure' = '좌측 말소의 징조'; 'omen-of-dextral-erasure' = '우측 말소의 징조'
    'omen-of-sinistral-necromancy' = '좌측 강령술의 징조'; 'omen-of-dextral-necromancy' = '우측 강령술의 징조'; 'preserved-rib' = '보존된 갈비뼈'; 'preserved-jawbone' = '보존된 턱뼈'; 'preserved-collarbone' = '보존된 빗장뼈'; 'omen-of-sinistral-crystallisation' = '좌측 결정화의 징조'; 'omen-of-dextral-crystallisation' = '우측 결정화의 징조'; 'alt' = '변화의 오브' }
function Get-CraftPage($it) {
    $cat = [string](Get-PriceCat $it); if (-not $cat) { return $null }
    if ($CraftPageByCat.ContainsKey($cat)) { return $CraftPageByCat[$cat] }
    $pre = @{ 'armour.gloves' = 'Gloves'; 'armour.helmet' = 'Helmets'; 'armour.chest' = 'Body_Armours'; 'armour.boots' = 'Boots'; 'armour.shield' = 'Shield' }[$cat]
    if (-not $pre) { return $null }
    $at = @(); $hit = $null
    foreach ($nm in @([string]$it.Base, (([string]$it.Base) -replace '^(룬숙련|우수한)\s+', ''))) { foreach ($b in (Get-BaseData)['b']) { if ($b[0] -eq $nm) { $hit = $b; break } }; if ($hit) { break } }
    if ($hit) { if ([int]$hit[4] -gt 0) { $at += 'str' }; if ([int]$hit[5] -gt 0) { $at += 'dex' }; if ([int]$hit[6] -gt 0) { $at += 'int' } }
    if (-not $at.Count) { if ($it.Ar -gt 0) { $at += 'str' }; if ($it.Ev -gt 0) { $at += 'dex' }; if ($it.Es -gt 0) { $at += 'int' } }
    if (-not $at.Count) { return $null }
    $a = $at -join '_'
    if ($pre -eq 'Shield') { return @{ 'str' = 'Tower_Shields'; 'str_dex' = 'Targes'; 'str_int' = 'Crest_Shields' }[$a] }
    if ($a -eq 'str_dex_int' -and $pre -ne 'Body_Armours') { return $null }
    "$($pre)_$a"
}
$CraftRangeRx = '\(\s*(-?\d+(?:\.\d+)?)\s*-\s*(-?\d+(?:\.\d+)?)\s*\)'
function Get-CraftKey([string]$line) { Norm-Mod ([regex]::Replace($line, $CraftRangeRx, '#')) }
# 옵션 표의 글 한 줄 → 아이템 글과 맞춰 볼 정규식 + 숫자 칸마다 범위
function Get-CraftRx([string]$line) {
    if ($script:CraftRxC.ContainsKey($line)) { return $script:CraftRxC[$line] }
    $rx = ''; $rg = @(); $pos = 0
    foreach ($m in [regex]::Matches($line, "$CraftRangeRx|(\d+(?:\.\d+)?)")) {
        $rx += ([regex]::Escape($line.Substring($pos, $m.Index - $pos)) -replace '(\\ )+', '\s*')
        if ($m.Groups[1].Success) { $lo = [Math]::Abs([double]$m.Groups[1].Value); $hi = [Math]::Abs([double]$m.Groups[2].Value) } else { $lo = [double]$m.Groups[3].Value; $hi = $lo }
        if ($hi -lt $lo) { $t = $lo; $lo = $hi; $hi = $t }
        $rx += '(\d+(?:\.\d+)?)'; $rg += , @($lo, $hi); $pos = $m.Index + $m.Length
    }
    $rx += ([regex]::Escape($line.Substring($pos)) -replace '(\\ )+', '\s*')
    $o = [pscustomobject]@{ Rx = (New-Object regex ('^\s*' + $rx + '\s*$')); Rg = $rg }
    $script:CraftRxC[$line] = $o; $o
}
function Test-CraftLine([string]$tpl, [string]$line) {
    $c = Get-CraftRx $tpl; $m = $c.Rx.Match($line); if (-not $m.Success) { return $false }
    for ($i = 0; $i -lt $c.Rg.Count; $i++) { $v = [double]$m.Groups[$i + 1].Value; if ($v -lt $c.Rg[$i][0] - 0.001 -or $v -gt $c.Rg[$i][1] + 0.001) { return $false } }
    $true
}
# 한 아이템 종류의 옵션 표 (Ents: G 1=접두 2=접미, Fam, Lv, W, Text, Lines, Key)
function Get-CraftPool([string]$pg) {
    if ($script:CraftPg.ContainsKey($pg)) { return $script:CraftPg[$pg] }
    $d = Get-CraftData; if (-not $d -or -not $d['p'] -or -not $d['p'].ContainsKey($pg)) { return $null }
    $p = $d['p'][$pg]; $ents = @(); $des = @(); $ess = @()
    foreach ($e in $p['m']) { $ln = @(([string]$e[4]) -split "`n"); $ents += [pscustomobject]@{ G = [int]$e[0]; Fam = [string]$e[1]; Lv = [int]$e[2]; W = [int]$e[3]; Text = [string]$e[4]; Lines = $ln; Key = ((@($ln | ForEach-Object { Get-CraftKey $_ })) -join '|') } }
    foreach ($e in $p['d']) { $ln = @(([string]$e[1]) -split "`n"); $des += [pscustomobject]@{ G = [int]$e[0]; Fam = 'D:' + [string]$e[1]; Lv = [int]$e[2]; W = 0; Text = [string]$e[1]; Lines = $ln; Key = ((@($ln | ForEach-Object { Get-CraftKey $_ })) -join '|'); Who = ([string]$e[3] -replace '^-\s*', '') } }
    foreach ($e in $p['e']) { $ess += [pscustomobject]@{ G = [int]$e[0]; Text = [string]$e[1]; Name = [string]$e[2]; Lv = [int]$e[3]; Key = (Get-CraftKey ([string]$e[1])) } }
    $o = [pscustomobject]@{ Ents = $ents; Des = $des; Ess = $ess }
    $script:CraftPg[$pg] = $o; $o
}
# 아이템의 옵션 줄마다 표에서 어떤 옵션(접두/접미, 등급)인지 찾음
function Find-CraftMods($it, $pool) {
    $lines = @(); $fr = @(); $skip = $false
    foreach ($raw in @(([string]$it.Raw) -split "`r?`n")) {
        $l = $raw.Trim(); if (-not $l) { continue }
        # 옵션 자세히 보기 글: { 고정 속성 부여 } 아래 줄은 고정 옵션
        if ($l -eq '--------') { $skip = $false; continue }
        if ($l.StartsWith('{')) { $skip = ($l -match '고정|Implicit|인챈트|Enchant|룬|Rune'); continue }
        if ($skip) { continue }
        $l = ([regex]::Replace($l, '(?<=\d)\s*\([+\-]?\d[\d\s\.,+\-–—~]*\)', '') -replace '\s+[—–]\s+[^\d]*$', '').Trim()
        if ($l -match '\((implicit|enchant|rune|augmented|고정|인챈트|룬)\)$') { continue }
        $isF = $false; if ($l -match '^(.*?)\s*\((fractured|분열|분열됨)\)$') { $l = $Matches[1]; $isF = $true }
        if ($l -match '^(.*?)\s*\((desecrated|crafted|훼손|훼손됨|제작|제작됨)\)$') { $l = $Matches[1] }
        $lines += $l; $fr += $isF
    }
    $used = New-Object bool[] $lines.Count; $found = @()
    $all = @(@($pool.Ents) + @($pool.Des))
    # 두 줄짜리 옵션(회피 % + 생명력 같은)을 먼저
    foreach ($e in @($all | Where-Object { $_.Lines.Count -ge 2 } | Sort-Object Lv -Descending)) {
        $pick = @(); $ok = $true
        foreach ($tl in $e.Lines) { $j = -1; for ($i = 0; $i -lt $lines.Count; $i++) { if (-not $used[$i] -and $pick -notcontains $i -and (Test-CraftLine $tl $lines[$i])) { $j = $i; break } }; if ($j -lt 0) { $ok = $false; break }; $pick += $j }
        if ($ok -and -not @($found | Where-Object { $_.E.Fam -eq $e.Fam }).Count) { foreach ($j in $pick) { $used[$j] = $true }; $found += [pscustomobject]@{ E = $e; Text = (@($pick | ForEach-Object { $lines[$_] }) -join ' / '); Frac = [bool]($fr[$pick[0]]) } }
    }
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($used[$i]) { continue }
        $cand = @($all | Where-Object { $_.Lines.Count -eq 1 -and (Test-CraftLine $_.Lines[0] $lines[$i]) } | Sort-Object Lv -Descending)
        $cand = @($cand | Where-Object { $f = $_.Fam; -not @($found | Where-Object { $_.E.Fam -eq $f }).Count })
        if (-not $cand.Count) { continue }
        $used[$i] = $true; $found += [pscustomobject]@{ E = $cand[0]; Text = $lines[$i]; Frac = [bool]$fr[$i]; Alts = $cand }
    }
    # 접두에도 접미에도 있는 옵션(예: 아이템 희귀도)은 자리 수에 맞게 옮김. 마법 아이템은 이름으로 접두/접미가 있는지 봄
    $cap = @{ 1 = 3; 2 = 3 }
    if ($it.Rarity -eq 'magic') {
        $cap = @{ 1 = 1; 2 = 1 }; $nm = [string]$it.Name; $bs = [string]$it.Base
        if ($bs -and $nm -ne $bs -and $nm.Contains($bs)) { $ix = $nm.IndexOf($bs); if (-not $nm.Substring(0, $ix).Trim()) { $cap[1] = 0 }; if (-not $nm.Substring($ix + $bs.Length).Trim(' -')) { $cap[2] = 0 } }
    }
    foreach ($g in 1, 2, 1, 2) {
        $og = 3 - $g
        while (@($found | Where-Object { $_.E.G -eq $g }).Count -gt $cap[$g] -and @($found | Where-Object { $_.E.G -eq $og }).Count -lt [Math]::Max(1, $cap[$og])) {
            $sw = $null
            foreach ($f in @($found | Where-Object { $_.E.G -eq $g -and $_.PSObject.Properties['Alts'] })) {
                $alt = @($f.Alts | Where-Object { $a = $_.Fam; $_.G -eq $og -and -not @($found | Where-Object { $_.E.Fam -eq $a }).Count })
                if ($alt.Count) { $sw = $f; $sw.E = $alt[0]; break }
            }
            if (-not $sw) { break }
        }
    }
    # 등급: 같은 옵션 중 레벨이 높은 순서 (1등급이 가장 좋음)
    foreach ($f in $found) {
        $sib = @($all | Where-Object { $_.G -eq $f.E.G -and $_.Fam -eq $f.E.Fam -and $_.Key -eq $f.E.Key } | Sort-Object Lv -Descending)
        $t = 1; foreach ($s in $sib) { if ($s.Lv -gt $f.E.Lv) { $t++ } }
        $f | Add-Member -NotePropertyName Tier -NotePropertyValue $t; $f | Add-Member -NotePropertyName Tiers -NotePropertyValue $sib.Count
    }
    # 거래소가 아는 옵션인데 표에서 못 찾은 것 (접두/접미를 모름)
    $unk = @(); foreach ($m in @($it.Mods)) { if ($m.Type -in 'implicit', 'rune', 'enchant') { continue }; $t = [string]$m.Text; if (-not @($found | Where-Object { $_.Text -eq $t -or $_.Text.Contains($t) }).Count -and $lines -contains $t) { $unk += $t } }
    [pscustomobject]@{ Found = $found; Unknown = $unk }
}
# 목표 빌드에서 이 칸에 원하는 옵션 (플래너 메모의 '#' 줄, POB 빌드면 실제 아이템 옵션)
function Get-CraftWants([string]$slot) {
    $items = @(); $src = ''
    try {
        $ps = Get-PlannerStageFor $script:Cfg.Target ([int](Get-CurLevel))
        if ($ps) { $items = @($ps.Stage.Items); $src = "$($ps.Stage.Title) 단계" }
        else { $tp = Get-TargetPobPath $script:Cfg.Target; if ($tp) { $items = @((Read-BuildKo $tp $script:Cfg.Target).Items); $src = 'POB 빌드' } }
    } catch {}
    $out = @()
    foreach ($x in $items) {
        if (-not $x -or -not $x.Item) { continue }
        $sn = [string]$x.Slot
        $okS = ($sn -eq $slot) -or ($slot -eq 'Ring' -and $sn -match '^Ring') -or ($slot -eq 'Weapon 1' -and $sn -eq 'Weapon 1') -or ($slot -eq 'Weapon 2' -and $sn -eq 'Weapon 2')
        if (-not $okS) { continue }
        foreach ($m in @($x.Item.Mods)) {
            if ($m.PSObject.Properties['Tag'] -and [string]$m.Tag -in 'enchant', 'rune', 'implicit') { continue }
            $tx = [string]$m.Text; if (-not $tx -or $tx -notmatch '[#\d]' -or $tx -match ':\s*[\d.]+%?$') { continue }
            $lab = (($tx -replace '^\s*\d+\.\s*', '') -replace '\s*\([^)]*\)', '').Trim()
            if (@($out | Where-Object { $_.L -eq $lab }).Count) { continue }
            $out += [pscustomobject]@{ L = $lab; A = @(Get-WantAlts $tx) }
        }
    }
    [pscustomobject]@{ Src = $src; W = $out }
}
function Test-CraftWant($e, $wants) { if ($e.Lines.Count -ne 1) { return '' }; foreach ($w in $wants) { if ($w.A -contains $e.Key) { return $w.L } }; '' }
function Get-CraftRule([string]$t) { foreach ($r in $PriceCoreRx) { if ($t -match $r[0]) { return [double]$r[1] } }; 0.0 }
function Get-CraftCost([string[]]$ids) { $s = 0.0; foreach ($id in $ids) { $v = Get-ExValue $id; if ($null -eq $v) { return $null }; $s += $v }; $s }
function Format-CraftEx($v) { if ($null -eq $v) { return '<span class="sub">시세 없음</span>' }; if ($v -ge 300) { $dv = Get-ExValue 'divine'; if ($dv -gt 0) { return "$(Format-Amt $v) 엑잘 <span class=""sub"">(≈ $(Format-Amt ($v / $dv)) 디바인)</span>" } }; "$(Format-Amt $v) 엑잘" }
function Format-Pct([double]$p) { if ($p -le 0) { return '<span class="sub">불가</span>' }; if ($p -lt 0.01) { return ('{0:0.0#}%' -f ($p * 100)) }; ('{0:0.#}%' -f ($p * 100)) }

# 젬 한국어 이름 → poe.ninja 값 (계보 보조 젬만 시세가 있음: Vorana's Siege → voranas-siege)
$script:GemEnC = $null
function Get-GemExValue([string]$ko) {
    $n = ([string]$ko -replace '\s+[IVX]+$', '').Trim(); if (-not $n) { return $null }
    if ($null -eq $script:GemEnC) {
        $script:GemEnC = @{}
        if ($script:Ko -and $script:Ko['names']) { foreach ($k in $script:Ko['names'].Keys) { $v = [string]$script:Ko['names'][$k]; if ($k -match "^[A-Z][A-Za-z'’]*( [A-Za-z'’]+)+$" -and -not $script:GemEnC.ContainsKey($v)) { $script:GemEnC[$v] = $k } } }
    }
    $en = [string]$script:GemEnC[$n]; if (-not $en) { return $null }
    Get-ExValue ((($en.ToLower() -replace "['’]", '') -replace '[^a-z0-9]+', '-').Trim('-'))
}
# 에센스 한국어 이름 → poe.ninja 이름표 (번역 사전의 영어 이름: Greater Essence of the Body → greater-essence-of-the-body)
$script:EssIdC = $null
function Get-CraftEssId([string]$ko) {
    if ($null -eq $script:EssIdC) {
        $script:EssIdC = @{}
        if ($script:Ko -and $script:Ko['names']) { foreach ($k in $script:Ko['names'].Keys) { $v = [string]$script:Ko['names'][$k]; if ($v -match '에센스$' -and $k -match '^[A-Z][a-z]+ ' -and -not $script:EssIdC.ContainsKey($v)) { $script:EssIdC[$v] = ((([string]$k).ToLower() -replace "['’]", '') -replace '[^a-z0-9]+', '-').Trim('-') } } }
    }
    [string]$script:EssIdC[$ko]
}
# 에센스로 만들기: 마법 → (하위/보통/상위 에센스) 희귀 + 옵션 1개 확정 / 희귀 → (완벽한 에센스 + 결정화의 징조) 한쪽 옵션 하나 지우고 확정 옵션
function Render-CraftEssence($it, $pool, $found, $wants, [int]$il, [int]$openP, [int]$openS) {
    if ($it.Rarity -notin 'magic', 'rare' -or -not @($pool.Ess).Count) { return '' }
    $sideKo = @{ 1 = '접두'; 2 = '접미' }
    $haveK = @{}; foreach ($f in @($found)) { foreach ($x in @($pool.Ents | Where-Object { $_.Fam -eq $f.E.Fam })) { $haveK[$x.Key] = 1 }; $haveK[$f.E.Key] = 1 }
    $rate = { param($e) $wl = ''; foreach ($w in $wants) { if ($w.A -contains $e.Key) { $wl = $w.L; break } }; $rw = Get-CraftRule $e.Text; [pscustomobject]@{ E = $e; Want = $wl; Rule = $rw; Score = $(if ($wl) { 10 } else { 0 }) + $rw } }
    $bw = { param($c) if ($c.Want) { '<b class="good">목표</b>' } elseif ($c.Rule -ge 0.4) { '<span class="mid">값 오름</span>' } else { '<span class="sub">-</span>' } }
    $tpl = { param($t) (($t -replace "`n", ' / ') -replace '\((\d+(?:\.\d+)?)-(\d+(?:\.\d+)?)\)', '($1-$2)') }
    $nonF = @($found | Where-Object { -not $_.Frac -and -not $_.E.Fam.StartsWith('D:') })
    $weak = @($nonF | Where-Object { -not (Test-CraftWant $_.E $wants) -and (Get-CraftRule $_.Text) -lt 0.4 })
    $nP = @($found | Where-Object { $_.E.G -eq 1 }).Count; $nS = @($found | Where-Object { $_.E.G -eq 2 }).Count
    $o = ''
    if ($it.Rarity -eq 'magic') {
        $cands = @($pool.Ess | Where-Object { $_.Name -notmatch '^완벽한|합금$|^심연의' -and $_.Lv -le $il -and -not $haveK.ContainsKey($_.Key) } | Group-Object Key | ForEach-Object { @($_.Group | Sort-Object Lv -Descending)[0] } | ForEach-Object { & $rate $_ } | Sort-Object Score -Descending)
        $show = @($cands | Where-Object { $_.Want -or $_.Rule -gt 0 } | Select-Object -First 8); if (-not $show.Count) { $show = @($cands | Select-Object -First 5) }
        if (-not $show.Count) { return '' }
        $o += '<div class="zh" style="margin-top:12px">에센스로 희귀 만들기 <span class="sub">(제왕의 오브 대신 · 원하는 옵션 1개 확정)</span></div>'
        $o += '<div class="pwhy">마법 아이템에 에센스를 쓰면 <b>지금 옵션은 그대로 두고 희귀가 되면서, 에센스 옵션이 확정으로 붙어요.</b> 제왕의 오브는 아무 옵션이나 붙지만 에센스는 붙을 옵션을 내가 골라요. (완벽한 에센스는 희귀 아이템에만 써요)</div>'
        $o += '<table class="cmptbl"><thead><tr><th>에센스</th><th>확정으로 붙는 옵션</th><th>자리</th><th>빌드</th><th>1개 값</th></tr></thead><tbody>'
        foreach ($c in $show) { $id = Get-CraftEssId $c.E.Name; $v = $null; if ($id) { $v = Get-CraftCost @($id) }; $o += "<tr><td>$(Esc $c.E.Name)</td><td>$(Esc (& $tpl $c.E.Text))</td><td>$($sideKo[$c.E.G])</td><td>$(& $bw $c)</td><td>$(Format-CraftEx $v)</td></tr>" }
        $o += '</tbody></table>'
        # 추천: 빌드 목표 옵션 > 저항(누구에게나 쓸모) 중 싼 것 > 값 오르는 옵션 중 50엑잘 이하
        $ecost = { param($c) $id = Get-CraftEssId $c.E.Name; if ($id) { Get-CraftCost @($id) } else { $null } }
        $b = @($show | Where-Object { $_.Want })[0]
        if (-not $b) { $b = @($show | Where-Object { $_.E.Text -match '저항' -and $null -ne (& $ecost $_) } | Sort-Object { & $ecost $_ })[0] }
        if (-not $b) { $b = @($show | Where-Object { $v = & $ecost $_; $null -ne $v -and $v -le 50 })[0] }
        if (-not $b) { $b = $show[0] }
        $aP = $nP + [int]($b.E.G -eq 1); $aS = $nS + [int]($b.E.G -eq 2)
        $o += "<div class=""pwhy"" style=""margin-top:6px""><b>추천 순서</b></div><ol class=""pmods"" style=""padding-left:20px"">"
        $o += "<li><b>$(Esc $b.E.Name)</b> 사용 → 희귀가 되고 <b>$(Esc (& $tpl $b.E.Text))</b>가 붙어요. (접두 $aP/3 · 접미 $aS/3)</li>"
        $both = ((3 - $aP -gt 0) -and (3 - $aS -gt 0))
        $rest = @(); if (3 - $aP -gt 0) { $rest += "빈 접두 $(3 - $aP)칸은 엑잘티드 오브$(if ($both) { ' + <b>좌측 찬미의 징조</b>' })" }; if (3 - $aS -gt 0) { $rest += "빈 접미 $(3 - $aS)칸은 엑잘티드 오브$(if ($both) { ' + <b>우측 찬미의 징조</b>' })" }
        if ($rest.Count) { $o += "<li>$($rest -join ', ')로 채워요. 희귀가 된 뒤 이 화면에서 F2로 다시 보면 자리마다 확률과 비용이 나와요.</li>" }
        if ($weak.Count) { $o += "<li>지금 붙어 있는 <b>$(Esc ((@($weak | ForEach-Object { $_.Text })) -join ', '))</b>는 빌드에 필요 없어요. 희귀가 된 뒤 <b>$(Esc $CraftCur[@{ 1 = 'omen-of-sinistral-crystallisation'; 2 = 'omen-of-dextral-crystallisation' }[$weak[0].E.G]])</b> + 완벽한 에센스로 그 쪽 옵션을 지우면서 좋은 옵션으로 바꿀 수 있어요.</li>" }
        $o += '</ol>'
        if (-not @($found | Where-Object { Test-CraftWant $_.E $wants }).Count) { $o += "<div class=""sub"">지금 마법 옵션이 하나도 필요 없으면, 에센스 전에 <b>변화의 오브</b>(1개 $(Format-CraftEx (Get-CraftCost @('alt'))))로 마법 옵션을 다시 굴려 좋은 옵션이 나왔을 때 에센스를 쓰는 게 싸요.</div>" }
        return $o
    }
    # 희귀: 완벽한 에센스
    $perf = @($pool.Ess | Where-Object { $_.Name -match '^완벽한' -and $_.Lv -le $il -and -not $haveK.ContainsKey($_.Key) } | ForEach-Object { & $rate $_ } | Sort-Object Score -Descending | Select-Object -First 8)
    if (-not $perf.Count) { return '' }
    $omen = @{ 1 = 'omen-of-sinistral-crystallisation'; 2 = 'omen-of-dextral-crystallisation' }; $open = @{ 1 = $openP; 2 = $openS }
    $o += '<div class="zh" style="margin-top:12px">완벽한 에센스로 바꾸기 <span class="sub">(희귀 · 옵션 하나 지우고 확정 옵션)</span></div>'
    $o += '<div class="pwhy">완벽한 에센스는 희귀 아이템의 <b>옵션 하나를 무작위로 지우고</b> 에센스 옵션을 확정으로 붙여요. <b>좌측 결정화의 징조</b>를 소지품에 두면 접두에서만, <b>우측 결정화의 징조</b>면 접미에서만 지워요. 쓸모없는 옵션이 있는 쪽을 고르면 좋은 옵션이 지워질 걱정이 줄어요.</div>'
    $o += '<table class="cmptbl"><thead><tr><th>완벽한 에센스</th><th>확정으로 붙는 옵션</th><th>자리</th><th>빌드</th><th>같이 쓸 징조</th><th>쓸모없는 옵션이 지워질 확률</th><th>1번 값</th></tr></thead><tbody>'
    foreach ($c in $perf) {
        $g = $c.E.G; $bestR = 0; $bestP = -1.0
        foreach ($r in 1, 2) {
            if ($r -ne $g -and $open[$g] -le 0) { continue }   # 에센스 옵션이 들어갈 자리가 있어야 함
            $nr = @($nonF | Where-Object { $_.E.G -eq $r }).Count; if (-not $nr) { continue }
            $pr = [double]@($weak | Where-Object { $_.E.G -eq $r }).Count / $nr; if ($pr -gt $bestP) { $bestP = $pr; $bestR = $r }
        }
        $id = Get-CraftEssId $c.E.Name
        if (-not $bestR) { $om = '<span class="sub">-</span>'; $pp = '<span class="sub">넣을 자리 없음</span>'; $v = $null; if ($id) { $v = Get-CraftCost @($id) } }
        else { $om = Esc $CraftCur[$omen[$bestR]]; $pp = Format-Pct $bestP; if ($bestP -le 0) { $pp = '<span class="bad">0% (좋은 옵션만 지워짐)</span>' }; $v = $null; if ($id) { $v = Get-CraftCost @($id, $omen[$bestR]) } }
        $o += "<tr><td>$(Esc $c.E.Name)</td><td>$(Esc (& $tpl $c.E.Text))</td><td>$($sideKo[$g])</td><td>$(& $bw $c)</td><td>$om</td><td>$pp</td><td>$(Format-CraftEx $v)</td></tr>"
    }
    $o += '</tbody></table>'
    if ($weak.Count) { $o += "<div class=""sub"">쓸모없는 옵션: $(Esc ((@($weak | ForEach-Object { "$($_.Text) ($($sideKo[$_.E.G]))" })) -join ', '))</div>" }
    else { $o += '<div class="sub">지금 옵션이 다 쓸모 있어서, 완벽한 에센스를 쓰면 좋은 옵션이 지워져요. 빈 자리를 엑잘티드 오브로 채우는 게 나아요.</div>' }
    $o
}

function Render-Craft($it) {
    $pg = Get-CraftPage $it; if (-not $pg) { return '' }
    $pool = Get-CraftPool $pg; if (-not $pool) { return '' }
    $cat = [string](Get-PriceCat $it)
    $slot = $CraftSlotByCat[$cat]; if (-not $slot) { if ($cat -like 'weapon.*') { $slot = 'Weapon 1' } }
    $il = [int]$it.Ilvl; $ilNote = ''; if ($il -le 0) { $il = 82; $ilNote = ' (아이템 레벨을 몰라 82로 계산)' }
    $fm = Find-CraftMods $it $pool; $found = @($fm.Found)
    $wt = Get-CraftWants $slot; $wants = @($wt.W)
    $mx = 3; if ($it.Rarity -eq 'magic') { $mx = 1 }
    $nP = @($found | Where-Object { $_.E.G -eq 1 }).Count; $nS = @($found | Where-Object { $_.E.G -eq 2 }).Count
    # 뼈를 쓰고 영혼의 우물에서 아직 안 드러낸 옵션('훼손된 접미어' 줄)도 자리를 차지함
    $hidP = 0; $hidS = 0
    foreach ($ln in @(([string]$it.Raw) -split "`r?`n")) { $t = $ln.Trim(); if ($t -match '^(훼손된\s*접두어|(Unrevealed\s+)?Desecrated\s+Prefix)') { $hidP++ } elseif ($t -match '^(훼손된\s*접미어|(Unrevealed\s+)?Desecrated\s+Suffix)') { $hidS++ } }
    $nP += $hidP; $nS += $hidS
    $openP = [Math]::Max(0, $mx - $nP); $openS = [Math]::Max(0, $mx - $nS)
    $have = @{}; foreach ($f in $found) { $have[$f.E.Fam] = 1 }
    $sideKo = @{ 1 = '접두'; 2 = '접미' }

    $o = "<div class=""card""><div class=""zh"">제작 안내 <span class=""sub"">어떤 옵션이 붙으면 좋아지고, 어떻게 붙이나</span>$(Help-Btn 'craft')</div>"
    $o += Help-Box 'craft' ('<ul><li>희귀 아이템은 <b>접두 3개 + 접미 3개</b>까지 옵션이 붙어요. 아래에 지금 옵션이 접두인지 접미인지, 몇 등급인지(1등급이 가장 좋음), 빈 자리가 어디인지 나와요.</li>' +
        '<li><b>확률</b>은 게임 자료의 옵션 가중치(poe2db 한국어판에서 뽑음)로 계산했어요. 아이템 레벨이 낮으면 높은 등급 옵션은 나오지 않아요.</li>' +
        '<li><b>좌측/우측 찬미의 징조</b>를 소지품에 두고 엑잘티드 오브를 쓰면 접두(좌측)/접미(우측)만 붙어요. 징조는 확률을 올리는 게 아니라 <b>붙는 자리를 정해 줘요</b>. 빈 자리가 한쪽에만 있으면 엑잘티드 오브는 무조건 그쪽에 붙으니 징조가 필요 없어요. <b>상위/완벽한 엑잘티드 오브</b>는 낮은 레벨 옵션(35/50 미만)이 안 나와서 높은 등급만 붙지만, 그 레벨보다 낮은 옵션(예: 근접 스킬 +1·+2)은 아예 못 붙여요.</li>' +
        '<li>실패하면 그 빈 자리가 다른 옵션으로 채워져요. 다시 비우려면 소멸의 오브(무작위 하나 제거)나 카오스 오브(하나 지우고 하나 붙임)를 써야 해서 비용이 늘어요. 그래서 <b>성공 1번당 평균 비용</b>은 "몇 번 해야 한 번 성공하나 × 1회 비용"으로만 계산했어요(지우는 비용 제외).</li>' +
        '<li><b>절사의 징조</b> + 카오스 오브 = 옵션 중 <b>레벨이 가장 낮은 것</b>을 확실히 지우고 새 옵션 1개를 붙여요. 쓸모없는 옵션이 가장 낮은 레벨일 때 좋아요.</li>' +
        '<li><b>훼손</b>(보존된 갈비뼈·턱뼈·빗장뼈): 빈 자리에 숨은 옵션을 붙이고, 드러낼 때 나온 선택지 중에서 골라요. 좌측/우측 강령술의 징조로 접두/접미를 정할 수 있어요.</li>' +
        '<li>목표 옵션은 빌드 가이드에서 고른 목표 빌드의 같은 칸 메모예요. 비용은 poe.ninja 화폐 시세(엑잘 기준)예요.</li></ul>')
    if ($it.Rarity -eq 'normal') { $o += '<div class="pwhy y">일반(흰색) 기본템이에요. 진화의 오브로 마법을 만든 뒤 에센스(옵션 하나 확정 + 희귀)를 쓰거나, 연금술의 오브로 바로 희귀로 만든 뒤 아래처럼 엑잘티드 오브로 빈 자리를 채워요.</div>' }
    $o += "<div class=""sub"">$(Esc $it.Base) · 아이템 레벨 $il$ilNote · 접두 <b>$nP/$mx</b> · 접미 <b>$nS/$mx</b>$(if ($wt.Src) { " · 목표: $(Esc $script:Cfg.Target) $(Esc $wt.Src)" })</div>"

    # 지금 옵션
    $o += '<table class="cmptbl" style="margin-top:6px"><thead><tr><th>지금 옵션</th><th>자리</th><th>등급</th><th>빌드</th></tr></thead><tbody>'
    foreach ($f in @($found | Sort-Object { $_.E.G }, { -$_.E.Lv })) {
        $wl = Test-CraftWant $f.E $wants; $rw = Get-CraftRule $f.Text
        $jd = '<span class="sub">필요 없음</span>'; if ($wl) { $jd = '<b class="good">필요</b>' } elseif ($rw -ge 0.4) { $jd = '<span class="mid">값 오름</span>' }
        $tc = ''; if ($f.Tier -le 1) { $tc = ' class="good"' } elseif ($f.Tier -ge 4) { $tc = ' class="bad"' }
        $tg = ''; if ($f.E.Fam.StartsWith('D:')) { $tg = ' <span class="sub">(훼손)</span>' }; if ($f.Frac) { $tg += ' <span class="sub">(분열 · 안 지워짐)</span>' }; if ($it.Rarity -ne 'magic' -and $f.PSObject.Properties['Alts'] -and @($f.Alts | Where-Object { $_.G -ne $f.E.G }).Count) { $tg += " <span class=""sub"">($($sideKo[3 - $f.E.G])일 수도 있음)</span>" }
        $tier = "<span$tc>$($f.Tier)등급</span> <span class=""sub"">/ $($f.Tiers) · 옵션 레벨 $($f.E.Lv)</span>"; if ($f.E.Fam.StartsWith('D:')) { $tier = '<span class="sub">-</span>' }
        $o += "<tr><td>$(Esc $f.Text)$tg</td><td>$($sideKo[$f.E.G])</td><td>$tier</td><td>$jd</td></tr>"
    }
    foreach ($u in @($fm.Unknown)) { $o += "<tr><td>$(Esc $u)</td><td class=""sub"">?</td><td class=""sub"">표에 없음</td><td></td></tr>" }
    foreach ($g in 1, 2) { $hn = $hidP; if ($g -eq 2) { $hn = $hidS }; for ($k = 0; $k -lt $hn; $k++) { $o += "<tr><td><b>숨은 심연 옵션</b> <span class=""sub"">(영혼의 우물에서 아직 안 드러냄 · 자리는 이미 차지함)</span></td><td>$($sideKo[$g])</td><td></td><td></td></tr>" } }
    for ($k = 0; $k -lt $openP; $k++) { $o += '<tr><td class="sub">(빈 자리)</td><td>접두</td><td></td><td></td></tr>' }
    for ($k = 0; $k -lt $openS; $k++) { $o += '<tr><td class="sub">(빈 자리)</td><td>접미</td><td></td><td></td></tr>' }
    $o += '</tbody></table>'
    if (@($fm.Unknown).Count) { $o += '<div class="sub">표에 없는 옵션은 접두/접미를 몰라서 빈 자리 수가 실제보다 많게 보일 수 있어요.</div>' }
    if ($hidP + $hidS) { $o += '<div class="pwhy y">아직 드러내지 않은 <b>숨은 심연 옵션</b>이 있어요. 그 자리는 이미 찼으니 빈 자리에서 뺐어요. 액트 2 <b>영혼의 우물</b>에서 먼저 드러내고 F2로 다시 보세요.</div>' }

    # 추천 순서 (희귀 · 빈 칸 있음): 뼈로 숨은 옵션을 먼저 걸고(영혼의 우물에서 선택지 중 고름) → 남은 칸은 엑잘
    # 걸 쪽 = 심연 옵션 목록에 꼭 필요한(목표) 옵션이 있는 쪽 > 값 오르는 심연 옵션이 많은 쪽.
    # 그쪽에 꼭 붙여야 할 일반 옵션이 있는데 빈 칸이 1개뿐이면 뼈로 막지 않음. 쓸 만한 게 없으면 뼈는 건너뜀.
    if ($it.Rarity -eq 'rare' -and ($openP + $openS) -gt 0 -and -not ($hidP + $hidS) -and @($pool.Des).Count) {
        $bn = 'preserved-rib'; if ($cat -like 'weapon.*' -or $cat -eq 'armour.quiver') { $bn = 'preserved-jawbone' } elseif ($cat -like 'accessory.*') { $bn = 'preserved-collarbone' }
        $dPick = @{}; $sg = 0
        foreach ($g in 1, 2) {
            $op = $openP; if ($g -eq 2) { $op = $openS }; if ($op -le 0) { continue }
            $dz = @($pool.Des | Where-Object { $_.G -eq $g -and -not $have.ContainsKey($_.Fam) } | ForEach-Object { [pscustomobject]@{ E = $_; Want = [bool](Test-CraftWant $_ $wants); Rule = [double](Get-CraftRule $_.Text) } } | Where-Object { $_.Want -or $_.Rule -ge 0.4 })
            $needN = @($pool.Ents | Where-Object { $_.G -eq $g -and $_.Lv -le $il -and $_.W -gt 0 -and -not $have.ContainsKey($_.Fam) -and (Test-CraftWant $_ $wants) }).Count
            if ($op -eq 1 -and $needN -and -not @($dz | Where-Object { $_.Want }).Count) { continue }
            if ($dz.Count) { $dPick[$g] = $dz }
        }
        foreach ($g in 1, 2) { if ($dPick.ContainsKey($g) -and @($dPick[$g] | Where-Object { $_.Want }).Count) { $sg = $g; break } }
        if (-not $sg) { $bn0 = 0; foreach ($g in 1, 2) { if ($dPick.ContainsKey($g) -and @($dPick[$g]).Count -gt $bn0) { $bn0 = @($dPick[$g]).Count; $sg = $g } } }
        $o += '<div class="zh" style="margin-top:12px">추천 순서 <span class="sub">(빈 칸이 있을 때 · 뼈 먼저, 엑잘은 나중에)</span></div><ol class="pmods" style="padding-left:20px">'
        if ($sg) {
            $names = @($dPick[$sg] | Sort-Object { if ($_.Want) { 0 } else { 1 } }, { -$_.Rule } | Select-Object -First 4 | ForEach-Object { $(if ($_.Want) { '<b class="good">' + (Esc ($_.E.Text -replace "`n", ' / ')) + '</b>' } else { Esc ($_.E.Text -replace "`n", ' / ') }) })
            $both = ($openP -gt 0 -and $openS -gt 0); $om = @{ 1 = '좌측 강령술의 징조'; 2 = '우측 강령술의 징조' }[$sg]
            $o += "<li><b>$(Esc $CraftCur[$bn])</b>$(if ($both) { ' + <b>' + $om + '</b>' })로 <b>$($sideKo[$sg])</b> 칸에 숨은 옵션을 걸어요$(if (-not $both) { " (빈 칸이 $($sideKo[$sg])에만 있어서 징조 없이도 그쪽에 걸려요)" }). 그다음 <b>바로</b> 액트 2 <b>영혼의 우물</b>에서 드러내고, 나온 선택지 중에서 골라요.<br><span class=""sub"">$($sideKo[$sg]) 심연 옵션 중 쓸 만한 것: $($names -join ' · ')</span></li>"
        } else {
            $o += '<li>이 아이템의 빈 칸 쪽 심연 옵션 중에는 쓸 만한 게 없어요. <b>뼈는 건너뛰고</b> 엑잘티드 오브로 채워요.</li>'
        }
        $left = $openP + $openS - [int][bool]$sg
        if ($left -gt 0) { $o += "<li>$(if ($sg) { '<b>드러낸 다음에</b> ' })남은 빈 칸 $($left)개는 엑잘티드 오브로 채워요 (낮은 등급을 피하려면 상위 엑잘티드 오브). <b>남은 칸을 다 채울 거면 찬미의 징조는 필요 없어요.</b> 접두 칸엔 결국 접두 옵션이, 접미 칸엔 접미 옵션이 들어가서 확률이 같아요. 징조는 한쪽 칸을 일부러 비워 둘 때만 써요.$(if ($sg) { '<br><span class="sub">드러낸 다음에 바르는 이유: 심연 옵션 결과를 보고 엑잘을 더 쓸지 정할 수 있고, 같은 종류 옵션이 엑잘로 먼저 붙어 우물 선택지가 줄어드는 것도 막아요.</span>' })</li>" }
        $o += "<li>결과가 나쁘면 카오스 오브 · 말소의 징조 · 완벽한 에센스로 고쳐요 (아래).$(if ($sg) { ' 이것도 <b>꼭 드러낸 다음에</b> 쓰세요. 드러내기 전에 쓰면 숨은 옵션이 지워져서 뼈값을 잃을 수 있어요.' })</li>"
        $o += '</ol>'
    }
    elseif ($hidP + $hidS) {
        $o += '<div class="zh" style="margin-top:12px">추천 순서 <span class="sub">(숨은 옵션이 있을 때)</span></div><ol class="pmods" style="padding-left:20px">'
        $o += '<li><b>먼저</b> 액트 2 <b>영혼의 우물</b>에서 숨은 옵션을 드러내고 선택지 중에서 골라요.</li>'
        $o += '<li>그다음 F2로 이 아이템을 다시 보면 남은 칸에 무엇을 붙일지 나와요. 엑잘티드 오브는 그때 발라요.</li>'
        $o += '</ol><div class="impmsg bad">드러내기 전에 <b>카오스 오브 · 말소의 징조 · 완벽한 에센스</b>를 쓰면 숨은 옵션이 지워질 수 있어요 (뼈값을 잃어요). 엑잘티드 오브도 드러낸 다음에 바르는 게 안전해요.</div>'
    }

    # 자리마다 붙을 수 있는 옵션 (아이템 레벨 이하, 이미 있는 옵션 종류 제외)
    $poolOf = { param($g, $minLv) @($pool.Ents | Where-Object { $_.G -eq $g -and $_.Lv -le $il -and $_.Lv -ge $minLv -and $_.W -gt 0 -and -not $have.ContainsKey($_.Fam) }) }
    $isMagic = ($it.Rarity -eq 'magic')
    $meth = @(
        @{ N = '엑잘티드 오브'; Min = 0; Id = 'exalted' }, @{ N = '상위 엑잘티드 오브'; Min = 35; Id = 'greater-exalted-orb' }, @{ N = '완벽한 엑잘티드 오브'; Min = 50; Id = 'perfect-exalted-orb' })
    if ($isMagic) { $meth = @(@{ N = '제왕의 오브'; Min = 0; Id = 'regal' }) }
    $omen = @{ 1 = 'omen-of-sinistral-exaltation'; 2 = 'omen-of-dextral-exaltation' }
    # 징조는 반대쪽에도 빈 자리가 있을 때만 의미가 있음 (한쪽만 비면 엑잘은 무조건 그쪽에 붙음)
    # 표·비용은 엑잘만 기준 (빈 칸을 다 채우면 징조 없이도 각 칸 확률이 같음). 양쪽이 비었을 때만 아래에 징조 안내 한 줄
    $bothOpen = @{ 1 = (-not $isMagic -and $openS -gt 0); 2 = (-not $isMagic -and $openP -gt 0) }
    $useOmen = @{ 1 = $false; 2 = $false }
    $best = @{}
    foreach ($g in 1, 2) {
        $open = $openP; if ($g -eq 2) { $open = $openS }
        if ($open -le 0) { continue }
        $all0 = & $poolOf $g 0; $tot = @{}; foreach ($m in $meth) { $tot[$m.Min] = ((& $poolOf $g $m.Min) | Measure-Object W -Sum).Sum }
        $fams = @($all0 | Group-Object Fam | ForEach-Object {
                $gr = @($_.Group | Sort-Object Lv -Descending); $top = $gr[0]
                $wl = Test-CraftWant $top $wants; $rw = Get-CraftRule $top.Text
                $pp = @{}; $pt = @{}; foreach ($m in $meth) { $w = ($gr | Where-Object { $_.Lv -ge $m.Min } | Measure-Object W -Sum).Sum; $pp[$m.Min] = $(if ($tot[$m.Min]) { [double]$w / $tot[$m.Min] } else { 0 }); $pt[$m.Min] = $(if ($tot[$m.Min] -and $top.Lv -ge $m.Min) { [double]$top.W / $tot[$m.Min] } else { 0 }) }
                [pscustomobject]@{ Top = $top; Want = $wl; Rule = $rw; P = $pp; PT = $pt; Score = $(if ($wl) { 10 } else { 0 }) + $rw }
            } | Where-Object { $_.Want -or $_.Rule -gt 0 } | Sort-Object Score, { $_.P[0] } -Descending | Select-Object -First 7)
        if (-not $fams.Count) { continue }
        $o += "<div class=""zh"" style=""margin-top:12px"">빈 $($sideKo[$g]) 자리에 붙일 옵션 <span class=""sub"">($($open)칸 · 이 아이템 레벨에서 나올 수 있는 가장 높은 등급 · 확률은 그 최고 등급이 붙을 확률, 작은 글씨는 등급 상관없이 그 옵션이 붙을 확률)</span></div>"
        $o += '<table class="cmptbl"><thead><tr><th>옵션</th><th>빌드</th>'
        foreach ($m in $meth) { $o += "<th>$(Esc $m.N)$(if ($useOmen[$g]) { ' + ' + $(if ($g -eq 1) { '좌측' } else { '우측' }) + ' 찬미 징조' })</th>" }
        $o += '</tr></thead><tbody>'
        foreach ($f in $fams) {
            $bw = '<span class="sub">-</span>'; if ($f.Want) { $bw = '<b class="good">목표</b>' } elseif ($f.Rule -ge 0.5) { $bw = '<span class="mid">값 오름</span>' }
            $o += "<tr><td>$(Esc ($f.Top.Text -replace "`n", ' / '))</td><td>$bw</td>"; foreach ($m in $meth) { $o += "<td>$(Format-Pct $f.PT[$m.Min])<br><span class=""sub"">등급 무관 $(Format-Pct $f.P[$m.Min])</span></td>" }; $o += '</tr>'
        }
        $o += '</tbody></table>'
        # 목표 옵션 중 가장 좋은 것으로 방법 비교
        $tg = @($fams | Where-Object { $_.Want }) | Select-Object -First 1; if (-not $tg) { $tg = $fams[0] }
        $best[$g] = $tg
        $rows = @()
        foreach ($m in $meth) {
            $ids = @($m.Id); if ($useOmen[$g]) { $ids += $omen[$g] }
            $c = Get-CraftCost $ids; $p = [double]$tg.P[$m.Min]; $pt = [double]$tg.PT[$m.Min]; $avgT = $null; if ($null -ne $c -and $pt -gt 0) { $avgT = $c / $pt }
            $avg = $null; if ($null -ne $c -and $p -gt 0) { $avg = $c / $p }
            $rows += [pscustomobject]@{ M = $m; C = $c; P = $p; Avg = $avg; PT = $pt; AvgT = $avgT }
        }
        $o += "<div class=""pwhy"">목표 <b>$(Esc (($tg.Top.Text -replace "`n", ' / ') -replace '\(\d+(?:\.\d+)?-\d+(?:\.\d+)?\)', '#'))</b> <span class=""sub"">(최고 등급: $(Esc ($tg.Top.Text -replace "`n", ' / ')))</span>:</div><ul class=""pmods"">"
        $ok = @($rows | Where-Object { $null -ne $_.AvgT } | Sort-Object AvgT)
        foreach ($r in $rows) {
            $nm = $r.M.N; if ($useOmen[$g]) { $nm += " + $($CraftCur[$omen[$g]])" }
            $mark = ''; if ($ok.Count -and $r -eq $ok[0]) { $mark = ' <b class="good">← 가장 쌈</b>' }
            $o += "<li>$(Esc $nm): 1번 $(Format-CraftEx $r.C) · <b>최고 등급 확률 $(Format-Pct $r.PT)</b>$(if ($null -ne $r.AvgT) { ' · 성공 1번당 평균 ' + (Format-CraftEx $r.AvgT) })$mark<br><span class=""sub"">등급 상관없이 이 옵션이 붙을 확률 $(Format-Pct $r.P)$(if ($null -ne $r.Avg) { ' · 1번당 평균 ' + (Format-CraftEx $r.Avg) })</span></li>"
        }
        $o += '</ul>'
        if (-not $isMagic) {
            $og = 3 - $g
            if ($bothOpen[$g]) {
                $oc = Get-CraftCost @($omen[$g])
                $o += "<div class=""sub"">표의 확률은 엑잘이 $($sideKo[$g]) 칸에 붙을 때 기준이에요. 빈 칸을 다 채울 거면 징조 없이 엑잘만 쓰면 돼요. $($sideKo[$og]) 칸을 일부러 비워 두고 $($sideKo[$g])만 채우고 싶을 때만 <b>$(Esc $CraftCur[$omen[$g]])</b>$(if ($null -ne $oc) { ' (1개 ' + (Format-CraftEx $oc) + ')' })를 같이 쓰세요.</div>"
            } else {
                $o += "<div class=""pwhy"">$($sideKo[$og]) 자리는 꽉 찼어요. 그래서 엑잘티드 오브만 발라도 <b>무조건 $($sideKo[$g])에 붙어요</b>. 징조는 필요 없어요.</div>"
            }
        }
        $o += "<div class=""sub"">실패하면 그 자리에 다른 $($sideKo[$g]) 옵션이 붙어요. 가장 잘 나오는 건 $(Esc ((@($all0 | Group-Object Fam | Sort-Object { -($_.Group | Measure-Object W -Sum).Sum } | Select-Object -First 3 | ForEach-Object { (@($_.Group | Sort-Object Lv -Descending)[0].Text -replace "`n", ' / ') -replace '\(\d+(?:\.\d+)?-\d+(?:\.\d+)?\)', '#' })) -join ' · '))예요.</div>"
    }

    # 심연(훼손) 옵션: 뼈로 숨은 옵션을 붙이고 액트 2 영혼의 우물에서 드러내며 고름
    if (-not $isMagic -and $it.Rarity -eq 'rare' -and @($pool.Des).Count) {
        $bone = 'preserved-rib'; $boneK = '방어구'; if ($cat -like 'weapon.*' -or $cat -eq 'armour.quiver') { $bone = 'preserved-jawbone'; $boneK = '무기·화살통' } elseif ($cat -like 'accessory.*') { $bone = 'preserved-collarbone'; $boneK = '목걸이·반지·허리띠' }
        $boneKo = $CraftCur[$bone]; $boneSh = $boneKo -replace '^보존된 ', ''
        $hasDes = @($found | Where-Object { $_.E.Fam.StartsWith('D:') }).Count
        $o += "<div class=""zh"" style=""margin-top:12px"">심연 옵션 넣기 <span class=""sub"">(훼손 → 액트 2 영혼의 우물)</span></div>"
        if ($hidP + $hidS) { $o += '<div class="pwhy y">이 아이템에는 아직 드러내지 않은 심연(훼손) 옵션이 있어요. 영혼의 우물에서 먼저 드러내세요.</div>' }
        elseif ($hasDes) { $o += '<div class="pwhy y">이 아이템에는 이미 심연(훼손) 옵션이 있어요.</div>' }
        $o += '<ol class="pmods" style="padding-left:20px">'
        $o += "<li><b>$($boneKo)</b>($($boneK)용)를 희귀 아이템에 써요. $(if ($openP -gt 0 -and $openS -gt 0) { '빈 자리가 양쪽에 있으니, 접두 자리를 원하면 <b>좌측 강령술의 징조</b>, 접미 자리를 원하면 <b>우측 강령술의 징조</b>를 소지품에 두고 쓰세요.' } elseif ($openP -gt 0) { '빈 자리가 <b>접두에만</b> 있어서 징조 없이도 접두에 붙어요.' } elseif ($openS -gt 0) { '빈 자리가 <b>접미에만</b> 있어서 징조 없이도 접미에 붙어요.' } else { '' }) 1번 $(Format-CraftEx (Get-CraftCost @($bone))), 징조까지 $(Format-CraftEx (Get-CraftCost @($bone, 'omen-of-dextral-necromancy')))<br><span class=""sub"">갉힌 $($boneSh) = 아이템 레벨 64 이하만 · 고대 $($boneSh) = 옵션 레벨 40 이상만 나옴</span></li>"
        $o += '<li>아이템에 <b>드러나지 않은 옵션</b>이 생겨요. <b>액트 2 마스토돈 불모지 → 무광의 통로 → 영혼의 우물</b>로 가세요 (처음 한 번 가서 웨이포인트를 켜 두면 다음부터 바로 가요).</li>'
        $o += '<li>영혼의 우물에서 드러내면 나온 <b>선택지 중 하나를 골라요</b>. 마음에 드는 게 없으면 <b>심연의 메아리의 징조</b>를 갖고 있을 때 선택지를 한 번 다시 뽑을 수 있어요' + $(if ((Get-CraftCost @('omen-of-abyssal-echoes'))) { " ($(Format-CraftEx (Get-CraftCost @('omen-of-abyssal-echoes'))))" }) + '.</li>'
        if ($cat -like 'weapon.*' -or $cat -like 'accessory.*') { $o += '<li>무기·장신구는 <b>군주의 징조</b>(울라만) · <b>군왕의 징조</b>(아마나무) · <b>검은 피의 징조</b>(쿠르갈)로 어느 군주의 옵션이 나올지 정할 수 있어요.</li>' }
        $o += '</ol>'
        if (-not $openP -and -not $openS) { $o += '<div class="impmsg bad">빈 자리가 없으면 뼈를 쓸 때 <b>기존 옵션 하나가 무작위로 지워져요</b>. 좋은 옵션이 지워질 수 있으니 조심하세요.</div>' }
        foreach ($g in 1, 2) {
            $dz = @($pool.Des | Where-Object { $_.G -eq $g -and -not $have.ContainsKey($_.Fam) })
            if (-not $dz.Count) { continue }
            $open = $openP; if ($g -eq 2) { $open = $openS }
            $o += "<div class=""sub"" style=""margin-top:6px"">$($sideKo[$g])에 나올 수 있는 심연 옵션$(if ($open -le 0) { ' (빈 자리 없음)' }):</div><table class=""cmptbl""><thead><tr><th>옵션</th><th>군주</th><th>빌드</th></tr></thead><tbody>"
            foreach ($e in @($dz | Sort-Object { if (Test-CraftWant $_ $wants) { 0 } elseif ((Get-CraftRule $_.Text) -gt 0) { 1 } else { 2 } }, Who)) {
                $wl = Test-CraftWant $e $wants; $bw = '<span class="sub">-</span>'; if ($wl) { $bw = '<b class="good">목표</b>' } elseif ((Get-CraftRule $e.Text) -ge 0.3) { $bw = '<span class="mid">값 오름</span>' }
                $o += "<tr><td>$(Esc ($e.Text -replace "`n", ' / '))</td><td>$(Esc $e.Who)</td><td>$bw</td></tr>"
            }
            $o += '</tbody></table>'
        }
    }
    if (-not $openP -and -not $openS -and -not $isMagic) { $o += '<div class="pwhy" style="margin-top:10px">빈 자리가 없어요. 바꾸려면 쓸모없는 옵션을 지워야 해요 (아래).</div>' }

    # 쓸모없는 옵션 지우고 다시 붙이기
    if (-not $isMagic) {
        $weak = @($found | Where-Object { -not $_.Frac -and -not $_.E.Fam.StartsWith('D:') -and -not (Test-CraftWant $_.E $wants) -and (Get-CraftRule $_.Text) -lt 0.4 })
        $nonF = @($found | Where-Object { -not $_.Frac })
        if ($weak.Count -and $nonF.Count) {
            $low = @($nonF | Sort-Object { $_.E.Lv })[0]
            $o += '<div class="zh" style="margin-top:12px">쓸모없는 옵션 바꾸기</div>'
            if ($hidP + $hidS) { $o += '<div class="impmsg bad">숨은 심연 옵션을 <b>드러낸 다음에</b> 하세요. 지금 쓰면 숨은 옵션이 지워질 수 있어요.</div>' }
            $o += '<ul class="pmods">'
            if ($weak -contains $low -and @($nonF | Where-Object { $_.E.Lv -eq $low.E.Lv }).Count -eq 1) {
                # 지운 뒤: 그 자리 + 원래 빈 자리 중 아무 곳에 새 옵션 하나
                $h2 = @{}; foreach ($k in $have.Keys) { if ($k -ne $low.E.Fam) { $h2[$k] = 1 } }
                $oP = $openP; $oS = $openS; if ($low.E.G -eq 1) { $oP++ } else { $oS++ }
                $pz = @($pool.Ents | Where-Object { $_.Lv -le $il -and $_.W -gt 0 -and -not $h2.ContainsKey($_.Fam) -and (($_.G -eq 1 -and $oP -gt 0) -or ($_.G -eq 2 -and $oS -gt 0)) })
                $tw = ($pz | Measure-Object W -Sum).Sum; $hw = ($pz | Where-Object { Test-CraftWant $_ $wants } | Measure-Object W -Sum).Sum
                $o += "<li><b>절사의 징조 + 카오스 오브</b> (1번 $(Format-CraftEx (Get-CraftCost @('omen-of-whittling', 'chaos')))): 레벨이 가장 낮은 <b>$(Esc $low.Text)</b>가 확실히 지워지고 새 옵션 1개가 붙어요. 새 옵션이 목표 옵션일 확률 $(Format-Pct $(if ($tw) { [double]$hw / $tw } else { 0 })).</li>"
            }
            foreach ($g in 1, 2) {
                $wg = @($weak | Where-Object { $_.E.G -eq $g }); if (-not $wg.Count) { continue }
                $ng = @($nonF | Where-Object { $_.E.G -eq $g }).Count + $(if ($g -eq 1) { $hidP } else { $hidS })
                $er = @{ 1 = 'omen-of-sinistral-erasure'; 2 = 'omen-of-dextral-erasure' }[$g]
                $o += "<li><b>$($CraftCur[$er]) + 카오스 오브</b> (1번 $(Format-CraftEx (Get-CraftCost @($er, 'chaos')))): $($sideKo[$g]) $($ng)개 중 하나가 무작위로 지워져요. 쓸모없는 $(Esc ((@($wg | ForEach-Object { $_.Text })) -join ', '))가 지워질 확률 $(Format-Pct ([double]$wg.Count / [Math]::Max(1, $ng))).</li>"
            }
            $o += '</ul>'
        }
    }

    $ess = Render-CraftEssence $it $pool $found $wants $il $openP $openS
    if (($hidP + $hidS) -and $ess) { $o += '<div class="impmsg bad" style="margin-top:12px">아래 완벽한 에센스도 숨은 심연 옵션을 <b>드러낸 다음에</b> 쓰세요. 옵션 하나를 지우는데, 숨은 옵션이 지워질 수 있어요.</div>' }
    $o += $ess
    if ($it.Rarity -eq 'normal') {
        $es = @(); $esN = @{}; foreach ($w in $wants) { $hit = @($pool.Ess | Where-Object { $w.A -contains $_.Key -and $_.Lv -le $il -and $_.Name -notmatch '^완벽한|합금$' } | Sort-Object Lv -Descending | Select-Object -First 1); if ($hit.Count -and -not $esN.ContainsKey($hit[0].Name)) { $esN[$hit[0].Name] = 1; $es += "$(($hit[0].Text) -replace '\(\d+(?:\.\d+)?-\d+(?:\.\d+)?\)', '#') → $($hit[0].Name)" } }
        if ($es.Count) { $o += "<div class=""sub"" style=""margin-top:10px"">에센스는 <b>마법</b> 아이템에만 써요. 흰색 기본템은 먼저 진화의 오브로 마법으로 만든 다음 에센스를 쓰세요. 목표 옵션이 확정되는 에센스: $(Esc ($es -join ' · '))</div>" }
    }
    if (-not $wants.Count) { $o += '<div class="sub" style="margin-top:6px">빌드 가이드에서 목표 빌드를 고르면 그 빌드에 필요한 옵션을 "목표"로 표시해요.</div>' }
    $o + '</div>'
}

Init-ZoneGuide
if ($script:Cfg.PriceOn) { Prefetch-TradeData }
if ($script:P2WSearch.Count) { $script:Guide = Get-GuideData $script:Cfg.Target }

# ---------------------------------------------------------------- 빌드 탭

$SlotKoShort = @{ 'Weapon 1' = '무기'; 'Weapon 2' = '보조 무기'; 'Weapon 1 Swap' = '2세트 무기'; 'Weapon 2 Swap' = '2세트 보조'; 'Weapon 1 Set 3' = '3세트 무기'; 'Weapon 2 Set 3' = '3세트 보조'; 'Helmet' = '투구'; 'Body Armour' = '갑옷'; 'Gloves' = '장갑'; 'Boots' = '신발'; 'Amulet' = '목걸이'; 'Ring 1' = '반지 1'; 'Ring 2' = '반지 2'; 'Ring 3' = '반지 3'; 'Belt' = '벨트'; 'Offhand2' = '2세트 보조'; 'Weapon2' = '2세트 무기' }
$SlotOrder = @('Weapon 1', 'Weapon 2', 'Helmet', 'Body Armour', 'Gloves', 'Boots', 'Amulet', 'Belt', 'Ring 1', 'Ring 2', 'Ring 3', 'Weapon 1 Swap', 'Weapon 2 Swap', 'Weapon 1 Set 3', 'Weapon 2 Set 3')

# ---------------- 장비 방향: 빌드자료.zip 안의 bases.json (지금 게임에 나오는 기본 템 이름 · 종류 · 요구치) + 빌드마다 손으로 정리한 우선순위
$script:BaseD = $null
function Get-BaseData {
    if ($null -eq $script:BaseD) {
        $script:BaseD = @{ b = @(); k = @{} }
        if (Load-BuildData) { try { $e = $script:BDZip.GetEntry('bases.json'); if ($e) { $sr = New-Object IO.StreamReader($e.Open(), [Text.Encoding]::UTF8); $ser = New-Object System.Web.Script.Serialization.JavaScriptSerializer; $ser.MaxJsonLength = [int]::MaxValue; try { $script:BaseD = $ser.DeserializeObject($sr.ReadToEnd()) } finally { $sr.Dispose() } } } catch {} }
    }
    $script:BaseD
}
$KindKo = @{ 'Two Hand Sword' = '양손 검'; 'One Hand Sword' = '한손 검'; 'Two Hand Axe' = '양손 도끼'; 'One Hand Axe' = '한손 도끼'; 'Two Hand Mace' = '양손 철퇴'; 'One Hand Mace' = '한손 철퇴'; 'Dagger' = '단검'; 'Claw' = '클로'; 'Flail' = '도리깨'; 'Spear' = '창'; 'Staff' = '지팡이'; 'Wand' = '마법봉'; 'Sceptre' = '셉터'; 'Bow' = '활'; 'Crossbow' = '석궁'; 'Talisman' = '부적'; 'Shield' = '방패'; 'Focus' = '집중구'; 'Helmet' = '투구'; 'Body Armour' = '갑옷'; 'Gloves' = '장갑'; 'Boots' = '신발' }
$DefKo = @{ 'Armour' = '방어도'; 'Evasion' = '회피'; 'Energy Shield' = '에너지 보호막' }
function Get-KindKo([string]$t, [string]$s) { $d = (@($s -split '/' | Where-Object { $DefKo.ContainsKey($_) } | ForEach-Object { $DefKo[$_] }) -join '+'); if ($d) { "$d $($KindKo[$t])" } else { [string]$KindKo[$t] } }
# 빌드 파일에 적힌 기본 템 이름 → @(종류, 방어 종류). 모르면 $null
function Get-ItemKind([string]$en) { $k = (Get-BaseData)['k']; if ($en -and $k.ContainsKey($en)) { return , @([string]$k[$en] -split '\|') }; $null }
# 그 레벨에 낄 수 있는 가장 좋은 기본 템과 다음 것
function Find-Base([string]$t, [string]$s, [int]$lv) {
    $l = @((Get-BaseData)['b'] | Where-Object { $_[1] -eq $t -and $_[2] -eq $s }); if (-not $l.Count) { return $null }
    $now = @($l | Where-Object { $_[3] -le $lv } | Sort-Object { [double]$_[7] }, { [int]$_[3] }) | Select-Object -Last 1
    $nx = @($l | Where-Object { $_[3] -gt $lv -and (-not $now -or [double]$_[7] -gt [double]$now[7]) } | Sort-Object { [int]$_[3] }, { -[double]$_[7] }) | Select-Object -First 1
    [pscustomobject]@{ Now = $now; Next = $nx }
}
function Format-BaseReq($b) { $q = @("Lv $($b[3])"); if ($b[4]) { $q += "힘 $($b[4])" }; if ($b[5]) { $q += "민첩 $($b[5])" }; if ($b[6]) { $q += "지능 $($b[6])" }; $q -join ' · ' }
# 빌드마다 손으로 정리한 장비 방향 (가이드 글을 읽고 정리). Gem = 레벨마다 주력 스킬 젬이 요구하는 힘/민첩
$GearGuides = @{
    'cyclone-duelist-build-leveling-starter' = @{
        Dir = '양손 검 · 방어도 빌드'
        Avoid = '회피만 있는 템, 에너지 보호막만 있는 템은 안 맞아요. 방어도+회피가 같이 붙은 템은 괜찮아요.'
        Attr = '힘 위주로 찍고, 민첩은 템과 스킬 요구치만큼만 맞추세요.'
        Why = '갑옷과 양손 검이 힘을 더 많이 요구하고, 힘은 생명력도 올려 줘요.'
        Order = '무기 → 이동 속도 신발 → 생명력·저항 붙은 방어구'
        Gem = @(@(22, 24, '회오리바람'), @(31, 32, '칼날 도관'), @(41, 41, '세계절단자'))
        Slots = @(
            @{ S = 'Weapon 1'; T = 'Two Hand Sword'; D = @(''); W = '물리 피해 #% 증가 > 공격 속도 #% 증가 > 모든 근접 스킬 레벨 #'; N = '새 양손 검이 나오면 제일 먼저 바꿀 칸이에요' }
            @{ S = 'Body Armour'; T = 'Body Armour'; D = @('Armour'); W = '생명력 최대치 # · 화염/냉기/번개 저항 #% · 방어도 #% 증가'; N = '' }
            @{ S = 'Helmet'; T = 'Helmet'; D = @('Armour', 'Armour/Evasion'); W = '생명력 최대치 # · 화염/냉기/번개 저항 #%'; N = '' }
            @{ S = 'Gloves'; T = 'Gloves'; D = @('Armour', 'Armour/Evasion'); W = '공격 시 물리 피해 #~# 추가 · 공격 속도 #% 증가 · 생명력 최대치 #'; N = '' }
            @{ S = 'Boots'; T = 'Boots'; D = @('Armour', 'Armour/Evasion'); W = '이동 속도 #% 증가 (1순위) · 생명력 최대치 # · 화염/냉기/번개 저항 #%'; N = '이동 속도 없는 희귀보다 이동 속도 있는 마법 신발이 나아요' }
            @{ S = 'Amulet'; T = ''; K = '목걸이 (종류 상관없음)'; W = '생명력 최대치 # · 화염/냉기/번개 저항 #% · 모자란 만큼 힘 # / 민첩 #'; N = '' }
            @{ S = 'Belt'; T = ''; K = '벨트 (종류 상관없음)'; W = '생명력 최대치 # · 화염/냉기/번개 저항 #%'; N = '' }
            @{ S = 'Ring'; T = ''; K = '반지 2개'; W = '공격 시 물리 피해 #~# 추가 · 생명력 최대치 # · 화염/냉기/번개 저항 #%'; N = '' }
        )
    }
}
function Get-GearGuide($g) { $l = [string]$g.Link; foreach ($k in $GearGuides.Keys) { if ($l -like "*$k*") { return $GearGuides[$k] } }; $null }
# 보고 있는 단계에 맞는 레벨 (내 레벨이 그 단계 안이면 내 레벨)
function Get-GearLevel($st) { $lv = [int](Get-CurLevel); if ($st.Range) { if ($lv -lt $st.Range[0]) { $lv = [int]$st.Range[0] }; if ($lv -gt $st.Range[1]) { $lv = [int]$st.Range[1] } }; [Math]::Max(1, $lv) }
# 빌드 파일에서 읽은 방향: 무기 종류 + 방어 종류 (패시브의 방어도/회피/보호막 증가와 장비 종류를 모두 더해서 판단)
function Get-AutoGearDir($g, $v) {
    $sc = @{ 'Armour' = 0.0; 'Evasion' = 0.0; 'Energy Shield' = 0.0 }; $wp = ''
    foreach ($it in @($v.Items)) { $k = Get-ItemKind ([string]$it.Item.Name); if (-not $k) { $k = Get-ItemKind ([string]$it.Item.Base) }; if (-not $k) { continue }; if ($it.Slot -eq 'Weapon 1') { $wp = [string]$KindKo[$k[0]] }; $ds = @($k[1] -split '/' | Where-Object { $sc.ContainsKey($_) }); foreach ($d in $ds) { $sc[$d] += 20 / $ds.Count } }
    $tn = $null; if ($v.Pob -and $v.Pob.Nodes.Count) { try { $tn = Get-TreeNodes $v.Pob.TreeVersion } catch {} }
    if ($tn) { foreach ($id in $v.Pob.Nodes) { $n = $tn[[string]$id]; if (-not $n) { continue }; foreach ($q in @($n['stats'])) { if ($q -match '^(\d+)% increased (?:maximum )?(Armour|Evasion|Energy Shield)(?: Rating)?(?: and (?:maximum )?(Evasion|Energy Shield)(?: Rating)?)?$') { $a = [double]$Matches[1]; $d1 = $Matches[2]; $d2 = $Matches[3]; if ($d2) { $sc[$d1] += $a / 2; $sc[$d2] += $a / 2 } else { $sc[$d1] += $a } } } } }
    $o = @($sc.Keys | Sort-Object { -$sc[$_] }); $df = ''
    if ($sc[$o[0]] -ge 15) { $df = $DefKo[$o[0]]; if ($sc[$o[1]] -ge 0.5 * $sc[$o[0]]) { $df += " + $($DefKo[$o[1]])" } }
    (@($wp, $(if ($df) { "$df 위주" })) | Where-Object { $_ }) -join ' · '
}
# 지금 필요한 힘/민첩/지능 (추천 템과 주력 스킬 중 가장 큰 값)
function Get-GearNeed($gg, [int]$lv, $v) {
    $tri = 1; if ($v -and $v.Pob -and $v.Pob.Nodes.Count) { try { $tn = Get-TreeNodes $v.Pob.TreeVersion; if ($tn) { foreach ($id in $v.Pob.Nodes) { $n = $tn[[string]$id]; if ($n -and $n['isKeystone'] -and (@($n['stats']) -join ' ') -match 'Triple Attribute requirements of Martial Weapons') { $tri = 3 } } } } catch {} }   # 거인의 피
    $m = @(0, 0, 0); $w = @('', '', '')
    foreach ($s in $gg.Slots) { if (-not $s.T) { continue }; $f = Find-Base $s.T $s.D[0] $lv; if ($f -and $f.Now) { $mul = 1; if ($s.S -eq 'Weapon 1') { $mul = $tri }; for ($i = 0; $i -lt 3; $i++) { $q = [int]$f.Now[4 + $i] * $mul; if ($q -gt $m[$i]) { $m[$i] = $q; $w[$i] = [string]$f.Now[0]; if ($mul -gt 1) { $w[$i] += ", '거인의 피'로 3배" } } } } }
    foreach ($x in $gg.Gem) { if ($lv -ge $x[0]) { for ($i = 0; $i -lt 2; $i++) { if ($x[1] -gt $m[$i]) { $m[$i] = [int]$x[1]; $w[$i] = "$($x[2]) 스킬" } } } }
    $n = @('힘', '민첩', '지능'); $p = @(); for ($i = 0; $i -lt 3; $i++) { if ($m[$i]) { $p += "$($n[$i]) $($m[$i]) ($($w[$i]))" } }; $p -join ' · '
}
function Render-GearDirCard($g, $v) {
    $gg = Get-GearGuide $g; $auto = Get-AutoGearDir $g $v
    if (-not $gg) { if (-not $auto) { return '' }; return (Card '장비 방향' '' "<div class=""gdir"">$(Esc $auto)</div><div class=""sub"" style=""margin-top:4px"">빌드 파일의 장비 종류와 패시브를 더해서 판단했어요.</div>") }
    $lv = Get-GearLevel $v.Stage
    $h = "<div class=""gdir"">$(Esc $gg.Dir)</div><div class=""gl""><b>능력치</b>$(Esc $gg.Attr) <span class=""sub"">$(Esc $gg.Why)</span></div><div class=""gl""><b>Lv $lv 요구치</b>$(Esc (Get-GearNeed $gg $lv $v))</div><div class=""gl""><b>바꿀 순서</b>$(Esc $gg.Order)</div><div class=""gl""><b>피할 것</b>$(Esc $gg.Avoid)</div>"
    Card '장비 방향' "Lv $lv 기준" $h
}
# 정리해 둔 빌드의 장비 칸: 지금 낄 템 이름 + 볼 옵션. 빌드 파일에 고유 아이템이나 제대로 된 옵션이 있으면 같이
function Render-GearGuide($g, $v) {
    $gg = Get-GearGuide $g; $lv = Get-GearLevel $v.Stage; $c = ''
    foreach ($s in $gg.Slots) {
        $its = @($v.Items | Where-Object { $_.Slot -eq $s.S -or ($s.S -eq 'Ring' -and $_.Slot -like 'Ring*') }); $lb = [string]$SlotKoShort[$s.S]; if ($s.S -eq 'Ring') { $lb = '반지' }
        $uq = @($its | Where-Object { $_.Item.Rarity -eq 'UNIQUE' } | ForEach-Object { Tr-ItemName $_.Item } | Where-Object { $_ }); $rows = ''
        if ($s.T) { foreach ($d in $s.D) { $f = Find-Base $s.T $d $lv; if ($f -and $f.Now) { $nx = ''; if ($f.Next) { $nx = "<div class=""sub"">다음: $(Esc $f.Next[0]) (Lv $($f.Next[3]))</div>" }; $rows += "<div class=""gb""><b>$(Esc $f.Now[0])</b> <span class=""sub"">$(Esc (Get-KindKo $s.T $d)) · $(Esc (Format-BaseReq $f.Now))</span>$nx</div>" } } } else { $rows = "<div class=""gb""><b>$(Esc $s.K)</b></div>" }
        if ($uq.Count) { $ut = (@($uq | Group-Object | ForEach-Object { if ($_.Count -gt 1) { "$($_.Name) ×$($_.Count)" } else { $_.Name } }) -join ', '); $rows = "<div class=""gu"">★ 최종 목표: $(Esc $ut)</div><div class=""sub"">구하기 전까지</div>$rows" }
        $fm = ''; if (-not $uq.Count -and $its.Count) { $md = @($its[0].Item.Mods); if ($md.Count -ge 3) { $fm = "<div class=""sub"" style=""margin-top:4px"">빌드 파일 옵션: $(Esc ((@($md | ForEach-Object { Tr-GearMod $_.Text })) -join ' / '))</div>" } }
        $nt = ''; if ($s.N) { $nt = "<div class=""sub"" style=""margin-top:3px"">$(Esc $s.N)</div>" }
        $c += "<div class=""slot""><div class=""in""><div class=""sl"">$(Esc $lb)</div>$rows<div class=""gw"">볼 옵션: $(Esc $s.W)</div>$nt$fm</div></div>"
    }
    $x = @($v.Items | Where-Object { $_.Slot -eq 'Weapon 2' -and $_.Item.Rarity -ne 'UNIQUE' }); $ex = ''
    if ($x.Count) { $k = Get-ItemKind ([string]$x[0].Item.Name); if ($k) { $ex = "두 번째 무기 세트: $(Get-KindKo $k[0] $k[1]) (빌드 파일에 $(Tr-ItemName $x[0].Item)(으)로 적혀 있어요). " } }
    "<div class=""gear"">$c</div><div class=""sub"" style=""line-height:1.6"">$(Esc $ex)빌드 파일에는 대부분 가장 낮은 템 이름만 적혀 있어서, 지금 레벨에 낄 수 있는 이름으로 바꿔서 보여줘요. 볼 옵션은 공개된 회오리 가이드 글을 정리한 거예요. 투구·목걸이·벨트는 일반적인 추천이에요. 옵션 이름은 거래소 검색 칸에 그대로 치면 나오는 이름이에요 (저항 3개를 한 번에 찾을 땐 [유사] 원소 저항력 총 +#%, 생명력은 [유사] 생명력 최대치 총 +#).</div>"
}
# 게임 위 창 · 질문하기에 넣을 글
function Get-GearLines($g, $v) {
    $gg = Get-GearGuide $g; if (-not $gg) { return @() }; $lv = Get-GearLevel $v.Stage; $o = @()
    foreach ($s in $gg.Slots) { $lb = [string]$SlotKoShort[$s.S]; if ($s.S -eq 'Ring') { $lb = '반지' }; $n = ''; if ($s.T) { $n = (@($s.D | ForEach-Object { $f = Find-Base $s.T $_ $lv; if ($f -and $f.Now) { $f.Now[0] } }) -join ' / ') }; $o += [pscustomobject]@{ L = $lb; N = $n; W = $s.W } }
    $o
}

function Test-PobFilled($p) { $p -and ($p.Skills.Count -or $p.Items.Count -or $p.Nodes.Count) }

# 비어 있는 단계는 가까운 앞 단계(없으면 뒤 단계) 내용을 대신 씀
function Get-StageView($g, [int]$i) {
    $st = $g.Stages[$i]; $p = $st.Pob; $from = ''
    if (-not (Test-PobFilled $p) -and -not ($st.Lines -and $st.Lines.Count)) {
        $fb = $null
        for ($k = $i - 1; $k -ge 0; $k--) { if (Test-PobFilled $g.Stages[$k].Pob) { $fb = $g.Stages[$k]; break } }
        if (-not $fb) { for ($k = $i + 1; $k -lt $g.Stages.Count; $k++) { if (Test-PobFilled $g.Stages[$k].Pob) { $fb = $g.Stages[$k]; break } } }
        if ($fb) { $p = $fb.Pob; $from = $fb.Title }
    }
    $items = @(); $itemFrom = ''
    if ($p) { $items = @($p.Items) }
    if (-not $items.Count) { for ($k = $i - 1; $k -ge 0; $k--) { $q = $g.Stages[$k].Pob; if ($q -and $q.Items.Count) { $items = @($q.Items); $itemFrom = $g.Stages[$k].Title; break } } }
    [pscustomobject]@{ Stage = $st; Pob = $p; From = $from; Items = $items; ItemFrom = $itemFrom }
}

# ---- 내 캐릭터와 비교 (예전 빌드비교 프로그램을 패널 안으로)
$MyPobFile = Join-Path $DataDir '내캐릭터.xml'
$script:CmpCache = @{}; $script:CmpMsg = $null
function Get-PobSavedList { if (Test-Path -LiteralPath $PobBuildsDir) { @(Get-ChildItem -LiteralPath $PobBuildsDir -Filter *.xml -Recurse -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending) } else { @() } }
function Get-MySources {
    $l = @()
    if (Test-Path -LiteralPath $MyPobFile) { $l += [pscustomobject]@{ Key = 'clip'; Name = "붙여 넣은 내 캐릭터 ($((Get-Item -LiteralPath $MyPobFile).LastWriteTime.ToString('M/d HH:mm')))"; Path = $MyPobFile } }
    foreach ($f in (Get-PobSavedList)) { $l += [pscustomobject]@{ Key = 'pob:' + $f.Name; Name = 'POB 저장 빌드: ' + $f.BaseName; Path = $f.FullName } }
    $l
}
function Get-MySource {
    $src = @(Get-MySources)
    if (-not $src.Count) { return $null }
    $pick = @($src | Where-Object { $_.Key -eq $script:Cfg.CmpMe })
    if ($pick.Count) { return $pick[0] }
    $src[0]
}
function Get-TargetPobPath([string]$name) {
    if (-not $name) { return $null }
    $safe = ($name -replace '[\\/:*?"<>|]', ' ').Trim()
    $p = [IO.Path]::Combine($TargetsDir, "$safe.xml")
    if ([IO.File]::Exists($p)) { return $p }
    $null
}
# 비교 도구가 읽은 빌드를 게임 한국어 표기로 바꿈
function Convert-BuildKo($b) {
    $b.Ascend = Tr $b.Ascend; $c = Tr $b.Class; if ($c -eq $b.Class -and $ClassKoFallback.ContainsKey($c)) { $c = $ClassKoFallback[$c] }; $b.Class = $c; $b.MainSkill = Tr $b.MainSkill
    foreach ($g in $b.Skills) { $g.Active = Tr $g.Active; $g.Supports = @($g.Supports | ForEach-Object { Tr $_ }) }
    foreach ($it in @(@($b.Items | ForEach-Object { $_.Item }) + @($b.Jewels))) {
        if (-not $it) { continue }
        $it | Add-Member -NotePropertyName EnName -NotePropertyValue ([string]$it.Name) -Force; $it | Add-Member -NotePropertyName EnBase -NotePropertyValue ([string]$it.Base) -Force; $it.Name = Tr-ItemName $it; $it.Base = Tr $it.Base
        foreach ($m in $it.Mods) { $m | Add-Member -NotePropertyName EnText -NotePropertyValue ([string]$m.Text) -Force; $m.Text = Tr-Mod $m.Text }
    }
    $b
}
# 노드 이름도 한국어로 (비교 도구의 함수를 덮어씀)
function Get-NodeInfo($nodes, [string]$id) {
    if (-not $nodes -or -not $nodes.ContainsKey($id)) { return $null }
    $n = $nodes[$id]
    $isN = $n.ContainsKey('isNotable') -and $n['isNotable']
    $isK = $n.ContainsKey('isKeystone') -and $n['isKeystone']
    $asc = $n.ContainsKey('ascendancyName') -and $n['ascendancyName']
    if ($isK) { $kind = 'key' } elseif ($asc -and $isN) { $kind = 'asc' } elseif ($isN) { $kind = 'not' } else { $kind = 'small' }
    $stats = ''
    if ($n.ContainsKey('stats') -and $n['stats']) { $stats = (@($n['stats']) | ForEach-Object { Tr-Mod ([string]$_) }) -join ' / ' }
    [pscustomobject]@{ Id = $id; Kind = $kind; Name = (Tr-Node $id ([string]$n['name'])); Stats = $stats }
}
function Read-BuildKo([string]$path, [string]$label) {
    $key = "$path|$((Get-Item -LiteralPath $path).LastWriteTime.Ticks)"
    if ($script:CmpCache.ContainsKey($key)) { return $script:CmpCache[$key] }
    $b = Convert-BuildKo (Read-PobBuild ([IO.File]::ReadAllText($path)) $label)
    $script:CmpCache[$key] = $b
    $b
}
function Import-MyPob([string]$text) {
    $text = $text.Trim()
    if (-not $text) { throw '클립보드가 비어 있어요. POB에서 [Export] → [복사]한 코드를 먼저 복사해 주세요.' }
    $xml = Get-PobXmlFromCode $text
    $b = Read-PobBuild $xml '내 캐릭터'
    $same = $false
    if (Test-Path -LiteralPath $MyPobFile) { $old = [IO.File]::ReadAllText($MyPobFile); if ($old -eq $xml) { $same = $true } else { Copy-Item -LiteralPath $MyPobFile -Destination (Join-Path $DataDir '내캐릭터.이전.xml') -Force } }
    [IO.File]::WriteAllText($MyPobFile, $xml, (New-Object Text.UTF8Encoding($false)))
    $script:Cfg.CmpMe = 'clip'; $script:Cfg.Tab = 'build'; $script:Cfg.BView = 'cmp'; Save-Cfg
    if ($same) { return "지난번과 똑같은 정보예요: $(Tr $b.Ascend) Lv $($b.Level) · poe.ninja가 아직 새 장비를 못 읽었을 수 있어요. 조금 뒤 다시 해 보세요." }
    "내 캐릭터를 업데이트했어요: $(Tr $b.Ascend) Lv $($b.Level) · 아래에 바뀐 장비가 나와요"
}
# ---- 장비 비교: 게임 아이템창처럼 그림으로 (내 장비 ↔ 빌드 장비, 칸을 누르면 자세히)
$GearSlotKo = [ordered]@{ 'Weapon 1' = '무기'; 'Helmet' = '투구'; 'Weapon 2' = '보조 무기'; 'Amulet' = '목걸이'; 'Ring 1' = '반지 1'; 'Body Armour' = '갑옷'; 'Ring 2' = '반지 2'; 'Gloves' = '장갑'; 'Belt' = '허리띠'; 'Boots' = '신발'; 'Weapon 1 Swap' = '무기 2세트'; 'Weapon 2 Swap' = '보조 2세트'; 'Weapon 1 Set 3' = '무기 3세트'; 'Weapon 2 Set 3' = '보조 3세트' }
# 게임 소지품 창과 같은 자리 (왼쪽 x, 위 y, 너비, 높이)
$GearPos = @{ 'Weapon 1' = @(10, 20, 110, 215); 'Helmet' = @(217, 7, 108, 108); 'Weapon 2' = @(425, 20, 110, 215); 'Body Armour' = @(217, 125, 108, 160); 'Ring 1' = @(140, 178, 58, 58); 'Amulet' = @(347, 112, 58, 58); 'Ring 2' = @(347, 178, 58, 58); 'Gloves' = @(88, 243, 110, 108); 'Boots' = @(348, 243, 110, 108); 'Belt' = @(217, 295, 108, 56) }; foreach ($q in 'Weapon 1', 'Weapon 2') { $GearPos["$q Swap"] = $GearPos[$q]; $GearPos["$q Set 3"] = $GearPos[$q] }
$ItemArtDir = Join-Path $MapDir '아이템그림'; $GearK = 0.82
$script:ArtUri = @{}; $script:ArtBusy = @{}; $script:ArtUsed = @{}; $script:GqSel = ''
function Norm-Mod([string]$s) { $s = ($s -replace '^\s*\d+\.\s*', '') -replace '\([^)]*\)', ''; $s = [regex]::Replace($s, '\d+(?:\.\d+)?', '#'); $s = $s -replace '\{\d+\}', '#'; ($s -replace '[\s+]', '').Trim() }
function Get-WantAlts([string]$line) {
    $a = @(Norm-Mod $line)
    if ($line -match '화염 / 냉기 / 번개 저항') { $a = @('화염', '냉기', '번개' | ForEach-Object { Norm-Mod ($line -replace '화염 / 냉기 / 번개', $_) }) + @(Norm-Mod '모든 원소 저항 +#%') }
    $a
}
function Get-ModNum([string]$s) {
    $n = @([regex]::Matches(($s -replace '\([^)]*\)', ''), '\d+(?:\.\d+)?') | ForEach-Object { [double]$_.Value }); if (-not $n.Count) { return 0 }
    if ($n.Count -ge 2 -and $s -match '\d\s*~\s*\d') { return ($n[0] + $n[1]) / 2 }; $n[0]
}
# ---- 아이템 그림 (poe2db의 게임 원본 그림을 한 번 받아 두고 씀)
function Get-ArtKey([string]$en) { ((($en -replace "['’]", '') -replace '[^A-Za-z0-9 \-]', '').Trim() -replace '\s+', '_') }
function Get-ArtName($it) {
    if (-not $it) { return '' }
    if ($it.PSObject.Properties['EnName']) { if ($it.Rarity -eq 'UNIQUE') { return [string]$it.EnName }; if ($it.EnBase) { return [string]$it.EnBase }; if ($it.Rarity -eq 'NORMAL') { return [string]$it.EnName }; return '' }
    if ($it.Rarity -in 'UNIQUE', 'RARE', 'NORMAL') { return [string]$it.Name }
    ''
}
function Get-ItemArt([string]$en) {
    $k = Get-ArtKey $en; if (-not $k) { return '' }
    if ($script:ArtUri.ContainsKey($k)) { $script:ArtUsed[$k] = $script:ArtUri[$k]; return "art-$k" }
    $png = Join-Path $ItemArtDir "$k.png"
    if (Test-Path -LiteralPath $png) { $script:ArtUri[$k] = 'data:image/png;base64,' + [Convert]::ToBase64String([IO.File]::ReadAllBytes($png)); $script:ArtUsed[$k] = $script:ArtUri[$k]; return "art-$k" }
    if ((Test-Path -LiteralPath (Join-Path $ItemArtDir "$k.none")) -or $script:ArtBusy.ContainsKey($k) -or $env:PANEL_NOART) { return '' }
    if (-not (Test-Path -LiteralPath $ItemArtDir)) { New-Item -ItemType Directory -Path $ItemArtDir -Force | Out-Null }
    $script:ArtBusy[$k] = 1; Start-Fetch "https://poe2db.tw/us/$k" (Join-Path $ItemArtDir "$k.html")
    ''
}
function Complete-ItemArt([string]$path) {
    $k = [IO.Path]::GetFileNameWithoutExtension($path)
    if ($path -like '*.html') {
        $tx = ''; try { $tx = [IO.File]::ReadAllText($path) } catch {}
        Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
        $m = [regex]::Match($tx, 'https://cdn\.poe2db\.tw/image/Art/2DItems/[^"''\s<>]+?\.webp')
        if ($m.Success) { Start-Fetch $m.Value (Join-Path $ItemArtDir "$k.webp") } else { [IO.File]::WriteAllText((Join-Path $ItemArtDir "$k.none"), ''); $script:ArtBusy.Remove($k) }
    } elseif ($path -like '*.webp') {
        try {
            Add-Type -AssemblyName PresentationCore
            $fs = [IO.File]::OpenRead($path); try { $dec = [Windows.Media.Imaging.BitmapDecoder]::Create($fs, 'None', 'OnLoad'); $fr = $dec.Frames[0] } finally { $fs.Close() }
            $sc = [Math]::Min(1.0, [Math]::Min(120.0 / $fr.PixelWidth, 230.0 / $fr.PixelHeight))
            $tb = New-Object Windows.Media.Imaging.TransformedBitmap($fr, (New-Object Windows.Media.ScaleTransform($sc, $sc)))
            $enc = New-Object Windows.Media.Imaging.PngBitmapEncoder; $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($tb))
            $out = [IO.File]::Create((Join-Path $ItemArtDir "$k.png")); try { $enc.Save($out) } finally { $out.Close() }
        } catch { [IO.File]::WriteAllText((Join-Path $ItemArtDir "$k.none"), '') }
        Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue; $script:ArtBusy.Remove($k)
    }
}
function Get-PlannerStageFor([string]$name, [int]$lv) {
    if (-not $name -or -not $name.StartsWith($PlannerPrefix)) { return $null }
    if (-not $script:PlannerGroups.Contains($name)) { [void](Get-PlannerGroups) }
    if (-not $script:PlannerGroups.Contains($name)) { return $null }
    $g = $script:PlannerGroups[$name]; $st = @(Get-PlannerStages $g); if (-not $st.Count) { return $null }
    $pick = @($st | Where-Object { $_.Range -and $lv -ge $_.Range[0] -and $lv -le $_.Range[1] } | Select-Object -Last 1)
    if (-not $pick.Count) { $pick = @($st | Where-Object { $_.Range -and $_.Range[0] -le $lv } | Select-Object -Last 1) }
    if (-not $pick.Count) { $pick = @($st[0]) }
    [pscustomobject]@{ Stage = $pick[0]; Link = [string]$g.Link }
}
# 칸마다 비교 결과
function Get-GearRows($meB, $wantList) {
    $mine = @{}; foreach ($x in @($meB.Items)) { if ($x -and -not $mine.ContainsKey($x.Slot)) { $mine[$x.Slot] = $x.Item } }
    $want = @{}; foreach ($x in @($wantList)) { if ($x -and -not $want.ContainsKey($x.Slot)) { $want[$x.Slot] = $x.Item } }
    $out = @(); $ix = 0
    foreach ($sn in $GearSlotKo.Keys) {
        $mi = $mine[$sn]; $wi = $want[$sn]
        $my = @(); if ($mi) { $my = @($mi.Mods | ForEach-Object { [string]$_.Text } | Where-Object { $_ -and $_ -notmatch ':\s*[\d.]+%?$' }) }
        $used = @{}; $rows = @(); $have = 0; $low = 0; $tot = 0; $miss = @(); $notes = @(); $score = 0
        if ($wi -and $wi.Rarity -eq 'UNIQUE') {
            $un = [string]$wi.Name; $unKo = Tr $un; if ($wi.PSObject.Properties['EnName']) { $un = [string]$wi.EnName }; $tot++
            if ($mi -and ($mi.Name -eq $wi.Name -or $mi.Name -eq $unKo -or ($mi.PSObject.Properties['EnName'] -and $mi.EnName -eq $un))) { $have++; $rows += @{ K = 'ok'; T = '같은 고유 아이템' } }
            else { $rows += @{ K = 'no'; T = "빌드는 고유 아이템 $unKo" }; $miss += "고유 아이템 $unKo"; $score += 3 }
            $notes = @($wi.Mods | ForEach-Object { [string]$_.Text } | Where-Object { $_ -and $_ -notmatch '[#\d]' })
        } elseif ($wi) {
            $p = 0
            foreach ($m in @($wi.Mods)) {
                $tx = [string]$m.Text; if (-not $tx) { continue }
                $tpl = $tx -match '#'
                if (-not $tpl -and $tx -notmatch '\d') { $notes += $tx; continue }
                if ($tx -match ':\s*[\d.]+%?$') { continue }
                $p++; $tot++; $alts = @(Get-WantAlts $tx); $hit = @()
                for ($i = 0; $i -lt $my.Count; $i++) { if ($alts -contains (Norm-Mod $my[$i])) { $hit += $my[$i]; $used[$i] = 1 } }
                $lab = ($tx -replace '\s*\([^)]*\)', '').Trim()
                if ($hit.Count) {
                    $have++
                    if (-not $tpl -and $hit.Count -eq 1 -and (Norm-Mod $hit[0]) -eq (Norm-Mod $tx)) {
                        $tv = Get-ModNum $tx; $mv = Get-ModNum $hit[0]
                        if ($tv -gt 0 -and $mv -lt $tv * 0.9) { $low++; $score += 1; $rows += @{ K = 'low'; T = $hit[0]; S = "빌드 $lab" }; continue }
                    }
                    $rows += @{ K = 'ok'; T = ($hit -join ' · ') }
                } else { $rows += @{ K = 'no'; T = $lab }; $miss += $lab; $score += [Math]::Max(1, 4 - $p) }
            }
        }
        $rest = @(); for ($i = 0; $i -lt $my.Count; $i++) { if (-not $used.ContainsKey($i)) { $rest += $my[$i] } }
        $st = ''; if ($tot) { if ($have -eq $tot -and -not $low) { $st = 'ok' } elseif ($have * 2 -ge $tot) { $st = 'mid' } else { $st = 'bad' } }
        $out += [pscustomobject]@{ Ix = $ix; Slot = $sn; Ko = $GearSlotKo[$sn]; Mine = $mi; Want = $wi; Have = $have; Low = $low; Tot = $tot; St = $st; Rows = $rows; Miss = $miss; Rest = $rest; Notes = $notes; Score = $score }
        $ix++
    }
    if (@($out | Where-Object { $_.Slot -match 'Swap|Set 3' -and ($_.Mine -or $_.Want) }).Count) { foreach ($x in $out) { if ($x.Slot -eq 'Weapon 1') { $x.Ko = '무기 1세트' } elseif ($x.Slot -eq 'Weapon 2') { $x.Ko = '보조 1세트' } } }
    $out
}
function Get-GearSig($it) { if (-not $it) { return '' }; "$($it.Name)|$($it.Base)|" + (@($it.Mods | ForEach-Object { $_.Text }) -join '|') }
# POB 아이템 읽기에 품질도 (비교 도구 함수를 감쌈)
if (-not $script:PobParse0) { $script:PobParse0 = ${function:Parse-PobItem} }
function Parse-PobItem([string]$raw) {
    $it = & $script:PobParse0 $raw
    $q = 0; if ($raw -match '(?m)^\s*Quality:\s*\+?(\d+)') { $q = [int]$Matches[1] }
    $it | Add-Member -NotePropertyName Quality -NotePropertyValue $q -Force
    $it
}
# 무기 기본 수치 (POB 게임 자료에서 뽑음): 영어 이름|물리 최소|최대|화염|..|냉기|..|번개|..|카오스|..|초당 공격
$WBaseRaw = 'Aberrant Sledge|74|154|0|0|0|0|0|0|0|0|1.2;Abyssal Flail|36|66|0|0|0|0|0|0|0|0|1.45;Adherent Bow|35|59|0|0|0|0|0|0|14|32|1.2;Aegis Quarterstaff|58|97|0|0|0|0|0|0|0|0|1.4;Akoyan Club|46|76|0|0|0|0|0|0|0|0|1.45;Akoyan Spear|39|72|0|0|0|0|0|0|0|0|1.6;Alloy Crossbow|12|50|0|0|0|0|0|0|0|0|1.7;Alpha Talisman|63|94|0|0|0|0|0|0|0|0|1.3;Ancient Greatblade|55|103|0|0|0|0|0|0|0|0|1.25;Anima Quarterstaff|47|79|0|0|0|0|0|0|0|0|1.4;Anvil Maul|101|136|0|0|0|0|0|0|0|0|1.05;Arcane Dirk|22|52|0|0|0|0|0|0|0|0|1.55;Arced Claw|12|46|0|0|0|0|0|0|0|0|1.65;Arced Longsword|31|58|0|0|0|0|0|0|0|0|1.35;Arched Greataxe|17|59|0|0|0|0|0|0|0|0|1.15;Arcing Quarterstaff|14|55|0|0|0|0|1|75|0|0|1.4;Armoured Claw|27|63|0|0|0|0|0|0|0|0|1.55;Artillery Bow|39|72|0|0|0|0|0|0|0|0|1.1;Ashbark Talisman|50|105|21|45|0|0|0|0|0|0|1.2;Bandit Hatchet|13|31|0|0|0|0|0|0|0|0|1.5;Bandit Mace|45|61|0|0|0|0|0|0|0|0|1.45;Barbarous Quarterstaff|42|71|0|0|0|0|0|0|0|0|1.4;Barbed Spear|20|38|0|0|0|0|0|0|0|0|1.5;Barrier Quarterstaff|35|58|0|0|0|0|0|0|0|0|1.4;Battle Axe|28|65|0|0|0|0|0|0|0|0|1.5;Battle Pick|35|47|0|0|0|0|0|0|0|0|1.45;Bearded Axe|8|21|0|0|0|0|0|0|0|0|1.45;Blackfire Crossbow|20|80|0|0|0|0|0|0|0|0|1.6;Blacksmith Maul|75|102|0|0|0|0|0|0|0|0|1.05;Bladed Quarterstaff|45|94|0|0|0|0|0|0|0|0|1.4;Bleak Crossbow|27|109|0|0|0|0|0|0|0|0|1.6;Blessed Claymore|19|32|0|0|0|0|0|0|0|0|1.3;Bloodletting Dagger|18|42|0|0|0|0|0|0|0|0|1.5;Boarding Hatchet|24|55|0|0|0|0|0|0|0|0|1.55;Bolting Quarterstaff|24|97|0|0|0|0|1|100|0|0|1.4;Bombard Crossbow|14|56|0|0|0|0|0|0|0|0|1.65;Branched Spear|23|69|0|0|0|0|0|0|0|0|1.55;Brigand Mace|28|38|0|0|0|0|0|0|0|0|1.45;Broad Greatsword|25|42|0|0|0|0|0|0|0|0|1.25;Broad Spear|32|48|0|0|0|0|0|0|0|0|1.4;Broadsword|8|13|0|0|0|0|0|0|0|0|1.6;Calescent Hammer|22|37|22|37|0|0|0|0|0|0|1.45;Cannonade Crossbow|23|90|0|0|0|0|0|0|0|0|1.65;Carving Hatchet|19|44|0|0|0|0|0|0|0|0|1.5;Cavalry Bow|49|82|0|0|0|0|0|0|0|0|1.2;Ceremonial Halberd|53|123|0|0|0|0|0|0|0|0|1.2;Chain Flail|8|14|0|0|0|0|0|0|0|0|1.45;Changeling Talisman|9|15|0|0|0|0|0|0|0|0|1.25;Charred Shortsword|19|34|0|0|0|0|0|0|0|0|1.6;Cinderbark Talisman|12|25|5|10|0|0|0|0|0|0|1.2;Cinquedea|21|62|0|0|0|0|0|0|0|0|1.55;Commander Sword|36|60|0|0|0|0|0|0|0|0|1.5;Composite Bow|19|31|0|0|0|0|0|0|0|0|1.2;Condemned Talisman|68|113|0|0|0|0|0|0|0|0|1.25;Construct Crossbow|18|72|0|0|0|0|0|0|0|0|1.6;Construct Hammer|31|38|0|0|0|0|0|0|0|0|1.4;Corroded Longsword|9|16|0|0|0|0|0|0|0|0|1.3;Coursing Spear|31|52|0|0|0|0|0|0|0|0|1.55;Crackling Quarterstaff|5|22|0|0|0|0|1|35|0|0|1.4;Crescent Axe|18|37|0|0|0|0|0|0|0|0|1.4;Crescent Quarterstaff|19|39|0|0|0|0|0|0|0|0|1.5;Crone Knife|4|15|0|0|0|0|0|0|0|0|1.55;Crossblade Spear|25|52|0|0|0|0|0|0|0|0|1.6;Crown Mace|43|89|0|0|0|0|0|0|0|0|1.4;Crude Bow|6|9|0|0|0|0|0|0|0|0|1.2;Crude Claw|4|10|0|0|0|0|0|0|0|0|1.65;Cruel Talisman|62|103|0|0|0|0|0|0|0|0|1.25;Crumbling Maul|62|75|0|0|0|0|0|0|0|0|1.1;Cultist Bow|22|36|0|0|0|0|0|0|7|19|1.2;Cultist Greathammer|36|49|0|0|0|0|0|0|0|0|1.05;Cumbrous Crossbow|19|76|0|0|0|0|0|0|0|0|1.6;Cutlass|33|49|0|0|0|0|0|0|0|0|1.5;Dark Blade|43|65|0|0|0|0|0|0|0|0|1.55;Dedalian Crossbow|25|99|0|0|0|0|0|0|0|0|1.55;Desolate Crossbow|33|132|0|0|0|0|0|0|0|0|1.6;Disintegrating Maul|92|112|0|0|0|0|0|0|0|0|1.1;Double Limb Bow|42|63|0|0|0|0|0|0|0|0|1.2;Dread Hatchet|34|79|0|0|0|0|0|0|0|0|1.5;Dreaming Quarterstaff|99|133|0|0|0|0|0|0|0|0|1.5;Dualstring Bow|19|35|0|0|0|0|0|0|0|0|1.15;Dull Hatchet|4|10|0|0|0|0|0|0|0|0|1.5;Dyad Crossbow|9|37|0|0|0|0|0|0|0|0|1.6;Edged Claw|11|38|0|0|0|0|0|0|0|0|1.7;Elegant Crossbow|31|123|0|0|0|0|0|0|0|0|1.65;Elegant Glaive|19|64|0|0|0|0|0|0|0|0|1.2;Ember Greataxe|0|0|58|154|0|0|0|0|0|0|1.2;Engraved Crossbow|31|124|0|0|0|0|0|0|0|0|1.6;Engraved Knife|11|34|0|0|0|0|0|0|0|0|1.55;Esoteric Crossbow|28|113|0|0|0|0|0|0|0|0|1.6;Ethereal Blade|5|10|0|0|0|0|0|0|0|0|1.5;Execratus Hammer|40|60|0|0|0|0|0|0|0|0|1.45;Executioner Greataxe|10|41|0|0|0|0|0|0|0|0|1.2;Extended Cleaver|8|25|0|0|0|0|0|0|0|0|1.5;Falchion|27|37|0|0|0|0|0|0|0|0|1.5;Familial Talisman|20|34|0|0|0|0|0|0|0|0|1.25;Fanatic Bow|47|79|0|0|0|0|0|0|28|64|1.2;Fanatic Greathammer|101|137|0|0|0|0|0|0|0|0|1.05;Fang Talisman|70|116|0|0|0|0|0|0|0|0|1.25;Felled Greatclub|13|18|0|0|0|0|0|0|0|0|1.1;Fishing Rod|10|18|0|0|0|0|0|0|0|0|1.2;Flanged Greatblade|51|106|0|0|0|0|0|0|0|0|1.3;Flanged Mace|45|67|0|0|0|0|0|0|0|0|1.55;Flared Mace|33|50|0|0|0|0|0|0|0|0|1.55;Flexed Crossbow|32|127|0|0|0|0|0|0|0|0|1.6;Flying Spear|46|77|0|0|0|0|0|0|0|0|1.6;Forge Maul|26|35|0|0|0|0|0|0|0|0|1.05;Forked Claw|10|26|0|0|0|0|0|0|0|0|1.55;Forked Spear|13|38|0|0|0|0|0|0|0|0|1.55;Fortified Hammer|60|73|0|0|0|0|0|0|0|0|1.4;Frenzied Talisman|23|38|0|0|0|0|0|0|0|0|1.4;Fungal Talisman|59|98|0|0|0|0|0|0|0|0|1.4;Fury Cleaver|30|62|0|0|0|0|0|0|0|0|1.55;Fury Talisman|49|91|0|0|0|0|0|0|0|0|1.25;Gemini Bow|39|72|0|0|0|0|0|0|0|0|1.15;Gemini Crossbow|28|112|0|0|0|0|0|0|0|0|1.6;Giant Maul|96|144|0|0|0|0|0|0|0|0|1.1;Glass Shank|3|10|0|0|0|0|0|0|0|0|1.55;Golden Blade|3|28|0|0|0|0|0|0|0|0|1.1;Golden Blade|6|9|0|0|0|0|0|0|0|0|1.55;Gothic Quarterstaff|16|26|0|0|0|0|0|0|0|0|1.4;Graceful Quarterstaff|47|87|0|0|0|0|0|0|0|0|1.4;Grand Spear|56|84|0|0|0|0|0|0|0|0|1.4;Great Flail|35|58|0|0|0|0|0|0|0|0|1.45;Greatbow|40|82|0|0|0|0|0|0|0|0|1.15;Greatmace|74|124|0|0|0|0|0|0|0|0|1.1;Guarded Flail|31|57|0|0|0|0|0|0|0|0|1.4;Guardian Bow|53|88|0|0|0|0|0|0|0|0|1.15;Guardian Quarterstaff|52|86|0|0|0|0|0|0|0|0|1.4;Guardian Spear|38|79|0|0|0|0|0|0|0|0|1.55;Hardwood Spear|5|9|0|0|0|0|0|0|0|0|1.6;Heartwood Shortbow|41|76|0|0|0|0|0|0|0|0|1.25;Heavy Bow|45|75|0|0|0|0|0|0|0|0|1.2;Heavy Greathammer|94|127|0|0|0|0|0|0|0|0|1.1;Hefty Quarterstaff|39|81|0|0|0|0|0|0|0|0|1.3;Helix Spear|37|68|0|0|0|0|0|0|0|0|1.6;Holy Flail|10|17|0|0|0|0|0|0|0|0|1.45;Hook Axe|5|14|0|0|0|0|0|0|0|0|1.45;Hooked Claw|16|49|0|0|0|0|0|0|0|0|1.55;Howling Talisman|52|78|0|0|0|0|0|0|0|0|1.3;Hunting Spear|10|17|0|0|0|0|0|0|0|0|1.55;Icicle Flail|0|0|0|0|24|55|0|0|0|0|1.45;Iron Flail|14|23|0|0|0|0|0|0|0|0|1.45;Iron Greatsword|13|23|0|0|0|0|0|0|0|0|1.35;Ironhead Spear|9|12|0|0|0|0|0|0|0|0|1.6;Ironwood Greathammer|105|196|0|0|0|0|0|0|0|0|1;Ironwood Shortbow|41|76|0|0|0|0|0|0|0|0|1.25;Jade Club|31|51|0|0|0|0|0|0|0|0|1.45;Jade Talisman|101|151|0|0|0|0|0|0|0|0|1.1;Jagged Greataxe|43|99|0|0|0|0|0|0|0|0|1.15;Jagged Spear|33|61|0|0|0|0|0|0|0|0|1.5;Kalguuran Forgehammer|33|55|0|0|0|0|0|0|0|0|1.45;Keen Greatsword|45|94|0|0|0|0|0|0|0|0|1.3;Keyblade|1|1|0|0|0|0|0|0|0|0|1.2;Kris Knife|16|48|0|0|0|0|0|0|0|0|1.65;Leaden Greathammer|58|78|0|0|0|0|0|0|0|0|1.1;Light Halberd|10|25|0|0|0|0|0|0|0|0|1.25;Long Quarterstaff|9|18|0|0|0|0|0|0|0|0|1.4;Lumbering Talisman|71|107|0|0|0|0|0|0|0|0|1.1;Lumen Mace|36|60|0|0|0|0|0|0|0|0|1.45;Lunar Quarterstaff|50|103|0|0|0|0|0|0|0|0|1.5;Mail Breaker|19|44|0|0|0|0|0|0|0|0|1.5;Maji Talisman|61|114|0|0|0|0|0|0|0|0|1.25;Makeshift Crossbow|7|12|0|0|0|0|0|0|0|0|1.6;Marauding Mace|51|84|0|0|0|0|0|0|0|0|1.45;Marching Mace|33|69|0|0|0|0|0|0|0|0|1.4;Massive Greathammer|119|161|0|0|0|0|0|0|0|0|1.1;Massive Spear|46|69|0|0|0|0|0|0|0|0|1.4;Messer|30|56|0|0|0|0|0|0|0|0|1.6;Militant Bow|46|69|0|0|0|0|0|0|0|0|1.2;Molten Hammer|35|59|35|59|0|0|0|0|0|0|1.45;Monument Greataxe|48|143|0|0|0|0|0|0|0|0|1.2;Moon Dagger|0|0|0|0|11|26|0|0|0|0|1.55;Morning Star|33|49|0|0|0|0|0|0|0|0|1.45;Nettle Talisman|12|20|0|0|0|0|0|0|0|0|1.25;Oak Greathammer|16|30|0|0|0|0|0|0|0|0|1;Obliterator Bow|62|115|0|0|0|0|0|0|0|0|1.1;Obsidian Dagger|13|39|0|0|0|0|0|0|0|0|1.55;Obsidian Greatsword|49|73|0|0|0|0|0|0|0|0|1.25;Orichalcum Spear|46|62|0|0|0|0|0|0|0|0|1.6;Painted Crossbow|23|92|0|0|0|0|0|0|0|0|1.6;Parrying Dagger|16|55|0|0|0|0|0|0|0|0|1.55;Pict Claw|4|16|0|0|0|0|0|0|0|0|1.7;Piercing Claw|23|68|0|0|0|0|0|0|0|0|1.6;Piercing Crossbow|21|84|0|0|0|0|0|0|0|0|1.65;Plated Claw|13|31|0|0|0|0|0|0|0|0|1.6;Plated Mace|18|38|0|0|0|0|0|0|0|0|1.4;Pointed Maul|68|102|0|0|0|0|0|0|0|0|1.1;Precise Greathammer|87|118|0|0|0|0|0|0|0|0|1.1;Primal Talisman|31|46|0|0|0|0|0|0|0|0|1.3;Profane Cleaver|26|69|0|0|0|0|0|0|0|0|1.5;Pronged Spear|30|89|0|0|0|0|0|0|0|0|1.55;Protector Bow|35|53|0|0|0|0|0|0|0|0|1.15;Rabid Talisman|31|58|0|0|0|0|0|0|0|0|1.25;Razor Quarterstaff|65|108|0|0|0|0|0|0|0|0|1.4;Razorglass Claw|23|54|0|0|0|0|0|0|0|0|1.6;Reaching Quarterstaff|35|72|0|0|0|0|0|0|0|0|1.4;Reaver Glaive|43|113|0|0|0|0|0|0|0|0|1.2;Recurve Bow|15|31|0|0|0|0|0|0|0|0|1.1;Regalia Longsword|61|92|0|0|0|0|0|0|0|0|1.35;Rending Halberd|27|91|0|0|0|0|0|0|0|0|1.2;Rider Bow|36|61|0|0|0|0|0|0|0|0|1.2;Ring Flail|23|44|0|0|0|0|0|0|0|0|1.45;Rippled Greatsword|28|52|0|0|0|0|0|0|0|0|1.3;Roaring Talisman|57|96|0|0|0|0|0|0|0|0|1.25;Robust Crossbow|22|89|0|0|0|0|0|0|0|0|1.55;Ruination Maul|104|127|0|0|0|0|0|0|0|0|1.1;Runeforged Barbed Spear|26|49|51|95|0|0|0|0|0|0|1.5;Runeforged Bombard Crossbow|21|85|0|0|0|0|0|0|0|0|1.65;Runeforged Changeling Talisman|91|151|0|0|0|0|0|0|0|0|1.25;Runeforged Composite Bow|53|88|0|0|0|0|0|0|0|0|1.2;Runeforged Crude Bow|0|0|0|0|0|0|0|0|42|62|1.2;Runeforged Crumbling Maul|105|128|0|0|0|0|0|0|0|0|1.1;Runeforged Cultist Greathammer|144|194|0|0|0|0|0|0|0|0|1.05;Runeforged Dualstring Bow|45|83|0|0|0|0|0|0|0|0|1.15;Runeforged Dyad Crossbow|32|127|0|0|0|0|0|0|0|0|1.6;Runeforged Familial Talisman|54|91|0|0|0|0|0|0|0|0|1.25;Runeforged Felled Greatclub|146|197|0|0|0|0|0|0|0|0|1.1;Runeforged Forge Maul|147|199|0|0|0|0|0|0|0|0|1.05;Runeforged Forked Spear|8|57|0|0|0|0|0|0|0|0|1.6;Runeforged Hardwood Spear|24|45|0|0|0|0|0|0|0|0|1.6;Runeforged Hunting Spear|65|108|0|0|0|0|0|0|0|0|1.55;Runeforged Ironhead Spear|40|54|0|0|0|0|0|0|0|0|1.6;Runeforged Kalguuran Forgehammer|59|99|0|0|0|0|0|0|0|0|1.45;Runeforged Kalguuran Forgehammer|59|99|0|0|0|0|0|0|0|0|1.75;Runeforged Kalguuran Forgehammer|98|163|0|0|0|0|0|0|0|0|1.45;Runeforged Leaden Greathammer|132|179|0|0|0|0|0|0|0|0|1.1;Runeforged Makeshift Crossbow|41|77|0|0|33|63|0|0|0|0|1.6;Runeforged Marching Mace|46|96|0|0|0|0|0|0|0|0|1.4;Runeforged Morning Star|0|0|90|134|0|0|0|0|0|0|1.45;Runeforged Nettle Talisman|51|86|0|0|0|0|0|0|0|0|1.25;Runeforged Oak Greathammer|73|135|0|0|0|0|0|0|0|0|1;Runeforged Pointed Maul|125|188|0|0|0|0|0|0|0|0|1.1;Runeforged Recurve Bow|41|84|0|0|0|0|0|0|0|0|1.1;Runeforged Shortbow|30|56|0|0|0|0|0|0|0|0|1.25;Runeforged Shortbow|44|81|0|0|0|0|0|0|0|0|1.4;Runeforged Slim Mace|48|72|0|0|48|72|0|0|0|0|1.55;Runeforged Spiked Club|56|93|0|0|0|0|0|0|0|0|1.5;Runeforged Studded Greatclub|23|62|0|0|0|0|70|186|0|0|1.1;Runeforged Sturdy Crossbow|4|41|0|0|0|0|26|67|0|0|1.6;Runeforged Temple Maul|64|134|0|0|0|0|0|0|0|0|1.3;Runeforged Tense Crossbow|44|83|0|0|0|0|0|0|0|0|1.6;Runeforged Vicious Talisman|123|205|0|0|0|0|0|0|0|0|1.25;Runeforged War Spear|59|98|0|0|0|0|0|0|0|0|1.6;Runeforged Warpick|75|102|0|0|0|0|0|0|0|0|1.45;Runeforged Winged Spear|0|0|0|0|0|0|0|125|0|0|1.7;Runeforged Wooden Club|83|138|0|0|0|0|0|0|0|0|1.45;Runeforged Zealot Bow|44|67|0|0|0|0|0|0|7|19|1.2;Runemastered Aberrant Sledge|151|315|0|0|0|0|0|0|0|0|1;Runemastered Aberrant Sledge|29|61|0|0|118|246|0|0|0|0|1.2;Runemastered Aberrant Sledge|74|154|0|0|0|0|0|0|0|0|1.2;Runemastered Dyad Crossbow|43|171|0|0|0|0|0|0|0|0|1.6;Runemastered Familial Talisman|73|122|0|0|0|0|0|0|0|0|1.25;Runemastered Felled Greatclub|217|293|0|0|0|0|0|0|0|0|1.1;Runemastered Ironhead Spear|94|127|0|0|0|0|0|0|0|0|1.25;Runemastered Nettle Talisman|68|114|0|0|0|0|0|0|0|0|1.25;Runemastered Oak Greathammer|111|207|0|0|0|0|0|0|0|0|1;Runemastered Studded Greatclub|15|140|0|0|0|0|46|420|0|0|1.1;Runemastered Tense Crossbow|62|115|0|0|0|0|0|0|0|0|1.6;Runemastered Torment Club|0|0|0|0|0|0|85|403|0|0|1.45;Runemastered Torment Club|0|0|0|0|44|209|0|0|0|0|1.45;Runemastered Torment Club|44|73|0|0|0|0|0|0|0|0|1.45;Runemastered Torment Club|54|91|0|0|0|0|0|0|0|0|1.45;Runemastered Warding Quarterstaff|51|85|0|0|0|0|0|0|0|0|1.4;Runemastered Warding Quarterstaff|51|85|0|0|0|0|0|0|0|0|1.6;Runemastered Warding Quarterstaff|85|141|0|0|0|0|0|0|0|0|1.4;Runemastered Wooden Club|132|220|0|0|0|0|0|0|0|0|1.45;Runic Shortsword|26|55|0|0|0|0|0|0|0|0|1.65;Sacred Maul|76|158|0|0|0|0|0|0|0|0|1.2;Sacrificial Axe|20|42|0|0|0|0|0|0|0|0|1.5;Savage Greataxe|23|70|0|0|0|0|0|0|0|0|1.2;Scimitar|14|23|0|0|0|0|0|0|0|0|1.55;Seaglass Spear|29|53|0|0|0|0|0|0|0|0|1.6;Sharktooth Claw|25|52|0|0|0|0|0|0|0|0|1.7;Shortbow|7|14|0|0|0|0|0|0|0|0|1.25;Shortsword|6|9|0|0|0|0|0|0|0|0|1.55;Sickle Sword|18|38|0|0|0|0|0|0|0|0|1.5;Siege Crossbow|29|115|0|0|0|0|0|0|0|0|1.65;Simple Dagger|8|19|0|0|0|0|0|0|0|0|1.55;Sinister Quarterstaff|55|91|0|0|0|0|0|0|0|0|1.4;Skinning Knife|8|22|0|0|0|0|0|0|0|0|1.65;Skullcrusher Quarterstaff|59|122|0|0|0|0|0|0|0|0|1.3;Slender Flail|19|32|0|0|0|0|0|0|0|0|1.5;Slicing Quarterstaff|29|60|0|0|0|0|0|0|0|0|1.4;Slim Mace|11|17|0|0|0|0|0|0|0|0|1.55;Smithing Hammer|5|9|5|9|0|0|0|0|0|0|1.45;Smooth Quarterstaff|59|79|0|0|0|0|0|0|0|0|1.5;Snakewood Greathammer|62|115|0|0|0|0|0|0|0|0|1.05;Snakewood Shortbow|29|54|0|0|0|0|0|0|0|0|1.25;Soaring Spear|35|65|0|0|0|0|0|0|0|0|1.7;Solemn Maul|59|123|0|0|0|0|0|0|0|0|1.2;Spiked Club|15|24|0|0|0|0|0|0|0|0|1.45;Spiked Spear|41|76|0|0|0|0|0|0|0|0|1.5;Spiny Talisman|60|99|0|0|0|0|0|0|0|0|1.25;Splintered Flail|6|9|0|0|0|0|0|0|0|0|1.45;Splitting Greataxe|8|20|0|0|0|0|0|0|0|0|1.2;Stalking Spear|47|79|0|0|0|0|0|0|0|0|1.55;Steelhead Spear|33|44|0|0|0|0|0|0|0|0|1.6;Steelpoint Quarterstaff|28|51|0|0|0|0|0|0|0|0|1.4;Stone Flail|23|38|0|0|0|0|0|0|0|0|1.45;Stone Greatsword|40|67|0|0|0|0|0|0|0|0|1.3;Stout Crossbow|30|119|0|0|0|0|0|0|0|0|1.55;Strife Pick|49|66|0|0|0|0|0|0|0|0|1.45;Striking Quarterstaff|53|111|0|0|0|0|0|0|0|0|1.4;Striking Spear|11|45|0|0|0|0|11|45|0|0|1.6;Structured Hammer|49|60|0|0|0|0|0|0|0|0|1.4;Studded Greatclub|32|48|0|0|0|0|0|0|0|0|1.1;Sturdy Crossbow|11|26|0|0|0|0|0|0|0|0|1.55;Swift Spear|32|53|0|0|0|0|0|0|0|0|1.6;Sword Spear|30|56|0|0|0|0|0|0|0|0|1.6;Talon Claw|23|79|0|0|0|0|0|0|0|0|1.65;Taut Crossbow|20|79|0|0|0|0|0|0|0|0|1.6;Tawhoan Greatclub|113|153|0|0|0|0|0|0|0|0|1.1;Tearing Flail|27|56|0|0|0|0|0|0|0|0|1.4;Temple Maul|35|72|0|0|0|0|0|0|0|0|1.2;Tense Crossbow|8|15|0|0|0|0|0|0|0|0|1.6;Thunder Talisman|23|130|0|0|0|0|9|56|0|0|1.3;Torment Club|44|73|0|0|0|0|0|0|0|0|1.45;Totemic Greatclub|77|105|0|0|0|0|0|0|0|0|1.1;Trarthan Cannon|58|134|0|0|0|0|0|0|0|0|1.4;Treasured Blade|27|45|0|0|0|0|0|0|0|0|1.55;Tribal Bow|38|57|0|0|0|0|0|0|0|0|1.2;Twin Bow|32|60|0|0|0|0|0|0|0|0|1.15;Twin Crossbow|20|82|0|0|0|0|0|0|0|0|1.6;Twin Flail|8|18|0|0|0|0|0|0|0|0|1.4;Ultra Greatsword|72|119|0|0|0|0|0|0|0|0|1.3;Vampiric Blade|11|20|0|0|0|0|0|0|0|0|1.5;Varnished Crossbow|12|36|0|0|0|0|0|0|0|0|1.6;Vicious Talisman|43|71|0|0|0|0|0|0|0|0|1.25;Vile Greataxe|59|155|0|0|0|0|0|0|0|0|1.2;Voltfang Talisman|16|91|0|0|0|0|6|39|0|0|1.3;War Spear|16|27|0|0|0|0|0|0|0|0|1.6;Warden Bow|12|20|0|0|0|0|0|0|0|0|1.15;Warding Quarterstaff|51|85|0|0|0|0|0|0|0|0|1.4;Warmonger Bow|56|84|0|0|0|0|0|0|0|0|1.2;Warpick|18|24|0|0|0|0|0|0|0|0|1.45;Waxing Quarterstaff|39|82|0|0|0|0|0|0|0|0|1.5;Wildwood Talisman|67|112|0|0|0|0|0|0|0|0|1.25;Wingbeat Talisman|45|83|0|0|0|0|0|0|0|0|1.45;Winged Spear|12|22|0|0|0|0|0|0|0|0|1.7;Wolfbone Claw|7|23|0|0|0|0|0|0|0|0|1.6;Wooden Club|6|10|0|0|0|0|0|0|0|0|1.45;Wrapped Quarterstaff|7|12|0|0|0|0|0|0|0|0|1.4;Wyrm Quarterstaff|57|94|0|0|0|0|0|0|0|0|1.4;Zealot Bow|31|47|0|0|0|0|0|0|0|0|1.2;Zealot Greathammer|70|95|0|0|0|0|0|0|0|0|1.05'
$script:WBase = $null
function Get-PobRound([double]$x) { [Math]::Floor($x + 0.5) }
# 무기 한 개의 DPS (POB와 같은 계산: (기본+추가) × (1+증가%) × (1+품질%) × 공격 속도). 치명타·스킬·패시브는 빼고 무기 자체만
function Get-WeaponDps($it) {
    if (-not $it -or -not $it.PSObject.Properties['EnBase']) { return $null }
    if ($null -eq $script:WBase) { $script:WBase = @{}; foreach ($e in $WBaseRaw -split ';') { $p = $e -split '\|'; if ($p.Count -ge 12) { $script:WBase[$p[0]] = $p } } }
    $b = $null; $bn = [string]$it.EnBase
    if ($bn -and $script:WBase.ContainsKey($bn)) { $b = $script:WBase[$bn] }
    elseif ([string]$it.EnName) { $nm = [string]$it.EnName; foreach ($k in @($script:WBase.Keys | Sort-Object { -$_.Length })) { if ($nm.Contains($k)) { $b = $script:WBase[$k]; break } } }
    if (-not $b) { return $null }
    $q = 0; if ($it.PSObject.Properties['Quality']) { $q = [int]$it.Quality }
    $inc = 0.0; $ias = 0.0; $add = @{ Physical = @(0.0, 0.0); Fire = @(0.0, 0.0); Cold = @(0.0, 0.0); Lightning = @(0.0, 0.0); Chaos = @(0.0, 0.0) }
    foreach ($m in @($it.Mods)) {
        if (-not $m.PSObject.Properties['EnText']) { continue }
        $x = ([string]$m.EnText).Trim()
        if ($x -match '^(\d+(?:\.\d+)?)% (increased|reduced) Physical Damage$') { $v = [double]$Matches[1]; if ($Matches[2] -eq 'reduced') { $v = -$v }; $inc += $v }
        elseif ($x -match '^(\d+(?:\.\d+)?)% (increased|reduced) Attack Speed$') { $v = [double]$Matches[1]; if ($Matches[2] -eq 'reduced') { $v = -$v }; $ias += $v }
        elseif ($x -match '^Adds (\d+) to (\d+) (Physical|Fire|Cold|Lightning|Chaos) Damage$') { $a = $add[$Matches[3]]; $a[0] += [double]$Matches[1]; $a[1] += [double]$Matches[2] }
    }
    $aps = [Math]::Round([double]$b[11] * (1 + $ias / 100), 2)
    $ty = @('Physical', 'Fire', 'Cold', 'Lightning', 'Chaos'); $r = @{}; $tot = 0.0
    for ($i = 0; $i -lt 5; $i++) {
        $mn = [double]$b[1 + 2 * $i] + $add[$ty[$i]][0]; $mx = [double]$b[2 + 2 * $i] + $add[$ty[$i]][1]
        if ($i -eq 0) { $mn = Get-PobRound ($mn * (1 + $inc / 100) * (1 + $q / 100)); $mx = Get-PobRound ($mx * (1 + $inc / 100) * (1 + $q / 100)) }
        if ($mn -gt 0 -and $mx -gt 0) { $d = ($mn + $mx) / 2 * $aps; $r[$ty[$i]] = @($mn, $mx, $d); $tot += $d }
    }
    if ($tot -le 0) { return $null }
    $ele = 0.0; foreach ($k in 'Fire', 'Cold', 'Lightning') { if ($r[$k]) { $ele += $r[$k][2] } }
    [pscustomobject]@{ Dps = $tot; Phys = $(if ($r['Physical']) { $r['Physical'] } else { $null }); Ele = $ele; Chaos = $(if ($r['Chaos']) { $r['Chaos'][2] } else { 0.0 }); Aps = $aps; Q = $q }
}
# 아이템에 적힌 방어 수치 (게임/POB가 계산해 둔 합계 줄)
function Get-DefVals($it) {
    $v = @{}; if (-not $it) { return $v }
    foreach ($m in @($it.Mods)) {
        $x = [string]$m.Text; if ($m.PSObject.Properties['EnText']) { $x = [string]$m.EnText }
        if ($x -match '^(Armour|Evasion Rating|Evasion|Energy Shield|방어도|회피|에너지 보호막):\s*(\d+)') { $k = @{ 'Armour' = '방어도'; 'Evasion Rating' = '회피'; 'Evasion' = '회피'; 'Energy Shield' = '에너지 보호막'; '방어도' = '방어도'; '회피' = '회피'; '에너지 보호막' = '에너지 보호막' }[$Matches[1]]; $v[$k] = [int]$Matches[2] }
    }
    $v
}
function Format-Num([double]$x) { if ([Math]::Abs($x) -ge 100) { '{0:N0}' -f $x } else { '{0:0.#}' -f $x } }
# ---- 계정으로 내 장비 불러오기
# POE2 캐릭터 장비는 계정 이름만으로 받을 수 있는 공식 주소가 없어요(POE1용 주소는 POE2에 404).
# 그래서 poe.ninja의 내 캐릭터 페이지를 열어 주고, [Path of Building] 코드를 복사하는 순간 패널이 클립보드에서 바로 가져와요.
$script:ClipWatch = $null
function Get-ClipText { try { [string][Windows.Forms.Clipboard]::GetText() } catch { '' } }
function Open-Url([string]$u) { if (-not $Test) { try { Start-Process $u } catch {} } }
function Get-NinjaSlug([string]$lg) {
    if (-not $lg) { return 'standard' }
    $hc = $false; if ($lg -match '^(?:HC|Hardcore)\s+(.+)$') { $hc = $true; $lg = $Matches[1] }
    $s = ($lg.ToLower() -replace '[^a-z0-9]', ''); if ($hc) { $s += 'hc' }; $s
}
function Get-MyCharName { $n = ''; if ($script:Char -and $script:Char.Name) { $n = [string]$script:Char.Name }; if (-not $n) { $n = [string]$script:Cfg.Char }; $n }
function Start-MyLoad {
    $acc = ([string]$script:Cfg.Account).Trim()
    if (-not $acc) {
        $acc = ([string](Read-CharInput "내 POE 계정 이름을 적어 주세요. (한 번만 적으면 기억해요)`n`n예: 홍길동#1234  (# 뒤 숫자까지)`n게임 [소셜] 창 또는 카카오 PoE 홈페이지 내 정보에 나와요." '')).Trim()
        if (-not $acc) { return }; $script:Cfg.Account = $acc
    }
    $ch = Get-MyCharName
    if (-not $ch) { $ch = ([string](Read-CharInput '불러올 캐릭터 이름을 적어 주세요.' '')).Trim(); if (-not $ch) { return } }
    $url = "https://poe.ninja/poe2/builds/$(Get-NinjaSlug (Get-TradeLeague))/character/$([uri]::EscapeDataString(($acc -replace '#', '-')))/$([uri]::EscapeDataString($ch))"
    $old = Get-ClipText
    $script:ClipWatch = @{ Until = (Get-Date).AddMinutes(3); Old = $old; Url = $url; Char = $ch }
    $script:CmpMsg = $null
    Open-Url $url
}
function Poll-ClipWatch {
    $w = $script:ClipWatch; if (-not $w) { return }
    if ((Get-Date) -gt $w.Until) { $script:ClipWatch = $null; $script:CmpMsg = @{ Ok = $false; Text = '3분 동안 복사한 코드가 없어서 기다리기를 멈췄어요. 다시 하려면 [계정으로 내 장비 불러오기]를 눌러 주세요.' }; Update-View; return }
    $c = Get-ClipText
    if (-not $c -or $c -eq $w.Old) { return }
    $w.Old = $c
    $x = $c.Trim(); if ($x.Length -lt 100 -or $x -notmatch '^[A-Za-z0-9_\-+/=\s]+$') { return }
    try { $m = Import-MyPob $x; $script:ClipWatch = $null; $script:CmpMsg = @{ Ok = $true; Text = $m }; $script:Cfg.Tab = 'build'; $script:Cfg.BView = 'guide'; $script:Scroll = @{}; Save-Cfg; Update-View } catch {}
}
function Render-MyLoadNote {
    $acc = ([string]$script:Cfg.Account).Trim(); $ch = Get-MyCharName
    $o = '<div class="myld">'
    if ($script:ClipWatch) {
        $o += "<b class=""good"">poe.ninja에서 $(Esc $script:ClipWatch.Char) 페이지를 열었어요.</b> 페이지의 <b>[Path of Building]</b> 코드 옆 <b>복사</b> 버튼만 누르면 바로 가져와요. <span class=""sub"">(3분 동안 기다려요 · <a href=""javascript:go('app://myloadstop')"">그만 기다리기</a>)</span>"
        $o += "<div class=""sub"">페이지가 '찾을 수 없음'이면: poe.ninja가 아직 이 캐릭터를 못 읽었거나 계정 이름이 달라요. 게임 안 [소셜] 창의 이름#숫자를 확인해 주세요.</div>"
    } else {
        $who = '계정 이름 아직 없음'; if ($acc) { $who = "계정 $(Esc $acc)" }; $cw = '캐릭터 모름'; if ($ch) { $cw = "캐릭터 $(Esc $ch)" }
        $o += "<span class=""sub"">$who · $cw · <a href=""javascript:go('app://myacct')"">계정 이름 바꾸기</a> · 버튼을 누르면 poe.ninja 내 캐릭터 페이지가 열려요. 거기서 [Path of Building] 복사만 누르면 끝이에요.</span>"
    }
    $o + '</div>'
}

# ---- 개선 가이드: 내 캐릭터 ↔ 목표 빌드를 비교해서 무엇을 먼저 바꿀지 순서대로
function Get-StarTxt([int]$n) { ('★' * [Math]::Max(1, [Math]::Min(3, $n))) }
function Render-Guide {
    $o = '<div class="cmpv gdv">'
    $me = Get-MySource; $tgPath = Get-TargetPobPath $script:Cfg.Target
    $lu = ''; if (Test-Path -LiteralPath $MyPobFile) { $lu = '<span class="sub">내 장비 정보 ' + (Get-Item -LiteralPath $MyPobFile).LastWriteTime.ToString('MM-dd HH:mm') + '</span>' }
    $o += "<div class=""card cmptop""><div class=""zh"">내 장비 불러오기</div><div class=""cmprow""><a class=""btn go"" href=""javascript:go('app://myload')"">계정으로 내 장비 불러오기</a><a class=""btn"" href=""javascript:go('app://cmpclip')"">복사한 코드로 업데이트</a>$lu</div>$(Render-MyLoadNote)"
    if ($script:CmpMsg) { $cls = 'impmsg'; if (-not $script:CmpMsg.Ok) { $cls += ' bad' }; $o += "<div class=""$cls"" style=""margin-top:8px"">$(Esc $script:CmpMsg.Text)</div>" }
    $o += '</div>'
    if (-not $me) { return $o + '<div class="hero"><b>내 캐릭터 정보가 아직 없어요</b>위 [계정으로 내 장비 불러오기]를 눌러 주세요.</div></div>' }
    if (-not $tgPath) { return $o + '<div class="hero"><b>비교할 목표 빌드를 골라 주세요</b>위쪽 빌드 목록에서 POB로 넣은 빌드를 고르면 개선 가이드가 나와요.</div></div>' }
    try { $meB = Read-BuildKo $me.Path '내 캐릭터'; $tgB = Read-BuildKo $tgPath $script:Cfg.Target } catch { return $o + "<div class=""note"">빌드를 읽지 못했어요: $(Esc $_.Exception.Message)</div></div>" }
    $ms = $meB.Stats; $ts = $tgB.Stats
    $rows = @(Get-GearRows $meB @($tgB.Items))
    $o += "<div class=""card""><div class=""zh"">개선 가이드 <span class=""sub"">내 캐릭터 $(Esc $meB.Ascend) Lv $(Esc $meB.Level) → $(Esc $script:Cfg.Target)</span></div>"
    # 한눈에: 핵심 수치
    $o += '<div class="gdchips">'
    $chip = { param($lab, $mv, $tv, [string]$f, [string]$kind)
        if ($null -eq $mv -and $null -eq $tv) { return '' }
        $c = ''; $tx = Format-Stat $mv $f
        if ($kind -eq 'res') { if ($null -ne $mv -and [double]$mv -lt 75) { $c = 'bad'; $tx += " <span class=""sub"">$('{0:N0}' -f (75 - [double]$mv))% 부족</span>" } else { $c = 'good' } }
        elseif ($null -ne $mv -and $null -ne $tv -and [double]$tv -gt 0) { $p = [double]$mv / [double]$tv; if ($p -lt 0.8) { $c = 'bad' } elseif ($p -lt 0.97) { $c = 'mid' } else { $c = 'good' } }
        $tt = ''; if ($kind -ne 'res' -and $null -ne $tv) { $tt = "<span class=""sub""> / 빌드 $(Format-Stat $tv $f)</span>" }
        "<div class=""gdchip $c""><div class=""sub"">$lab</div><b>$tx</b>$tt</div>"
    }
    $o += & $chip '생명력' $ms['Life'] $ts['Life'] 'int' ''
    if ([double]$ms['EnergyShield'] -gt 0 -or [double]$ts['EnergyShield'] -gt 0) { $o += & $chip '에너지 보호막' $ms['EnergyShield'] $ts['EnergyShield'] 'int' '' }
    if ([double]$ms['Armour'] -gt 0 -or [double]$ts['Armour'] -gt 0) { $o += & $chip '방어도' $ms['Armour'] $ts['Armour'] 'int' '' }
    if ([double]$ms['Evasion'] -gt 100 -or [double]$ts['Evasion'] -gt 100) { $o += & $chip '회피' $ms['Evasion'] $ts['Evasion'] 'int' '' }
    $o += & $chip '유효 체력' $ms['TotalEHP'] $ts['TotalEHP'] 'int' ''
    foreach ($r in @(@('FireResist', '화염 저항'), @('ColdResist', '냉기 저항'), @('LightningResist', '번개 저항'))) { $o += & $chip $r[1] $ms[$r[0]] $ts[$r[0]] 'pct' 'res' }
    if ($null -ne $ms['ChaosResist']) { $o += & $chip '카오스 저항' $ms['ChaosResist'] $ts['ChaosResist'] 'pct' '' }
    $same = $meB.MainSkill -and $meB.MainSkill -eq $tgB.MainSkill
    if ($same) { $o += & $chip "DPS ($(Esc $meB.MainSkill))" $ms['DPS'] $ts['DPS'] 'int' '' }
    $o += '</div><div class="sub">숫자는 POB 계산값이에요 (내 캐릭터 = 불러온 POB 정보, 빌드 = 목표 빌드 파일). 아래 추천 문장은 두 정보를 비교해서 자동으로 만든 거예요.</div></div>'

    # 스킬 · 패시브 차이 계산
    $gemRows = @(); $miss = @()
    foreach ($g in @($tgB.Skills)) {
        if (-not $g.Active) { continue }
        $mg = @($meB.Skills | Where-Object { $_.Active -eq $g.Active })[0]
        $sup = @($g.Supports | Where-Object { $_ })
        if (-not $mg) { $gemRows += @{ A = $g.Active; Main = $g.Main; Now = '없음'; Add = @($sup); Rem = @(); New = $true; Score = $(if ($g.Main) { 3 } elseif ($sup.Count -ge 3) { 2 } else { 1 }) }; continue }
        $ms2 = @($mg.Supports | Where-Object { $_ })
        $add = @($sup | Where-Object { $ms2 -notcontains $_ }); $rem = @($ms2 | Where-Object { $sup -notcontains $_ })
        $sc = 0; if ($add.Count -or $rem.Count) { $sc = [Math]::Min(3, [Math]::Max(1, $add.Count)); if ($g.Main) { $sc = 3 } }
        $gemRows += @{ A = $g.Active; Main = $g.Main; Now = ($ms2 -join ', '); Add = $add; Rem = $rem; New = $false; Score = $sc }
    }
    $extraSkills = @($meB.Skills | Where-Object { $a = $_.Active; $a -and -not ($tgB.Skills | Where-Object { $_.Active -eq $a }) } | ForEach-Object { $_.Active } | Select-Object -Unique)
    $tn = Get-TreeNodes $tgB.TreeVersion
    $setM = @{}; foreach ($n in $meB.Nodes) { $setM[[string]$n] = 1 }; $setT = @{}; foreach ($n in $tgB.Nodes) { $setT[[string]$n] = 1 }
    $take = @(); $drop = @(); $takeSmall = 0; $dropSmall = 0
    if ($tn) {
        foreach ($n in $tgB.Nodes) { if (-not $setM.ContainsKey([string]$n)) { $ni = Get-NodeInfo $tn ([string]$n); if ($ni) { if ($ni.Kind -eq 'small') { $takeSmall++ } else { $take += $ni } } } }
        foreach ($n in $meB.Nodes) { if (-not $setT.ContainsKey([string]$n)) { $ni = Get-NodeInfo $tn ([string]$n); if ($ni) { if ($ni.Kind -eq 'small') { $dropSmall++ } else { $drop += $ni } } } }
    }
    $kOrder = @{ 'key' = 0; 'asc' = 1; 'not' = 2 }
    $take = @($take | Sort-Object { $kOrder[$_.Kind] }); $drop = @($drop | Sort-Object { $kOrder[$_.Kind] })

    # 가장 먼저 할 것 (중요한 순서)
    $todo = @()
    foreach ($r in @(@('FireResist', '화염'), @('ColdResist', '냉기'), @('LightningResist', '번개'))) { $v = $ms[$r[0]]; if ($null -ne $v -and [double]$v -lt 75) { $todo += @{ S = 9; T = "$($r[1]) 저항 $('{0:N0}' -f [double]$v)% → 75%까지 $('{0:N0}' -f (75 - [double]$v))% 더 채우기"; D = '저항이 모자라면 그 속성 피해를 그대로 더 맞아요. 반지 · 목걸이 · 허리띠 · 신발의 저항 옵션이나 룬으로 먼저 채우세요.' } } }
    if ($null -ne $ms['ChaosResist'] -and [double]$ms['ChaosResist'] -lt 0) { $todo += @{ S = 6; T = "카오스 저항이 마이너스 ($('{0:N0}' -f [double]$ms['ChaosResist'])%)"; D = '카오스 저항 옵션이 붙은 장비로 0% 이상 만들기' } }
    if ($ms['Life'] -and $ts['Life'] -and [double]$ms['Life'] -lt [double]$ts['Life'] * 0.85) { $todo += @{ S = 7; T = "생명력 $('{0:N0}' -f [double]$ms['Life']) → 빌드 $('{0:N0}' -f [double]$ts['Life']) (약 $('{0:N0}' -f ([double]$ts['Life'] - [double]$ms['Life'])) 부족)"; D = '아래 아이템 단계에서 생명력 옵션이 없는 칸부터 바꾸세요.' } }
    if ($meB.MainSkill -and $tgB.MainSkill -and $meB.MainSkill -ne $tgB.MainSkill) { $todo += @{ S = 8; T = "메인 스킬이 달라요: 지금 $($meB.MainSkill) → 빌드 $($tgB.MainSkill)"; D = '빌드의 메인 스킬 젬을 넣고 POB에서 메인 스킬로 고르세요. DPS 비교도 그 다음에 맞아져요.' } }
    foreach ($gr in @($gemRows | Where-Object { $_.Score -ge 2 } | Sort-Object { -$_.Score } | Select-Object -First 3)) { if ($gr.New) { $todo += @{ S = 5 + $gr.Score; T = "스킬 $($gr.A) 새로 넣기"; D = "보조 젬: $(@($gr.Add) -join ', ')" } } else { $todo += @{ S = 4 + $gr.Score; T = "$($gr.A) 보조 젬 바꾸기"; D = "넣기: $(@($gr.Add) -join ', ')$(if ($gr.Rem.Count) { ' · 빼기: ' + (@($gr.Rem) -join ', ') })" } } }
    $topGear = @($rows | Where-Object { $_.Score -ge 2 } | Sort-Object Score -Descending | Select-Object -First 3)
    foreach ($r in $topGear) { $todo += @{ S = 3 + [Math]::Min(4, $r.Score); T = "$($r.Ko) 바꾸기 (빌드 옵션 $($r.Have)/$($r.Tot))"; D = $(if ($r.Miss.Count) { '없는 것: ' + (@($r.Miss | Select-Object -First 4) -join ', ') } else { '수치가 낮은 옵션이 있어요' }); Ix = $r.Ix } }
    $keys = @($take | Where-Object { $_.Kind -in 'key', 'asc' })
    if ($keys.Count) { $todo += @{ S = 6; T = "핵심 패시브 $($keys.Count)개 없음: $(@($keys | Select-Object -First 4 | ForEach-Object { $_.Name }) -join ', ')"; D = '아래 패시브 단계 참고' } }
    $todo = @($todo | Sort-Object { -[double]$_.S } | Select-Object -First 7)
    $o += '<div class="card"><div class="zh">가장 먼저 할 것 <span class="sub">위에서부터 순서대로</span></div><ol class="gdtodo">'
    if (-not $todo.Count) { $o += '<li class="good">큰 차이가 없어요. 아래에서 세부만 맞추면 돼요.</li>' }
    foreach ($x in $todo) { $lk = ''; if ($null -ne $x.Ix) { $lk = " <a class=""mb"" href=""javascript:go('app://gqgo/$($x.Ix)')"">비교 화면에서 보기</a>" }; $o += "<li><b>$(Esc $x.T)</b>$lk<div class=""sub"">$(Esc $x.D)</div></li>" }
    $o += '</ol></div>'

    # 1단계 젬
    $gl = @($gemRows | Where-Object { $_.Score -gt 0 } | Sort-Object { -$_.Score })
    # 계보(Lineage) 보조 젬은 거래소에서 비쌈 → poe.ninja 값 (일반 젬은 시세가 없어 싸다고 봄)
    $gp = @{}; $gsum = 0.0; foreach ($g in $gl) { foreach ($a in $g.Add) { if (-not $gp.ContainsKey($a)) { $v = Get-GemExValue $a; $gp[$a] = $v; if ($null -ne $v -and $v -ge 5) { $gsum += $v } } } }
    $gsub = '돈이 거의 안 들어요 · 지금 바로'; if ($gsum -gt 0) { $gsub = "일반 젬은 싸요 · <b class=""mid"">계보 젬은 비싸요</b> (값이 적힌 것, 모두 사면 약 $(Format-CraftEx $gsum))" }
    $o += "<div class=""card""><div class=""zh"">1단계 · 젬 바꾸기 <span class=""sub"">$gsub</span></div>"
    if ($gl.Count) {
        $o += '<table class="cmptbl gdtbl"><thead><tr><th>스킬</th><th>지금 끼운 보조 젬</th><th>이렇게 바꾸기</th><th>중요</th></tr></thead><tbody>'
        foreach ($g in $gl) {
            $ch = @(); if ($g.New) { $ch += "<span class=""gdadd"">스킬 젬 새로 넣기</span>" }
            foreach ($a in $g.Add) { $pv = $gp[$a]; $pt = ''; if ($null -ne $pv -and $pv -ge 5) { $pt = " <span class=""mid"">($(Format-CraftEx $pv))</span>" }; $ch += "<span class=""gdadd"">+ $(Esc $a)$pt</span>" }; foreach ($a in $g.Rem) { $ch += "<span class=""gdrem"">− $(Esc $a)</span>" }
            $mn = ''; if ($g.Main) { $mn = ' <span class="sub">메인</span>' }
            $o += "<tr><td><b>$(Esc $g.A)</b>$mn</td><td class=""sub"">$(Esc $g.Now)</td><td>$($ch -join ' ')</td><td class=""gdstar"">$(Get-StarTxt $g.Score)</td></tr>"
        }
        $o += '</tbody></table>'
    } else { $o += '<div class="good">젬 구성이 빌드와 같아요 ✔</div>' }
    $same2 = @($gemRows | Where-Object { $_.Score -eq 0 } | ForEach-Object { $_.A })
    if ($same2.Count) { $o += "<div class=""sub"" style=""margin-top:6px"">그대로 둬도 되는 스킬: $(Esc ($same2 -join ', ')) ✔</div>" }
    if ($extraSkills.Count) { $o += "<div class=""sub"">빌드에 없는 내 스킬: $(Esc ($extraSkills -join ', '))</div>" }
    $o += '</div>'

    # 2단계 패시브
    $o += "<div class=""card""><div class=""zh"">2단계 · 패시브 다시 찍기 <span class=""sub"">금화만 들어요 · 지도는 <a href=""javascript:go('app://bview/tree')"">패시브 트리</a>에서</span></div>"
    if (-not $tn) { $o += '<div class="sub">패시브 자료가 없어서 비교를 못 했어요 (POB 업데이트 필요).</div>' }
    else {
        $o += "<div class=""sub"">내 포인트 $($meB.Nodes.Count) · 빌드 $($tgB.Nodes.Count) (빌드는 Lv $(Esc $tgB.Level)이라 더 많아요). 레벨이 낮아 다 못 찍으면 위쪽(핵심)부터 찍으세요.</div>"
        $kn = @{ 'key' = '핵심'; 'asc' = '전직'; 'not' = '주요' }
        $o += '<div class="gdtree"><div class="gdcol"><div class="gqch">찍기 (빌드에만 있음)</div>'
        if (-not $take.Count) { $o += '<div class="sub">없음 ✔</div>' }
        foreach ($n in $take) { $o += "<div class=""gdn $($n.Kind)""><span class=""gdk"">$($kn[$n.Kind])</span>$(Esc $n.Name)</div>" }
        if ($takeSmall) { $o += "<div class=""sub"">작은 노드 $($takeSmall)개 더</div>" }
        $o += '</div><div class="gdcol"><div class="gqch">빼기 (나만 찍음)</div>'
        if (-not $drop.Count) { $o += '<div class="sub">없음 ✔</div>' }
        foreach ($n in $drop) { $o += "<div class=""gdn rm $($n.Kind)""><span class=""gdk"">$($kn[$n.Kind])</span>$(Esc $n.Name)</div>" }
        if ($dropSmall) { $o += "<div class=""sub"">작은 노드 $($dropSmall)개 더</div>" }
        $o += '</div></div>'
    }
    $o += '</div>'

    # 3단계 아이템 (게임 아이템 창 모양: 왼쪽 내 것 → 오른쪽 빌드 것)
    $script:ArtUsed = @{}
    $o += '<div class="card"><div class="zh">3단계 · 아이템 바꾸기 <span class="sub">많이 부족한 칸부터 · 왼쪽 내 것 → 오른쪽 빌드 것 · 초록 = 빌드도 가진 옵션, 빨강 = 내 것에 없는 옵션</span></div>'
    $gr = @($rows | Where-Object { $_.Want -and ($_.Score -gt 0 -or $_.Low -gt 0) } | Sort-Object Score -Descending)
    if (-not $gr.Count) { $o += '<div class="good">빌드가 원하는 옵션을 다 갖췄어요 ✔</div>' }
    foreach ($r in $gr) {
        $lv = '조금 부족'; $sc = 'gmid'; $sn = 1; if ($r.Score -ge 6) { $lv = '많이 부족'; $sc = 'gbad'; $sn = 3 } elseif ($r.Score -ge 3) { $lv = '부족'; $sc = 'gbad'; $sn = 2 }
        $o += "<div class=""gdsl $sc""><div class=""gdslh""><span class=""gdt"">$(Esc $r.Ko)</span><span class=""gdtag $sc"">$lv</span><span class=""gdstar"">$(Get-StarTxt $sn)</span><span class=""sub"">빌드 옵션 $($r.Have)/$($r.Tot)</span><a class=""mb"" href=""javascript:go('app://gqgo/$($r.Ix)')"">비교 화면에서 보기</a></div><div class=""gdpair"">"
        $o += Render-GdCard $r.Mine '내 것' $r.Want 'me'
        $o += '<div class="gdvs">➜</div>'
        $o += Render-GdCard $r.Want '빌드' $r.Mine 'tg'
        $o += '</div>'
        $nos = @($r.Rows | Where-Object { $_.K -eq 'no' }); $lows = @($r.Rows | Where-Object { $_.K -eq 'low' })
        $ml = @()
        $dm = Get-WeaponDps $r.Mine; $dw = Get-WeaponDps $r.Want
        if ($dm -and $dw) { $ml += "무기 DPS <b>$([Math]::Round($dm.Dps))</b> → 빌드 <b>$([Math]::Round($dw.Dps))</b>"; if ($dw.Aps -gt $dm.Aps + 0.01) { $ml += "초당 공격 $('{0:0.00}' -f $dm.Aps)회 → 빌드 $('{0:0.00}' -f $dw.Aps)회" } }
        $vm = Get-DefVals $r.Mine; $vw = Get-DefVals $r.Want
        foreach ($k in '방어도', '회피', '에너지 보호막') { if ($vw.ContainsKey($k) -and (-not $vm.ContainsKey($k) -or $vm[$k] -lt $vw[$k] * 0.9)) { $mv = 0; if ($vm.ContainsKey($k)) { $mv = $vm[$k] }; $ml += "총 $k <b>$mv</b> → 빌드 <b>$($vw[$k])</b>" } }
        foreach ($x in $nos) { $ml += "<b>$(Esc $x.T)</b> 없음" }
        foreach ($x in $lows) { $ml += "$(Esc $x.T) <span class=""sub"">낮음 · $(Esc $x.S)</span>" }
        $tip = ''
        if ($r.Want.Rarity -eq 'UNIQUE') { $tip = "고유 아이템 <b>$(Esc $r.Want.Name)</b>을(를) 구하세요." }
        else {
            $core = @($nos | Select-Object -First 3 | ForEach-Object { "<b>$(Esc $_.T)</b>" })
            $kind = ''; if ($r.Want.PSObject.Properties['EnBase']) { $k2 = Get-ItemKind ([string]$r.Want.EnBase); if ($k2) { $kind = Get-KindKo $k2[0] $k2[1] } }
            if (-not $kind) { $kind = $r.Ko }
            if ($core.Count) { $tip = "$(Esc $kind) 중에서 $($core -join ' + ') 이(가) 붙은 것을 고르세요." }
            elseif ($lows.Count) { $tip = '같은 옵션이 더 높게 붙은 것으로 바꾸면 돼요.' }
            if ($dm -and $dw -and $dm.Dps -lt $dw.Dps * 0.85) { $tip += " 지금 무기 DPS는 빌드의 <b>$('{0:N0}' -f ($dm.Dps / $dw.Dps * 100))%</b>예요." }
           
        }
        $o += "<div class=""gdadv""><div class=""gda1""><div class=""gdlb"">부족한 것</div><ul>$(($ml | ForEach-Object { "<li>$_</li>" }) -join '')</ul></div><div class=""gda2""><div class=""gdlb"">이렇게 바꾸세요</div>$tip</div></div></div>"
    }
    $o += '</div></div>'
    $css = ''; foreach ($k in $script:ArtUsed.Keys) { $css += ".art-$k{background-image:url($($script:ArtUsed[$k]))}" }
    $o += "<style>$css</style>"
    $o
}
# 게임 아이템 창 모양 카드. side=me: 빌드도 가진 옵션 초록 / side=tg: 내가 가진 옵션 초록, 없는 옵션 빨강
function Render-GdCard($it, [string]$who, $other, [string]$side) {
    if (-not $it) { return "<div class=""gdit empty""><div class=""gdwho"">$who</div><div class=""gdnohave"">없음</div></div>" }
    $om = @(); if ($other) { $om = @($other.Mods | ForEach-Object { [string]$_.Text } | Where-Object { $_ }) }
    $set = @{}; if ($side -eq 'me') { foreach ($x in $om) { foreach ($a in @(Get-WantAlts $x)) { $set[$a] = 1 } } } else { foreach ($x in $om) { $set[(Norm-Mod $x)] = 1 } }
    $rc = ([string]$it.Rarity).ToLower(); $nm = [string]$it.Name; $bs = [string]$it.Base
    $ac = Get-ItemArt (Get-ArtName $it); $art = ''; if ($ac) { $art = "<span class=""gdart $ac""></span>" }
    $n2 = ''; if ($bs -and $bs -ne $nm) { $n2 = '<div class="gdn2">' + (Esc $bs) + '</div>' }
    $o = "<div class=""gdit $rc""><div class=""gdwho"">$who</div><div class=""gdhd""><div class=""gdn1"">$(Esc $nm)</div>$n2</div><div class=""gdbd"">$art"
    $pr = @()
    if ($it.PSObject.Properties['Quality'] -and [int]$it.Quality) { $pr += "<div class=""gdpp"">퀄리티<b>+$($it.Quality)%</b></div>" }
    $d = Get-WeaponDps $it
    if ($d) { if ($d.Phys) { $pr += "<div class=""gdpp"">물리 피해<b>$([int]$d.Phys[0])-$([int]$d.Phys[1])</b></div>" }; $pr += "<div class=""gdpp"">초당 공격 횟수<b>$('{0:0.##}' -f $d.Aps)</b></div><div class=""gdpp dps"">무기 DPS<b>$([Math]::Round($d.Dps))</b></div>" }
    $mods = @()
    foreach ($m in @($it.Mods)) {
        $tx = [string]$m.Text; if (-not $tx) { continue }
        if ($tx -match '^([^:]{1,12}):\s*([\d.]+%?)$') { $pr += "<div class=""gdpp"">$(Esc $Matches[1])<b>$(Esc $Matches[2])</b></div>"; continue }
        $mods += $m
    }
    if ($pr.Count) { $o += "<div class=""gdprops"">$($pr -join '')</div><div class=""gdsep""></div>" }
    $tagOf = { param($m) $tg = ''; if ($m.PSObject.Properties['Tag']) { $tg = [string]$m.Tag }; $tg }
    $grp = @(@($mods | Where-Object { (& $tagOf $_) -in 'enchant', 'rune' }), @($mods | Where-Object { (& $tagOf $_) -eq 'implicit' }), @($mods | Where-Object { (& $tagOf $_) -notin 'enchant', 'rune', 'implicit' }))
    $first = $true
    foreach ($g in $grp) {
        if (-not $g.Count) { continue }; if (-not $first) { $o += '<div class="gdsep"></div>' }; $first = $false
        foreach ($m in $g) {
            $tx = [string]$m.Text; $tg = & $tagOf $m
            $c = 'gdmd ' + @{ 'enchant' = 'rune'; 'rune' = 'rune'; 'implicit' = 'imp'; 'fractured' = 'frac'; 'desecrated' = 'des'; 'crafted' = 'craft' }[$tg]
            $badge = ''
            if ($side -eq 'me') { if ($set.ContainsKey((Norm-Mod $tx))) { $c += ' key' } }
            else { if (@(Get-WantAlts $tx | Where-Object { $set.ContainsKey($_) }).Count) { $c += ' key'; $badge = '<i>있음</i>' } elseif ($tx -match '\d' -and $other) { $c += ' miss'; $badge = '<i class="no">없음</i>' } }
            $o += "<div class=""$c"">$(Esc ($tx -replace '^\s*\d+\.\s*', ''))$badge</div>"
        }
    }
    if ($it.PSObject.Properties['Corrupted'] -and $it.Corrupted) { $o += '<div class="gdsep"></div><div class="gdcorr">타락</div>' }
    $o + '</div></div>'
}
# 비교 칸 맨 위: 무기 DPS 대 DPS, 방어구 방어도 대 방어도

function Render-GqStat($r) {
    $rows = @(); $note = ''
    $dm = Get-WeaponDps $r.Mine; $dw = Get-WeaponDps $r.Want
    if ($dm -or $dw) {
        $sub = { param($d) if (-not $d) { return '계산 못 함' }; $q = @(); if ($d.Phys) { $q += "물리 $([int]$d.Phys[0])~$([int]$d.Phys[1])" }; if ($d.Ele -gt 0) { $q += "원소 DPS $(Format-Num $d.Ele)" }; if ($d.Chaos -gt 0) { $q += "카오스 DPS $(Format-Num $d.Chaos)" }; $q += "초당 공격 $('{0:0.00}' -f $d.Aps)회"; $q += "품질 $($d.Q)%"; $q -join ' · ' }
        $rows += @{ L = '무기 DPS'; M = $(if ($dm) { $dm.Dps } else { $null }); W = $(if ($dw) { $dw.Dps } else { $null }); SM = (& $sub $dm); SW = (& $sub $dw) }
        if ($dm -and $dw -and $dm.Phys -and $dw.Phys) { $pm = $dm.Phys[2]; $pw = $dw.Phys[2]; if ([Math]::Abs($pm - $dm.Dps) -gt 0.5 -or [Math]::Abs($pw - $dw.Dps) -gt 0.5) { $rows += @{ L = '물리 DPS'; M = $pm; W = $pw } } }
        $note = '무기 자체 DPS예요. 치명타 · 스킬 레벨 · 패시브는 빼고 POB와 같은 식으로 계산했어요.'
    }
    $vm = Get-DefVals $r.Mine; $vw = Get-DefVals $r.Want
    foreach ($k in '방어도', '회피', '에너지 보호막') { if ($vm.ContainsKey($k) -or $vw.ContainsKey($k)) { $rows += @{ L = "총 $k"; M = $(if ($vm.ContainsKey($k)) { [double]$vm[$k] } else { $null }); W = $(if ($vw.ContainsKey($k)) { [double]$vw[$k] } else { $null }) } } }
    if (-not $rows.Count) { return '' }
    $h = '<table class="gqvs"><tr><th></th><th>내 아이템</th><th>빌드</th><th>차이</th></tr>'
    foreach ($x in $rows) {
        $m = '없음'; if ($null -ne $x.M) { $m = Format-Num $x.M }; $w = '없음'; if ($null -ne $x.W) { $w = Format-Num $x.W }
        $df = ''; $dc = ''
        if ($null -ne $x.M -and $null -ne $x.W) { $dd = $x.M - $x.W; $pc = ''; if ($x.W -gt 0) { $pc = " ($(('{0:+0;-0;0}' -f ($dd / $x.W * 100)).Replace('-', '−'))%)" }; $df = "$(if ($dd -ge 0) { '+' } else { '−' })$(Format-Num ([Math]::Abs($dd)))$pc"; if ($dd -ge 0) { $dc = 'up' } else { $dc = 'dn' } }
        elseif ($null -ne $x.M) { $dc = 'up'; $df = '빌드엔 없음' } else { $dc = 'dn'; $df = '내 템엔 없음' }
        $h += "<tr><td class=""gqvl"">$(Esc $x.L)</td><td><b>$m</b></td><td><b>$w</b></td><td class=""$dc"">$df</td></tr>"
        if ($x.SM) { $h += "<tr class=""gqvsub""><td></td><td>$(Esc $x.SM)</td><td>$(Esc $x.SW)</td><td></td></tr>" }
    }
    $h += '</table>'
    if ($note) { $h += "<div class=""gqvn"">$(Esc $note)</div>" }
    $h
}

# 소지품 창 하나 (side = me / tg)
function Render-Inv($rows, [string]$side, [string]$sel) {
    $h = '<div class="inv">'
    $w1 = $null
    foreach ($r in $rows) {
        $p = $GearPos[$r.Slot]; if (-not $p) { continue }
        $it = $r.Mine; if ($side -eq 'tg') { $it = $r.Want }
        $cls = 'invs'; if ($side -eq 'me') { if ($r.St) { $cls += " $($r.St)" } } else { $cls += ' tg'; if ($it -and $it.Rarity -eq 'UNIQUE') { $cls += ' uq' } }
        if ("$($r.Ix)" -eq $sel) { $cls += ' sel' }; if ($r.Slot -match 'Swap$') { $cls += ' w2' } elseif ($r.Slot -match 'Set 3$') { $cls += ' w3' } elseif ($r.Slot -like 'Weapon*') { $cls += ' w1' }
        $ac = ''; $ghost = $false
        if ($it) { $ac = Get-ItemArt (Get-ArtName $it) }
        elseif ($r.Slot -like 'Weapon 2*' -and ($w1 = @($rows | Where-Object { $_.Slot -eq ($r.Slot -replace '^Weapon 2', 'Weapon 1') })[0])) { $wi1 = $w1.Mine; if ($side -eq 'tg') { $wi1 = $w1.Want }; if ($wi1) { $ac = Get-ItemArt (Get-ArtName $wi1); $ghost = $true } }
        if ($ghost) { $cls += ' ghost' }
        $lab = ''; if ($it -and -not $ac) { $lab = "<span class=""invt"">$(Esc $it.Name)</span>" }
        $bd = ''; if ($side -eq 'me' -and $r.Tot) { $bd = "<span class=""invb"">$($r.Have)/$($r.Tot)</span>" }
        $h += "<a id=""s-$side-$($r.Ix)"" class=""$cls"" style=""left:$([int]($p[0]*$GearK))px;top:$([int]($p[1]*$GearK))px;width:$([int]($p[2]*$GearK))px;height:$([int]($p[3]*$GearK))px"" href=""javascript:gq($($r.Ix))"" title=""$(Esc $r.Ko)""><span class=""inva $ac""></span>$lab$bd</a>"
    }
    $h + '</div>'
}
function Render-GqDetail($r, [string]$sel) {
    $c = 'gqd'; if ("$($r.Ix)" -eq $sel) { $c += ' on' }
    $h = "<div id=""gd-$($r.Ix)"" class=""$c""><div class=""gqx1""><div class=""gqh""><b>$(Esc $r.Ko)</b>"
    if ($r.Tot) { $h += "<span class=""gqb $($r.St)"">$($r.Have) / $($r.Tot)</span>" }
    $h += '</div><div class="gqpair">'
    foreach ($q in @(@('내 아이템', $r.Mine), @('빌드', $r.Want))) {
        $it = $q[1]; $ac = ''; if ($it) { $ac = Get-ItemArt (Get-ArtName $it) }
        $nm = '비어 있음'; $bs = ''
        if ($it) { $nm = [string]$it.Name; if ($it.Rarity -eq 'UNIQUE' -and $q[0] -eq '빌드' -and -not $it.PSObject.Properties['EnName']) { $nm = Tr $nm }; $bs = [string]$it.Base; if ($q[0] -eq '빌드' -and $it.Rarity -ne 'UNIQUE' -and -not $it.PSObject.Properties['EnName']) { $nm = Tr $nm; $bs = '빌드 기본템' }; if ($bs -eq $nm) { $bs = '' } }
        $rc = ''; if ($it) { $rc = "r-$($it.Rarity)" }
        $h += "<div class=""gqone""><span class=""gqart inva $ac""></span><div><div class=""sub"">$($q[0])</div><div class=""gqn $rc"">$(Esc $nm)</div><div class=""gqs"">$(Esc $bs)</div></div></div>"
    }
    $h += '</div>'
    try { $h += Render-GqStat $r } catch {}
    $h += '</div><div class="gqx2">'
    $mm = @(); if ($r.Mine) { $mm = @($r.Mine.Mods | ForEach-Object { [string]$_.Text } | Where-Object { $_ }) }
    $wm = @(); if ($r.Want) { $wm = @($r.Want.Mods | ForEach-Object { [string]$_.Text } | Where-Object { $_ }) }
    if ($mm.Count -or $wm.Count) {
        $wn = @{}; foreach ($x in $wm) { foreach ($a in @(Get-WantAlts $x)) { $wn[$a] = 1 } }
        $mn = @{}; foreach ($x in $mm) { $mn[(Norm-Mod $x)] = 1 }
        $h += '<div class="gqcols"><div class="gqc"><div class="gqch">내 아이템 옵션</div>'
        if (-not $mm.Count) { $h += '<div class="bs">비어 있음</div>' }
        foreach ($x in $mm) { $c = 'm'; $pre = ''; if ($x -match ':\s*[\d.]+%?$') { $c = 'bs' } elseif ($wn.ContainsKey((Norm-Mod $x))) { $c = 'hit'; $pre = '✓ ' }; $h += "<div class=""$c"">$pre$(Esc $x)</div>" }
        $h += '</div><div class="gqc"><div class="gqch">빌드 아이템 옵션</div>'
        if (-not $wm.Count) { $h += '<div class="bs">옵션 정보 없음</div>' }
        foreach ($x in $wm) { $c = 'm'; $pre = ''; if ($x -match ':\s*[\d.]+%?$') { $c = 'bs' } elseif (@(Get-WantAlts $x | Where-Object { $mn.ContainsKey($_) }).Count) { $c = 'hit'; $pre = '✓ ' } elseif ($x -match '[#\d]') { $c = 'no' }; $h += "<div class=""$c"">$pre$(Esc ($x -replace '^\s*\d+\.\s*', ''))</div>" }
        $h += '</div></div>'
    }
    $h += '</div><div class="gqx3">'
    if ($r.Rows.Count) {
        $h += '<div class="gql">빌드가 원하는 옵션</div><ul>'
        foreach ($x in $r.Rows) {
            if ($x.K -eq 'ok') { $h += "<li class=""ok"">✓ $(Esc $x.T)</li>" }
            elseif ($x.K -eq 'low') { $h += "<li class=""low"">▼ $(Esc $x.T) <span class=""sub"">낮음 · $(Esc $x.S)</span></li>" }
            else { $h += "<li class=""no"">✗ $(Esc $x.T) <span class=""sub"">없음</span></li>" }
        }
        $h += '</ul>'
    }
    if ($r.Notes.Count) { $h += "<div class=""gqnote"">$(Esc ($r.Notes -join ' · '))</div>" }
    if (-not $r.Mine -and -not $r.Want) { $h += '<div class="sub">이 칸은 둘 다 비어 있어요</div>' }
    $h + '</div></div>'
}
# 지난 업데이트 뒤 바뀐 장비
function Render-MyChanges($meB, $wantList) {
    $prevF = Join-Path $DataDir '내캐릭터.이전.xml'
    if (-not (Test-Path -LiteralPath $prevF) -or -not (Test-Path -LiteralPath $MyPobFile)) { return '' }
    $me = Get-MySource; if (-not $me -or $me.Path -ne $MyPobFile) { return '' }
    $pB = $null; try { $pB = Read-BuildKo $prevF '이전 내 캐릭터' } catch { return '' }
    $cur = @(Get-GearRows $meB $wantList); $pre = @(Get-GearRows $pB $wantList)
    $when = (Get-Item -LiteralPath $MyPobFile).LastWriteTime.ToString('MM-dd HH:mm'); $was = (Get-Item -LiteralPath $prevF).LastWriteTime.ToString('MM-dd HH:mm')
    $o = "<div class=""card""><div class=""zh"">바뀐 장비 <span class=""sub"">$was 정보 → $when 업데이트</span></div>"
    $h0 = ($pre | Measure-Object Have -Sum).Sum; $h1 = ($cur | Measure-Object Have -Sum).Sum; $tt = ($cur | Measure-Object Tot -Sum).Sum
    if ($tt) { $cc = 'good'; if ($h1 -lt $h0) { $cc = 'bad' }; $o += "<div class=""gqstat"">빌드 옵션 맞춘 수 <b>$h0</b> → <b class=""$cc"">$h1</b> / $tt</div>" }
    $n = 0; $o += '<div class="chg">'
    for ($i = 0; $i -lt $cur.Count; $i++) {
        $a = $pre[$i].Mine; $b = $cur[$i].Mine
        if ((Get-GearSig $a) -eq (Get-GearSig $b)) { continue }
        $n++
        $aa = ''; if ($a) { $aa = Get-ItemArt (Get-ArtName $a) }; $ba = ''; if ($b) { $ba = Get-ItemArt (Get-ArtName $b) }
        $am = @(); if ($a) { $am = @($a.Mods | ForEach-Object { $_.Text }) }; $bm = @(); if ($b) { $bm = @($b.Mods | ForEach-Object { $_.Text }) }
        $plus = @($bm | Where-Object { $am -notcontains $_ -and $_ -notmatch ':\s*[\d.]+%?$' } | Select-Object -First 4); $minus = @($am | Where-Object { $bm -notcontains $_ -and $_ -notmatch ':\s*[\d.]+%?$' } | Select-Object -First 4)
        $d0 = $pre[$i]; $d1 = $cur[$i]; $sc = ''; if ($d1.Tot) { $sc = " <span class=""gqb $($d1.St)"">$($d0.Have) → $($d1.Have) / $($d1.Tot)</span>" }
        $o += "<a class=""chgi"" href=""javascript:gq($i)""><span class=""chga inva $aa""></span><span class=""chgx"">→</span><span class=""chga inva $ba""></span><span class=""chgt""><b>$(Esc $d1.Ko)</b>$sc<br><span class=""sub"">$(Esc $(if ($a) { $a.Name } else { '없음' })) → </span>$(Esc $(if ($b) { $b.Name } else { '없음' }))"
        if ($plus.Count) { $o += "<br><span class=""pl"">+ $(Esc ($plus -join ' · '))</span>" }
        if ($minus.Count) { $o += "<br><span class=""mi"">− $(Esc ($minus -join ' · '))</span>" }
        $o += '</span></a>'
    }
    $o += '</div>'
    if (-not $n) { $o += '<div class="sub">지난번과 장비가 같아요. poe.ninja가 아직 새 장비를 못 읽었을 수 있어요. 조금 뒤 다시 업데이트해 보세요.</div>' }
    $o + '</div>'
}
# 전체적으로 부족한 것 (그림 창 아래)
function Get-ModLabel([string]$s) { ((([regex]::Replace($s, '[+\-]?\d+(?:\.\d+)?%?', '')) -replace '[#~]', '' -replace '\s+', ' ').Trim() -replace '\s+(증가|감소)$', ' $1').Trim() }
function Render-GearShort($rows, $meB, $tgB) {
    $o = '<div class="gsum"><div class="gql2">전체적으로 부족한 것</div>'
    # 능력치
    $ms = $meB.Stats; $ts = $null; if ($tgB) { $ts = $tgB.Stats }; $ch = @()
    foreach ($q in @(@('Life', '생명력'), @('EnergyShield', '에너지 보호막'), @('Armour', '방어도'), @('Evasion', '회피'), @('TotalEHP', '실질 체력'))) {
        if (-not $ts) { break }; $tv = [double]$ts[$q[0]]; if ($tv -le 0) { continue }; $mv = [double]$ms[$q[0]]
        $pc = [Math]::Round($mv / $tv * 100); $c = 'good'; if ($pc -lt 80) { $c = 'bad' } elseif ($pc -lt 100) { $c = 'mid' }
        $ch += "<span class=""gch $c"">$($q[1]) <b>$('{0:N0}' -f $mv)</b> <span class=""sub"">/ 빌드 $('{0:N0}' -f $tv)</span></span>"
    }
    foreach ($q in @(@('FireResist', '화염'), @('ColdResist', '냉기'), @('LightningResist', '번개'))) {
        if ($null -eq $ms[$q[0]]) { continue }; $v = [Math]::Round([double]$ms[$q[0]])
        if ($v -lt 75) { $ch += "<span class=""gch bad"">$($q[1]) 저항 <b>$v%</b> <span class=""sub"">· 75%까지 $(75 - $v)% 부족</span></span>" }
    }
    if ($ch.Count) { $o += "<div class=""gchs"">$($ch -join '')</div>" }
    # 빌드 옵션 중 없는 것 (같은 옵션끼리 묶음)
    $grp = [ordered]@{}
    foreach ($r in $rows) { foreach ($m in @($r.Miss)) { $k = Get-ModLabel $m; if (-not $k) { continue }; if (-not $grp.Contains($k)) { $grp[$k] = New-Object Collections.ArrayList }; if (-not $grp[$k].Contains($r)) { [void]$grp[$k].Add($r) } } }
    $keys = @($grp.Keys | Sort-Object @{ e = { $grp[$_].Count }; Descending = $true })
    if ($keys.Count) {
        $o += '<div class="gql3">빌드엔 있는데 나한테 없는 옵션 <span class="sub">칸 이름을 누르면 그 칸 비교로</span></div><ul class="gmiss">'
        foreach ($k in ($keys | Select-Object -First 12)) { $o += "<li><b>$(Esc $k)</b> <span class=""sub"">$($grp[$k].Count)곳</span> "; foreach ($r in $grp[$k]) { $o += "<a class=""gslot"" href=""javascript:gq($($r.Ix))"">$(Esc $r.Ko)</a>" }; $o += '</li>' }
        $o += '</ul>'
    }
    # 있지만 낮은 것
    $lows = @(); foreach ($r in $rows) { foreach ($x in @($r.Rows | Where-Object { $_.K -eq 'low' })) { $lows += "<li><a class=""gslot"" href=""javascript:gq($($r.Ix))"">$(Esc $r.Ko)</a> $(Esc $x.T) <span class=""sub"">→ $(Esc $x.S)</span></li>" } }
    if ($lows.Count) { $o += "<div class=""gql3"">있지만 빌드보다 낮은 옵션</div><ul class=""gmiss"">$($lows -join '')</ul>" }
    if (-not $ch.Count -and -not $keys.Count -and -not $lows.Count) { $o += '<div class="good">빌드보다 부족한 게 없어요</div>' }
    $o + '</div>'
}
function Render-GearCompare($meB, $tgB = $null) {
    $script:ArtUsed = @{}
    if ($tgB) { $wantList = @($tgB.Items); $title = [string]$tgB.Label; $planner = $false; $link = '' }
    else {
        $ps = Get-PlannerStageFor $script:Cfg.Target ([int]$meB.Level)
        if (-not $ps) { return '<div class="hero"><b>지금 고른 목표 빌드에서 장비 정보를 찾지 못했어요</b>빌드 가이드에서 다른 목표를 골라 보세요.</div>' }
        $wantList = @($ps.Stage.Items); $title = "$($ps.Stage.Title) 단계"; $planner = $true; $link = $ps.Link
    }
    $rows = @(Get-GearRows $meB $wantList)
    $todo = @($rows | Where-Object { $_.Score } | Sort-Object Score -Descending | Select-Object -First 3)
    $sel = [string]$script:GqSel; if (-not ($rows | Where-Object { "$($_.Ix)" -eq $sel })) { $sel = ''; if ($todo.Count) { $sel = "$($todo[0].Ix)" } else { $sel = '0' } }
    $o = Render-MyChanges $meB $wantList
    $o += '<div class="card"><div class="zh">장비 비교 <span class="sub">반지·투구 등 칸을 누르면 아래에 내 것과 빌드 것 비교가 바로 나와요</span></div>'
    # 한 줄 요약: 생명력·저항 + 먼저 바꿀 곳
    $st = $meB.Stats; $sl = @()
    if ($st['Life']) { $sl += "생명력 <b>$('{0:N0}' -f [double]$st['Life'])</b>" }
    foreach ($r in @(@('FireResist', '화염'), @('ColdResist', '냉기'), @('LightningResist', '번개'))) { if ($null -ne $st[$r[0]]) { $v = [double]$st[$r[0]]; $rc = 'good'; if ($v -lt 75) { $rc = 'bad' }; $sl += "$($r[1]) <b class=""$rc"">$([Math]::Round($v))%</b>" } }
    if ($null -ne $st['ChaosResist']) { $sl += "카오스 <b>$([Math]::Round([double]$st['ChaosResist']))%</b>" }
    $o += '<div class="gqtop">'
    if ($sl.Count) { $o += "<span class=""gqstat"">$($sl -join ' · ')</span>" }
    if ($todo.Count) { $o += '<span class="gqfirst">먼저 바꿀 곳</span>'; foreach ($x in $todo) { $o += "<a class=""mb"" href=""javascript:gq($($x.Ix))"">$(Esc $x.Ko)</a>" } }
    else { $o += '<span class="gqstat good">빌드가 원하는 옵션을 다 갖췄어요</span>' }
    $sets = @(1); foreach ($n in 2, 3) { $pat = @{ 2 = 'Swap$'; 3 = 'Set 3$' }[$n]; if (@($rows | Where-Object { $_.Slot -match $pat -and ($_.Mine -or $_.Want) }).Count) { $sets += $n } }
    $ws = 1; if ($script:GqWs -and $sets -contains [int]$script:GqWs) { $ws = [int]$script:GqWs }
    $sr = @($rows | Where-Object { "$($_.Ix)" -eq $sel })[0]; if ($sr) { if ($sr.Slot -match 'Swap$') { $ws = 2 } elseif ($sr.Slot -match 'Set 3$') { $ws = 3 } elseif ($sr.Slot -like 'Weapon*') { $ws = 1 } }
    $o += '</div>'
    if ($sets.Count -gt 1) { $o += '<div class="wsbar">무기 세트'; foreach ($n in $sets) { $c = 'wsb'; if ($n -eq $ws) { $c += ' on' }; $o += "<a id=""wsb$n"" class=""$c"" href=""javascript:gws($n)"">$n</a>" }; $o += '<span class="sub">게임의 무기 세트 I · II · III 과 같아요. 3세트가 비어 있으면 2세트를 복사한 거예요.</span></div>' }
    $o += "<div class=""gqwrap ws$ws"">"
    $o += "<div class=""invbox""><div class=""invh"">내 장비</div>$(Render-Inv $rows 'me' $sel)</div>"
    $o += "<div class=""invbox""><div class=""invh"">빌드 장비 <span class=""sub"">$(Esc $title)</span></div>$(Render-Inv $rows 'tg' $sel)</div>"
    $o += '<div class="gqdbox"><div class="gqhint">▲ 위 칸을 누르면 여기에 바로 비교가 나와요</div>'; foreach ($r in $rows) { $o += Render-GqDetail $r $sel }; $o += '</div></div>'; $o += Render-GearShort $rows $meB $tgB
    $o += '<div class="sub gqleg"><span class="gqlg ok"></span>빌드 옵션 다 있음 <span class="gqlg mid"></span>절반 이상 <span class="gqlg bad"></span>많이 부족 · 숫자는 맞춘 옵션 수'
    if ($planner) { $o += ' · 플래너에는 숫자가 없어서 옵션이 있다/없다만 비교해요.'; if ($link -match 'poe\.ninja') { $o += " 숫자까지 비교하려면 <a href=""$(Esc $link)"">원본 캐릭터 poe.ninja 페이지</a>에서 Path of Building 코드를 복사해 [+ 빌드 추가]로 넣으세요." } }
    else { $o += ' · ▼는 빌드보다 10% 넘게 낮은 옵션' }
    $o += '</div></div>'
    # 그림은 한 번만 넣고 칸마다 이름으로 씀
    $css = ''; foreach ($k in $script:ArtUsed.Keys) { $css += ".art-$k{background-image:url($($script:ArtUsed[$k]))}" }
    $o += "<style>$css</style>"
    $o += "<script>function gq(i){var d=document.getElementsByTagName('div');for(var k=0;k<d.length;k++){if(d[k].id&&d[k].id.indexOf('gd-')==0){d[k].className=(d[k].id=='gd-'+i)?'gqd on':'gqd';}}var a=document.getElementsByTagName('a');for(var k=0;k<a.length;k++){var c=a[k].className;if(c.indexOf('invs')==0){c=c.replace(' sel','');if(a[k].id=='s-me-'+i||a[k].id=='s-tg-'+i)c+=' sel';a[k].className=c;}}var e=document.getElementById('s-me-'+i);if(e){var m=e.className.match(/ w(\d)/);if(m)gws(m[1],1);}try{go('app://gqsel/'+i)}catch(e){}}function gws(n,q){var d=document.getElementsByTagName('div');for(var k=0;k<d.length;k++){if(d[k].className.indexOf('gqwrap')==0)d[k].className='gqwrap ws'+n;}for(var k=1;k<=3;k++){var b=document.getElementById('wsb'+k);if(b)b.className=(k==n)?'wsb on':'wsb';}if(!q){try{go('app://gqws/'+n)}catch(e){}}}</script>"
    $o
}
function Render-Compare {
    $me = Get-MySource
    $tgPath = Get-TargetPobPath $script:Cfg.Target
    $o = '<div class="cmpv">'
    # 위쪽: 내 캐릭터 고르기
    $o += '<div class="card cmptop"><div class="zh">내 캐릭터</div><div class="cmprow">'
    $src = @(Get-MySources)
    if ($src.Count) {
        $o += '<select class="zsel" style="max-width:520px" onchange="go(''app://cmpme/''+encodeURIComponent(this.value))">'
        foreach ($s in $src) { $sel = ''; if ($me -and $s.Key -eq $me.Key) { $sel = ' selected' }; $o += "<option value=""$(Esc $s.Key)""$sel>$(Esc $s.Name)</option>" }
        $o += '</select>'
    } else { $o += '<span class="sub">아직 내 캐릭터가 없어요 →</span>' }
    $lu = ''; if (Test-Path -LiteralPath $MyPobFile) { $lu = '<span class="sub">마지막 업데이트 ' + (Get-Item -LiteralPath $MyPobFile).LastWriteTime.ToString('MM-dd HH:mm') + '</span>' }
    $o += "<a class=""btn go"" href=""javascript:go('app://myload')"">계정으로 내 장비 불러오기</a><a class=""btn"" href=""javascript:go('app://cmpclip')"">복사한 코드로 업데이트</a>$lu</div>"
    $o += Render-MyLoadNote
    $o += '<div class="upd3"><span class="stp"><b>1</b><a href="https://poe.ninja/poe2/builds">poe.ninja</a>에서 내 캐릭터 열기</span><span class="stp"><b>2</b>[Path of Building] 코드 복사</span><span class="stp"><b>3</b>[내 캐릭터 업데이트] 누르기</span><span class="sub">POB에서 [Import/Export Build] → [Copy] 해도 돼요</span></div>'
    if ($script:CmpMsg) { $cls = 'impmsg'; if (-not $script:CmpMsg.Ok) { $cls += ' bad' }; $o += "<div class=""$cls"" style=""margin-top:8px"">$(Esc $script:CmpMsg.Text)</div>" }
    $o += '</div>'

    # 목표 전체 한눈에
    $tgs = @(Get-ChildItem -LiteralPath $TargetsDir -Filter *.xml -File -ErrorAction SilentlyContinue | Sort-Object Name)
    $meB = $null
    if ($me) { try { $meB = Read-BuildKo $me.Path '내 캐릭터' } catch { $o += "<div class=""note"">내 캐릭터를 읽지 못했어요: $(Esc $_.Exception.Message)</div>" } }
    if ($meB -and $tgs.Count) {
        $o += '<div class="card"><div class="zh">저장된 목표 빌드 한눈에 <span class="sub">(이름을 누르면 아래에 자세히)</span></div><table class="cmptbl"><thead><tr><th>목표 빌드</th><th>전직</th><th>메인 스킬</th><th>DPS</th><th>EHP (내 것 대비)</th><th>최저 원소 저항</th><th>없는 스킬</th><th>찍어야 할 주요 노드</th></tr></thead><tbody>'
        $setM = @{}; foreach ($n in $meB.Nodes) { $setM[$n] = 1 }
        $ehpM = $meB.Stats['TotalEHP']
        foreach ($t in $tgs) {
            try {
                $b = Read-BuildKo $t.FullName $t.BaseName; $st = $b.Stats
                $tn = Get-TreeNodes $b.TreeVersion
                $missNot = @($b.Nodes | Where-Object { -not $setM.ContainsKey($_) } | ForEach-Object { Get-NodeInfo $tn $_ } | Where-Object { $_ -and $_.Kind -ne 'small' }).Count
                $missSkill = @($b.Skills | Where-Object { $a = $_.Active; -not ($meB.Skills | Where-Object { $_.Active -eq $a }) }).Count
                $ehp = $st['TotalEHP']; $ehpTxt = Format-Stat $ehp 'int'
                if ($ehp -and $ehpM) { $ehpTxt += " <span class=""sub"">($('{0:N0}' -f ($ehp / $ehpM * 100))%)</span>" }
                $res = @('FireResist', 'ColdResist', 'LightningResist' | ForEach-Object { $st[$_] } | Where-Object { $null -ne $_ })
                $minRes = $null; if ($res.Count) { $minRes = ($res | Measure-Object -Minimum).Minimum }
                $rc = ''; if ($null -ne $minRes) { if ($minRes -ge 75) { $rc = 'good' } else { $rc = 'bad' } }
                $nodeTxt = "$($missNot)개"; if (-not $tn) { $nodeTxt = '<span class="sub">POB 업데이트 필요</span>' }
                $cur = ''; if ($t.BaseName -eq ($script:Cfg.Target -replace '[\\/:*?"<>|]', ' ').Trim()) { $cur = ' class="cur"' }
                $o += "<tr$cur><td><a href=""javascript:go('app://target/$([uri]::EscapeDataString($t.BaseName))')"">$(Esc $t.BaseName)</a></td><td>$(Esc $b.Ascend)</td><td>$(Esc $b.MainSkill)</td><td>$(Format-Stat $st['DPS'] 'int')</td><td>$ehpTxt</td><td class=""$rc"">$(Format-Stat $minRes 'pct')</td><td>$($missSkill)개</td><td>$nodeTxt</td></tr>"
            } catch { $o += "<tr><td>$(Esc $t.BaseName)</td><td colspan=""7"" class=""bad"">읽기 실패: $(Esc $_.Exception.Message)</td></tr>" }
        }
        $o += '</tbody></table><div class="sub" style="margin-top:6px">DPS는 각 빌드의 메인 스킬 기준이라 스킬이 다르면 단순 비교가 어려워요.</div></div>'
    }

    # 자세히: 지금 고른 목표
    if (-not $meB) { $o += '<div class="hero"><b>내 캐릭터를 먼저 넣어 주세요</b>POB 코드를 복사한 뒤 [클립보드에서 내 캐릭터 가져오기]</div>' }
    elseif (-not $tgPath) {
        $o += Render-GearCompare $meB; if ($false) { $o += '<div class="hero"><b>지금 고른 목표는 POB 형식이 아니라서 수치 비교를 못 해요</b>게임 빌드 플래너 파일에는 DPS·저항 같은 계산 결과가 없어요.<br>poe.ninja의 <b>Import Code for Path of Building</b>으로 넣은 빌드(위 표)를 고르면 자세히 비교돼요.</div>' }
    } else {
        try {
            $tgB = Read-BuildKo $tgPath $script:Cfg.Target
            $tgB.Label = $script:Cfg.Target
            $o += Render-GearCompare $meB $tgB
            $html = New-Report $meB $tgB
            $a = $html.IndexOf('<div class="wrap">'); $z = $html.LastIndexOf('</div></body>')
            if ($a -ge 0 -and $z -gt $a) { $html = $html.Substring($a + 18, $z - $a - 18) }
            $html = [regex]::Replace($html, '(?s)<nav>.*?</nav>', '')
            $html = $html.Replace('<div style="display:grid;grid-template-columns:repeat(auto-fit,minmax(280px,1fr));gap:16px">', '<div class="pgrid">')
            $html = $html.Replace('<h1>빌드 비교</h1>', "<h1>내 캐릭터 ↔ $(Esc $script:Cfg.Target)</h1>")
            $o += "<div class=""rep"">$html</div>"
        } catch { $o += "<div class=""note"">비교하지 못했어요: $(Esc $_.Exception.Message)</div>" }
    }
    $o + '</div>'
}

function Render-BuildTop {
    $names = Get-TargetNames
    $o = '<div class="bsel"><select onchange="go(''app://target/''+encodeURIComponent(this.value))">'
    if (-not $names.Count) { $o += '<option value="">(따라할 빌드 없음)</option>' }
    else {
        if (-not $script:Cfg.Target) { $o += '<option value="" selected>따라할 빌드를 고르세요</option>' }
        foreach ($n in $names) { $sel = ''; if ($n -eq $script:Cfg.Target) { $sel = ' selected' }; $o += "<option value=""$(Esc $n)""$sel>$(Esc $n)</option>" }
    }
    $lv = Get-CurLevel; $lvShow = '–'; if ($lv) { $lvShow = $lv }
    $o += "</select><span class=""lvctl"">레벨 미리보기 Lv $lvShow<a href=""javascript:go('app://lvl/down')"">−</a><a href=""javascript:go('app://lvl/up')"">+</a><a href=""javascript:go('app://lvl/auto')"" title=""게임 레벨 따라가기"">↺</a></span>"
    $bvA = 'seg'; $bvB = 'seg'; $bvC = 'seg'; $bvD = 'seg'; $bvE = 'seg'; if ($script:Cfg.BView -eq 'atlas') { $bvE += ' on' } elseif ($script:Cfg.BView -eq 'asc') { $bvD += ' on' } elseif ($script:Cfg.BView -eq 'tree') { $bvB += ' on' } elseif ($script:Cfg.BView -eq 'cmp') { $bvC += ' on' } elseif ($script:Cfg.BView -eq 'guide') { $bvG = 'seg on' } else { $bvA += ' on' }; if (-not $bvG) { $bvG = 'seg' }
    $o += "<span class=""segs""><a class=""$bvA"" href=""javascript:go('app://bview/info')"">구성 보기</a><a class=""$bvD"" href=""javascript:go('app://bview/asc')"">전직</a><a class=""$bvB"" href=""javascript:go('app://bview/tree')"">패시브 트리</a><a class=""$bvC"" href=""javascript:go('app://bview/cmp')"">내 캐릭터와 비교</a><a class=""$bvG"" href=""javascript:go('app://bview/guide')"">개선 가이드</a><a class=""$bvE"" href=""javascript:go('app://bview/atlas')"">아틀라스 패시브</a></span>"
    $impC = 'btn imp'; if ($script:ImportOpen) { $impC += ' on' }
    $o += "<span class=""bact""><a class=""$impC"" href=""javascript:go('app://importopen')"">+ 빌드 추가</a><a class=""btn"" href=""javascript:go('app://openfolder')"">목표빌드 폴더</a></span></div>"
    if ($script:ImportOpen) {
        $o += '<div class="impwrap"><div class="impbox"><input id="imp" type="text" placeholder="Maxroll 빌드 주소, POB 코드, pobb.in·poe2db 주소, 또는 poe.ninja 캐릭터 주소를 붙여 넣으세요" onkeydown="if((event||window.event).keyCode==13){go(''app://import'');return false}">' +
              "<a class=""btn go"" href=""javascript:go('app://import')"">추가</a><a class=""btn"" href=""javascript:go('app://importclip')"">클립보드에서 가져오기</a><a class=""btn bf"" href=""javascript:go('app://importbuild')"">다운로드한 플래너 파일 넣기</a></div>" +
              (Help-Btn 'imp') + '</div>' +
              (Help-Box 'imp' '<ul><li><b>게임 빌드 플래너에서도 보려면</b>: poe.ninja 캐릭터 페이지 → <b>Export Build Planner file</b>로 파일 받기 → [다운로드한 플래너 파일 넣기]. 다운로드 폴더의 가장 최근 .build 파일을 게임 빌드 플래너 폴더로 복사해요.</li><li><b>Maxroll 빌드</b>: 빌드 가이드 페이지 주소를 위 칸에 붙여 넣고 [추가]만 누르면 돼요. 레벨별 단계로 나눠서 들어가요. 게임 안 빌드 플래너에서도 보려면 그 페이지의 <b>Download Build File</b>로 단계 파일을 모두 받아서 [다운로드한 플래너 파일 넣기]를 누르세요.</li><li><b>이 패널에서만 보려면</b>: poe.ninja의 <b>Import Code for Path of Building</b> 복사 → [클립보드에서 가져오기]. POB 코드, pobb.in·poe2db.tw/pob 주소도 위 칸에 붙여 넣으면 돼요.</li></ul>') + '</div>'
    }
    if ($script:ImportMsg) {
        $cls = 'impmsg'; if (-not $script:ImportMsg.Ok) { $cls += ' bad' }
        $o += "<div class=""impwrap""><div class=""$cls"">$(Esc $script:ImportMsg.Text)</div></div>"
    }

    $o += Render-BOvBar
    $g = $script:Guide
    if ($script:Cfg.Target -and $g -and $g.Stages.Count) {
        $si = Select-Stage $g $lv
        $saved = $script:StageOverride; $script:StageOverride = -1; $auto = Select-Stage $g $lv; $script:StageOverride = $saved
        $o += '<div class="steps">'
        for ($i = 0; $i -lt $g.Stages.Count; $i++) {
            $s = $g.Stages[$i]
            $cls = 'step'
            if ($i -lt $auto) { $cls += ' past' } elseif ($i -eq $auto) { $cls += ' cur' }
            if ($i -eq $si -and $si -ne $auto) { $cls += ' view' }
            $rng = ''; if ($s.Range) { $rng = "Lv $($s.Range[0])~$($s.Range[1])" }
            $pb = ''
            if ($i -eq $auto -and $s.Range -and $lv) {
                $span = [Math]::Max(1, $s.Range[1] - $s.Range[0]); $pct = [Math]::Max(0, [Math]::Min(100, [Math]::Round(($lv - $s.Range[0]) / $span * 100)))
                $pb = "<div class=""pb""><span style=""width:$pct%""></span></div>"
            }
            $tag = $i + 1; if ($i -eq $auto) { $tag = "$($i + 1) · 지금" } elseif ($i -eq $si) { $tag = "$($i + 1) · 보는 중" }
            $o += "<a class=""$cls"" href=""javascript:go('app://stage/$i')"" title=""$(Esc $s.Title)""><div class=""n"">$tag · $rng</div><div class=""st"">$(Esc $s.Title)</div>$pb</a>"
        }
        $o += '</div>'
        if ($script:StageOverride -ge 0) { $o += '<div style="padding:0 16px 10px"><a class="btn on" href="javascript:go(''app://stage/auto'')">← 내 레벨 단계로 돌아가기</a></div>' }
    }
    $o
}

function Render-GuideLines($lines) {
    $s = ''; $inList = $false
    foreach ($l in $lines) {
        $t = $l.Trim()
        $isLi = $t -match '^[-*]\s+(.+)$'
        $txt = $t; if ($isLi) { $txt = $Matches[1] }
        $body = Esc $txt
        if ($body -match '^([^:：]{1,20})[:：]\s*(.+)$') { $body = "<span class=""k"">$($Matches[1]):</span> $($Matches[2])" }
        if ($isLi) { if (-not $inList) { $s += '<ul>'; $inList = $true }; $s += "<li>$body</li>" }
        else { if ($inList) { $s += '</ul>'; $inList = $false }; $s += "<p>$body</p>" }
    }
    if ($inList) { $s += '</ul>' }
    $s
}

function Render-Build {
    if ($script:Cfg.BView -eq 'cmp') { return "<div class=""col"" id=""c1"">$(Render-Compare)</div>" }
    if ($script:Cfg.BView -eq 'guide') { return "<div class=""col"" id=""c1"">$(Render-Guide)</div>" }
    if ($script:Cfg.BView -eq 'atlas') { return (Render-Atlas) }
    $g = $script:Guide
    if (-not $script:Cfg.Target -or -not $g) {
        return '<div class="col"><div class="hero"><b>따라할 빌드를 골라 주세요</b>위 목록에는 게임 빌드 플래너 파일, [+ 빌드 추가]로 넣은 POB 빌드,<br>목표빌드 폴더의 가이드 메모가 함께 나와요.</div></div>'
    }
    $err = ''; if ($g.Error) { $err = "<div class=""note"">$(Esc $g.Error)</div>" }
    if (-not $g.Stages.Count) { return "<div class=""col"">$err<div class=""hero""><b>표시할 단계가 없어요</b></div></div>" }

    $lv = Get-CurLevel
    $si = Select-Stage $g $lv
    $v = Get-StageView $g $si
    $prev = $null; if ($si -gt 0) { $prev = Get-StageView $g ($si - 1) }
    $p = $v.Pob
    if ($script:Cfg.BView -eq 'tree') { return (Render-Tree $p $prev $v) }
    if ($script:Cfg.BView -eq 'asc') { return (Render-Asc $g $si) }
    $note = $err
    if ($v.From) { $note += "<div class=""note"">이 단계는 파일 내용이 비어 있어서 <b>$(Esc $v.From)</b> 단계 구성을 대신 보여줘요. 세부 변경은 가이드 원문을 확인하세요.</div>" }

    # ---- 1단: 스킬
    $c1 = ''
    if ($p -and $p.Skills.Count) {
        $prevNames = @(); if ($prev -and $prev.Pob -and $prev.Pob -ne $p) { $prevNames = @($prev.Pob.Skills | ForEach-Object { $_.Active }) }
        $curNames = @($p.Skills | ForEach-Object { $_.Active })
        $rows = ''
        foreach ($s in $p.Skills) {
            $tag = ''; if ($prevNames.Count -and $prevNames -notcontains $s.Active) { $tag = '<span class="tag new">새로 추가</span>' }
            $sup = ($s.Supports | ForEach-Object { "<span class=""sock""$(Get-GemTip $_)>$(Gem-Html $_ 'gs')<span class=""gn"">$(Esc $_)</span></span>" }) -join ''
            if ($sup) { $sup = "<div class=""gbar""><span class=""sock mn""$(Get-GemTip $s.Active)>$(Gem-Html $s.Active 'gm')</span>$sup</div>" } else { $sup = '<div class="sub gno">서포트 없음</div>' }
            $rows += "<div class=""sk""><div class=""an""$(Get-GemTip $s.Active)>$(Gem-Html $s.Active 'gi')$(Esc $s.Active)$tag</div>$sup</div>"
        }
        foreach ($pn in $prevNames) { if ($curNames -notcontains $pn) { $rows += "<div class=""sk gone""><div class=""an"">$(Gem-Html $pn 'gi')$(Esc $pn)<span class=""tag gone"">이번 단계에서 뺌</span></div></div>" } }
        $c1 += Card '스킬 · 서포트' "$($p.Skills.Count)개" $rows
    } else { $c1 += Card '스킬 · 서포트' '' '<div class="empty">이 단계에는 스킬 정보가 없어요.</div>' }

    # ---- 2단: 장비
    $c2 = Render-GearDirCard $g $v
    if (Get-GearGuide $g) { $c2 += Card '장비' '지금 낄 템과 볼 옵션' (Render-GearGuide $g $v) }
    elseif ($v.Items.Count) {
        $prevBy = @{}; if ($prev) { foreach ($it in $prev.Items) { $prevBy[$it.Slot] = $it.Item.Name } }
        $sorted = @($v.Items | Where-Object { $_.Slot -notmatch '^(Flask|Charm)' } | Sort-Object { $ix = [array]::IndexOf($SlotOrder, $_.Slot); if ($ix -lt 0) { 99 } else { $ix } })
        $cells = ''
        foreach ($it in $sorted) {
            $x = $it.Item
            $lbl = $it.Slot; if ($SlotKoShort.ContainsKey($it.Slot)) { $lbl = $SlotKoShort[$it.Slot] }
            $chg = ''; if ($prevBy.Count -and $prevBy.ContainsKey($it.Slot) -and $prevBy[$it.Slot] -ne $x.Name -and -not $v.ItemFrom) { $chg = '<span class="tag chg">교체</span>' }
            $mods = @($x.Mods | Where-Object { $_.Tag -notin 'enchant', 'rune' } | Select-Object -First 5 | ForEach-Object { $ko = Tr-GearMod $_.Text; "<span title=""$(Esc $_.Text)"">$(Esc $ko)</span>" }) -join '<br>'
            $bs = ''; if ($x.Base) { $bs = "<div class=""bs"">$(Esc (Tr $x.Base))</div>" }
            $md = ''; if ($mods) { $md = "<div class=""md"">$mods</div>" }
            $nm = Tr-ItemName $x; if (-not $nm) { $nm = '(이름 없음)' }
            if ($x.Rarity -eq 'RARE' -and $x.Base -and $nm -eq (Tr $x.Base)) { $bs = '' }
            # 빌드 파일에 시작 템 이름만 적혀 있으면 지금 레벨에 낄 수 있는 같은 종류를 알려줌
            if ($x.Rarity -ne 'UNIQUE') { $k = Get-ItemKind ([string]$x.Name); if ($k) { $gl = Get-GearLevel $v.Stage; $f = Find-Base $k[0] $k[1] $gl; if ($f -and $f.Now -and $f.Now[3] -ge 15 -and $f.Now[0] -ne $nm) { $md += "<div class=""sub"">Lv $gl 같은 종류: $(Esc $f.Now[0])</div>" } } }
            $cells += "<div class=""slot""><div class=""in $($x.Rarity)""><div class=""sl"">$lbl$chg</div><div class=""nm"">$(Esc $nm)</div>$bs$md</div></div>"
        }
        $right = "$($sorted.Count)칸"; if ($v.ItemFrom) { $right = "$(Esc $v.ItemFrom) 단계 장비 유지" }
        $c2 += Card '장비' $right "<div class=""gear"">$cells</div>"
    } else { $c2 += Card '장비' '' '<div class="empty">이 단계에는 장비 정보가 없어요.</div>' }

    try { $c2 += Render-JewelCard $g $p $prev } catch {}

    # ---- 3단: 지금 할 일 · 패시브 · 메모
    $c3 = ''
    $st = $v.Stage
    $head = "<div style=""font-size:18px;font-weight:bold;color:#fff"">$(Esc $st.Title)</div>"
    if ($st.Range) { $head += "<span class=""pill"">Lv $($st.Range[0])~$($st.Range[1])</span>" }
    if ($si + 1 -lt $g.Stages.Count) {
        $nx = $g.Stages[$si + 1]; $left = ''
        if ($nx.Range -and $lv) { $gap = $nx.Range[0] - $lv; if ($gap -gt 0) { $left = " · <b>$($gap)레벨</b> 남음" } else { $left = ' · <b class="mid">지금 넘어가도 돼요</b>' } }
        $at = ''; if ($nx.Range) { $at = "Lv $($nx.Range[0])에 " }
        $head += "<div class=""sub"" style=""margin-top:6px"">다음: $at$(Esc $nx.Title)$left</div>"
    } else { $head += '<div class="sub" style="margin-top:6px">마지막 단계예요.</div>' }
    if ($g.Intro.Count) { $head += "<div class=""sub"" style=""margin-top:6px"">$(Esc ($g.Intro -join ' '))</div>" }
    if ($g.Link) { $head += "<div style=""margin-top:8px""><a class=""btn"" href=""$(Esc $g.Link)"">가이드 원문 열기 ↗</a></div>" }
    $c3 += Card '지금 단계' "$($si + 1) / $($g.Stages.Count)" $head
    $c3 += Render-AscCard $g $si
    if ($st.Lines -and $st.Lines.Count) { $c3 += Card '가이드 메모' '' "<div class=""guide"">$(Render-GuideLines $st.Lines)</div>" }

    if ($p -and -not $p.Nodes.Count -and $p.PSObject.Properties['PlannerPassives'] -and $p.PlannerPassives) {
        $c3 += Card '패시브' "$($p.PlannerPassives)포인트" '<div class="sub" style="line-height:1.7">게임 안 패시브 트리 → [빌드 플래너]에서 이 빌드를 불러오면 찍을 위치가 표시돼요.</div>'
    } elseif ($p -and $p.Nodes.Count) {
        $tn = Get-TreeNodes $p.TreeVersion
        if (-not $tn) { $c3 += Card '패시브' "$($p.Nodes.Count)포인트" '<div class="empty">이 트리 버전 데이터가 POB에 없어요. POB를 업데이트하면 노드 이름이 보여요.</div>' }
        else {
            $prevIds = @{}; if ($prev -and $prev.Pob -and $prev.Pob -ne $p) { foreach ($n in $prev.Pob.Nodes) { $prevIds[$n] = 1 } }
            $infos = @($p.Nodes | ForEach-Object { Get-NodeInfo $tn $_ } | Where-Object { $_ -and $_.Kind -ne 'small' } | Sort-Object { @{ key = 0; asc = 1; not = 2 }[$_.Kind] }, Name)
            $chips = ''
            foreach ($n in $infos) {
                $c = 'chip'; if ($n.Kind -eq 'key') { $c += ' key' } elseif ($n.Kind -eq 'asc') { $c += ' asc' }
                if ($prevIds.Count -and -not $prevIds.ContainsKey($n.Id)) { $c += ' nw' }
                $tip = (@($n.Stats -split ' / ' | ForEach-Object { Tr-Mod $_ }) -join ' / ')
                $chips += "<span class=""$c"" title=""$(Esc $tip)"">$(Esc (Tr-Node $n.Id $n.Name))</span>"
            }
            $legend = '<div class="sub" style="margin-top:8px"><span class="chip key">키스톤</span><span class="chip asc">전직</span><span class="chip nw">이번 단계 새로 찍기</span> · 마우스를 올리면 효과가 보여요</div>'
            $c3 += Card '패시브 주요 노드' "$($p.Nodes.Count)포인트" "<div class=""nodes"">$chips</div>$legend"
        }
    }
    if ($g.Notes) { $c3 += Card 'POB 작성자 메모' '' "<div class=""notes"">$(Esc $g.Notes)</div>" }

    "<div class=""col"" id=""c1"">$note$c1</div><div class=""col w2"" id=""c2"">$c2</div><div class=""col"" id=""c3"">$c3</div>"
}

# ---------------------------------------------------------------- 패시브 트리 (POB 트리 데이터 위치 계산 → 캔버스로 그림)
$script:TreeLayout = @{}
function Get-TreeLayout([string]$ver) {
    $j = Get-TreeJson $ver; if (-not $j) { return $null }; $dir = [string]$j['ver']
    if ($script:TreeLayout.ContainsKey($dir)) { return $script:TreeLayout[$dir] }
    $groups = $j['groups']; $nodes = $j['nodes']; $cst = $j['constants']
    $radii = @($cst['orbitRadii']); $per = @($cst['skillsPerOrbit']); $angles = $cst['orbitAnglesByOrbit']
    $pos = @{}; $sbN = New-Object Text.StringBuilder; $idx = @{}; $i = 0; $names = New-Object Text.StringBuilder; $starts = @(); $byName = @{}
    $inv = [Globalization.CultureInfo]::InvariantCulture
    foreach ($id in $nodes.Keys) {
        $n = $nodes[$id]
        if ($n['ascendancyName'] -or $null -eq $n['group'] -or $n['isProxy'] -or $n['isOnlyImage']) { continue }
        $gi = [int]$n['group'] - 1; if ($gi -lt 0 -or $gi -ge $groups.Count -or -not $groups[$gi]) { continue }   # 그룹 번호는 1부터 시작
        $gr = $groups[$gi]; $o = [int]$n['orbit']; $oi = [int]$n['orbitIndex']
        $r = [double]$radii[$o]
        $a = 0.0
        if ($angles -and $o -lt $angles.Count -and $oi -lt @($angles[$o]).Count) { $a = [double]@($angles[$o])[$oi] } else { $a = 2 * [Math]::PI * $oi / [Math]::Max(1, [int]$per[$o]) }
        $x = [double]$gr['x'] + $r * [Math]::Sin($a); $y = [double]$gr['y'] - $r * [Math]::Cos($a)
        $tp = 0
        if ($n['isKeystone']) { $tp = 2 } elseif ($n['isNotable']) { $tp = 1 } elseif ($n['isJewelSocket']) { $tp = 3 } elseif ($n['classesStart'] -or $n['classStartIndex'] -ne $null) { $tp = 4 }
        if ($n['classesStart']) { $starts += [pscustomobject]@{ Id = [string]$id; Classes = @($n['classesStart']); X = $x; Y = $y } }
        $nmEn = [string]$n['name']; if ($nmEn -and ($tp -eq 1 -or $tp -eq 2) -and -not $byName.ContainsKey($nmEn)) { $byName[$nmEn] = [string]$id }
        if ($i) { [void]$sbN.Append(',') }
        [void]$sbN.Append('[' + $id + ',' + [Math]::Round($x).ToString($inv) + ',' + [Math]::Round($y).ToString($inv) + ',' + $tp + ']')
        $idx[[string]$id] = $i; $i++
        if ($tp -eq 1 -or $tp -eq 2) {
            $nm = Tr-Node ([string]$id) ([string]$n['name'])
            [void]$names.Append('"' + $id + '":"' + ($nm -replace '\\', '' -replace '"', "'") + '",')
        }
    }
    $sbE = New-Object Text.StringBuilder; $seen = @{}; $e = 0
    foreach ($id in $nodes.Keys) {
        if (-not $idx.ContainsKey([string]$id)) { continue }
        foreach ($c in @($nodes[$id]['connections'])) {
            if (-not $c) { continue }
            $to = [string]$c['id']; if (-not $idx.ContainsKey($to)) { continue }
            $a1 = $idx[[string]$id]; $b1 = $idx[$to]
            $k = if ($a1 -lt $b1) { "$a1-$b1" } else { "$b1-$a1" }
            if ($seen.ContainsKey($k)) { continue }; $seen[$k] = 1
            if ($e) { [void]$sbE.Append(',') }; [void]$sbE.Append("[$a1,$b1]"); $e++
        }
    }
    $js = 'var TN=[' + $sbN.ToString() + '];var TE=[' + $sbE.ToString() + '];var TNM={' + $names.ToString().TrimEnd(',') + '};'
    $classes = @(foreach ($c in @($j['classes'])) { [pscustomobject]@{ Name = [string]$c['name']; Asc = @(@($c['ascendancies']) | ForEach-Object { [string]$_['name'] }) } })
    $res = @{ Js = $js; Nodes = $nodes; Dir = $dir; Starts = $starts; Classes = $classes; ByName = $byName }
    $script:TreeLayout[$dir] = $res
    $res
}

# 트리 부가 정보: 시작 노드·직업, 주얼, 연결 없이 찍은 노드, 목걸이 부여, 무기 세트, 속성 선택
$ClassKoFallback = @{ Warrior = '워리어'; Ranger = '레인저'; Huntress = '헌트리스'; Mercenary = '머서너리'; Druid = '드루이드'; Witch = '위치'; Sorceress = '소서리스'; Monk = '몽크'; Duelist = '듀얼리스트'; Shadow = '쉐도우'; Marauder = '머라우더'; Templar = '템플러' }
function Get-TreeExtras($p, $lay, $alloc) {
    $nodes = $lay.Nodes
    $al = @{}; foreach ($x in $alloc) { $al[[string]$x] = 1 }
    $an = @(); foreach ($nm in @($p.Anoints)) { if ($lay.ByName.ContainsKey($nm)) { $id = $lay.ByName[$nm]; $an += $id; $al[$id] = 1 } }
    $isStart = @{}; foreach ($s in $lay.Starts) { $isStart[$s.Id] = $s }
    # 연결 (양쪽 방향)
    $adj = @{}
    foreach ($id in @($al.Keys + $isStart.Keys)) {
        if (-not $nodes.ContainsKey($id)) { continue }
        foreach ($c in @($nodes[$id]['connections'])) {
            if (-not $c) { continue }; $to = [string]$c['id']
            if (-not ($al.ContainsKey($to) -or $isStart.ContainsKey($to))) { continue }
            if (-not $adj.ContainsKey($id)) { $adj[$id] = New-Object Collections.ArrayList }; [void]$adj[$id].Add($to)
            if (-not $adj.ContainsKey($to)) { $adj[$to] = New-Object Collections.ArrayList }; [void]$adj[$to].Add($id)
        }
    }
    $startId = $null
    foreach ($s in $lay.Starts) { if ($al.ContainsKey($s.Id)) { $startId = $s.Id; break } }
    if (-not $startId) { foreach ($s in $lay.Starts) { if ($adj.ContainsKey($s.Id) -and @($adj[$s.Id] | Where-Object { $al.ContainsKey($_) }).Count) { $startId = $s.Id; break } } }
    # 직업 · 전직
    $ascEn = ''
    $ac = @($alloc | ForEach-Object { [string]$nodes[[string]$_]['ascendancyName'] } | Where-Object { $_ } | Group-Object | Sort-Object Count -Descending)
    if ($ac.Count) { $ascEn = $ac[0].Name }
    $clsEn = [string]$p.Class
    if (-not $ascEn -and $p.Ascend) {
        $ascEn = [string]$p.Ascend
        if ($ascEn -match '^([A-Za-z]+?)(\d)$') { $c = @($lay.Classes | Where-Object { $_.Name -eq $Matches[1] }); $k = [int]$Matches[2]; if ($c.Count -and $c[0].Asc.Count -ge $k) { $clsEn = $c[0].Name; $ascEn = $c[0].Asc[$k - 1] } }
    }
    $aid = Find-AscId $ascEn; if ($aid -and -not $clsEn) { $clsEn = $aid -replace '\d.*$', ''; $clsEn = $clsEn.Substring(0, 1).ToUpper() + $clsEn.Substring(1) }
    if (-not $clsEn -and $ascEn) { $c = @($lay.Classes | Where-Object { $_.Asc -contains $ascEn }); if ($c.Count) { $clsEn = $c[0].Name } }
    if (-not $clsEn -and $startId) {
        $cands = @($isStart[$startId].Classes); $known = @($cands | Where-Object { ($lay.Classes | ForEach-Object { $_.Name }) -contains $_ }); $unknown = @($cands | Where-Object { ($lay.Classes | ForEach-Object { $_.Name }) -notcontains $_ })
        if ($ascEn -and $unknown.Count) { $clsEn = $unknown[0] } elseif ($known.Count) { $clsEn = $known[0] } elseif ($cands.Count) { $clsEn = $cands[0] }
    }
    $clsKo = ''; if ($clsEn) { $clsKo = Tr $clsEn; if ($clsKo -eq $clsEn -and $ClassKoFallback.ContainsKey($clsEn)) { $clsKo = $ClassKoFallback[$clsEn] } }
    $ascKo = ''; if ($ascEn) { $ascKo = Tr $ascEn; if ($ascKo -eq $ascEn -and $ascEn -match '-') { $ascKo = (($ascEn -split '-') | ForEach-Object { if ($_.Length) { $_.Substring(0, 1).ToUpper() + $_.Substring(1) } }) -join ' ' } }
    if ($aid) { $ascKo = [string](Get-AscData)[$aid]['ko'] }
    # 연결 없이 찍은 노드
    $disc = @()
    if ($startId) {
        $seen = @{ $startId = 1 }; $q = New-Object Collections.Queue; $q.Enqueue($startId)
        while ($q.Count) { $c = $q.Dequeue(); if ($adj.ContainsKey($c)) { foreach ($to in $adj[$c]) { if (-not $seen.ContainsKey($to) -and $al.ContainsKey($to)) { $seen[$to] = 1; $q.Enqueue($to) } } } }
        $disc = @($al.Keys | Where-Object { -not $seen.ContainsKey($_) -and $nodes.ContainsKey($_) -and -not $nodes[$_]['ascendancyName'] -and $an -notcontains $_ })
    }
    # 주얼
    $tj = New-Object Text.StringBuilder; $fromNothing = @()
    foreach ($sid in @($p.Sockets.Keys)) {
        $jw = $p.Sockets[$sid]; if (-not $jw) { continue }
        $mods = @($jw.Mods | ForEach-Object { $tt = [string]$_.Text; if ($tt -match 'Passives in Radius of (.+?) can be Allocated') { $fromNothing += $Matches[1] }; Tr-Mod $tt }) -join '<br>'
        $nm = $jw.Name; if (-not $nm) { $nm = $jw.Base }; $nm = Tr $nm; $bs = ''; if ($jw.Base -and $jw.Name) { $bs = Tr $jw.Base }
        [void]$tj.Append('"' + $sid + '":["' + (($nm -replace '"', "'") -replace '\\', '') + '","' + $jw.Rarity + '","' + (($bs -replace '"', "'") -replace '\\', '') + '","' + (($mods -replace '"', "'") -replace '[\r\n]+', ' ' -replace '\\', '') + '"],')
    }
    $attr = New-Object Text.StringBuilder; foreach ($k in @($p.Attr.Keys)) { [void]$attr.Append('"' + $k + '":"' + $p.Attr[$k].Substring(0, 1) + '",') }
    $tc = 'null'
    if ($lay.Starts.Count) {
        $cx = ($lay.Starts | Measure-Object X -Average).Average; $cy = ($lay.Starts | Measure-Object Y -Average).Average
        $tc = '{x:' + [Math]::Round($cx) + ',y:' + [Math]::Round($cy) + ',a:"' + ($ascKo -replace '"', '') + '",c:"' + ($clsKo -replace '"', '') + '"}'
    }
    $js = 'var TSI=' + $(if ($startId) { $startId } else { 0 }) + ';var TC=' + $tc + ';var TD=[' + ($disc -join ',') + '];var TAN=[' + ($an -join ',') + '];var TW1=[' + (@($p.WS1) -join ',') + '];var TW2=[' + (@($p.WS2) -join ',') + '];var TW3=[' + (@($p.WS3 | Where-Object { $_ }) -join ',') + '];var TJ={' + $tj.ToString().TrimEnd(',') + '};var TAT={' + $attr.ToString().TrimEnd(',') + '};var TSN="' + ($clsKo -replace '"', '') + '";'
    $lg = ''
    if ($tj.Length) { $lg += ' <span class="dot jw"></span>주얼' }
    if ($disc.Count) { $lg += " <span class=""dot dc""></span>연결 없이 찍은 노드 $($disc.Count)개" }
    if ($an.Count) { $lg += ' <span class="dot an"></span>목걸이 부여' }
    if (@($p.WS1).Count -or @($p.WS2).Count -or @($p.WS3 | Where-Object { $_ }).Count) { $lg += ' <span class="dot w1"></span>무기 세트 I <span class="dot w2"></span>무기 세트 II'; if (@($p.WS3 | Where-Object { $_ }).Count) { $lg += ' <span class="dot w3"></span>무기 세트 III' } }
    if ($p.Attr.Count) { $lg += ' · 속성 노드: <span style="color:#ff8a80">힘</span>/<span style="color:#7fdc8a">민첩</span>/<span style="color:#86a8ff">지능</span>' }
    $nt = ''
    [void](Get-AscData); $gone = @($p.Nodes | ForEach-Object { [string]$_ } | Where-Object { -not $nodes.ContainsKey($_) -and -not $script:AscIx.ContainsKey($_) })
    if ($gone.Count) {
        $gn = (@($gone | ForEach-Object { Tr-Node $_ '' } | Where-Object { $_ } | Group-Object | Sort-Object Name | ForEach-Object { if ($_.Count -gt 1) { "$($_.Name) ×$($_.Count)" } else { $_.Name } }) -join ', ')
        $nt += "<div class=""sub"" style=""margin-top:4px;color:#f0b25e"">이 그림에 없는 노드가 $($gone.Count)개 있어요 (나중 패치에서 생긴 노드일 수 있어요): $(Esc $gn). 정확한 위치는 게임 안 빌드 플래너에서 보세요.</div>"
    }
    if ($disc.Count) {
        $why = '주얼이나 목걸이 효과로 트리에 연결하지 않고 찍은 노드예요.'; if (-not $p.Sockets.Count -and -not $an.Count) { $why = '빌드 파일에 이어지는 길 없이 적힌 노드예요. 이어진 노드부터 찍으세요.' }; if ($gone.Count) { $why = '그림에 없는 새 노드 때문에 끊겨 보이거나, 주얼·목걸이 효과로 따로 찍은 노드예요.' }
        if ($fromNothing.Count) { $why = "<b>무에서(From Nothing)</b> 주얼 효과: <b>$(Esc (Tr-Node '' $fromNothing[0]))</b> 주변 노드는 연결 없이 찍을 수 있어요." }
        $nt += "<div class=""sub"" style=""margin-top:4px""><span style=""color:#4fd1c5"">●</span> $why</div>"
    }
    if ($an.Count) { $nt += "<div class=""sub"" style=""margin-top:2px""><span style=""color:#ff7ad9"">●</span> 목걸이 부여: " + (($p.Anoints | ForEach-Object { Esc (Tr $_) }) -join ', ') + '</div>' }
    if ($p.Missing) { $nt += "<div class=""sub"" style=""margin-top:2px"">플래너 파일의 노드 $($p.Missing)개는 지금 트리 데이터에 없어서 빠졌어요 (1.0에서 바뀐 노드일 수 있어요).</div>" }
    [pscustomobject]@{ Js = $js; Legend = $lg; Notes = $nt; StartId = $startId; Disc = $disc; Class = $clsKo; Ascend = $ascKo }
}

function Render-Tree($p, $prev, $v) {
    $lay = $null; if ($p) { $lay = Get-TreeLayout $p.TreeVersion }
    if (-not $p -or -not $p.Nodes.Count) {
        return '<div class="col"><div class="hero"><b>이 단계에는 패시브 정보가 없어요</b>POB 빌드나 패시브가 들어 있는 빌드 플래너 파일이면 트리가 보여요.</div></div>'
    }
    if (-not $lay) {
        return "<div class=""col""><div class=""hero""><b>패시브 트리 데이터가 없어요</b>POB(Path of Building PoE2)를 실행해서 업데이트하면 트리 데이터($(Esc $p.TreeVersion))가 받아져요.</div></div>"
    }
    $nodes = $lay.Nodes
    $alloc = @($p.Nodes | Where-Object { $nodes.ContainsKey([string]$_) })
    $prevSet = @{}; if ($prev -and $prev.Pob -and $prev.Pob -ne $p) { foreach ($n in $prev.Pob.Nodes) { $prevSet[[string]$n] = 1 } }
    $new = @(); if ($prevSet.Count) { $new = @($alloc | Where-Object { -not $prevSet.ContainsKey([string]$_) -and -not $nodes[[string]$_]['ascendancyName'] }) }
    # 찍은 노드 정보(한글 이름·효과)
    $info = New-Object Text.StringBuilder
    $asc = @()
    foreach ($id in $alloc) {
        $n = $nodes[[string]$id]
        $nm = Tr-Node ([string]$id) ([string]$n['name'])
        $st = (@($n['stats']) | Where-Object { $_ } | ForEach-Object { Tr-Mod ([string]$_) }) -join '<br>'
        if ($n['ascendancyName']) { if ($n['isNotable']) { $asc += $nm }; continue }
        [void]$info.Append('"' + $id + '":["' + ($nm -replace '\\', '' -replace '"', "'") + '","' + (($st -replace '"', "'") -replace '[\r\n]+', ' ') + '"],')
    }
    $plan = Get-AscPlan $script:Guide; $ascNow = @()
    if ($plan -and $plan.Phases.Count) { $sx = $plan.Pos[[array]::IndexOf(@($script:Guide.Stages), $v.Stage)]; $ad = (Get-AscData)[$plan.Id]; foreach ($as in $plan.Phases[(Get-AscPhaseIndex $plan $sx)].Steps) { if ($as.At -le $sx) { foreach ($x in @($as.Nodes) + @($as.Free)) { $ascNow += "$($as.No)차 $(Get-AscNodeName $ad $x)" } } } }
    if ($ascNow.Count) { $asc = $ascNow }
    $tx = Get-TreeExtras $p $lay $alloc
    $data = $lay.Js + 'var TA=[' + (($alloc | ForEach-Object { $_ }) -join ',') + '];var TW=[' + ($new -join ',') + '];var TI={' + $info.ToString().TrimEnd(',') + '};var TV="' + (Esc $script:Cfg.TreeView) + '";var TAS=' + $script:AscTips + ';' + $tx.Js
    $mainCount = @($alloc | Where-Object { -not $nodes[[string]$_]['ascendancyName'] }).Count
    $ascHtml = ''; if ($asc.Count) { $ascHtml = '<div class="tl2"><b>전직</b> ' + (($asc | ForEach-Object { "<span class=""chip asc"">$(Esc $_)</span>" }) -join '') + ' <a class="btn" href="javascript:go(''app://bview/asc'')">전직 트리 보기</a></div>' }
    $ascOv = ''; $script:AscTips = '[]'
    if ($plan -and $plan.Phases.Count) {
        $six = [array]::IndexOf(@($script:Guide.Stages), $v.Stage); $sh = Get-AscShown $plan $six; $sx = $plan.Pos[$six]; $ad = (Get-AscData)[$plan.Id]
        $ascOv = Render-AscSvg $ad $plan.Phases[$sh] $sx -Full
        $ascHtml = "<div class=""tasc""><b class=""h"">전직 순서 · $(Esc $plan.Ko)</b>"
        for ($i = 0; $i -lt $plan.Phases.Count; $i++) {
            $f = $plan.Phases[$i]
            if ($plan.Phases.Count -gt 1) { $t = [string]$script:Guide.Stages[$plan.Ord[$f.From]].Title; if ($i -eq 0) { $t = "처음 전직 ($t 부터)" } else { $t = "다시 찍기 ($t)" }; $ascHtml += "<a class=""tph$(if ($i -eq $sh) { ' on' })"" href=""javascript:go('app://ascph/$i')"">$(Esc $t)$(if ($i -eq $sh) { ' · 그림에 표시 중' } else { ' · 눌러서 그림으로 보기' })</a>" }
            foreach ($as in $f.Steps) {
                $nm = (@($as.Nodes) | ForEach-Object { $pk = Get-AscPick $_; (Esc (Get-AscNodeName $ad $_)) + $(if ($pk) { " <span class=""pk"">$($pk)번</span>" }) }) -join ' → '; if ($as.Free.Count) { $nm += ' → ' + ((@($as.Free) | ForEach-Object { Esc (Get-AscNodeName $ad $_) }) -join ', ') + ' <span class="sub">(포인트 없이)</span>' }
                $ascHtml += "<div class=""ts$(if ($as.At -gt $sx) { ' later' })""><b>$($as.No)차</b>$nm</div>"
            }
        }
        $ascHtml += '<a class="btn" style="margin:6px 4px 0 0" href="#" onclick="fitAsc();return false">전직 그림 크게</a><a class="btn" style="margin:6px 0 0" href="javascript:go(''app://bview/asc'')">효과 자세히</a></div>'
    }
    $newTxt = ''; if ($prevSet.Count) { $newTxt = " · <span style=""color:#9aa6ff"">이번 단계 새로 $($new.Count)개</span>" }
    @"
<div class="col" id="treecol" style="padding:0;overflow:hidden;position:relative">
<canvas id="cv" style="display:block;background:#0b0e13;border-radius:10px;cursor:grab"></canvas>$ascOv
<div class="tov" id="tovb">
 <div style="font-weight:bold;color:#fff;font-size:15px">$(Esc $v.Stage.Title) · 패시브 $($mainCount)포인트$newTxt</div>
 <div class="lg"><span class="dot a"></span>찍은 노드 <span class="dot w"></span>이번 단계 새로 찍기 <span class="dot k"></span>키스톤 <span class="dot n"></span>주요 노드 <span class="dot st"></span>시작 위치$($tx.Legend)</div>
 $ascHtml$($tx.Notes)
 <div style="margin-top:6px"><a class="btn" href="#" onclick="zoomBy(1.4);return false">확대 +</a><a class="btn" href="#" onclick="zoomBy(1/1.4);return false">축소 −</a><a class="btn" href="#" onclick="fitAlloc();return false">내 노드에 맞춤</a><a class="btn" href="#" onclick="fitAll();return false">전체 보기</a></div>
 <div class="sub" style="margin-top:4px">마우스 휠: 확대·축소 · 드래그: 이동 · 노드에 마우스를 올리면 효과가 보여요</div>
</div>
<div id="tip" class="ttip"></div>
</div>
<script>$data
$TreeJs
</script>
"@
}

$TreeJs = @'
var cv,ctx,W,H,sc=0.05,ox=0,oy=0,A={},NW={},drag=null,hov=-1,saveT=null;
var D={},AN={},W1={},W2={},W3={},AO=null;
function fitAsc(){if(!TC)return;var p=document.getElementById("tovb"),l=(p&&W>p.offsetWidth+460)?p.offsetWidth+20:0;sc=Math.min((W-l)/2900,H/2900);ox=l+(W-l)/2-TC.x*sc;oy=H/2-TC.y*sc;draw();saveView()}
function placeAsc(){if(!AO||!TC)return;var z=3000*sc,e=document.getElementById("ascnm"),e2=document.getElementById("ascnm2"),fs=Math.round(Math.min(330,Math.max(104,13/sc)));AO.style.left=Math.round(TC.x*sc+ox-z/2)+"px";AO.style.top=Math.round(TC.y*sc+oy-z/2)+"px";AO.style.width=AO.style.height=Math.round(z)+"px";if(e){e.style.fontSize=e2.style.fontSize=fs+"px"}}
function nodeColor(n,id,jw){if(NW[id])return '#f0b25e';if(D[id])return '#4fd1c5';if(AN[id])return '#ff7ad9';if(n[3]==3){if(!jw)return '#3a4a55';if(jw[1]=='UNIQUE')return '#e0873a';if(jw[1]=='RARE')return '#e8d36a';if(jw[1]=='MAGIC')return '#7fa2ff';return '#d9cfbf'}if(id==TSI)return '#7fd7ff';var at=TAT[id];if(at=='s')return '#e06c62';if(at=='d')return '#62c46f';if(at=='i')return '#6f93f2';if(n[3]==2)return '#ffb347';if(n[3]==1)return '#ffd27a';return '#e2bd63'}
function initTree(){cv=document.getElementById('cv');if(!cv)return;AO=document.getElementById('ascov');ctx=cv.getContext('2d');for(var i=0;i<TA.length;i++)A[TA[i]]=1;for(i=0;i<TW.length;i++)NW[TW[i]]=1;
 for(i=0;i<TD.length;i++)D[TD[i]]=1;for(i=0;i<TAN.length;i++){AN[TAN[i]]=1;A[TAN[i]]=1}for(i=0;i<TW1.length;i++)W1[TW1[i]]=1;for(i=0;i<TW2.length;i++)W2[TW2[i]]=1;for(i=0;i<TW3.length;i++)W3[TW3[i]]=1;if(TSI)A[TSI]=1;
 sizeTree();var ok=false;if(TV){var p=TV.split(',');if(p.length==3){ox=+p[0];oy=+p[1];sc=+p[2];ok=sc>0}}if(!ok)fitAlloc();else draw();
 cv.onmousedown=function(e){e=e||window.event;drag={x:e.clientX,y:e.clientY,ox:ox,oy:oy};cv.style.cursor='grabbing';return false};
 document.onmousemove=function(e){e=e||window.event;if(drag){ox=drag.ox+(e.clientX-drag.x);oy=drag.oy+(e.clientY-drag.y);draw();return false}hover(e)};
 document.onmouseup=function(){if(drag){drag=null;cv.style.cursor='grab';saveView()}};
 cv.onmousewheel=function(e){e=e||window.event;var r=cv.getBoundingClientRect();zoomAt(e.clientX-r.left,e.clientY-r.top,e.wheelDelta>0?1.2:1/1.2);if(e.preventDefault)e.preventDefault();e.returnValue=false;return false};
 window.onresize=function(){layout();sizeTree();draw()};}
function sizeTree(){var m=document.getElementById('main'),c=document.getElementById('treecol');W=Math.max(300,c.clientWidth);H=Math.max(300,m.clientHeight-16);c.style.height=H+'px';cv.width=W;cv.height=H}
function zoomAt(px,py,f){var ns=Math.max(0.008,Math.min(1.2,sc*f));ox=px-(px-ox)*ns/sc;oy=py-(py-oy)*ns/sc;sc=ns;draw();saveView()}
function zoomBy(f){zoomAt(W/2,H/2,f)}
function fitBox(x0,y0,x1,y1){var w=Math.max(800,x1-x0),h=Math.max(800,y1-y0);sc=Math.min(W/w,H/h)*0.85;ox=W/2-(x0+x1)/2*sc;oy=H/2-(y0+y1)/2*sc;draw();saveView()}
function fitAll(){var x0=1e9,y0=1e9,x1=-1e9,y1=-1e9;for(var i=0;i<TN.length;i++){var n=TN[i];if(n[1]<x0)x0=n[1];if(n[1]>x1)x1=n[1];if(n[2]<y0)y0=n[2];if(n[2]>y1)y1=n[2]}fitBox(x0,y0,x1,y1)}
function fitAlloc(){var x0=1e9,y0=1e9,x1=-1e9,y1=-1e9,c=0;if(TC){x0=x1=TC.x;y0=y1=TC.y;if(AO)y0-=1300}for(var i=0;i<TN.length;i++){var n=TN[i];if(!A[n[0]])continue;c++;if(n[1]<x0)x0=n[1];if(n[1]>x1)x1=n[1];if(n[2]<y0)y0=n[2];if(n[2]>y1)y1=n[2]}if(!c){fitAll();return}fitBox(x0,y0,x1,y1)}
function saveView(){if(saveT)clearTimeout(saveT);saveT=setTimeout(function(){go('app://treeview/'+Math.round(ox)+','+Math.round(oy)+','+sc.toFixed(5))},600)}
function draw(){if(!ctx)return;ctx.setTransform(1,0,0,1,0,0);ctx.clearRect(0,0,W,H);ctx.fillStyle='#0b0e13';ctx.fillRect(0,0,W,H);
 var i,n,a,b,X=function(v){return v*sc+ox},Y=function(v){return v*sc+oy};
 ctx.lineWidth=Math.max(1,6*sc);ctx.strokeStyle='#232a36';ctx.beginPath();
 for(i=0;i<TE.length;i++){a=TN[TE[i][0]];b=TN[TE[i][1]];if(A[a[0]]&&A[b[0]])continue;ctx.moveTo(X(a[1]),Y(a[2]));ctx.lineTo(X(b[1]),Y(b[2]))}ctx.stroke();
 ctx.lineWidth=Math.max(2.5,14*sc);ctx.strokeStyle='#c9a24a';ctx.beginPath();
 for(i=0;i<TE.length;i++){a=TN[TE[i][0]];b=TN[TE[i][1]];if(!(A[a[0]]&&A[b[0]]))continue;ctx.moveTo(X(a[1]),Y(a[2]));ctx.lineTo(X(b[1]),Y(b[2]))}ctx.stroke();
 ctx.lineWidth=Math.max(2.5,14*sc);ctx.strokeStyle='#f0b25e';ctx.beginPath();
 for(i=0;i<TE.length;i++){a=TN[TE[i][0]];b=TN[TE[i][1]];if(!(A[a[0]]&&A[b[0]])||!(NW[a[0]]||NW[b[0]]))continue;ctx.moveTo(X(a[1]),Y(a[2]));ctx.lineTo(X(b[1]),Y(b[2]))}ctx.stroke();
 var R=[22,38,52,34,60];
 for(var pass=0;pass<2;pass++){for(i=0;i<TN.length;i++){n=TN[i];var al=A[n[0]]?1:0;if(al!=pass)continue;var x=X(n[1]),y=Y(n[2]);if(x<-60||y<-60||x>W+60||y>H+60)continue;
  var id=n[0],r=Math.max(n[3]==0?1.6:(n[3]==2?5:3.2),R[n[3]]*sc),jw=TJ[id];ctx.beginPath();
  if(n[3]==3){var q=r*1.25;ctx.moveTo(x,y-q);ctx.lineTo(x+q,y);ctx.lineTo(x,y+q);ctx.lineTo(x-q,y);ctx.closePath()}else{ctx.arc(x,y,r,0,6.2832)}
  if(al){ctx.fillStyle=nodeColor(n,id,jw)}
  else{ctx.fillStyle=n[3]==2?'#6b4f2a':(n[3]==1?'#5e5244':(n[3]==3?'#2f5d5a':(n[3]==4?'#5b4b7a':'#2c3442')))}
  ctx.fill();if(al&&(n[3]>=1||jw)){ctx.lineWidth=2;ctx.strokeStyle=(n[3]==3&&!jw)?'#9fb4c4':'#fff';ctx.stroke()}
  if(al&&(W1[id]||W2[id]||W3[id])){ctx.beginPath();ctx.arc(x,y,r+Math.max(2,5*sc)+1,0,6.2832);ctx.lineWidth=Math.max(1.5,6*sc);ctx.strokeStyle=W1[id]?'#ff9b5e':(W2[id]?'#5ec8ff':'#c792ff');ctx.stroke()}
  if(id==TSI){ctx.beginPath();ctx.arc(x,y,r+Math.max(5,14*sc),0,6.2832);ctx.lineWidth=Math.max(2,8*sc);ctx.strokeStyle='#7fd7ff';ctx.stroke()}
  if(i==hov){ctx.beginPath();ctx.arc(x,y,r+2,0,6.2832);ctx.lineWidth=2;ctx.strokeStyle='#ffffff';ctx.stroke()}}}
 if(AO){placeAsc()}else if(TC){var cx=X(TC.x),cy=Y(TC.y),fs=Math.max(13,Math.min(46,520*sc));ctx.textAlign='center';ctx.fillStyle='rgba(127,215,255,0.10)';ctx.beginPath();ctx.arc(cx,cy,Math.max(30,1150*sc),0,6.2832);ctx.fill();
  ctx.font='bold '+fs+'px "Malgun Gothic"';ctx.fillStyle='#e8f6ff';ctx.fillText(TC.a||TC.c||'',cx,cy+(TC.a&&TC.c?-fs*0.15:fs*0.35));
  if(TC.a&&TC.c){ctx.font=Math.round(fs*0.55)+'px "Malgun Gothic"';ctx.fillStyle='#9fc9e0';ctx.fillText(TC.c,cx,cy+fs*0.75)}}
 if(TSI){for(i=0;i<TN.length;i++){if(TN[i][0]!=TSI)continue;var sx=X(TN[i][1]),sy=Y(TN[i][2]);ctx.font='bold 13px "Malgun Gothic"';ctx.textAlign='center';ctx.lineWidth=4;ctx.strokeStyle='#0b0e13';var lab='시작'+(TSN?' · '+TSN:'');ctx.strokeText(lab,sx,sy+Math.max(22,80*sc));ctx.fillStyle='#7fd7ff';ctx.fillText(lab,sx,sy+Math.max(22,80*sc));break}}
 if(sc>0.034){ctx.font='bold '+(sc>0.12?'13px':'11px')+' "Malgun Gothic"';ctx.textAlign='center';for(i=0;i<TN.length;i++){n=TN[i];var j2=TJ[n[0]];if(!j2||!A[n[0]])continue;var jx=X(n[1]),jy=Y(n[2]);if(jx<0||jy<0||jx>W||jy>H)continue;ctx.lineWidth=3;ctx.strokeStyle='#0b0e13';ctx.strokeText(j2[0],jx,jy+Math.max(16,60*sc));ctx.fillStyle=j2[1]=='UNIQUE'?'#f0a060':'#f0e08a';ctx.fillText(j2[0],jx,jy+Math.max(16,60*sc))}}
 if(sc>0.034){ctx.font=(sc>0.12?'13px':'11px')+' "Malgun Gothic"';ctx.textAlign='center';
  for(i=0;i<TN.length;i++){n=TN[i];if(n[3]!=1&&n[3]!=2)continue;var al2=A[n[0]];if(!al2&&sc<0.09)continue;var x2=X(n[1]),y2=Y(n[2]);if(x2<0||y2<0||x2>W||y2>H)continue;var nm=TNM[n[0]];if(!nm)continue;
   ctx.fillStyle=al2?(NW[n[0]]?'#c7ccff':'#ffe3a3'):'#968a78';ctx.fillText(nm,x2,y2-Math.max(8,R[n[3]]*sc)-4)}}}
function hover(e){if(!cv)return;var r=cv.getBoundingClientRect(),mx=e.clientX-r.left,my=e.clientY-r.top,tip=document.getElementById('tip');
 if(mx<0||my<0||mx>W||my>H){if(hov!=-1){hov=-1;tip.style.display='none';draw()}return}
 if(AO&&TC){for(var q=0;q<TAS.length;q++){var w=TAS[q],ax=(TC.x+w[0])*sc+ox-mx,ay=(TC.y+w[1])*sc+oy-my,ar=Math.max(8,w[2]*sc);if(ax*ax+ay*ay<ar*ar){if(hov!=-1){hov=-1;draw()}tip.innerHTML=w[3];tip.style.display='block';tip.style.left=Math.min(mx+16,W-300)+'px';tip.style.top=Math.min(my+16,H-150)+'px';return}}}
 var best=-1,bd=14*14;for(var i=0;i<TN.length;i++){var n=TN[i],dx=n[1]*sc+ox-mx,dy=n[2]*sc+oy-my,d=dx*dx+dy*dy;if(d<bd){bd=d;best=i}}
 if(best!=hov){hov=best;draw()}
 if(best<0){tip.style.display='none';return}var id=TN[best][0],inf=TI[id],nm=inf?inf[0]:(TNM[id]||'일반 노드'),st=inf?inf[1]:'',jw=TJ[id],ex='';
 if(id==TSI){nm='시작 위치'+(TSN?' · '+TSN:'')}
 if(TN[best][3]==3){nm=jw?jw[0]:'주얼 슬롯';if(jw){st=(jw[2]?'<span style="color:#a09482">'+jw[2]+'</span><br>':'')+jw[3]}else if(A[id]){st='빈 주얼 슬롯'}}
 if(D[id])ex+='<div style="color:#4fd1c5;margin-top:3px">주얼·목걸이 효과로 연결 없이 찍은 노드</div>';if(AN[id])ex+='<div style="color:#ff7ad9;margin-top:3px">목걸이 부여로 찍힘</div>';
 if(W1[id])ex+='<div style="color:#ff9b5e;margin-top:3px">무기 세트 I 전용</div>';if(W2[id])ex+='<div style="color:#5ec8ff;margin-top:3px">무기 세트 II 전용</div>';if(W3[id])ex+='<div style="color:#c792ff;margin-top:3px">무기 세트 III 전용</div>';
 if(TAT[id])ex+='<div style="margin-top:3px">속성 선택: '+({s:'힘',d:'민첩',i:'지능'})[TAT[id]]+'</div>';
 tip.innerHTML='<b>'+nm+'</b>'+(A[id]?(NW[id]?' <span style="color:#9aa6ff">· 이번 단계 새로</span>':' <span style="color:#ffd27a">· 찍음</span>'):'')+(st?'<div style="margin-top:3px;color:#d9cfbf">'+st+'</div>':'')+ex;
 tip.style.display='block';tip.style.left=Math.min(mx+16,W-300)+'px';tip.style.top=Math.min(my+16,H-80)+'px'}
if(window.attachEvent){window.attachEvent('onload',initTree)}else{window.addEventListener('load',initTree)}
'@

# ---------------------------------------------------------------- 질문하기 (Claude Code로 질문, 게임 상황 자동 첨부)
$ClaudeExe = Join-Path $env:USERPROFILE '.local\bin\claude.exe'
if (-not (Test-Path -LiteralPath $ClaudeExe)) { $c = Get-Command claude -ErrorAction SilentlyContinue; if ($c) { $ClaudeExe = $c.Source } }
$ChatDir = Join-Path $PanelDir '채팅'
$ChatFile = Join-Path $ChatDir '채팅기록.json'
$script:Chat = New-Object Collections.ArrayList
$script:AskProc = $null; $script:AskOut = $null; $script:AskErr = $null; $script:AskStart = $null
try {
    if (Test-Path -LiteralPath $ChatFile) {
        $saved = Get-Content -LiteralPath $ChatFile -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($m in @($saved.Messages)) { [void]$script:Chat.Add([pscustomobject]@{ Role = $m.Role; Text = $m.Text; Time = $m.Time }) }
        $script:ChatSession = [string]$saved.Session; $script:ChatStarted = [bool]$saved.Started
    }
} catch {}
if (-not $script:ChatSession) { $script:ChatSession = [guid]::NewGuid().ToString(); $script:ChatStarted = $false }

function Save-Chat {
    try {
        if (-not (Test-Path -LiteralPath $ChatDir)) { New-Item -ItemType Directory -Path $ChatDir | Out-Null }
        $keep = @($script:Chat | Select-Object -Last 60)
        @{ Session = $script:ChatSession; Started = $script:ChatStarted; Messages = $keep } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $ChatFile -Encoding UTF8
    } catch {}
}

$ChatSystem = @'
너는 패스 오브 엑자일 2(PoE2) 게임 도우미야. 플레이어는 한국 카카오 서버에서 게임을 하면서 보조 모니터의 POEEUNE 패널로 짧게 질문해.
- 한국어로, 게임 한국어판 공식 용어를 써. 결론부터 말하고 보통 3~8줄로 짧게 답해. 게임하면서 읽는 거라 장황하면 안 돼.
- 질문 앞의 [게임 상황]은 패널이 게임 로그와 따라하는 빌드에서 자동으로 붙인 정보야. 그걸 근거로 구체적으로 답해.
- 1.0 버전은 2026년 12월 12일에 막 출시돼서 바뀐 내용이 많아. 확실하지 않은 수치나 사실은 추측하지 말고 모른다고 하거나 확인 방법을 알려줘. 필요하면 웹 검색을 써도 돼.
- 표나 긴 머리말 없이, 필요하면 "- " 목록과 **굵게** 정도만 써.
'@

function Get-GameContext {
    $L = New-Object Collections.ArrayList
    $lv = Get-CurLevel
    if ($script:Char.Name) { [void]$L.Add("캐릭터: $($script:Char.Name) ($($script:Char.Class)) Lv $lv") } elseif ($lv) { [void]$L.Add("캐릭터 레벨: $lv") }
    if ($script:Area) {
        $a = $script:Area; $act = ''; if ($a.Act) { $act = " · 액트 $($a.Act)" }
        [void]$L.Add("현재 지역: $($a.Name)$act · 몬스터 레벨 $($script:AreaLevel) · 이 지역에서 $(if ($script:AreaSince) { [int]((Get-Date) - $script:AreaSince).TotalMinutes } else { 0 })분")
    }
    $rs = Get-RunStart
    if ($rs -ge 0) { [void]$L.Add("캠페인 진행 시간: $(Fmt-Span ((Get-Date) - $script:Visits[$rs].Time)) · 이번 실행 사망 $(Get-Deaths)회") }
    $g = $script:Guide
    if ($script:Cfg.Target -and $g -and $g.Stages.Count) {
        $si = Select-Stage $g $lv; $v = Get-StageView $g $si; $st = $v.Stage
        $rng = ''; if ($st.Range) { $rng = " (Lv $($st.Range[0])~$($st.Range[1]))" }
        [void]$L.Add("따라하는 빌드: $($script:Cfg.Target) · 지금 단계 $($si + 1)/$($g.Stages.Count): $($st.Title)$rng")
        if ($si + 1 -lt $g.Stages.Count) { $nx = $g.Stages[$si + 1]; $at = ''; if ($nx.Range) { $at = " (Lv $($nx.Range[0])부터)" }; [void]$L.Add("다음 단계: $($nx.Title)$at") }
        $p = $v.Pob
        if ($p -and $p.Skills.Count) {
            [void]$L.Add('스킬 구성: ' + ((@($p.Skills) | ForEach-Object { $sup = ''; if ($_.Supports.Count) { $sup = ' [' + ($_.Supports -join ', ') + ']' }; "$($_.Active)$sup" }) -join ' / '))
        }
        if ($v.Items.Count) {
            $gear = @($v.Items | Where-Object { $_.Slot -notmatch '^(Flask|Charm)' } | ForEach-Object {
                $lbl = $_.Slot; if ($SlotKoShort.ContainsKey($_.Slot)) { $lbl = $SlotKoShort[$_.Slot] }
                $m = @($_.Item.Mods | Select-Object -First 3 | ForEach-Object { Tr-GearMod $_.Text }) -join ', '
                $mm = ''; if ($m) { $mm = " ($m)" }
                "$($lbl): $(Tr $_.Item.Name)$mm" })
            [void]$L.Add('빌드 장비: ' + ($gear -join ' / '))
            $gg = Get-GearGuide $g; if ($gg) { $glv = Get-GearLevel $st; [void]$L.Add("장비 방향: $($gg.Dir). $($gg.Attr) $($gg.Avoid) 바꿀 순서: $($gg.Order). Lv $glv 요구치: $(Get-GearNeed $gg $glv $v). 칸마다: " + ((@(Get-GearLines $g $v) | ForEach-Object { "$($_.L) $($_.N) [$($_.W)]" }) -join ' / ')) } else { $ad = Get-AutoGearDir $g $v; if ($ad) { [void]$L.Add("장비 방향: $ad") } }
        }
        if ($p -and $p.Nodes.Count) {
            $tn = Get-TreeNodes $p.TreeVersion
            if ($tn) {
                $nk = @($p.Nodes | ForEach-Object { Get-NodeInfo $tn $_ } | Where-Object { $_ -and $_.Kind -ne 'small' } | ForEach-Object { Tr-Node $_.Id $_.Name })
                [void]$L.Add("패시브: $($p.Nodes.Count)포인트 · 주요 노드: " + (($nk | Select-Object -First 40) -join ', '))
            }
        }
        $plan = Get-AscPlan $g
        if ($plan -and $plan.Phases.Count) { $ad = (Get-AscData)[$plan.Id]; [void]$L.Add("전직: $($plan.Class) → $($plan.Ko) · " + ((@($plan.Phases[(Get-AscPhaseIndex $plan $plan.Pos[$si])].Steps) | ForEach-Object { "$($_.No)차 " + ((@($_.Nodes) + @($_.Free) | ForEach-Object { Get-AscNodeName $ad $_ }) -join '·') }) -join ' / ')) }
        if ($st.Lines -and $st.Lines.Count) { [void]$L.Add('가이드 메모: ' + ($st.Lines -join ' ')) }
    } else { [void]$L.Add('따라하는 빌드: 아직 고르지 않음') }
    if ($script:Area -and $script:Area.Act) {
        $left = @($script:Rewards | Where-Object { $_.Act -eq $script:Area.Act -and $script:Cfg.Checks -notcontains $_.Id } | ForEach-Object { "$($_.Where) $($_.T) → $($_.R)" })
        if ($left.Count) { [void]$L.Add("이번 액트에서 아직 체크 안 한 영구 보상: " + ($left -join ' / ')) }
    }
    $L -join "`n"
}

function Quote-Arg([string]$s) { $s = $s -replace '"', "'"; if ($s.EndsWith('\')) { $s += ' ' }; '"' + $s + '"' }

function Start-Ask([string]$q) {
    if ($script:AskProc) { return }
    [void]$script:Chat.Add([pscustomobject]@{ Role = 'user'; Text = $q; Time = (Get-Date).ToString('HH:mm') })
    if (-not (Test-Path -LiteralPath $ClaudeExe)) {
        [void]$script:Chat.Add([pscustomobject]@{ Role = 'err'; Text = 'Claude Code(claude.exe)를 찾지 못했어요.'; Time = (Get-Date).ToString('HH:mm') })
        Save-Chat; Push-Answer; return
    }
    if (-not (Test-Path -LiteralPath $ChatDir)) { New-Item -ItemType Directory -Path $ChatDir | Out-Null }
    $prompt = "[게임 상황]`n" + (Get-GameContext) + "`n`n[질문]`n" + $q
    $sess = if ($script:ChatStarted) { "--resume $($script:ChatSession)" } else { "--session-id $($script:ChatSession)" }
    $psi = New-Object Diagnostics.ProcessStartInfo
    $psi.FileName = $ClaudeExe
    $psi.Arguments = '-p ' + (Quote-Arg $prompt) + ' --model sonnet --output-format text --tools WebSearch --allowedTools WebSearch --append-system-prompt ' + (Quote-Arg $ChatSystem) + ' ' + $sess
    $psi.WorkingDirectory = $ChatDir
    $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = [Text.Encoding]::UTF8; $psi.StandardErrorEncoding = [Text.Encoding]::UTF8
    try {
        $script:AskProc = [Diagnostics.Process]::Start($psi)
        $script:AskOut = $script:AskProc.StandardOutput.ReadToEndAsync()
        $script:AskErr = $script:AskProc.StandardError.ReadToEndAsync()
        $script:AskStart = Get-Date
        $askTimer.Start()
    } catch {
        $script:AskProc = $null
        [void]$script:Chat.Add([pscustomobject]@{ Role = 'err'; Text = "질문을 보내지 못했어요: $($_.Exception.Message)"; Time = (Get-Date).ToString('HH:mm') })
        Save-Chat; Push-Answer
    }
}

function Format-Answer([string]$t) {
    $out = @()
    foreach ($l in ($t.Trim() -split '\r?\n')) {
        $x = Esc $l
        $x = [regex]::Replace($x, '\*\*(.+?)\*\*', '<b>$1</b>')
        $x = [regex]::Replace($x, '`([^`]+)`', '<b>$1</b>')
        $x = [regex]::Replace($x, '\[([^\]]+)\]\((https?://[^)\s]+)\)', '<a href="$2" style="color:#9aa6ff">$1</a>')
        if ($x -match '^\s*#{1,4}\s*(.+)$') { $x = "<b>$($Matches[1])</b>" }
        elseif ($x -match '^\s*[-*]\s+(.+)$') { $x = "• $($Matches[1])" }
        $out += $x
    }
    ($out -join '<br>') -replace '(<br>){3,}', '<br><br>'
}

function Render-Msg($m) {
    switch ($m.Role) {
        'user' { "<div class=""msg me""><div class=""bub"">$(Esc $m.Text)</div></div>" }
        'ai'   { "<div class=""msg ai""><div class=""bub"">$(Format-Answer $m.Text)</div><div class=""mt"">$(Esc $m.Time)</div></div>" }
        default { "<div class=""msg ai""><div class=""bub err"">$(Esc $m.Text)</div></div>" }
    }
}

# 답이 오면 화면 전체를 다시 그리지 않고 대화창에만 붙임 (입력 중인 글자 보호)
function Push-Answer {
    $m = $script:Chat[$script:Chat.Count - 1]
    try { if ($wb -and $wb.Document) { [void]$wb.Document.InvokeScript('addAnswer', @((Render-Msg $m))) } } catch {}
}

function Poll-Ask {
    if (-not $script:AskProc) { $askTimer.Stop(); return }
    $done = $script:AskProc.HasExited -and $script:AskOut.IsCompleted
    $tooLong = ((Get-Date) - $script:AskStart).TotalSeconds -gt 150
    if (-not $done -and -not $tooLong) { return }
    $askTimer.Stop()
    if ($tooLong -and -not $script:AskProc.HasExited) {
        try { $script:AskProc.Kill() } catch {}
        [void]$script:Chat.Add([pscustomobject]@{ Role = 'err'; Text = '답이 너무 오래 걸려서 멈췄어요. 다시 물어봐 주세요.'; Time = (Get-Date).ToString('HH:mm') })
    } else {
        $txt = ''; try { $txt = $script:AskOut.Result.Trim() } catch {}
        $err = ''; try { $err = $script:AskErr.Result.Trim() } catch {}
        if ($script:AskProc.ExitCode -eq 0 -and $txt) {
            $script:ChatStarted = $true
            [void]$script:Chat.Add([pscustomobject]@{ Role = 'ai'; Text = $txt; Time = (Get-Date).ToString('HH:mm') })
        } else {
            $why = $err; if (-not $why) { $why = $txt }; if (-not $why) { $why = "종료 코드 $($script:AskProc.ExitCode)" }
            if ($why -match '(?i)limit|usage|rate') { $why = "사용량 한도에 걸린 것 같아요. 초기화된 뒤 다시 물어봐 주세요. ($why)" }
            if ($why -match '(?i)login|auth|unauthori') { $why = "Claude 로그인이 필요해요. 터미널에서 claude 를 한 번 실행해 로그인해 주세요. ($why)" }
            [void]$script:Chat.Add([pscustomobject]@{ Role = 'err'; Text = $why; Time = (Get-Date).ToString('HH:mm') })
        }
    }
    $script:AskProc = $null
    Save-Chat
    Push-Answer
}

function Render-Chat {
    if (-not $script:Cfg.ChatOpen) { return '' }
    $msgs = (@($script:Chat | Select-Object -Last 40) | ForEach-Object { Render-Msg $_ }) -join ''
    if (-not $msgs) { $msgs = '<div class="sub" style="padding:10px 4px;line-height:1.7">게임 상황(레벨·지역·빌드 단계·스킬·장비·패시브)이 질문에 자동으로 붙어요. 짧게 물어보세요.</div>' }
    $pending = ''
    if ($script:AskProc) { $pending = "<div class=""msg ai"" id=""pend""><div class=""bub""><span class=""dots"">생각 중</span> <span data-since=""$(To-Ms $script:AskStart)""></span></div></div>" }
    $quick = @('지금 뭐 하면 돼?', '다음에 찍을 패시브는?', '장비에서 제일 먼저 바꿀 건?', '이 지역 조심할 거 있어?', '저항이나 방어 부족한 거 있어?')
    $qh = ($quick | ForEach-Object { "<a class=""qk"" href=""#"" onclick=""ask('$_');return false"">$_</a>" }) -join ''
    $draft = Esc $script:Draft
@"
<div id="chat"><div class="chh"><b>질문하기</b><span class="sub"> · Claude가 답해요</span><span style="float:right"><a class="btn" href="javascript:go('app://chat/new')">새 대화</a><a class="btn" href="javascript:go('app://chat/toggle')">닫기</a></span></div>
<div id="msgs">$msgs$pending</div>
<div class="qks">$qh</div>
<div class="inp"><textarea id="q" rows="2" placeholder="질문 입력 후 Enter (줄바꿈은 Shift+Enter)" onkeydown="return qkey(event)">$draft</textarea><a class="send" href="#" onclick="send();return false">보내기</a></div>
</div>
"@
}

$ChatJs = @'
var busy=false;
function scrollMsgs(){var m=document.getElementById('msgs');if(m)m.scrollTop=m.scrollHeight}
function esc(s){return s.replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;')}
function ask(t){if(!t||busy)return;var m=document.getElementById('msgs');if(!m)return;busy=true;
 m.innerHTML+='<div class="msg me"><div class="bub">'+esc(t)+'</div></div><div class="msg ai" id="pend"><div class="bub"><span class="dots">생각 중</span> <span data-since="'+new Date().getTime()+'"></span></div></div>';scrollMsgs();
 go('app://ask/'+encodeURIComponent(t))}
function send(){var q=document.getElementById('q');if(!q)return;var t=q.value.replace(/^\s+|\s+$/g,'');if(!t)return;q.value='';ask(t);q.focus()}
function qkey(e){e=e||window.event;if(e.keyCode==13&&!e.shiftKey){send();return false}return true}
function addAnswer(h){var p=document.getElementById('pend');if(p)p.parentNode.removeChild(p);var m=document.getElementById('msgs');if(m){m.innerHTML+=h;scrollMsgs()}busy=false}
function getDraft(){var q=document.getElementById('q');if(!q)return '';return (document.activeElement==q?'1':'0')+q.value}
function chatInit(){scrollMsgs();if(document.getElementById('pend'))busy=true;if(window.QF){var q=document.getElementById('q');if(q){q.focus();try{var r=q.createTextRange();r.collapse(false);r.select()}catch(e){}}}}
if(window.attachEvent){window.attachEvent('onload',chatInit)}else{window.addEventListener('load',chatInit)}
'@

$ChatCss = @'
#chat{position:absolute;right:0;bottom:0;width:440px;background:#15120f;border-left:1px solid #322b23;display:flex;flex-direction:column}
.chh{padding:10px 12px;border-bottom:1px solid #322b23;font-size:14px;color:#fff}
#msgs{flex:1 1 0%;overflow-y:auto;padding:10px 12px;scrollbar-face-color:#3a3229;scrollbar-track-color:#15120f;scrollbar-arrow-color:#706657}
.msg{margin:6px 0;overflow:hidden}
.msg .bub{display:inline-block;max-width:92%;padding:8px 11px;border-radius:12px;font-size:13px;line-height:1.6;word-break:break-all}
.msg.me{text-align:right}.msg.me .bub{background:#45311a;color:#fff;text-align:left}
.msg.ai .bub{background:#221e19;color:#efe7da}
.msg .bub.err{background:#3d1717;color:#fecaca}
.msg .mt{font-size:10px;color:#706657;margin:2px 4px}
.dots{color:#9aa6ff}
.qks{padding:6px 10px 0;border-top:1px solid #322b23}
.qk{display:inline-block;font-size:12px;padding:3px 9px;margin:0 4px 6px 0;border-radius:12px;background:#221e19;border:1px solid #40372d;color:#d9cfbf}
.qk:hover{border-color:#e8a04a;color:#fff}
.inp{display:flex;padding:6px 10px 10px}
.inp textarea{flex:1 1 0%;resize:none;background:#100e0c;color:#fff;border:1px solid #40372d;border-radius:8px;padding:7px 9px;font-family:"Malgun Gothic";font-size:13px}
.send{margin-left:6px;align-self:stretch;display:flex;align-items:center;padding:0 14px;border-radius:8px;background:#b06a22;color:#fff;font-weight:bold}
@media (max-width:1100px){ #chat{width:100%;left:0} }
'@

function Render-Page {
    $body = if ($script:Cfg.Tab -eq 'build') { Render-Build } elseif ($script:Cfg.Tab -eq 'price') { Render-Price } elseif ($script:Cfg.Tab -eq 'settings') { Render-Settings } elseif ($script:Cfg.Tab -eq 'loot') { Render-Loot } elseif ($script:Cfg.Tab -eq 'end') { Render-End } else { Render-Act }
    $bc = ''; if ($script:Cfg.ChatOpen) { $bc = ' class="chaton"' }
    $qf = 'false'; if ($script:QFocus) { $qf = 'true' }
    "<!DOCTYPE html><html><head><meta http-equiv=""X-UA-Compatible"" content=""IE=edge""><meta charset=""utf-8""><style>$PanelCss$ChatCss</style><script>$PanelJs`nvar QF=$qf;`n$ChatJs</script></head><body$bc>$(Render-Top)<div id=""main"">$body</div>$(Render-Chat)</body></html>"
}

# ================================================================ 테스트 모드
if ($Test) {
    if ($TestBuildFile) { Import-PlannerFile; "import: ok=$($script:ImportMsg.Ok) $($script:ImportMsg.Text)"; "target now: $($script:Cfg.Target) stages=$($script:Guide.Stages.Count)"; return }
    if ($TestImport) { $code = [IO.File]::ReadAllText($TestImport); if ($TestImportUrl) { Import-Build $TestImportUrl $code } else { Import-Build $code }; "import: ok=$($script:ImportMsg.Ok) $($script:ImportMsg.Text)"; "target now: $($script:Cfg.Target) stages=$($script:Guide.Stages.Count)"; return }
    if ($TestLog) { $script:Cfg.LogPath = $TestLog; $script:Cfg.Char = ''; $script:Cfg.MyChars = @(); $script:Cfg.PerChar = @{}; $script:Cfg.Target = '빌드A'; $script:Cfg.Checks = @('a1_beira') }
    Initialize-Log
    "mine: " + ((@($script:Chars.Values | Where-Object { $_.Level -and (Test-MyChar $_.Name) } | Sort-Object { $_.Seen }) | ForEach-Object { "$($_.Name)/$($_.Class)/Lv$($_.Level)" }) -join ' | ')
    "others: " + ((@($script:Chars.Values | Where-Object { $_.Level -and -not (Test-MyChar $_.Name) }) | ForEach-Object { $_.Name }) -join ', ')
    "game cfg: " + ($script:GameCfgChars -join ', ')
    $show = { "  active=$($script:Cfg.Char) Lv$($script:Char.Level) mine=[$($script:Cfg.MyChars -join ',')] target=$($script:Cfg.Target) checks=[$($script:Cfg.Checks -join ',')] runstart=$(Get-RunStart) myVisits=$(@($script:Visits | Where-Object { Test-Mine $_ } | ForEach-Object { $_.Id }) -join ',') deaths=$(Get-Deaths)" }
    "after load:"; & $show
    if ($TestLog -and (Test-Path -LiteralPath "$TestLog.more")) {
        $script:SessionStart = (Get-Date).AddYears(-5)
        foreach ($blk in ([IO.File]::ReadAllText("$TestLog.more", [Text.Encoding]::UTF8) -split '(?m)^----\s*(.*)$')) {
            if ($blk -match '^\s*!(\w+)\s*(.*)$') { $c = $Matches[1]; $a = $Matches[2].Trim()
                if ($c -eq 'pick') { Switch-Char $a } elseif ($c -eq 'target') { $script:Cfg.Target = $a } elseif ($c -eq 'check') { $script:Cfg.Checks = @($script:Cfg.Checks) + $a }
                "! $c $a"; & $show; continue }
            if (-not $blk.Trim()) { continue }
            [IO.File]::AppendAllText($TestLog, ($blk.Trim() + "`n"), (New-Object Text.UTF8Encoding($false)))
            [void](Poll-Log); "+ " + (($blk.Trim() -split "`n" | ForEach-Object { $_ -replace '^.*\] : ', '' -replace '^.*Generating level (\d+) area "([^"]+)".*$', 'area $2' }) -join ' / '); & $show
        }
    }
    Wait-Fetches
    if ($TestMap) {
        $script:Area = Get-AreaInfo $TestMap
        $zv = Get-ZoneView; "zone: ch=$($zv.Ch.Title) idx=$($zv.Ch.Idx) map=$($zv.MapId) next=$($zv.Next.Title) hi=$($zv.Hi -join ',')"
        [void](Get-MapData $zv.MapId); Wait-Fetches
        foreach ($h in @($zv.Hi)) { [void](Get-MapData $h) }
        $md = Get-MapData $zv.MapId; "map: $($md.Name) objs=$($md.Objs.Count) icons=$($md.Icons.Count) pathPts=$($md.Path.PointCount)"
        $bmp = Draw-Map $md 760 0 (Get-MapXf $zv.MapId) $zv.Hi $false; $bmp.Save((Join-Path $TestOut "map_$TestMap.png")); $bmp.Dispose()
        $ob = Draw-RowsBitmap (Get-OvRows $zv) 420 900
        $bg = New-Object Drawing.Bitmap(($ob.Width + 80), ($ob.Height + 80)); $gg = [Drawing.Graphics]::FromImage($bg); $gg.Clear([Drawing.Color]::FromArgb(255, 70, 90, 60)); $gg.DrawImage($ob, 40, 40, $ob.Width, $ob.Height); $gg.Dispose()
        $bg.Save((Join-Path $TestOut "overlay_$TestMap.png")); $bg.Dispose(); $ob.Dispose()
    }
    if ($Target) { $script:Cfg.Target = $Target; $script:Guide = Get-GuideData $Target }
    if ($TestPrice) {
        Wait-Fetches
        foreach ($pf in ($TestPrice -split ';')) {
            $txt = [IO.File]::ReadAllText($pf, [Text.Encoding]::UTF8)
            $ok = Start-PriceCheck $txt; "price start: $ok"
            $it = $script:PC.Item; "  parsed: lang=$($it.Lang) rarity=$($it.Rarity) name=$($it.Name) base=$($it.Base) ilvl=$($it.Ilvl) stack=$($it.Stack) mods=$($it.Mods.Count) kind=$($script:PC.Kind)"
            foreach ($m in $it.Mods) { "    $($m.Type) $($m.Id) v=$($m.Value) | $($m.Text)" }
            $sw = [Diagnostics.Stopwatch]::StartNew()
            while ($script:PC.Stage -notin 'done', 'error' -and $sw.Elapsed.TotalSeconds -lt 60) { [void](Step-PriceCheck); Start-Sleep -Milliseconds 200 }
            "  stage=$($script:PC.Stage) msg=$($script:PC.Msg) total=$($script:PC.Total) url=$($script:PC.Url)"
            if ($script:PC.Result) { "  prices: " + (($script:PC.Result.Prices | ForEach-Object { "$($_.Amt) $($_.Cur)" }) -join ', ') }
            $pb = Draw-PriceBitmap $script:PC; $pb.Save((Join-Path $TestOut ("price_" + [IO.Path]::GetFileNameWithoutExtension($pf) + ".png"))); $pb.Dispose()
        }
        $script:Cfg.Tab = 'price'
        if ($env:PANEL_CRAFTTEST) { $script:CraftIt = Parse-ItemText ([IO.File]::ReadAllText($env:PANEL_CRAFTTEST, [Text.Encoding]::UTF8)) }   # [복사한 아이템으로 제작법 보기] 시험
        [IO.File]::WriteAllText((Join-Path $TestOut 'panel_price.html'), (Render-Page), (New-Object Text.UTF8Encoding($true)))
        return
    }
    if ($TestMyPob) { $MyPobFile = $TestMyPob; $script:Cfg.CmpMe = 'clip'; $script:Cfg.BView = 'cmp'; $script:Cfg.Tab = 'build' }
    if ($TestTree) {
        foreach ($st in $script:Guide.Stages) {
            $p = $st.Pob; if (-not $p -or -not $p.Nodes.Count) { "stage $($st.Title): no nodes"; continue }
            $lay = Get-TreeLayout $p.TreeVersion; $nodes = $lay.Nodes
            $al = @{}; foreach ($x in $p.Nodes) { $al[[string]$x] = 1 }
            $missing = @($p.Nodes | Where-Object { -not $nodes.ContainsKey([string]$_) })
            $adj = @{}; foreach ($id in $al.Keys) { if (-not $nodes.ContainsKey($id)) { continue }; foreach ($c in @($nodes[$id]['connections'])) { if ($c) { $to = [string]$c['id']; if ($al.ContainsKey($to)) { if (-not $adj[$id]) { $adj[$id] = @() }; $adj[$id] += $to; if (-not $adj[$to]) { $adj[$to] = @() }; $adj[$to] += $id } } } }
            $starts = @($nodes.Keys | Where-Object { $nodes[$_]['classesStart'] })
            $seen = @{}; $q = New-Object Collections.Queue; foreach ($s in $starts) { $seen[$s] = 1; $q.Enqueue($s) }
            while ($q.Count) { $c = $q.Dequeue(); foreach ($to in @($adj[$c])) { if ($to -and -not $seen.ContainsKey($to)) { $seen[$to] = 1; $q.Enqueue($to) } } }
            $disc = @($al.Keys | Where-Object { $nodes.ContainsKey($_) -and -not $seen.ContainsKey($_) -and -not $nodes[$_]['ascendancyName'] })
            "stage $($st.Title): ver=$($p.TreeVersion) alloc=$($p.Nodes.Count) plannerPassives=$($p.PlannerPassives) notInTree=$($missing.Count) disconnected=$($disc.Count) startAlloc=$(@($starts | Where-Object { $al.ContainsKey($_) }) -join ',')"
            foreach ($d in ($disc | Select-Object -First 25)) { $n = $nodes[$d]; "   $d $($n['name']) notable=$([bool]$n['isNotable']) jewel=$([bool]$n['isJewelSocket']) attr=$([bool]$n['isAttribute']) unlock=$($n['unlockConstraint']) conns=$(@($n['connections']).Count) allocNeighbors=$(@($adj[$d]).Count)" }
        }
        return
    }
    if ($TestLevel) { $script:ManualLevel = $TestLevel }
    "log: $($script:Cfg.LogPath)"; "char: $($script:Char.Name) $($script:Char.Class) Lv$($script:Char.Level)"; "area: $($script:Area.Id) $($script:Area.Name) Lv$($script:AreaLevel)"; "visits: $($script:Visits.Count)"
    Set-Content -LiteralPath (Join-Path $TestOut 'context.txt') -Value (Get-GameContext) -Encoding UTF8
    if ($env:PANEL_LOOTDEMO) { $now = Get-Date; foreach ($d in @(@('신성한 오브', 'currency', 2, 1.0, 'divine', 'divine'), @('엑잘티드 오브', 'currency', 14, 0.004, 'divine', 'exalted'), @('고통의 멍에', 'unique', 1, 35, 'exalted', ''), @('재앙 고리 (자수정 반지)', 'rare', 1, $null, '', ''))) { [void]$script:Loot.Add([pscustomobject]@{ T = $now.AddMinutes(-[int](Get-Random -Maximum 90)); Name = $d[0]; Rarity = $d[1]; Qty = $d[2]; Amt = $d[3]; Cur = $d[4]; CurId = $d[5] }) } }
    if ($env:PANEL_VARTEST) {
        Init-MapVar; "variant zones $($script:MV.Count)"
        foreach ($case in ($env:PANEL_VARTEST -split ';')) {   # 지역=이름
            $zn, $pk = $case -split '='; $script:Area = Get-AreaInfo $zn; $script:AreaSeed = '7'; $script:Cfg.MapPick = @{}; if ($pk) { $script:Cfg.MapPick["$zn|7"] = $pk }; $script:GuidePick = -1
            $env:PANEL_OVTEST = '1'; $zv = Get-ZoneView; $vs = Get-VarState $zv.MapId; $b = Draw-RowsBitmap (Get-OvRows $zv) 420 900; $b.Save((Join-Path $TestOut "var_$($zn)_$(($pk -replace '\W', '')).png")); "$zn map=$($zv.MapId) how=$($vs.How) show=$($vs.Show -join ',') of $($vs.Leaves.Count) | $(Get-VarTitle $vs) | $($b.Width)x$($b.Height)"; $b.Dispose(); $env:PANEL_OVTEST = $null
            $script:Cfg.Tab = 'act'; [IO.File]::WriteAllText((Join-Path $TestOut "panel_var_$zn.html"), (Render-Page), [Text.Encoding]::UTF8)
        }
        return
    }
    if ($env:PANEL_ENDTEST) {   # 엔드게임 창 시험: '지역;방문,방문' 을 | 로 여러 개
        $env:PANEL_OVTEST = '1'; $n = 0; $c0 = @($script:Cfg.Checks)
        foreach ($case in ($env:PANEL_ENDTEST -split '\|')) {
            $n++; $ar, $vs = $case -split ';'; $script:Cfg.Checks = $c0; $script:Cfg.AutoSeen = @{}; $script:EndSeenKey = ''; $script:EndReachKey = ''; $script:EndEv.Clear(); $script:EndFight = $null; $script:Visits.Clear(); foreach ($v in @($vs -split ',' | Where-Object { $_ })) { [void]$script:Visits.Add([pscustomobject]@{ Id = $v; Level = 65; Time = (Get-Date); Char = $null; Maybe = $null }) }
            $script:Area = Get-AreaInfo $ar; $script:AreaLevel = $(if ($ar -match '^G\d') { 20 } else { 79 }); $ch = Update-EndSeen; $r = Get-OvRows (Get-ZoneView); $b = Draw-RowsBitmap $r ([int]$script:Cfg[(Get-OvK 'OvSize')]) 918; $b.Save((Join-Path $TestOut "overlay_end$n.png"))
            "end $n area=$ar endArea=$(Test-EndArea) key=$(Get-OvK 'Overlay') auto=$ch checks=$(@($script:Cfg.Checks | Where-Object { $_ -like 'end_*' }) -join ',') $($b.Width)x$($b.Height) | $($r[0][1])"; $b.Dispose()
        }
        $script:Cfg.Tab = 'end'; [IO.File]::WriteAllText((Join-Path $TestOut 'panel_end.html'), (Render-Page), [Text.Encoding]::UTF8); $env:PANEL_OVTEST = $null; return
    }
    if ($env:PANEL_BOVTEST) { $env:PANEL_OVTEST = '1'; $bb = Draw-BuildBitmap ([int]$script:Cfg.BOvSize) 918; $bb.Save((Join-Path $TestOut 'overlay_build.png')); "build overlay $($bb.Width)x$($bb.Height)"; $bb.Dispose(); $env:PANEL_OVTEST = $null }
    $tabs = @('act', 'build', 'tree', 'chat', 'settings', 'loot'); if ($TestMyPob) { $tabs += 'cmp' }
    foreach ($tab in $tabs) {
        $script:Cfg.ChatOpen = ($tab -eq 'chat'); if ($tab -eq 'chat') { $tab = 'build_chat' }; if ($tab -eq 'settings') { $script:KeyMsg = '[시세 확인] → Ctrl+F5 로 바꿨어요.' }
        $script:Cfg.Tab = $tab; $script:Cfg.BView = 'info'; $script:ImportOpen = ($tab -eq 'build'); if ($tab -eq 'build_chat') { $script:Cfg.Tab = 'build' }; if ($tab -eq 'tree') { $script:Cfg.Tab = 'build'; $script:Cfg.BView = 'tree'; $script:Cfg.TreeView = '' }; if ($tab -eq 'cmp') { $script:Cfg.Tab = 'build'; $script:Cfg.BView = 'cmp' }
        $f = Join-Path $TestOut "panel_$tab.html"
        [IO.File]::WriteAllText($f, (Render-Page), (New-Object Text.UTF8Encoding($true)))
        $f
    }
    return
}

# ================================================================ 창
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()

# IE11 엔진으로 표시 (기본은 IE7 모드라 화면이 깨짐)
try {
    $exe = [IO.Path]::GetFileName([Diagnostics.Process]::GetCurrentProcess().MainModule.FileName)
    $k = 'HKCU:\Software\Microsoft\Internet Explorer\Main\FeatureControl\FEATURE_BROWSER_EMULATION'
    if (-not (Test-Path $k)) { New-Item -Path $k -Force | Out-Null }
    Set-ItemProperty -Path $k -Name $exe -Value 11001 -Type DWord
} catch {}

$form = New-Object Windows.Forms.Form
$form.Text = 'POEEUNE'
$form.BackColor = [Drawing.Color]::FromArgb(16, 14, 12)
$form.TopMost = [bool]$script:Cfg.TopMost
$form.StartPosition = 'Manual'

$form.MinimumSize = New-Object Drawing.Size(420, 420)
$form.Icon = [Drawing.SystemIcons]::Information

# 기본 위치: 보조 모니터(없으면 주 모니터). 창 모드 크기는 기억해 둔 값, 없으면 오른쪽 끝 세로 패널.
$screens = [Windows.Forms.Screen]::AllScreens
$scr = $screens | Where-Object { -not $_.Primary } | Select-Object -First 1
if (-not $scr) { $scr = [Windows.Forms.Screen]::PrimaryScreen }
$wa = $scr.WorkingArea
$defaultBounds = New-Object Drawing.Rectangle(($wa.Right - 560), $wa.Top, 560, $wa.Height)
$normal = $defaultBounds
if ($null -ne $script:Cfg.X -and $null -ne $script:Cfg.Y -and $script:Cfg.H -and $script:Cfg.W) {
    $cand = New-Object Drawing.Rectangle([int]$script:Cfg.X, [int]$script:Cfg.Y, [int]$script:Cfg.W, [int]$script:Cfg.H)
    foreach ($s in $screens) { if ($s.WorkingArea.IntersectsWith($cand)) { $normal = $cand } }
}
$form.Bounds = $normal
if ($null -eq $script:Cfg.Fill) { $script:Cfg.Fill = ($screens.Count -gt 1) }   # 처음 실행: 모니터가 2개면 보조 모니터를 꽉 채우고, 1개면 오른쪽 세로 패널로
if ($script:Cfg.Fill) { $form.WindowState = 'Maximized' }
$script:IsFilled = [bool]$script:Cfg.Fill

$wb = New-Object Windows.Forms.WebBrowser
$wb.Dock = 'Fill'; $wb.ScriptErrorsSuppressed = $true; $wb.IsWebBrowserContextMenuEnabled = $false; $wb.AllowWebBrowserDrop = $false
$form.Controls.Add($wb)

# 다시 그릴 때 각 칸의 스크롤 위치 유지
$script:Scroll = @{}
function Update-View([switch]$Auto) {
    try { foreach ($id in 'main', 'c0', 'cm', 'c1', 'c2', 'c3', 'cp') { $el = $wb.Document.GetElementById($id); if ($el) { $script:Scroll[$id] = $el.ScrollTop } } } catch {}
    # 시세 칸: 새 아이템을 확인했거나 제작법을 새로 열었을 때만 맨 위로 (시세 갱신 중 다시 그릴 땐 보던 위치 유지)
    if (-not [object]::ReferenceEquals($script:PC, $script:ScrollPC) -or -not [object]::ReferenceEquals($script:CraftIt, $script:ScrollCI)) { $script:ScrollPC = $script:PC; $script:ScrollCI = $script:CraftIt; $script:Scroll['cp'] = 0; if ($script:Cfg.Tab -eq 'price') { $script:Scroll['main'] = 0 } }
    # 질문 입력 중이던 글자와 커서 위치 보존
    try { if ($wb.Document -and $wb.Document.GetElementById('q')) { $d = [string]$wb.Document.InvokeScript('getDraft'); if ($d) { $script:QFocus = ($d[0] -eq '1'); $script:Draft = $d.Substring(1) } } } catch {}
    $html = Render-Page
    if ($Auto -and $html -ceq $script:LastHtml) { return }   # 바뀐 게 없으면 다시 그리지 않음 (깜빡임 방지)
    $script:LastHtml = $html; $wb.DocumentText = $html
}
$wb.Add_DocumentCompleted({
    if ($script:FocusImp) { $script:FocusImp = $false; try { $wb.Document.GetElementById('imp').Focus() } catch {} }
    try { foreach ($id in @($script:Scroll.Keys)) { $el = $wb.Document.GetElementById($id); if ($el -and $script:Scroll[$id] -gt 0) { $el.ScrollTop = $script:Scroll[$id] } } } catch {}
})

# 최대화/복원 상태가 바뀌면 버튼 글자를 맞춰 줌 (제목 표시줄로 바꿔도 반영)
$form.Add_Resize({
    $f = ($form.WindowState -eq 'Maximized')
    if ($form.WindowState -ne 'Minimized' -and $f -ne $script:IsFilled) { $script:IsFilled = $f; $script:Cfg.Fill = $f; if ($wb.Document) { Update-View } }
})

function Queue-Command([string]$u) {
    if ($u -notmatch '^app://([^/]+)/?(.*)$') { return }
    $script:PendingCmd = @($Matches[1], [Uri]::UnescapeDataString($Matches[2]))
    $cmdTimer.Start()
}
# 화면 클릭 → 페이지 제목을 'cmd|번호|app://...'로 바꿈 → 여기서 받아 처리 (IE 내장 브라우저에서 가장 확실한 방법)
$wb.Add_DocumentTitleChanged({
    $tt = $wb.DocumentTitle
    if ($tt -match '^cmd\|\d+\|(.+)$') { Queue-Command $Matches[1] }
})
$wb.Add_Navigating({
    param($s, $e)
    $u = $e.Url.OriginalString
    if ($u -eq 'about:blank') { return }
    $e.Cancel = $true
    if ($u -match '^https?://') { Start-Process $u; return }
    Queue-Command $u
})

# 클릭 처리는 탐색 이벤트가 끝난 뒤에 (이벤트 안에서 화면을 바꾸면 불안정함)
$cmdTimer = New-Object Windows.Forms.Timer
$cmdTimer.Interval = 30
$cmdTimer.Add_Tick({
    $cmdTimer.Stop()
    if (-not $script:PendingCmd) { return }
    $cmd = $script:PendingCmd[0]; $arg = $script:PendingCmd[1]; $script:PendingCmd = $null
        try {
            if ($cmd -eq 'treeview') { $script:Cfg.TreeView = $arg; return }; if ($cmd -eq 'aview') { $script:AView = $arg; return }; if ($cmd -eq 'gqsel') { $script:GqSel = $arg; return }; if ($cmd -eq 'gqws') { $script:GqWs = $arg; return }
            if ($cmd -eq 'ask') { $script:Draft = ''; Start-Ask $arg; return }   # 화면은 JS가 이미 바꿔 둠
            if ($cmd -eq 'chat') {
                if ($arg -eq 'new') { if (-not $script:AskProc) { $script:Chat.Clear(); $script:ChatSession = [guid]::NewGuid().ToString(); $script:ChatStarted = $false; Save-Chat } }
                else { $script:Cfg.ChatOpen = -not $script:Cfg.ChatOpen; $script:QFocus = [bool]$script:Cfg.ChatOpen }
                Save-Cfg; Update-View; return
            }
            switch ($cmd) {
                'bview'  { $script:Cfg.BView = $arg; $script:Scroll = @{} }
        'ascph'  { $sg = $script:Guide; if ($sg -and $arg -match '^\d+$') { $script:AscPh = "$($script:Cfg.Target)|$(Select-Stage $sg (Get-CurLevel))|$arg"; $script:Scroll = @{} } }
                'importopen' { $script:ImportOpen = -not $script:ImportOpen; $script:ImportMsg = $null; if ($script:ImportOpen) { $script:FocusImp = $true } }
                'import' {
                    $val = ''; try { $val = [string]$wb.Document.GetElementById('imp').GetAttribute('value') } catch {}
                    $clip = ''; if ($val -match 'poe\.ninja') { try { $clip = [Windows.Forms.Clipboard]::GetText() } catch {} }
                    Import-Build $val $clip
                }
                'importbuild' { Import-PlannerFile }
                'cmpme' { $script:Cfg.CmpMe = $arg; $script:CmpMsg = $null }
                'myload' { Start-MyLoad }
                'myacct' { $v = ([string](Read-CharInput '내 POE 계정 이름을 적어 주세요.`n`n예: 홍길동#1234  (# 뒤 숫자까지)`n게임 [소셜] 창 또는 카카오 PoE 홈페이지 내 정보에 나와요.' ([string]$script:Cfg.Account))).Trim(); if ($v) { $script:Cfg.Account = $v } }
                'myloadstop' { $script:ClipWatch = $null; $script:CmpMsg = $null }
                'gqgo' { $script:GqSel = $arg; $script:Cfg.BView = 'cmp'; $script:Scroll = @{} }
                'cmpclip' {
                    $clip = ''; try { $clip = [Windows.Forms.Clipboard]::GetText() } catch {}
                    try { $script:CmpMsg = @{ Ok = $true; Text = (Import-MyPob $clip) } } catch { $script:CmpMsg = @{ Ok = $false; Text = $_.Exception.Message } }
                }
                'importclip' {
                    $clip = ''; try { $clip = [Windows.Forms.Clipboard]::GetText() } catch {}
                    $val = ''; try { $val = [string]$wb.Document.GetElementById('imp').GetAttribute('value') } catch {}
                    if ($val -match '^https?://(?:www\.)?poe\.ninja/') { Import-Build $val $clip } else { Import-Build $clip }
                }
                'char'   {
                    if ($arg -eq '__others') { $script:Cfg.ShowOthers = -not $script:Cfg.ShowOthers }
                    elseif ($arg -eq '__type') {
                        Add-Type -AssemblyName Microsoft.VisualBasic
                        $nm = ([string](Read-CharInput '게임 캐릭터 이름을 그대로 적어 주세요.' '')).Trim()
                        if ($nm) {
                            $lv = 0; $lvs = ''; if (-not $script:Chars.ContainsKey($nm) -or -not $script:Chars[$nm].Level) { $lvs = [string](Read-CharInput "$nm 캐릭터의 지금 레벨을 적어 주세요. (모르면 비워 두세요. 레벨이 오르면 자동으로 맞춰져요)" '') }
                            [void][int]::TryParse($lvs.Trim(), [ref]$lv); if ($lv -lt 1 -or $lv -gt 100) { $lv = 1 }
                            Set-TypedChar $nm $lv
                            if (-not $script:Chars.ContainsKey($nm)) { Note-Char $nm '' $lv (Get-Date) $false } elseif (-not $script:Chars[$nm].Level) { $script:Chars[$nm].Level = $lv; $script:Chars[$nm].Seen = Get-Date }
                            $script:Cfg.NotMine = @($script:Cfg.NotMine | Where-Object { $_ -ne $nm })
                            if ($nm -eq $script:Cfg.Char) { Add-MyChar $nm; Sync-Char } else { Switch-Char $nm }
                            $script:Cfg.ShowOthers = $false
                        }
                    }
                    elseif ($arg -eq '__forget') {
                        $gone = $script:Cfg.Char
                        $next = @($script:Chars.Values | Where-Object { $_.Level -and $_.Name -ne $gone -and (Test-MyChar $_.Name) } | Sort-Object { $_.Seen } | Select-Object -Last 1)
                        $script:Cfg.MyChars = @($script:Cfg.MyChars | Where-Object { $_ -ne $gone }); $script:Cfg.NotMine = @($script:Cfg.NotMine) + $gone
                        [void]$script:Cfg.PerChar.Remove($gone)
                        if ($next.Count) { Switch-Char $next[0].Name } else { $script:Cfg.ShowOthers = $true }
                    } else { Switch-Char $arg; $script:Cfg.ShowOthers = $false }
                    $script:Scroll = @{}
                }
                'tab'    { if ($arg -eq 'settings' -and $script:Cfg.Tab -ne 'settings') { $script:PrevTab = $script:Cfg.Tab; $script:KeyMsg = '' }; $script:Cfg.Tab = $arg; $script:Scroll = @{} }
                'key'    {
                    if ($arg -eq 'reset') { $script:Cfg['Hotkeys'] = @{}; Save-Cfg; Reset-Hotkeys; $script:KeyMsg = '모든 단축키를 기본값으로 돌렸어요.' }
                    elseif ($arg -like 'def:*') { $n = $arg.Substring(4); $script:Cfg['Hotkeys'].Remove($n); Save-Cfg; Reset-Hotkeys; if ($KeyDefs.Contains($n)) { $script:KeyMsg = "[$($KeyDefs[$n].Name)]을(를) 기본값으로 돌렸어요." } }
                    elseif ($arg -match '^set:(\w+):(.+)$') { Set-Key $Matches[1] $Matches[2] }
                }
                'guide'  {
                    $aidNow = ''; if ($script:Area) { $aidNow = $script:Area.Id }
                    if ($arg -eq 'auto') { $script:GuidePick = -1 }
                    elseif ($script:AG) {
                        $cur = Get-GuideChapter; $ci = -1; if ($cur) { $ci = $cur.Idx }
                        if ($arg -eq 'prev') { $ni = [Math]::Max(0, $ci - 1) } elseif ($arg -eq 'next') { $ni = [Math]::Min($script:AG.Count - 1, $ci + 1) } else { $ni = [int]$arg }
                        $script:GuidePick = $ni; $script:GuidePickArea = $aidNow
                        $nc = $script:AG[$ni]; if ($nc.Regions.Count) { [void](Get-MapData $nc.Regions[0]) }
                    }
                }
                'mapxf'  {
                    $zv = Get-ZoneView; $mid = $zv.MapId
                    if ($mid) {
                        $xf = Get-MapXf $mid; $r = $xf.Rot; $fx = $xf.FX; $fy = $xf.FY
                        switch ($arg) { 'fx' { $fx = -not $fx } 'fy' { $fy = -not $fy } 'rl' { $r = ($r + 270) % 360 } 'rr' { $r = ($r + 90) % 360 } 'reset' { $r = 0; $fx = $false; $fy = $false } }
                        if ($r -eq 0 -and -not $fx -and -not $fy) { [void]$script:Cfg.MapXf.Remove($mid) } else { $script:Cfg.MapXf[$mid] = "$r,$([int]$fx),$([int]$fy)" }
                    }
                }
                'ov'     {
                    if ($arg -eq 'toggle') { $script:Cfg.Overlay = -not $script:Cfg.Overlay; $script:OvHidden = $false; $script:OvToast = $(if ($script:Cfg.Overlay) { '안내 켜짐' } else { '' }); $script:OvToastAt = Get-Date }
                    elseif ($arg -eq 'move') { Set-MoveMode (-not $script:MoveMode) }
                    elseif ($arg -eq 'text') { $script:Cfg.OvTodo = -not $script:Cfg.OvTodo }
                    elseif ($arg -like 'pos:*') { $script:Cfg.OvPos = $arg.Substring(4) }
                    elseif ($arg -eq 'size:+') { $script:Cfg.OvSize = [Math]::Min(900, [int]$script:Cfg.OvSize + 60) }
                    elseif ($arg -eq 'size:-') { $script:Cfg.OvSize = [Math]::Max(240, [int]$script:Cfg.OvSize - 60) }
                    elseif ($arg -eq 'alpha:+') { $script:Cfg.OvAlpha = [Math]::Round([Math]::Min(1.0, [double]$script:Cfg.OvAlpha + 0.1), 1); if ($script:PcOv -and $script:PcOv.Visible) { Show-PricePopup } }
                    elseif ($arg -eq 'alpha:-') { $script:Cfg.OvAlpha = [Math]::Round([Math]::Max(0.2, [double]$script:Cfg.OvAlpha - 0.1), 1); if ($script:PcOv -and $script:PcOv.Visible) { Show-PricePopup } }
                }
                'update' {
                    $bat = Join-Path (Split-Path -Parent $PanelDir) 'POEEUNE.exe'; if (-not (Test-Path -LiteralPath $bat)) { $bat = Join-Path (Split-Path -Parent $PanelDir) 'POEEUNE.bat' }
                    if (Test-Path -LiteralPath $bat) { Start-Process -FilePath $bat -WorkingDirectory (Split-Path -Parent $bat); $form.Close() }
                }
                'helper' { Start-Helper }
                'mv'     { $vs = Get-VarState (Get-ZoneView).MapId; if ($vs -and $vs.Here) { if ($arg -eq 'auto') { Set-VarPick $vs '' } elseif ($arg -like 'pick:*' -and $vs.Leaves -contains $arg.Substring(5)) { Set-VarPick $vs $arg.Substring(5) } } }
                'eov'    {
                    if ($arg -eq 'toggle') { $script:Cfg.EOverlay = -not $script:Cfg.EOverlay; $script:OvHidden = $false }
                    elseif ($arg -like 'pos:*') { $script:Cfg.EOvPos = $arg.Substring(4) }
                    elseif ($arg -eq 'size:+') { $script:Cfg.EOvSize = [Math]::Min(900, [int]$script:Cfg.EOvSize + 60) }
                    elseif ($arg -eq 'size:-') { $script:Cfg.EOvSize = [Math]::Max(240, [int]$script:Cfg.EOvSize - 60) }
                }
                'bov'    {
                    if ($arg -eq 'toggle') { $script:Cfg.BOverlay = -not $script:Cfg.BOverlay; $script:OvHidden = $false }
                    elseif ($arg -like 'pos:*') { $script:Cfg.BOvPos = $arg.Substring(4) }
                    elseif ($arg -eq 'size:+') { $script:Cfg.BOvSize = [Math]::Min(700, [int]$script:Cfg.BOvSize + 40) }
                    elseif ($arg -eq 'size:-') { $script:Cfg.BOvSize = [Math]::Max(280, [int]$script:Cfg.BOvSize - 40) }
                }
                'loot'   {
                    if ($arg -like 'del:*') { $i = [int]$arg.Substring(4); if ($i -ge 0 -and $i -lt $script:Loot.Count) { $script:Loot.RemoveAt($i); Save-Loot } }
                    elseif ($arg -eq 'cleartoday') { foreach ($e in @($script:Loot | Where-Object { $_.T.Date -eq (Get-Date).Date })) { [void]$script:Loot.Remove($e) }; Save-Loot }
                    elseif ($arg -like 'addhist:*') { $i = [int]$arg.Substring(8); if ($i -ge 0 -and $i -lt $script:PCHist.Count) { Add-Loot $script:PCHist[$i]; $script:Cfg.Tab = 'loot' } }
                }
                'atree'  { $script:Cfg.ATree = $arg; $script:Scroll = @{} }
                'atlas'  { $script:Cfg.Tab = 'build'; $script:Cfg.BView = 'atlas'; $script:Scroll = @{} }
                'scanlab' { $q = $arg -split ':'; if ($q.Count -eq 2) { Add-ScanRef ([int]$q[0]) $q[1]; Update-Overlay -Force } }
                'mech'   { if (Test-EndMap) { if ($arg -eq 'clear') { Set-MechSeen @() } elseif ($Mech.Contains($arg)) { $l = @($script:MechSeen); if ($l -contains $arg) { $l = @($l | Where-Object { $_ -ne $arg }) } else { $l += $arg }; Set-MechSeen $l }; Update-Overlay -Force } }
                'help'   { if ($script:HelpOpen.ContainsKey($arg)) { $script:HelpOpen.Remove($arg) } else { $script:HelpOpen[$arg] = 1 } }
                'craft'  {
                    $script:CraftMsg = $null
                    if ($arg -eq 'clear') { $script:CraftIt = $null }
                    else {
                        $clip = ''; try { $clip = [Windows.Forms.Clipboard]::GetText() } catch {}
                        $ci = $null; try { $ci = Parse-ItemText $clip } catch {}
                        if (-not $ci) { $script:CraftMsg = '클립보드에 아이템 글이 없어요. 게임에서 아이템 위에 마우스를 두고 Ctrl+C를 누른 뒤 다시 눌러 주세요.' }
                        elseif ($ci.Rarity -notin 'normal', 'magic', 'rare') { $script:CraftMsg = '일반·마법·희귀 아이템만 제작법을 볼 수 있어요 (고유 아이템은 옵션을 바꿀 수 없어요).' }
                        elseif ($ci.Corrupted) { $script:CraftMsg = '타락한 아이템은 더 이상 옵션을 바꿀 수 없어요.' }
                        else { $script:CraftIt = $ci }
                    }
                }
                'price'  {
                    if ($arg -eq 'toggle') { $script:Cfg.PriceOn = -not $script:Cfg.PriceOn; $script:ClipSeq = [P2Clip]::GetClipboardSequenceNumber(); if ($script:Cfg.PriceOn) { Prefetch-TradeData } }
                    elseif ($arg -eq 'popup') { $script:Cfg.PricePopup = -not $script:Cfg.PricePopup; if (-not $script:Cfg.PricePopup -and $script:PcOv) { $script:PcOv.Hide() } }
                    elseif ($arg -like 'srv:*') { $script:Cfg.TradeServer = $arg.Substring(4) }
                    elseif ($arg -like 'league:*') { $v = $arg.Substring(7).Trim(); if ($v) { $script:Cfg.TradeLeague = $v } }
                    elseif ($arg -eq 'open') { if ($script:PC -and $script:PC.Url) { Start-Process $script:PC.Url } }
                    elseif ($arg -eq 'clear') { $script:PCHist.Clear(); $script:PC = $null }
                }
                'target' { $script:Cfg.TreeView = ''; $script:Cfg.Target = $arg; $script:StageOverride = -1; $script:Guide = Get-GuideData $arg; $script:Scroll = @{} }
                'fill'   {
                    if ($form.WindowState -eq 'Maximized') { $form.WindowState = 'Normal' }
                    else { $form.WindowState = 'Maximized' }
                    $script:IsFilled = ($form.WindowState -eq 'Maximized'); $script:Cfg.Fill = $script:IsFilled
                }
                'stage'  { if ($arg -eq 'auto') { $script:StageOverride = -1 } else { $script:StageOverride = [int]$arg } }
                'check'  { if ($script:Cfg.Checks -contains $arg) { $script:Cfg.Checks = @($script:Cfg.Checks | Where-Object { $_ -ne $arg }) } else { $script:Cfg.Checks = @($script:Cfg.Checks) + $arg } }
                'topmost' { $script:Cfg.TopMost = -not $script:Cfg.TopMost; $form.TopMost = [bool]$script:Cfg.TopMost }
                'lvl'    {
                    $cur = Get-CurLevel
                    if ($arg -eq 'up') { $script:ManualLevel = [Math]::Min(100, [Math]::Max(1, $cur) + 1) }
                    elseif ($arg -eq 'down') { $script:ManualLevel = [Math]::Max(1, $cur - 1) }
                    else { $script:ManualLevel = 0 }
                }
                'reload' { $script:FetchFail = @{}; $script:NoMap = @{}; $script:MapCache = @{}; $script:MapImg = @{}; Init-ZoneGuide; $script:AreaNames = Load-AreaNames; $script:Rewards = @(Load-Rewards); $script:Tips = Load-Tips; $script:Guide = Get-GuideData $script:Cfg.Target; Initialize-Log }
                'openfolder' { Start-Process explorer.exe $TargetsDir }
                'logpick' {
                    $dlg = New-Object Windows.Forms.OpenFileDialog
                    $dlg.Filter = '게임 기록 (KakaoClient.txt, Client.txt)|KakaoClient.txt;Client.txt|모든 txt|*.txt'; $dlg.Title = '게임 설치 폴더 → logs 폴더 안의 KakaoClient.txt(카카오) 또는 Client.txt(스팀·공식)를 고르세요'
                    $gl = $null; try { $gl = Find-GameLog } catch {}
                    if (-not $gl -and $script:Cfg.LogPath) { $gl = $script:Cfg.LogPath }
                    if ($gl -and (Test-Path -LiteralPath (Split-Path -Parent $gl))) { $dlg.InitialDirectory = Split-Path -Parent $gl; $dlg.FileName = Split-Path -Leaf $gl }
                    if ($dlg.ShowDialog() -eq 'OK') { $script:Cfg.LogPath = $dlg.FileName; Initialize-Log }
                }
            }
            Save-Cfg
            Update-View
            Update-Overlay -Force
        } catch { [void][Windows.Forms.MessageBox]::Show($_.Exception.Message, 'POEEUNE') }
})

$askTimer = New-Object Windows.Forms.Timer
$askTimer.Interval = 300
$askTimer.Add_Tick({ try { Poll-Ask } catch { $askTimer.Stop(); $script:AskProc = $null } })

$timer = New-Object Windows.Forms.Timer
$timer.Interval = 1000
$timer.Add_Tick({
    try {
        if (-not $script:Cfg.LogPath -and ((Get-Date) - $script:LogSearchAt).TotalSeconds -ge 5) { $script:LogSearchAt = Get-Date; $lp = Find-GameLog; if ($lp) { $script:Cfg.LogPath = $lp; Save-Cfg; Initialize-Log; Update-View } }
        elseif ($script:Cfg.LogPath -and -not $Test -and ((Get-Date) - $script:LogSearchAt).TotalSeconds -ge 60) { $script:LogSearchAt = Get-Date; try { Test-StaleLog } catch {} }
        Check-Update
        if ($script:ClipWatch) { try { Poll-ClipWatch } catch {} }
        $oldLv = "$($script:Char.Name)|$($script:Char.Level)"
        $changed = Poll-Log
        try { if (Poll-Dict) { $changed = $true } } catch {}
        try { if (Update-EndSeen) { $changed = $true } } catch {}
        if ($changed -and $oldLv -ne "$($script:Char.Name)|$($script:Char.Level)" -and $script:ManualLevel -gt 0) { $script:ManualLevel = 0 }
        [void](Get-Ninja)
        if (Test-FetchRedraw (Poll-Fetches)) { $changed = $true }
        if ($changed) { Update-View -Auto }
        Update-Overlay
    } catch {}
})
# 게임 위 안내 단축키 (Ctrl+Shift+M)
$ovTimer = New-Object Windows.Forms.Timer
$ovTimer.Interval = 150
$ovTimer.Add_Tick({
    try { if ($script:Ov -and $script:Ov.HotkeyHits -ne $script:OvHits) { $script:OvHits = $script:Ov.HotkeyHits; $script:OvHidden = -not $script:OvHidden; Update-Overlay -Force } } catch {}
    # 시세가 바뀌어도 시세/전리품 탭을 보고 있을 때만 화면을 다시 그림 (다른 탭은 바뀔 게 없는데 그리느라 멈칫했음)
    try { if (Poll-Price) { if ($script:HelperRedraw -or $script:Cfg.Tab -in 'price', 'loot') { Update-View }; $script:HelperRedraw = $false } } catch {}
    try { if ($script:OneShow -and $script:OneShow.WaitOne(0)) { [void]$script:OneAck.Set(); if ($form.WindowState -eq 'Minimized') { $form.WindowState = $(if ($script:Cfg.Fill) { 'Maximized' } else { 'Normal' }) }; $tm = $form.TopMost; $form.TopMost = $true; $form.TopMost = $tm; $form.Activate() } } catch {}
    try { Poll-OvKeys } catch {}
})

$form.Add_FormClosing({
    $timer.Stop(); $askTimer.Stop(); $ovTimer.Stop(); if ($script:AskProc) { try { $script:AskProc.Kill() } catch {} }
    if ($script:Ov) { try { $script:Ov.Close(); $script:Ov.Dispose() } catch {} }
    if ($script:PcOv) { try { $script:PcOv.Close(); $script:PcOv.Dispose() } catch {} }
    if ($script:Http) { try { $script:Http.Dispose() } catch {} }
    $b = $form.Bounds; if ($form.WindowState -ne 'Normal') { $b = $form.RestoreBounds }
    if ($b.Width -gt 0) { $script:Cfg.X = $b.X; $script:Cfg.Y = $b.Y; $script:Cfg.W = $b.Width; $script:Cfg.H = $b.Height }
    $script:Cfg.Fill = ($form.WindowState -eq 'Maximized')
    Save-Cfg
})

$form.Add_Shown({
    try { Init-MapVar; Initialize-Log; Init-Overlay; Update-View; $timer.Start(); $ovTimer.Start(); Update-Overlay -Force }
    finally { if ($script:Splash) { try { $script:Splash.Stop() } catch {}; $script:Splash = $null; try { $form.Activate() } catch {} } }
})

if ($SelfTestLog) {
    # 개발용: 화면의 링크/버튼을 실제 클릭처럼 눌러 보고(click 이벤트) 상태를 기록
    $script:Steps = New-Object Collections.Queue
    foreach ($u in @('tab/build', 'bview/tree', 'ZOOM', 'stage/3', 'bview/info', 'SELECT', 'stage/0', 'lvl/down', 'stage/auto', 'fill', 'fill', 'tab/act', 'check/a1_beira', 'check/a1_beira', 'done')) { $script:Steps.Enqueue($u) }
    if ($env:PANEL_OVTEST) { $script:Steps.Clear(); foreach ($u in @('tab/act', 'AREA:G1_4', 'OVSNAP', 'HOTKEY', 'OVSTATE', 'HOTKEY', 'OVSTATE', 'CLICKTEXT:좌우 반전', 'OVSNAP', 'CLICKTEXT:초기화', 'CLICKTEXT:▶', 'OVSTATE', 'SNAP', 'done')) { $script:Steps.Enqueue($u) } }
    if ($env:PANEL_BFTEST) { $script:Steps.Clear(); foreach ($u in @('tab/build', 'importopen', 'CLICKTEXT:다운로드한 플래너 파일 넣기', 'SNAP', 'done')) { $script:Steps.Enqueue($u) } }
    if ($env:PANEL_IMPTEST) { $script:Steps.Clear(); foreach ($u in @('tab/build', 'importopen', 'CLICKTEXT:클립보드에서 가져오기', 'importopen', 'SETIMP:https://poe.ninja/poe2/builds/standard/character/Babalao-2774/NoGrimFeast', 'CLICKTEXT:추가', 'SNAP', 'done')) { $script:Steps.Enqueue($u) } }
    if ($env:PANEL_UITEST) { $script:Steps.Clear(); foreach ($u in @('tab/act', 'SNAPN:ui_act', 'help/zone', 'help/ov', 'SNAPN:ui_act_help', 'tab/price', 'help/price', 'SNAPN:ui_price_help', 'tab/build', 'help/imp', 'SNAPN:ui_build_help', 'done')) { $script:Steps.Enqueue($u) } }
    if ($env:PANEL_LOOTTEST) { $script:Steps.Clear(); foreach ($u in @('tab/loot', 'KEY:13', 'PCSTATE', 'PCSTATE', 'PCSTATE', 'PCSTATE', 'HTML:loot_live', 'tab/price', 'HTML:price_live', 'done')) { $script:Steps.Enqueue($u) } }
    if ($env:PANEL_SETTEST) { $script:Steps.Clear(); foreach ($u in @('tab/price', 'tab/settings', 'KEYSTATE', 'SNAPN:set_1', 'key/set:price:Ctrl+F5', 'KEYSTATE', 'key/set:map:Q', 'KEYSTATE', 'key/set:up:F3', 'KEYSTATE', 'key/set:pop:Num5', 'KEYSTATE', 'SNAPN:set_2', 'KEY:8', 'KEYSTATE', 'key/def:pop', 'KEYSTATE', 'tab/price', 'help/price', 'SNAPN:set_price', 'tab/settings', 'key/reset', 'KEYSTATE', 'done')) { $script:Steps.Enqueue($u) } }
    if ($env:PANEL_KEYTEST) { $script:Steps.Clear(); foreach ($u in @('tab/act', 'KEY:9', 'OVQ', 'KEY:9', 'OVQ', 'KEY:11', 'KEY:11', 'KEY:10', 'KEY:12', 'KEY:12', 'tab/price', 'SNAPN:price_theme', 'done')) { $script:Steps.Enqueue($u) } }
    if ($env:PANEL_F2TEST -and -not $env:PANEL_LOOTTEST) { $script:Steps.Clear(); foreach ($u in @('tab/price', 'CLIPCHECK', 'F2', 'PCSTATE', 'PCSTATE', 'PCSTATE', 'CLIPCHECK', 'SNAPN:f2_live', 'done')) { $script:Steps.Enqueue($u) } }
    if ($env:PANEL_PRICETEST) { $script:Steps.Clear(); foreach ($u in @('tab/price', 'CLIP:uniq', 'PCSTATE', 'PCSTATE', 'PCSTATE', 'PCSNAP', 'SNAPN:price_live', 'CLIP:cur', 'PCSTATE', 'PCSTATE', 'PCSTATE', 'SNAPN:price_live2', 'tab/build', 'bview/cmp', 'SNAPN:cmp_live', 'bview/info', 'tab/act', 'SNAPN:act_live', 'done')) { $script:Steps.Enqueue($u) } }
    if ($env:PANEL_CHARTEST) { $cn = @($env:PANEL_CHARTEST -split ','); $script:Steps.Clear(); foreach ($u in @('tab/act', "CHAR:$($cn[0])", 'CHAR:__others', 'SNAP', 'CHAR:__others', "CHAR:$($cn[-1])", 'done')) { $script:Steps.Enqueue($u) } }
    if ($ChatTest) { $script:Steps.Clear(); foreach ($u in @('tab/build', 'chat/toggle', 'TYPE', 'reload', 'ASK', 'WAIT', 'SNAP', 'chat/new', 'chat/toggle', 'done')) { $script:Steps.Enqueue($u) } }
    $st = New-Object Windows.Forms.Timer; $st.Interval = 1500
    $st.Add_Tick({
        if ($script:Steps.Peek() -eq 'WAIT' -and $script:AskProc) { Add-Content -Path $SelfTestLog -Value "  waiting $([int]((Get-Date) - $script:AskStart).TotalSeconds)s" -Encoding UTF8; return }
        $u = $script:Steps.Dequeue()
        $state = "tab=$($script:Cfg.Tab) target=$($script:Cfg.Target) lv=$(Get-CurLevel) stage=$($script:StageOverride) checks=$($script:Cfg.Checks -join ',') state=$($form.WindowState) char=$($script:Cfg.Char) imp=$($script:ImportOpen) msg=$($script:ImportMsg.Text)"
        Add-Content -Path $SelfTestLog -Value "$u | before: $state" -Encoding UTF8
        if ($u -eq 'done') { $st.Stop(); $form.Close(); return }
        try {
            if ($u -like 'CLICKTEXT:*') {
                $want = $u.Substring(10); $hit = $null; foreach ($el in $wb.Document.GetElementsByTagName('a')) { if ($el.InnerText -eq $want) { $hit = $el; break } }
                if ($hit) { [void]$hit.InvokeMember('click') } else { Add-Content -Path $SelfTestLog -Value "  (no link: $want)" -Encoding UTF8 }
            } elseif ($u -like 'SETIMP:*') {
                $el = $wb.Document.GetElementById('imp'); if ($el) { $el.SetAttribute('value', $u.Substring(7)) } else { Add-Content -Path $SelfTestLog -Value '  (no input box)' -Encoding UTF8 }
            } elseif ($u -like 'CHAR:*') {
                $val = $u.Substring(5)
                [void]$wb.Document.InvokeScript('eval', @("var s=document.getElementsByTagName('select')[0]; for(var i=0;i<s.options.length;i++){ if(s.options[i].value=='$val'){ s.selectedIndex=i } } s.onchange();"))
                Add-Content -Path $SelfTestLog -Value "  options: $(@($wb.Document.GetElementsByTagName('option')).Count) groups: $((@($wb.Document.GetElementsByTagName('optgroup')) | ForEach-Object { $_.GetAttribute('label') }) -join ' | ')" -Encoding UTF8
            } elseif ($u -like 'AREA:*') {
                $script:Area = Get-AreaInfo $u.Substring(5); $script:GuidePick = -1; Update-View; Update-Overlay -Force
            } elseif ($u -eq 'HOTKEY') { $script:Ov.TestHotkey()
            } elseif ($u -eq 'OVSTATE') {
                $zv = Get-ZoneView
                Add-Content -Path $SelfTestLog -Value "  overlay visible=$($script:Ov.Visible) hidden=$($script:OvHidden) keyOk=$($script:OvKeyOk) bounds=$($script:Ov.Bounds) chapter=$($zv.Ch.Title) map=$($zv.MapId) xf=$((Get-MapXf $zv.MapId).Key)" -Encoding UTF8
            } elseif ($u -eq 'OVSNAP') {
                $b = $script:Ov.Bounds
                Add-Content -Path $SelfTestLog -Value "  overlay visible=$($script:Ov.Visible) bounds=$b exstyle-clickthrough=$((([Int64]$script:Ov.GetType().GetProperty('CreateParams', [Reflection.BindingFlags]'NonPublic,Instance').GetValue($script:Ov).ExStyle) -band 0x20) -ne 0)" -Encoding UTF8
                if ($b.Width -gt 10) { $bmp = New-Object Drawing.Bitmap($b.Width, $b.Height); $g = [Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen($b.Location, [Drawing.Point]::Empty, $b.Size); $g.Dispose(); $n = 1; while (Test-Path (Join-Path (Split-Path $SelfTestLog) "ov_live$n.png")) { $n++ }; $bmp.Save((Join-Path (Split-Path $SelfTestLog) "ov_live$n.png")); $bmp.Dispose() }
            } elseif ($u -eq 'TYPE') {
                [void]$wb.Document.InvokeScript('eval', @('var q=document.getElementById("q");q.value="입력중인 글자";q.focus();'))
            } elseif ($u -eq 'reload') {
                $hit = $null; foreach ($el in $wb.Document.GetElementsByTagName('a')) { if ($el.GetAttribute('href') -like "*app://reload'*") { $hit = $el } }; [void]$hit.InvokeMember('click')
                $st.Interval = 4000
            } elseif ($u -eq 'ASK') {
                $st.Interval = 1500
                Add-Content -Path $SelfTestLog -Value "  draft after reload: [$($wb.Document.GetElementById('q').GetAttribute('value'))] focus=$($script:QFocus)" -Encoding UTF8
                [void]$wb.Document.InvokeScript('eval', @('document.getElementById("q").value="지금 내 상황에서 제일 먼저 할 일 두 가지만 짧게";'))
                foreach ($el in $wb.Document.GetElementsByTagName('a')) { if ($el.InnerText -eq '보내기') { [void]$el.InvokeMember('click'); break } }
            } elseif ($u -eq 'WAIT') {
                $last = $script:Chat[$script:Chat.Count - 1]
                Add-Content -Path $SelfTestLog -Value "  answer [$($last.Role)] in $([int]((Get-Date) - $script:AskStart).TotalSeconds)s: $($last.Text)" -Encoding UTF8
                Add-Content -Path $SelfTestLog -Value "  bubbles on page: $(@($wb.Document.GetElementById('msgs').GetElementsByTagName('div') | Where-Object { $_.GetAttribute('className') -like 'msg*' }).Count) pending=$([bool]$wb.Document.GetElementById('pend'))" -Encoding UTF8
            } elseif ($u -like 'CLIP:*') {
                [Windows.Forms.Clipboard]::SetText([IO.File]::ReadAllText((Join-Path $env:PANEL_PRICEDIR ($u.Substring(5) + '.txt')), [Text.Encoding]::UTF8))
            } elseif ($u -like 'KEY:*') { $script:Ov.TestHotkeyId([int]$u.Substring(4)); [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 400; [Windows.Forms.Application]::DoEvents(); Add-Content -Path $SelfTestLog -Value "  overlay=$($script:Cfg.Overlay) alpha=$($script:Cfg.OvAlpha) pricePopup=$($script:Cfg.PricePopup) keysOn=$($script:OvKeysOn) keysFail=$($script:OvKeysFail)" -Encoding UTF8
            } elseif ($u -like 'HTML:*') { [IO.File]::WriteAllText((Join-Path (Split-Path -Parent $SelfTestLog) ($u.Substring(5) + '.html')), (Render-Page), (New-Object Text.UTF8Encoding($true)))
            } elseif ($u -eq 'KEYSTATE') { Add-Content -Path $SelfTestLog -Value "  keys: $(($KeyDefs.Keys | ForEach-Object { "$_=$(Get-Key $_)" }) -join ' ') | msg=$($script:KeyMsg) | f2on=$($script:F2On) ovkeys=$($script:OvKeysOn) fail=$($script:KeyFail.Keys -join ',') saved=$(($script:Cfg['Hotkeys'].Keys | ForEach-Object { "$_=$($script:Cfg['Hotkeys'][$_])" }) -join ',')" -Encoding UTF8
            } elseif ($u -eq 'OVQ') { Add-Content -Path $SelfTestLog -Value "  later: overlay=$($script:Cfg.Overlay) visible=$($script:Ov.Visible) hits9=$($script:Ov.Hits[9]) seen=$($script:OvKeyHits[0])" -Encoding UTF8
            } elseif ($u -eq 'F2') { $script:Ov.TestHotkeyId(8)
            } elseif ($u -eq 'CLIPCHECK') {
                $ct = ''; try { $ct = [Windows.Forms.Clipboard]::GetText() } catch {}; Add-Content -Path $SelfTestLog -Value "  clipboard now: [$($ct.Substring(0, [Math]::Min(40, $ct.Length)))] f2on=$($script:F2On) f2fail=$($script:F2Fail) league=$(Get-TradeLeague)" -Encoding UTF8
            } elseif ($u -eq 'PCSTATE') {
                Add-Content -Path $SelfTestLog -Value "  pc stage=$($script:PC.Stage) msg=$($script:PC.Msg) hist=$($script:PCHist.Count) popup=$(if ($script:PcOv) { "$($script:PcOv.Visible) $($script:PcOv.Bounds)" })" -Encoding UTF8
            } elseif ($u -eq 'PCSNAP') {
                if ($script:PcOv -and $script:PcOv.Visible) { $b = $script:PcOv.Bounds; $bmp = New-Object Drawing.Bitmap($b.Width, $b.Height); $g = [Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen($b.Location, [Drawing.Point]::Empty, $b.Size); $g.Dispose(); $bmp.Save((Join-Path (Split-Path $SelfTestLog) 'price_popup_live.png')); $bmp.Dispose() }
            } elseif ($u -like 'key/*') { Queue-Command "app://$u"; Start-Sleep -Milliseconds 300; [Windows.Forms.Application]::DoEvents()
            } elseif ($u -like 'SNAPN:*') {
                $b = $form.Bounds; $bmp = New-Object Drawing.Bitmap($b.Width, $b.Height); $g = [Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen($b.Location, [Drawing.Point]::Empty, $b.Size)
                $bmp.Save((Join-Path (Split-Path $SelfTestLog) ($u.Substring(6) + '.png')), [Drawing.Imaging.ImageFormat]::Png); $g.Dispose(); $bmp.Dispose()
            } elseif ($u -eq 'SNAP') {
                $b = $form.Bounds; $bmp = New-Object Drawing.Bitmap($b.Width, $b.Height); $g = [Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen($b.Location, [Drawing.Point]::Empty, $b.Size)
                $bmp.Save((Join-Path (Split-Path $SelfTestLog) 'chat_live.png'), [Drawing.Imaging.ImageFormat]::Png); $g.Dispose(); $bmp.Dispose()
            } elseif ($u -eq 'ZOOM') {
                foreach ($el in $wb.Document.GetElementsByTagName('a')) { if ($el.InnerText -like '확대*') { [void]$el.InvokeMember('click'); break } }
                Add-Content -Path $SelfTestLog -Value "  canvas: $(@($wb.Document.GetElementsByTagName('canvas')).Count)" -Encoding UTF8
            } elseif ($u -eq 'SELECT') {
                $sel = $wb.Document.GetElementsByTagName('select')
                Add-Content -Path $SelfTestLog -Value "  selects on page: $($sel.Count)" -Encoding UTF8
                if ($sel.Count) { [void]$wb.Document.InvokeScript('eval', @('var s=document.getElementsByTagName("select")[0]; for(var i=0;i<s.options.length;i++){ if(s.options[i].value.indexOf("Trinity")>=0){ s.selectedIndex=i } } s.onchange();')) }
            } else {
                $hit = $null
                foreach ($el in $wb.Document.GetElementsByTagName('a')) { if ($el.GetAttribute('href') -like "*app://$u'*") { $hit = $el; break } }
                if ($hit) { [void]$hit.InvokeMember('click') } else { Add-Content -Path $SelfTestLog -Value "  (link not on page: $u)" -Encoding UTF8 }
            }
        } catch { Add-Content -Path $SelfTestLog -Value "  ERR $($_.Exception.Message)" -Encoding UTF8 }
    })
    $st.Start()
}
[void]$form.ShowDialog()