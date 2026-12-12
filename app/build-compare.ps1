# POE2 빌드 비교 도구
# 내 POB 코드와 목표 POB 코드를 비교해서 HTML 결과 페이지를 만듭니다.
# 사용: 빌드비교.bat 더블클릭  (또는 -MyXml/-TargetXml 로 테스트)
param(
    [string]$MyXml,
    [string]$TargetXml,
    [switch]$NoGui,
    [switch]$NoOpen,
    [switch]$LibOnly   # 다른 스크립트(가이드 패널)에서 함수만 불러갈 때
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Web.Extensions
try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch {}

$ScriptDir    = Split-Path -Parent $MyInvocation.MyCommand.Path
$PobAppDir    = Join-Path $env:APPDATA 'Path of Building Community (PoE2)'
$PobBuildsDir = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'Path of Building (PoE2)\Builds'
$OutDir       = Join-Path $ScriptDir '결과'
$StateFile    = Join-Path $ScriptDir 'last.json'
$Inv          = [Globalization.CultureInfo]::InvariantCulture

function Esc($s) { if ($null -eq $s) { return '' }; [System.Net.WebUtility]::HtmlEncode([string]$s) }

# ---------------------------------------------------------------- 코드 → XML
function Get-PobXmlFromCode([string]$code) {
    $code = "$code".Trim()
    if (-not $code) { throw '코드가 비어 있어요.' }
    if ($code -match 'pobb\.in/([A-Za-z0-9_-]+)') {
        $id = $Matches[1]
        try { $resp = Invoke-WebRequest -UseBasicParsing -Uri "https://pobb.in/$id/raw" -TimeoutSec 20 }
        catch { throw "pobb.in 링크에서 코드를 가져오지 못했어요. ($($_.Exception.Message))" }
        $content = $resp.Content
        if ($content -is [byte[]]) { $content = [Text.Encoding]::UTF8.GetString($content) }
        $code = "$content".Trim()
    } elseif ($code -match '^https?://') {
        throw '이 링크는 지원하지 않아요. POB 코드나 pobb.in 링크를 넣어주세요.'
    }
    $c = ($code -replace '\s', '').Replace('-', '+').Replace('_', '/')
    while ($c.Length % 4) { $c += '=' }
    try { $bytes = [Convert]::FromBase64String($c) }
    catch { throw 'POB 코드 형식이 아니에요. POB에서 [생성] → [복사]한 코드를 그대로 붙여넣어 주세요.' }
    $ms = New-Object IO.MemoryStream(, $bytes); $ms.Position = 2
    $ds = New-Object IO.Compression.DeflateStream($ms, [IO.Compression.CompressionMode]::Decompress)
    $sr = New-Object IO.StreamReader($ds, [Text.Encoding]::UTF8)
    try { return $sr.ReadToEnd() }
    catch { throw 'POB 코드를 풀지 못했어요. 코드가 중간에 잘리지 않았는지 확인해 주세요.' }
    finally { $sr.Dispose() }
}

# ---------------------------------------------------------------- 패시브 트리 데이터
$script:TreeCache = @{}; $script:TreeZipVers = $null
# 트리 자료 찾기: POB 폴더(TreeData\<버전>\tree.json)와 빌드자료.zip(tree_<버전>.json). 버전을 안 주면 가장 새 것
function Get-TreeJson([string]$ver) {
    $zf = Join-Path $PSScriptRoot '빌드자료.zip'
    if ($null -eq $script:TreeZipVers) {
        $script:TreeZipVers = @()
        if (Test-Path -LiteralPath $zf) { try { Add-Type -AssemblyName System.IO.Compression.FileSystem; $z = [IO.Compression.ZipFile]::OpenRead($zf); try { $script:TreeZipVers = @($z.Entries | Where-Object { $_.Name -match '^tree_\d+_\d+\.json$' } | ForEach-Object { $_.Name -replace '^tree_|\.json$', '' }) } finally { $z.Dispose() } } catch {} }
    }
    $root = Join-Path $PobAppDir 'TreeData'; $has = @()
    if (Test-Path -LiteralPath $root) { $has = @(Get-ChildItem -LiteralPath $root -Directory | Where-Object { $_.Name -match '^\d+_\d+$' -and (Test-Path -LiteralPath (Join-Path $_.FullName 'tree.json')) } | ForEach-Object { $_.Name }) }
    # 버전이 정해진 코드는 그 버전 데이터만 씀 (버전마다 노드 번호가 달라질 수 있어서 다른 버전으로 대신하지 않음)
    if (-not $ver) { $ver = @($has + $script:TreeZipVers | Select-Object -Unique | Sort-Object { [int]($_.Split('_')[0]) }, { [int]($_.Split('_')[1]) })[-1]; if (-not $ver) { return $null } }
    if ($script:TreeCache.ContainsKey($ver)) { return $script:TreeCache[$ver] }
    $txt = ''
    if ($has -contains $ver) { $txt = [IO.File]::ReadAllText((Join-Path $root "$ver\tree.json")) }
    elseif ($script:TreeZipVers -contains $ver) { $z = [IO.Compression.ZipFile]::OpenRead($zf); try { $sr = New-Object IO.StreamReader($z.GetEntry("tree_$ver.json").Open(), [Text.Encoding]::UTF8); $txt = $sr.ReadToEnd(); $sr.Dispose() } finally { $z.Dispose() } }
    else { return $null }
    $ser = New-Object System.Web.Script.Serialization.JavaScriptSerializer; $ser.MaxJsonLength = [int]::MaxValue; $ser.RecursionLimit = 1000
    $d = $ser.DeserializeObject($txt); $d['ver'] = $ver; $script:TreeCache[$ver] = $d
    $d
}
function Get-TreeNodes([string]$ver) { $d = Get-TreeJson $ver; if ($d) { return $d['nodes'] }; $null }

function Get-NodeInfo($nodes, [string]$id) {
    if (-not $nodes -or -not $nodes.ContainsKey($id)) { return $null }
    $n = $nodes[$id]
    $isN = $n.ContainsKey('isNotable') -and $n['isNotable']
    $isK = $n.ContainsKey('isKeystone') -and $n['isKeystone']
    $asc = $n.ContainsKey('ascendancyName') -and $n['ascendancyName']
    if ($isK) { $kind = 'key' } elseif ($asc -and $isN) { $kind = 'asc' } elseif ($isN) { $kind = 'not' } else { $kind = 'small' }
    $stats = ''
    if ($n.ContainsKey('stats') -and $n['stats']) { $stats = (@($n['stats']) | ForEach-Object { [string]$_ }) -join ' / ' }
    [pscustomobject]@{ Id = $id; Kind = $kind; Name = [string]$n['name']; Stats = $stats }
}

# ---------------------------------------------------------------- 아이템 파싱
function Parse-PobItem([string]$raw) {
    $lines = @($raw -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    $rarity = 'NORMAL'; $i = 0
    if ($lines.Count -gt 0 -and $lines[0] -match '^Rarity:\s*(\S+)') { $rarity = $Matches[1].ToUpper(); $i = 1 }
    $name = ''; if ($i -lt $lines.Count) { $name = $lines[$i] }; $i++
    $base = ''
    if ($rarity -in 'RARE', 'UNIQUE' -and $i -lt $lines.Count) { $base = $lines[$i]; $i++ }
    $skip = '^(Unique ID|Item Level|Quality|Sockets|LevelReq|Level:|Implicits|Rune:|Prefix:|Suffix:|Crafted:|Selected Variant|Variant:|League:|Has Alt Variant|Catalyst|Radius:|Limited to|Requires)'
    $mods = @(); $corrupted = $false
    for (; $i -lt $lines.Count; $i++) {
        $l = $lines[$i]
        if ($l -match $skip) { continue }
        if ($l -eq 'Corrupted') { $corrupted = $true; continue }
        $tag = ''
        foreach ($t in 'enchant', 'rune', 'fractured', 'desecrated', 'crafted', 'implicit') { if ($l -match "\{$t\}") { $tag = $t; break } }
        $text = ($l -replace '\{[^}]*\}', '').Trim()
        if ($text) { $mods += [pscustomobject]@{ Text = $text; Tag = $tag } }
    }
    [pscustomobject]@{ Rarity = $rarity; Name = $name; Base = $base; Mods = $mods; Corrupted = $corrupted }
}

# ---------------------------------------------------------------- 빌드 읽기
function Read-PobBuild([string]$xmlText, [string]$label) {
    [xml]$doc = $xmlText
    $root = $doc.DocumentElement
    $build = $root.SelectSingleNode('Build')
    if (-not $build) { throw "$label 코드에서 빌드 정보를 찾지 못했어요." }

    $stats = @{}
    foreach ($s in $build.SelectNodes('PlayerStat')) {
        $v = 0.0
        if ([double]::TryParse($s.GetAttribute('value'), [Globalization.NumberStyles]::Float, $Inv, [ref]$v)) { $stats[$s.GetAttribute('stat')] = $v }
    }
    foreach ($k in 'FullDPS', 'CombinedDPS', 'TotalDPS') { if ($stats.ContainsKey($k) -and $stats[$k] -gt 0) { $stats['DPS'] = $stats[$k]; break } }

    # 스킬
    $mainIdx = 0; [void][int]::TryParse($build.GetAttribute('mainSocketGroup'), [ref]$mainIdx)
    $groups = @()
    $sk = $root.SelectSingleNode('Skills')
    if ($sk) {
        $set = $null; $act = $sk.GetAttribute('activeSkillSet')
        if ($act) { $set = $sk.SelectSingleNode("SkillSet[@id='$act']") }
        if (-not $set) { $set = $sk.SelectSingleNode('SkillSet') }
        if (-not $set) { $set = $sk }
        $i = 0
        foreach ($g in $set.SelectNodes('Skill')) {
            $i++
            $gems = @()
            foreach ($gem in $g.SelectNodes('Gem')) {
                $n = $gem.GetAttribute('nameSpec'); if (-not $n) { continue }
                $isSup = ($gem.GetAttribute('gemId') -match 'Support') -or ($gem.GetAttribute('skillId') -match '^Support')
                $gems += [pscustomobject]@{ Name = $n; Level = $gem.GetAttribute('level'); Quality = $gem.GetAttribute('quality'); Support = $isSup }
            }
            if ($gems.Count -eq 0) { continue }
            $actives = @($gems | Where-Object { -not $_.Support })
            if ($actives.Count -eq 0) { $actives = @($gems[0]) }
            $groups += [pscustomobject]@{
                Main = ($i -eq $mainIdx); Slot = $g.GetAttribute('slot')
                Active = $actives[0].Name; Gems = $gems
                Supports = @($gems | Where-Object { $_.Support } | ForEach-Object { $_.Name })
            }
        }
    }
    $main = $groups | Where-Object { $_.Main } | Select-Object -First 1
    $mainName = ''; if ($main) { $mainName = $main.Active }

    # 아이템
    $items = @{}; $slots = @()
    $it = $root.SelectSingleNode('Items')
    if ($it) {
        foreach ($x in $it.SelectNodes('Item')) { $items[$x.GetAttribute('id')] = $x.InnerText }
        $set = $null; $act = $it.GetAttribute('activeItemSet')
        if ($act) { $set = $it.SelectSingleNode("ItemSet[@id='$act']") }
        if (-not $set) { $set = $it.SelectSingleNode('ItemSet') }
        if (-not $set) { $set = $it }
        foreach ($sl in $set.SelectNodes('Slot')) {
            $id = $sl.GetAttribute('itemId')
            if ($id -and $id -ne '0' -and $items.ContainsKey($id)) {
                $slots += [pscustomobject]@{ Slot = $sl.GetAttribute('name'); Item = (Parse-PobItem $items[$id]) }
            }
        }
    }

    # 패시브
    $nodeIds = @(); $ver = ''; $jewels = @()
    $tree = $root.SelectSingleNode('Tree')
    if ($tree) {
        $specs = $tree.SelectNodes('Spec'); $ai = 1; [void][int]::TryParse($tree.GetAttribute('activeSpec'), [ref]$ai)
        $spec = $null
        if ($specs.Count -ge $ai -and $ai -ge 1) { $spec = $specs[$ai - 1] } elseif ($specs.Count -gt 0) { $spec = $specs[0] }
        if ($spec) {
            $ver = $spec.GetAttribute('treeVersion')
            $nodeIds = @($spec.GetAttribute('nodes') -split ',' | Where-Object { $_ })
            foreach ($so in $spec.SelectNodes('Sockets/Socket')) {
                $id = $so.GetAttribute('itemId')
                if ($id -and $id -ne '0' -and $items.ContainsKey($id)) { $jewels += (Parse-PobItem $items[$id]) }
            }
        }
    }

    [pscustomobject]@{
        Label = $label
        Class = $build.GetAttribute('className'); Ascend = $build.GetAttribute('ascendClassName'); Level = $build.GetAttribute('level')
        Stats = $stats; Skills = $groups; MainSkill = $mainName
        Items = $slots; TreeVersion = $ver; Nodes = $nodeIds; Jewels = $jewels
    }
}

# ---------------------------------------------------------------- 수치 표
$StatDefs = @(
    @{ H = '공격' }
    @{ K = 'DPS'; L = 'DPS (메인 스킬)'; B = 'high'; F = 'int' }
    @{ K = 'CritChance'; L = '치명타 확률'; B = 'high'; F = 'pct' }
    @{ K = 'CritMultiplier'; L = '치명타 피해 배율'; B = 'high'; F = 'mult' }
    @{ K = 'Speed'; L = '공격/시전 속도 (초당)'; B = 'high'; F = 'dec' }
    @{ H = '생존' }
    @{ K = 'TotalEHP'; L = '유효 체력 (EHP)'; B = 'high'; F = 'int' }
    @{ K = 'Life'; L = '생명력'; B = 'high'; F = 'int' }
    @{ K = 'EnergyShield'; L = '에너지 보호막'; B = 'high'; F = 'int' }
    @{ K = 'Mana'; L = '마나'; B = 'high'; F = 'int' }
    @{ K = 'Spirit'; L = '정신력'; B = 'high'; F = 'int' }
    @{ K = 'Evasion'; L = '회피'; B = 'high'; F = 'int' }
    @{ K = 'EvadeChance'; L = '회피 확률'; B = 'high'; F = 'pct' }
    @{ K = 'DeflectChance'; L = '튕겨내기 확률'; B = 'high'; F = 'pct' }
    @{ K = 'Armour'; L = '방어도'; B = 'high'; F = 'int' }
    @{ K = 'PhysicalDamageReduction'; L = '물리 피해 감소'; B = 'high'; F = 'pct' }
    @{ K = 'LifeRegenRecovery'; L = '생명력 재생 (초당)'; B = 'high'; F = 'dec' }
    @{ H = '저항 (최대 75%)' }
    @{ K = 'FireResist'; L = '화염 저항'; B = 'res'; F = 'pct' }
    @{ K = 'ColdResist'; L = '냉기 저항'; B = 'res'; F = 'pct' }
    @{ K = 'LightningResist'; L = '번개 저항'; B = 'res'; F = 'pct' }
    @{ K = 'ChaosResist'; L = '카오스 저항'; B = 'chaos'; F = 'pct' }
    @{ H = '최대 허용치 (한 방에 버틸 수 있는 피해)' }
    @{ K = 'PhysicalMaximumHitTaken'; L = '물리'; B = 'high'; F = 'int' }
    @{ K = 'FireMaximumHitTaken'; L = '화염'; B = 'high'; F = 'int' }
    @{ K = 'ColdMaximumHitTaken'; L = '냉기'; B = 'high'; F = 'int' }
    @{ K = 'LightningMaximumHitTaken'; L = '번개'; B = 'high'; F = 'int' }
    @{ K = 'ChaosMaximumHitTaken'; L = '카오스'; B = 'high'; F = 'int' }
    @{ H = '기타' }
    @{ K = 'EffectiveMovementSpeedMod'; L = '이동 속도'; B = 'high'; F = 'ms' }
    @{ K = 'Str'; L = '힘'; B = 'none'; F = 'int' }
    @{ K = 'Dex'; L = '민첩'; B = 'none'; F = 'int' }
    @{ K = 'Int'; L = '지능'; B = 'none'; F = 'int' }
)

function Format-Stat($v, [string]$f) {
    if ($null -eq $v) { return '–' }
    switch ($f) {
        'pct'  { return ('{0:N1}%' -f $v) }
        'int'  { return ('{0:N0}' -f $v) }
        'mult' { return ('{0:N0}%' -f ($v * 100)) }
        'ms'   { return ('{0:+0.0;-0.0;0}%' -f (($v - 1) * 100)) }
        default { return ('{0:N2}' -f $v) }
    }
}
function Format-Diff($d, [string]$f) {
    if ($null -eq $d) { return '' }
    switch ($f) {
        'pct'  { return ('{0:+#,0.0;-#,0.0;0}%p' -f $d) }
        'int'  { return ('{0:+#,0;-#,0;0}' -f $d) }
        'mult' { return ('{0:+#,0;-#,0;0}%p' -f ($d * 100)) }
        'ms'   { return ('{0:+0.0;-0.0;0}%p' -f ($d * 100)) }
        default { return ('{0:+#,0.00;-#,0.00;0}' -f $d) }
    }
}
function Get-Rating($me, $tg, [string]$b) {
    if ($null -eq $me) { return '' }
    switch ($b) {
        'res'   { if ($me -ge 75) { return 'good' } else { return 'bad' } }
        'chaos' { if ($me -lt 0) { return 'bad' } elseif ($me -lt 75) { return 'mid' } else { return 'good' } }
        'high'  {
            if ($null -eq $tg) { return '' }
            if ($tg -le 0) { if ($me -ge $tg) { return 'good' } else { return 'bad' } }
            $r = $me / $tg
            if ($r -ge 0.95) { return 'good' } elseif ($r -ge 0.7) { return 'mid' } else { return 'bad' }
        }
        default { return '' }
    }
}

# ---------------------------------------------------------------- HTML
$SlotOrder = @('Weapon 1', 'Weapon 2', 'Weapon 1 Swap', 'Weapon 2 Swap', 'Helmet', 'Body Armour', 'Gloves', 'Boots', 'Amulet', 'Ring 1', 'Ring 2', 'Ring 3', 'Belt', 'Charm 1', 'Charm 2', 'Charm 3', 'Flask 1', 'Flask 2')
$SlotKo = @{
    'Weapon 1' = '무기'; 'Weapon 2' = '보조 무기'; 'Weapon 1 Swap' = '무기 (스왑)'; 'Weapon 2 Swap' = '보조 무기 (스왑)'
    'Helmet' = '투구'; 'Body Armour' = '갑옷'; 'Gloves' = '장갑'; 'Boots' = '신발'; 'Amulet' = '목걸이'
    'Ring 1' = '반지 1'; 'Ring 2' = '반지 2'; 'Ring 3' = '반지 3'; 'Belt' = '벨트'
    'Charm 1' = '부적 1'; 'Charm 2' = '부적 2'; 'Charm 3' = '부적 3'; 'Flask 1' = '생명력 플라스크'; 'Flask 2' = '마나 플라스크'
}
$TagKo = @{ enchant = '인챈트'; rune = '룬'; fractured = '분열'; desecrated = '모독'; crafted = '제작'; implicit = '고유' }

$Css = @'
:root{--bg:#f5f6f8;--card:#fff;--text:#1c1f26;--muted:#6b7280;--line:#e4e6eb;--accent:#4f46e5;
--good:#15803d;--goodbg:#dcfce7;--mid:#a16207;--midbg:#fef3c7;--bad:#b91c1c;--badbg:#fee2e2;
--uniq:#b45309;--rare:#a16207;--magic:#2563eb;--chip:#eef0f4}
@media (prefers-color-scheme:dark){:root{--bg:#0f1115;--card:#181b22;--text:#e6e8ec;--muted:#9aa1ad;--line:#2a2f3a;--accent:#818cf8;
--good:#4ade80;--goodbg:#14532d66;--mid:#facc15;--midbg:#713f1266;--bad:#f87171;--badbg:#7f1d1d66;
--uniq:#f59e0b;--rare:#fde047;--magic:#93c5fd;--chip:#242833}}
*{box-sizing:border-box}
body{margin:0;background:var(--bg);color:var(--text);font:15px/1.55 "Malgun Gothic","Apple SD Gothic Neo",system-ui,sans-serif}
.wrap{max-width:1180px;margin:0 auto;padding:24px 16px 60px}
h1{font-size:22px;margin:0 0 4px}
h2{font-size:18px;margin:0 0 14px}
.sub{color:var(--muted);font-size:13px}
.head{display:grid;grid-template-columns:1fr 1fr;gap:12px;margin:16px 0}
.who{background:var(--card);border:1px solid var(--line);border-radius:12px;padding:14px 16px}
.who b{font-size:16px}.who .tag{font-size:12px;color:var(--muted)}
.card{background:var(--card);border:1px solid var(--line);border-radius:12px;padding:18px;margin:16px 0}
nav{display:flex;gap:8px;flex-wrap:wrap;margin:8px 0}
nav a{padding:6px 12px;border-radius:999px;background:var(--card);border:1px solid var(--line);color:var(--text);text-decoration:none;font-size:13px}
.warn{list-style:none;margin:0;padding:0}
.warn li{padding:8px 12px;border-radius:8px;margin:6px 0}
.warn .bad{background:var(--badbg);color:var(--bad)}.warn .mid{background:var(--midbg);color:var(--mid)}.warn .good{background:var(--goodbg);color:var(--good)}
table{width:100%;border-collapse:collapse}
th,td{padding:7px 10px;border-bottom:1px solid var(--line);text-align:right;vertical-align:top}
th:first-child,td:first-child{text-align:left}
thead th{font-size:12px;color:var(--muted);font-weight:600}
tr.sec td{background:var(--chip);font-weight:700;text-align:left;font-size:13px}
td.good{color:var(--good);font-weight:700}td.mid{color:var(--mid);font-weight:700}td.bad{color:var(--bad);font-weight:700}
.dot{display:inline-block;width:8px;height:8px;border-radius:50%;margin-right:6px}
.dot.good{background:var(--good)}.dot.mid{background:var(--mid)}.dot.bad{background:var(--bad)}
.diffneg{color:var(--bad)}.diffpos{color:var(--good)}
.grid2{display:grid;grid-template-columns:1fr 1fr;gap:12px}
.slot{display:grid;grid-template-columns:110px 1fr 1fr;gap:12px;padding:12px 0;border-bottom:1px solid var(--line)}
.slot .lbl{font-weight:700;padding-top:2px}
.item .nm{font-weight:700}.item .bs{font-size:12px;color:var(--muted)}
.item.UNIQUE .nm{color:var(--uniq)}.item.RARE .nm{color:var(--rare)}.item.MAGIC .nm{color:var(--magic)}
.item ul{margin:6px 0 0;padding-left:16px;font-size:13px}
.item li.miss{color:var(--muted)}
.t{font-size:11px;padding:0 5px;border-radius:4px;background:var(--chip);color:var(--muted);margin-right:4px}
.corr{font-size:11px;color:var(--bad);margin-left:6px}
.empty{color:var(--muted);font-size:13px}
.chips{display:flex;flex-wrap:wrap;gap:6px}
.chip{padding:3px 9px;border-radius:999px;background:var(--chip);font-size:13px;cursor:default}
.chip.key{outline:2px solid var(--accent)}.chip.asc{outline:2px dashed var(--uniq)}
.chip.miss{background:var(--badbg);color:var(--bad)}
.pcol h3{font-size:14px;margin:0 0 8px}
.legend{font-size:12px;color:var(--muted);margin-top:10px}
.sk{padding:10px 0;border-bottom:1px solid var(--line)}
.sk .an{font-weight:700}.sk .an .main{font-size:11px;background:var(--accent);color:#fff;border-radius:4px;padding:1px 6px;margin-left:6px}
.sk .an.miss{color:var(--bad)}
.note{font-size:13px;color:var(--muted);margin-top:8px}
@media (max-width:760px){.head,.grid2{grid-template-columns:1fr}.slot{grid-template-columns:1fr}th,td{padding:6px}}
'@

function Render-Item($slotObj, $otherSlotObj) {
    if (-not $slotObj) { return '<div class="empty">비어 있음</div>' }
    $it = $slotObj.Item
    $otherTexts = @()
    if ($otherSlotObj) { $otherTexts = @($otherSlotObj.Item.Mods | ForEach-Object { $_.Text }) }
    $s = "<div class=""item $($it.Rarity)""><div class=""nm"">$(Esc $it.Name)"
    if ($it.Corrupted) { $s += '<span class="corr">타락</span>' }
    $s += '</div>'
    if ($it.Base) { $s += "<div class=""bs"">$(Esc $it.Base)</div>" }
    if ($it.Mods.Count) {
        $s += '<ul>'
        foreach ($m in $it.Mods) {
            $t = ''; if ($m.Tag -and $TagKo.ContainsKey($m.Tag)) { $t = "<span class=""t"">$($TagKo[$m.Tag])</span>" }
            $s += "<li>$t$(Esc $m.Text)</li>"
        }
        $s += '</ul>'
    }
    $s + '</div>'
}

function New-Report($me, $tg) {
    $sb = New-Object Text.StringBuilder
    function A($x) { [void]$sb.Append($x) }

    $meNodes = Get-TreeNodes $me.TreeVersion
    $tgNodes = Get-TreeNodes $tg.TreeVersion

    # ---- 경고/요약
    $warn = @()
    foreach ($r in @(@('FireResist', '화염'), @('ColdResist', '냉기'), @('LightningResist', '번개'))) {
        $v = $me.Stats[$r[0]]
        if ($null -ne $v -and $v -lt 75) { $warn += @{ C = 'bad'; T = "$($r[1]) 저항이 $('{0:N0}' -f $v)%예요. 75%까지 $('{0:N0}' -f (75 - $v))% 더 필요해요 (가장 먼저 채우세요)." } }
    }
    $cr = $me.Stats['ChaosResist']
    if ($null -ne $cr -and $cr -lt 0) { $warn += @{ C = 'bad'; T = "카오스 저항이 마이너스($('{0:N0}' -f $cr)%)예요." } }
    $ehpM = $me.Stats['TotalEHP']; $ehpT = $tg.Stats['TotalEHP']
    if ($ehpM -and $ehpT -and $ehpT -gt 0) {
        $p = $ehpM / $ehpT * 100
        if ($p -lt 70) { $warn += @{ C = 'bad'; T = "유효 체력(EHP)이 목표의 $('{0:N0}' -f $p)% 수준이에요. 방어 보강이 우선이에요." } }
        elseif ($p -lt 95) { $warn += @{ C = 'mid'; T = "유효 체력(EHP)이 목표의 $('{0:N0}' -f $p)% 수준이에요." } }
    }
    $dM = $me.Stats['DeflectChance']; $dT = $tg.Stats['DeflectChance']
    if ($dT -and $dT -gt 20 -and (-not $dM -or $dM -lt $dT / 2)) { $warn += @{ C = 'mid'; T = "목표 빌드는 튕겨내기 $('{0:N0}' -f $dT)%인데 내 캐릭터는 $('{0:N0}' -f [double]$dM)%예요." } }
    $dpsM = $me.Stats['DPS']; $dpsT = $tg.Stats['DPS']
    if ($me.MainSkill -and $tg.MainSkill -and $me.MainSkill -ne $tg.MainSkill) {
        $warn += @{ C = 'mid'; T = "메인 스킬이 달라요 (내 캐릭터: $($me.MainSkill) / 목표: $($tg.MainSkill)). DPS 숫자는 직접 비교하기 어려워요." }
    } elseif ($dpsM -and $dpsT -and $dpsT -gt 0 -and $dpsM / $dpsT -lt 0.7) {
        $warn += @{ C = 'mid'; T = "DPS가 목표의 $('{0:N0}' -f ($dpsM / $dpsT * 100))% 수준이에요." }
    }
    if ($me.Class -ne $tg.Class -or $me.Ascend -ne $tg.Ascend) {
        $warn += @{ C = 'bad'; T = "직업/전직이 달라요 ($($me.Ascend) ↔ $($tg.Ascend)). POE2는 직업을 바꿀 수 없어서 비교가 참고용이에요." }
    }
    if (-not $warn.Count) { $warn += @{ C = 'good'; T = '큰 문제는 없어요. 아래에서 세부 차이를 확인하세요.' } }

    $now = (Get-Date).ToString('yyyy-MM-dd HH:mm')
    A "<!doctype html><html lang=""ko""><head><meta charset=""utf-8""><meta name=""viewport"" content=""width=device-width,initial-scale=1""><title>빌드 비교</title><style>$Css</style></head><body><div class=""wrap"">"
    A "<h1>빌드 비교</h1><div class=""sub"">$now · POB 계산 수치 기준</div>"
    A '<div class="head">'
    foreach ($p in @(@($me, '내 캐릭터'), @($tg, '목표 빌드'))) {
        $b = $p[0]
        A "<div class=""who""><div class=""tag"">$($p[1])</div><b>$(Esc $b.Ascend) Lv$(Esc $b.Level)</b><div class=""sub"">$(Esc $b.Class) · 메인 스킬: $(Esc $b.MainSkill) · 패시브 $($b.Nodes.Count)포인트</div></div>"
    }
    A '</div>'
    A '<nav><a href="#sum">요약</a><a href="#stats">수치</a><a href="#items">장비</a><a href="#skills">스킬</a><a href="#tree">패시브</a></nav>'

    A '<div class="card" id="sum"><h2>먼저 볼 것</h2><ul class="warn">'
    foreach ($w in $warn) { A "<li class=""$($w.C)"">$(Esc $w.T)</li>" }
    A '</ul></div>'

    # ---- 수치
    A '<div class="card" id="stats"><h2>수치 비교</h2><table><thead><tr><th>항목</th><th>내 캐릭터</th><th>목표</th><th>차이</th></tr></thead><tbody>'
    foreach ($d in $StatDefs) {
        if ($d.H) { A "<tr class=""sec""><td colspan=""4"">$(Esc $d.H)</td></tr>"; continue }
        $mv = $me.Stats[$d.K]; $tv = $tg.Stats[$d.K]
        if ($null -eq $mv -and $null -eq $tv) { continue }
        $cls = Get-Rating $mv $tv $d.B
        $dot = ''; if ($cls) { $dot = "<span class=""dot $cls""></span>" }
        $diff = ''
        if ($null -ne $mv -and $null -ne $tv) {
            $dd = $mv - $tv; $dc = ''
            if ($d.B -ne 'none') { if ($dd -lt 0) { $dc = 'diffneg' } elseif ($dd -gt 0) { $dc = 'diffpos' } }
            $diff = "<span class=""$dc"">$(Format-Diff $dd $d.F)</span>"
        }
        A "<tr><td>$dot$(Esc $d.L)</td><td class=""$cls"">$(Format-Stat $mv $d.F)</td><td>$(Format-Stat $tv $d.F)</td><td>$diff</td></tr>"
    }
    A '</tbody></table><div class="legend"><span class="dot good"></span>목표와 비슷하거나 이상 <span class="dot mid"></span>목표의 70~95% <span class="dot bad"></span>목표의 70% 미만 / 저항 미달</div></div>'

    # ---- 장비
    A '<div class="card" id="items"><h2>장비 비교</h2><div class="slot"><div></div><div class="sub">내 캐릭터</div><div class="sub">목표 빌드</div></div>'
    $allSlots = @($me.Items + $tg.Items | ForEach-Object { $_.Slot } | Select-Object -Unique)
    $ordered = @($SlotOrder | Where-Object { $allSlots -contains $_ }) + @($allSlots | Where-Object { $SlotOrder -notcontains $_ } | Sort-Object)
    foreach ($sn in $ordered) {
        $mi = $me.Items | Where-Object { $_.Slot -eq $sn } | Select-Object -First 1
        $ti = $tg.Items | Where-Object { $_.Slot -eq $sn } | Select-Object -First 1
        $lbl = $sn; if ($SlotKo.ContainsKey($sn)) { $lbl = $SlotKo[$sn] }
        A "<div class=""slot""><div class=""lbl"">$(Esc $lbl)</div><div>$(Render-Item $mi $ti)</div><div>$(Render-Item $ti $mi)</div></div>"
    }
    if ($me.Jewels.Count -or $tg.Jewels.Count) {
        $jm = (@($me.Jewels | ForEach-Object { "<div class=""item $($_.Rarity)""><div class=""nm"">$(Esc $_.Name)</div><div class=""bs"">$(Esc $_.Base)</div></div>" }) -join '')
        $jt = (@($tg.Jewels | ForEach-Object { "<div class=""item $($_.Rarity)""><div class=""nm"">$(Esc $_.Name)</div><div class=""bs"">$(Esc $_.Base)</div></div>" }) -join '')
        if (-not $jm) { $jm = '<div class="empty">없음</div>' }; if (-not $jt) { $jt = '<div class="empty">없음</div>' }
        A "<div class=""slot""><div class=""lbl"">주얼</div><div>$jm</div><div>$jt</div></div>"
    }
    A '</div>'

    # ---- 스킬
    A '<div class="card" id="skills"><h2>스킬 · 서포트 젬</h2><div class="note">빨간색 = 목표 빌드에는 있는데 내 캐릭터에는 없는 스킬/서포트</div><div class="grid2">'
    foreach ($p in @(@($me, $tg, '내 캐릭터', $false), @($tg, $me, '목표 빌드', $true))) {
        $b = $p[0]; $o = $p[1]; $markMiss = $p[3]
        A "<div class=""pcol""><h3>$($p[2])</h3>"
        $sorted = @($b.Skills | Sort-Object { -[int]$_.Main })
        foreach ($g in $sorted) {
            $og = $o.Skills | Where-Object { $_.Active -eq $g.Active } | Select-Object -First 1
            $anCls = 'an'; if ($markMiss -and -not $og) { $anCls = 'an miss' }
            $mainTag = ''; if ($g.Main) { $mainTag = '<span class="main">메인</span>' }
            A "<div class=""sk""><div class=""$anCls"">$(Esc $g.Active)$mainTag</div>"
            if ($g.Supports.Count) {
                A '<div class="chips" style="margin-top:6px">'
                foreach ($s in $g.Supports) {
                    $c = 'chip'; if ($markMiss -and (-not $og -or $og.Supports -notcontains $s)) { $c = 'chip miss' }
                    A "<span class=""$c"">$(Esc $s)</span>"
                }
                A '</div>'
            }
            A '</div>'
        }
        if (-not $sorted.Count) { A '<div class="empty">스킬 정보 없음</div>' }
        A '</div>'
    }
    A '</div></div>'

    # ---- 패시브
    A '<div class="card" id="tree"><h2>패시브 차이 (주요 노드)</h2>'
    foreach ($p in @(@($me, $meNodes, '내 캐릭터'), @($tg, $tgNodes, '목표 빌드'))) {
        if (-not $p[1]) { A "<div class=""warn""><li class=""mid"">$($p[2]) 코드의 패시브 트리 버전($(Esc $p[0].TreeVersion)) 데이터가 설치된 POB에 없어요. POB를 최신 버전으로 업데이트하면 노드 이름이 보여요.</li></div>" }
    }
    if ($meNodes -or $tgNodes) {
        $setM = @{}; foreach ($n in $me.Nodes) { $setM[$n] = 1 }
        $setT = @{}; foreach ($n in $tg.Nodes) { $setT[$n] = 1 }
        $cols = @(
            @('목표에만 있음 (찍어야 할 것)', @($tg.Nodes | Where-Object { -not $setM.ContainsKey($_) }), $tgNodes),
            @('나에게만 있음 (빼도 되는 후보)', @($me.Nodes | Where-Object { -not $setT.ContainsKey($_) }), $meNodes),
            @('공통', @($me.Nodes | Where-Object { $setT.ContainsKey($_) }), $meNodes)
        )
        A '<div style="display:grid;grid-template-columns:repeat(auto-fit,minmax(280px,1fr));gap:16px">'
        foreach ($c in $cols) {
            $infos = @($c[1] | ForEach-Object { Get-NodeInfo $c[2] $_ } | Where-Object { $_ })
            $big = @($infos | Where-Object { $_.Kind -ne 'small' } | Sort-Object { @{ key = 0; asc = 1; not = 2 }[$_.Kind] }, Name)
            $small = @($infos | Where-Object { $_.Kind -eq 'small' }).Count
            A "<div class=""pcol""><h3>$($c[0])</h3><div class=""chips"">"
            foreach ($n in $big) { A "<span class=""chip $($n.Kind)"" title=""$(Esc $n.Stats)"">$(Esc $n.Name)</span>" }
            if (-not $big.Count) { A '<span class="empty">없음</span>' }
            A "</div><div class=""note"">그 외 일반 노드 $($small)개</div></div>"
        }
        A '</div><div class="legend">파란 테두리 = 키스톤 · 주황 점선 = 전직 노드 · 칩에 마우스를 올리면 효과가 보여요</div>'
        if ($me.TreeVersion -ne $tg.TreeVersion) { A "<div class=""note"">트리 버전이 달라요 (내 캐릭터 $($me.TreeVersion) / 목표 $($tg.TreeVersion)).</div>" }
    }
    A '</div>'
    A '<div class="sub">POE2 빌드 비교 도구 · 수치는 각 POB 코드에 저장된 계산 결과예요.</div></div></body></html>'
    $sb.ToString()
}

function Get-SafeName([string]$s) { ($s -replace '[\\/:*?"<>|]', '').Trim() }

function Invoke-Compare([string]$meXml, [string]$tgXml, [string]$tgName) {
    $me = Read-PobBuild $meXml '내 캐릭터'
    $tg = Read-PobBuild $tgXml '목표 빌드'
    if ($tgName) { $tg.Label = $tgName }
    $html = New-Report $me $tg
    if ($tgName) { $html = $html.Replace('<h1>빌드 비교</h1>', "<h1>빌드 비교 · $(Esc $tgName)</h1>") }
    if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory -Path $OutDir | Out-Null }
    $nm = $tgName; if (-not $nm) { $nm = "$($me.Ascend)_vs_$($tg.Ascend)" }
    $path = Join-Path $OutDir ("비교_{0}_{1}.html" -f (Get-Date -Format 'yyyyMMdd_HHmmss'), (Get-SafeName $nm))
    [IO.File]::WriteAllText($path, $html, (New-Object Text.UTF8Encoding($true)))
    return $path
}

# 저장된 목표 빌드 여러 개를 한 번에 비교 → 한눈에 보는 요약 페이지 + 빌드별 상세 페이지
function Invoke-CompareAll([string]$meXml, $targets) {
    $me = Read-PobBuild $meXml '내 캐릭터'
    $stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
    $dir = Join-Path $OutDir "전체비교_$stamp"
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    $rows = @()
    foreach ($t in $targets) {
        try {
            $tg = Read-PobBuild ([IO.File]::ReadAllText($t.FullName)) $t.BaseName
            $html = New-Report $me $tg
            $html = $html.Replace('<h1>빌드 비교</h1>', "<h1>빌드 비교 · $(Esc $t.BaseName)</h1><div class=""sub""><a href=""요약.html"">← 전체 요약으로</a></div>")
            $file = (Get-SafeName $t.BaseName) + '.html'
            [IO.File]::WriteAllText((Join-Path $dir $file), $html, (New-Object Text.UTF8Encoding($true)))
            $setM = @{}; foreach ($n in $me.Nodes) { $setM[$n] = 1 }
            $tn = Get-TreeNodes $tg.TreeVersion
            $missNot = @($tg.Nodes | Where-Object { -not $setM.ContainsKey($_) } | ForEach-Object { Get-NodeInfo $tn $_ } | Where-Object { $_ -and $_.Kind -ne 'small' }).Count
            $missSkill = @($tg.Skills | Where-Object { $a = $_.Active; -not ($me.Skills | Where-Object { $_.Active -eq $a }) }).Count
            $rows += [pscustomobject]@{ Name = $t.BaseName; File = $file; B = $tg; MissNot = $missNot; MissSkill = $missSkill; Err = $null; HasTree = [bool]$tn }
        } catch {
            $rows += [pscustomobject]@{ Name = $t.BaseName; File = $null; B = $null; Err = $_.Exception.Message }
        }
    }
    $sb = New-Object Text.StringBuilder
    function A($x) { [void]$sb.Append($x) }
    A "<!doctype html><html lang=""ko""><head><meta charset=""utf-8""><meta name=""viewport"" content=""width=device-width,initial-scale=1""><title>전체 비교</title><style>$Css</style></head><body><div class=""wrap"">"
    A "<h1>목표 빌드 전체 비교</h1><div class=""sub"">$((Get-Date).ToString('yyyy-MM-dd HH:mm')) · 내 캐릭터: $(Esc $me.Ascend) Lv$(Esc $me.Level) · 메인 $(Esc $me.MainSkill)</div>"
    A '<div class="card"><table><thead><tr><th>목표 빌드</th><th>직업</th><th>메인 스킬</th><th>DPS</th><th>EHP (내 것 대비)</th><th>최저 원소 저항</th><th>없는 스킬</th><th>찍어야 할 주요 노드</th></tr></thead><tbody>'
    $ehpM = $me.Stats['TotalEHP']
    foreach ($r in $rows) {
        if ($r.Err) { A "<tr><td>$(Esc $r.Name)</td><td colspan=""7"" class=""bad"">읽기 실패: $(Esc $r.Err)</td></tr>"; continue }
        $b = $r.B; $st = $b.Stats
        $ehp = $st['TotalEHP']; $ehpTxt = Format-Stat $ehp 'int'
        if ($ehp -and $ehpM) { $ehpTxt += " <span class=""sub"">(내 것의 $('{0:N0}' -f ($ehp / $ehpM * 100))%)</span>" }
        $res = @('FireResist', 'ColdResist', 'LightningResist' | ForEach-Object { $st[$_] } | Where-Object { $null -ne $_ })
        $minRes = $null; if ($res.Count) { $minRes = ($res | Measure-Object -Minimum).Minimum }
        $resCls = ''; if ($null -ne $minRes) { if ($minRes -ge 75) { $resCls = 'good' } else { $resCls = 'bad' } }
        $same = ''; if ($b.Class -ne $me.Class) { $same = ' <span class="sub">(직업 다름)</span>' }
        $nodeTxt = "$($r.MissNot)개"; if (-not $r.HasTree) { $nodeTxt = '<span class="sub">POB 업데이트 필요</span>' }
        A "<tr><td><a href=""$($r.File)"">$(Esc $r.Name)</a></td><td>$(Esc $b.Ascend)$same</td><td>$(Esc $b.MainSkill)</td><td>$(Format-Stat $st['DPS'] 'int')</td><td>$ehpTxt</td><td class=""$resCls"">$(Format-Stat $minRes 'pct')</td><td>$($r.MissSkill)개</td><td>$nodeTxt</td></tr>"
    }
    A '</tbody></table><div class="note">빌드 이름을 누르면 내 캐릭터와의 상세 비교(장비·스킬·패시브)가 열려요. DPS는 각 빌드의 메인 스킬 기준이라 스킬이 다르면 단순 비교가 어려워요.</div></div>'
    A '</div></body></html>'
    $sum = Join-Path $dir '요약.html'
    [IO.File]::WriteAllText($sum, $sb.ToString(), (New-Object Text.UTF8Encoding($true)))
    return $sum
}

# ---------------------------------------------------------------- 테스트/명령줄 모드
if ($LibOnly) { return }
if ($NoGui) {
    $p = Invoke-Compare ([IO.File]::ReadAllText($MyXml)) ([IO.File]::ReadAllText($TargetXml))
    Write-Output $p
    if (-not $NoOpen) { Start-Process $p }
    return
}

# ---------------------------------------------------------------- 입력 창
Add-Type -AssemblyName System.Windows.Forms, System.Drawing, Microsoft.VisualBasic
[Windows.Forms.Application]::EnableVisualStyles()

$TargetsDir = Join-Path $ScriptDir '목표빌드'
if (-not (Test-Path $TargetsDir)) { New-Item -ItemType Directory -Path $TargetsDir | Out-Null }

$state = @{}
try { if (Test-Path $StateFile) { $j = Get-Content $StateFile -Raw -Encoding UTF8 | ConvertFrom-Json; foreach ($pp in $j.PSObject.Properties) { $state[$pp.Name] = $pp.Value } } } catch {}

function Get-PobSaved { if (Test-Path $PobBuildsDir) { @(Get-ChildItem $PobBuildsDir -Filter *.xml -Recurse | Sort-Object LastWriteTime -Descending) } else { @() } }
function Get-Targets { @(Get-ChildItem $TargetsDir -Filter *.xml -ErrorAction SilentlyContinue | Sort-Object Name) }

$form = New-Object Windows.Forms.Form
$form.Text = 'POE2 빌드 비교'
$form.ClientSize = New-Object Drawing.Size(720, 580)
$form.StartPosition = 'CenterScreen'
$form.Font = New-Object Drawing.Font('Malgun Gothic', 10)
$form.FormBorderStyle = 'FixedDialog'; $form.MaximizeBox = $false

function Add-Label([string]$text, [int]$x, [int]$y, [switch]$Bold, [switch]$Gray) {
    $l = New-Object Windows.Forms.Label
    $l.Text = $text; $l.Location = New-Object Drawing.Point($x, $y); $l.AutoSize = $true
    if ($Bold) { $l.Font = New-Object Drawing.Font('Malgun Gothic', 11, [Drawing.FontStyle]::Bold) }
    if ($Gray) { $l.ForeColor = [Drawing.Color]::Gray; $l.Font = New-Object Drawing.Font('Malgun Gothic', 9) }
    $form.Controls.Add($l); return $l
}
function Add-Button([string]$text, [int]$x, [int]$y, [int]$w, [int]$h, [switch]$Bold) {
    $b = New-Object Windows.Forms.Button
    $b.Text = $text; $b.Location = New-Object Drawing.Point($x, $y); $b.Size = New-Object Drawing.Size($w, $h)
    if ($Bold) { $b.Font = New-Object Drawing.Font('Malgun Gothic', 11, [Drawing.FontStyle]::Bold) }
    $form.Controls.Add($b); return $b
}
function New-CodeBox([int]$y) {
    $tb = New-Object Windows.Forms.TextBox
    $tb.Multiline = $true; $tb.ScrollBars = 'Vertical'; $tb.Location = New-Object Drawing.Point(16, $y); $tb.Size = New-Object Drawing.Size(688, 100)
    $tb.Font = New-Object Drawing.Font('Consolas', 9)
    $form.Controls.Add($tb); return $tb
}
function New-Combo([int]$y) {
    $cb = New-Object Windows.Forms.ComboBox
    $cb.DropDownStyle = 'DropDownList'; $cb.Location = New-Object Drawing.Point(16, $y); $cb.Width = 688
    $form.Controls.Add($cb); return $cb
}

# ---- ① 내 캐릭터
[void](Add-Label '① 내 캐릭터' 16 12 -Bold)
$cbMe = New-Combo 40
$tbMe = New-CodeBox 72
[void](Add-Label 'POB에서 내 캐릭터를 가져온 뒤 [생성] → [복사]한 코드 (또는 POB에 저장한 빌드 선택)' 16 176 -Gray)
$script:meSources = @()
function Refresh-MeCombo {
    $cbMe.Items.Clear(); $script:meSources = @()
    [void]$cbMe.Items.Add('POB 코드 붙여넣기'); $script:meSources += @{ Kind = 'paste' }
    foreach ($f in (Get-PobSaved)) { [void]$cbMe.Items.Add('POB 저장 빌드: ' + $f.BaseName); $script:meSources += @{ Kind = 'file'; Path = $f.FullName; Name = $f.BaseName } }
}
Refresh-MeCombo
$cbMe.SelectedIndex = 0
if ($state['MySel']) { $i = $cbMe.Items.IndexOf([string]$state['MySel']); if ($i -ge 0) { $cbMe.SelectedIndex = $i } }
if ($state['MyCode']) { $tbMe.Text = [string]$state['MyCode'] }
$cbMe.Add_SelectedIndexChanged({ $tbMe.Enabled = ($cbMe.SelectedIndex -eq 0) })
$tbMe.Enabled = ($cbMe.SelectedIndex -eq 0)

# ---- ② 따라할 빌드
[void](Add-Label '② 따라할 빌드 (목표)' 16 210 -Bold)
$cbTg = New-Combo 238
$tbTg = New-CodeBox 270
[void](Add-Label 'poe.ninja / 가이드의 POB 코드 또는 pobb.in 링크. 이름을 붙여 [목록에 저장]하면 다음부터 고르기만 하면 돼요.' 16 374 -Gray)
[void](Add-Label '이름:' 16 404)
$tbName = New-Object Windows.Forms.TextBox
$tbName.Location = New-Object Drawing.Point(62, 401); $tbName.Width = 330
$form.Controls.Add($tbName)
$btnSave = Add-Button '목록에 저장' 402 398 140 30
$btnDel  = Add-Button '목록에서 삭제' 552 398 152 30

$script:tgSources = @()
function Refresh-TgCombo([string]$selectText) {
    $cbTg.Items.Clear(); $script:tgSources = @()
    [void]$cbTg.Items.Add('POB 코드 / pobb.in 링크 붙여넣기'); $script:tgSources += @{ Kind = 'paste' }
    foreach ($f in (Get-Targets)) { [void]$cbTg.Items.Add('★ 저장된 목표: ' + $f.BaseName); $script:tgSources += @{ Kind = 'target'; Path = $f.FullName; Name = $f.BaseName } }
    foreach ($f in (Get-PobSaved)) { [void]$cbTg.Items.Add('POB 저장 빌드: ' + $f.BaseName); $script:tgSources += @{ Kind = 'file'; Path = $f.FullName; Name = $f.BaseName } }
    $cbTg.SelectedIndex = 0
    if ($selectText) { $i = $cbTg.Items.IndexOf($selectText); if ($i -ge 0) { $cbTg.SelectedIndex = $i } }
}
$cbTg.Add_SelectedIndexChanged({
    $src = $script:tgSources[$cbTg.SelectedIndex]
    $tbTg.Enabled = ($src.Kind -eq 'paste')
    $btnDel.Enabled = ($src.Kind -eq 'target')
    if ($src.Kind -ne 'paste') { $tbName.Text = $src.Name }
})
Refresh-TgCombo ([string]$state['TargetSel'])
if ($state['TargetCode']) { $tbTg.Text = [string]$state['TargetCode'] }
if ($state['TargetName'] -and $script:tgSources[$cbTg.SelectedIndex].Kind -eq 'paste') { $tbName.Text = [string]$state['TargetName'] }
$tbTg.Enabled = ($script:tgSources[$cbTg.SelectedIndex].Kind -eq 'paste')
$btnDel.Enabled = ($script:tgSources[$cbTg.SelectedIndex].Kind -eq 'target')

# ---- 실행 버튼
$btnOpen = Add-Button '결과 폴더' 16 452 110 44
$btnAll  = Add-Button '저장된 목표 전체와 비교' 372 452 200 44
$btnGo   = Add-Button '비교하기' 582 452 122 44 -Bold
$status = Add-Label '두 칸을 채우고 [비교하기]를 누르세요. 입력한 내용은 다음 실행 때도 남아 있어요.' 16 512
$status.ForeColor = [Drawing.Color]::DimGray
$status.MaximumSize = New-Object Drawing.Size(690, 0)

function Get-MeXml {
    $src = $script:meSources[$cbMe.SelectedIndex]
    if ($src.Kind -eq 'file') { return [IO.File]::ReadAllText($src.Path) }
    if (-not $tbMe.Text.Trim()) { throw '① 내 캐릭터 칸이 비어 있어요.' }
    return (Get-PobXmlFromCode $tbMe.Text)
}
function Get-TgXml {
    $src = $script:tgSources[$cbTg.SelectedIndex]
    if ($src.Kind -ne 'paste') { return [IO.File]::ReadAllText($src.Path) }
    if (-not $tbTg.Text.Trim()) { throw '② 따라할 빌드 칸이 비어 있어요.' }
    return (Get-PobXmlFromCode $tbTg.Text)
}
function Save-State {
    try {
        @{ MyCode = $tbMe.Text; MySel = [string]$cbMe.SelectedItem; TargetCode = $tbTg.Text; TargetSel = [string]$cbTg.SelectedItem; TargetName = $tbName.Text } |
            ConvertTo-Json | Set-Content -Path $StateFile -Encoding UTF8
    } catch {}
}
function Invoke-Safe([scriptblock]$work, [string]$busy) {
    try {
        $form.Cursor = 'WaitCursor'; foreach ($b in $btnGo, $btnAll, $btnSave) { $b.Enabled = $false }
        $status.Text = $busy; $form.Refresh()
        & $work
    } catch {
        $status.Text = '실패했어요.'
        [void][Windows.Forms.MessageBox]::Show($_.Exception.Message, 'POE2 빌드 비교', 'OK', 'Warning')
    } finally {
        $form.Cursor = 'Default'; foreach ($b in $btnGo, $btnAll, $btnSave) { $b.Enabled = $true }
    }
}

$btnSave.Add_Click({
    Invoke-Safe {
        $name = Get-SafeName $tbName.Text
        if (-not $name) { throw '저장할 이름을 적어주세요. (예: 사이클론 듀얼리스트)' }
        $xml = Get-TgXml
        [void](Read-PobBuild $xml '목표 빌드')   # 올바른 빌드인지 확인
        $path = Join-Path $TargetsDir "$name.xml"
        if ((Test-Path $path) -and ([Windows.Forms.MessageBox]::Show("'$name'이(가) 이미 있어요. 새 코드로 바꿀까요?", 'POE2 빌드 비교', 'YesNo', 'Question') -ne 'Yes')) { $status.Text = '저장을 취소했어요.'; return }
        [IO.File]::WriteAllText($path, $xml, (New-Object Text.UTF8Encoding($false)))
        Refresh-TgCombo ('★ 저장된 목표: ' + $name)
        $status.Text = "'$name'을(를) 목표 목록에 저장했어요."
        Save-State
    } '저장하는 중...'
})

$btnDel.Add_Click({
    $src = $script:tgSources[$cbTg.SelectedIndex]
    if ($src.Kind -ne 'target') { return }
    if ([Windows.Forms.MessageBox]::Show("'$($src.Name)'을(를) 목표 목록에서 지울까요? (휴지통으로 이동)", 'POE2 빌드 비교', 'YesNo', 'Question') -ne 'Yes') { return }
    [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($src.Path, 'OnlyErrorDialogs', 'SendToRecycleBin')
    Refresh-TgCombo ''
    $status.Text = "'$($src.Name)'을(를) 휴지통으로 옮겼어요."
})

$btnGo.Add_Click({
    Invoke-Safe {
        $meX = Get-MeXml
        $tgX = Get-TgXml
        $src = $script:tgSources[$cbTg.SelectedIndex]
        $nm = $tbName.Text.Trim(); if ($src.Kind -ne 'paste') { $nm = $src.Name }
        $out = Invoke-Compare $meX $tgX $nm
        Save-State
        $status.Text = '완료! 브라우저에서 결과 페이지가 열려요.'
        Start-Process $out
    } '비교하는 중... (처음엔 패시브 데이터를 읽느라 몇 초 걸려요)'
})

$btnAll.Add_Click({
    Invoke-Safe {
        $targets = Get-Targets
        if (-not $targets.Count) { throw '저장된 목표 빌드가 없어요. ②에 코드를 넣고 이름을 적은 뒤 [목록에 저장]을 먼저 눌러주세요.' }
        $meX = Get-MeXml
        $out = Invoke-CompareAll $meX $targets
        Save-State
        $status.Text = "완료! 목표 $($targets.Count)개와 비교한 요약 페이지가 열려요."
        Start-Process $out
    } '저장된 목표 전체와 비교하는 중...'
})

$btnOpen.Add_Click({ if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory -Path $OutDir | Out-Null }; Start-Process explorer.exe $OutDir })

[void]$form.ShowDialog()
