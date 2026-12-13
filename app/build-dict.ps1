# POE2WAY가 내 컴퓨터에 받아 둔 게임 데이터(공식 한국어 표기)에서 영→한 번역 사전을 만듭니다.
# 가이드 패널이 POE2WAY 데이터가 바뀌었을 때(예: 1.0 업데이트) 자동으로 실행해요.
param(
    [string]$Out = (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) '번역사전.json')
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Web.Extensions

$gd = Join-Path $env:APPDATA 'com.poe2way.overlay\game-data'
$cur = Get-Content (Join-Path $gd 'current.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$pack = Get-ChildItem $gd -Filter "$($cur.revision)*.json.gz" | Select-Object -First 1
if (-not $pack) { $pack = Get-ChildItem $gd -Filter '*.json.gz' | Sort-Object LastWriteTime -Descending | Select-Object -First 1 }
if (-not $pack) { throw 'POE2WAY 게임 데이터가 없어요.' }

$in = [IO.File]::OpenRead($pack.FullName)
$gz = New-Object IO.Compression.GZipStream($in, [IO.Compression.CompressionMode]::Decompress)
$sr = New-Object IO.StreamReader($gz, [Text.Encoding]::UTF8)
$text = $sr.ReadToEnd(); $sr.Close()
$ser = New-Object System.Web.Script.Serialization.JavaScriptSerializer
$ser.MaxJsonLength = [int]::MaxValue; $ser.RecursionLimit = 1000
$j = $ser.DeserializeObject($text); $text = $null

$numRe = '\(\s*[+-]?\d+(?:\.\d+)?\s*[–-]\s*[+-]?\d+(?:\.\d+)?\s*\)|\d+(?:\.\d+)?'
function Clean([string]$s) {
    $s = $s -replace '\[[^\]|]+\|([^\]]+)\]', '$1'
    $s = $s -replace '\[([^\]]+)\]', '$1'
    $s = $s -replace '<[^>]+>\{([^}]*)\}', '$1'
    ($s -replace '\s+', ' ').Trim()
}
function KeyOf([string]$s) { ([regex]::Replace((Clean $s), $numRe, '#')) }
function KoTemplate([string]$s) {
    $i = 0
    [regex]::Replace((Clean $s), $numRe, { param($m) $r = '{' + $script:ti + '}'; $script:ti++; $r })
}

$names = @{}; $ids = @{}; $mods = @{}; $pskill = @{}; $pko = @{}; $gems = @{}; $kw = @{}; $atlas = @{}; $maps = @{}
# 젬 설명: 한국어 이름 → [종류 글, 설명 글]  (가이드 패널에서 젬에 마우스를 대면 보여줌)
function Plain([string]$s) { (($s -replace '\[[^\]|]+\|([^\]]+)\]', '$1') -replace '\[([^\]]+)\]', '$1').Trim() }
function Add-Name($en, $ko) { if ($en -and $ko -and $en -ne $ko -and -not $names.ContainsKey($en)) { $names[$en] = $ko } }
function Add-Lines($enArr, $koArr) {
    $en = @($enArr); $ko = @($koArr)
    if ($en.Count -ne $ko.Count) { return }
    for ($k = 0; $k -lt $en.Count; $k++) {
        $e = [string]$en[$k]; $o = [string]$ko[$k]
        if (-not $e -or -not $o) { continue }
        # 한국어 문장 속 [영어|한국어] 키워드 짝 (예: [Grenade|유탄])
        foreach ($mm in [regex]::Matches($o, '\[([^\]|]+)\|([^\]]+)\]')) { Add-Name $mm.Groups[1].Value.Trim() $mm.Groups[2].Value.Trim() }
        foreach ($pair in @(@($e -split "`n"), @($o -split "`n"))) { }
        $eL = @($e -split '\r?\n'); $oL = @($o -split '\r?\n')
        if ($eL.Count -ne $oL.Count) { continue }
        for ($q = 0; $q -lt $eL.Count; $q++) {
            $key = KeyOf $eL[$q]
            if (-not $key -or $mods.ContainsKey($key)) { continue }
            $ne = [regex]::Matches((Clean $eL[$q]), $numRe).Count
            $script:ti = 0; $tpl = KoTemplate $oL[$q]
            if ($script:ti -ne $ne) { continue }
            $mods[$key] = $tpl
            if ($eL[$q] -match '^Grants Skill: ([^\d]+)$') { $sn = $Matches[1].Trim(); if ($oL[$q] -match '^스킬 부여: (.+)$') { Add-Name $sn $Matches[1].Trim() } }
        }
    }
}

# 어디에 있든 {en, ko} 짝이면 사전에 넣음 (implicits처럼 배열 안에 든 것도)
function Walk($o, [int]$depth) {
    if ($depth -gt 7 -or $null -eq $o) { return }
    if ($o -is [Collections.IDictionary]) {
        if ($o.ContainsKey('en') -and $o.ContainsKey('ko')) {
            $e = $o['en']; $k = $o['ko']
            if ($e -is [string] -and $k -is [string]) { if ($e.Length -lt 70 -and $e -notmatch '[\r\n]') { Add-Name $e $k } else { Add-Lines @($e) @($k) } }
            elseif (($e -is [array] -or $e -is [Collections.IList]) -and ($k -is [array] -or $k -is [Collections.IList])) { Add-Lines $e $k }
        }
        foreach ($key in @($o.Keys)) { if ($key -ne 'en' -and $key -ne 'ko') { $v = $o[$key]; if ($v -is [Collections.IDictionary] -or $v -is [array] -or $v -is [Collections.IList]) { Walk $v ($depth + 1) } } }
    } elseif ($o -is [array] -or $o -is [Collections.IList]) { foreach ($x in $o) { if ($x -is [Collections.IDictionary] -or $x -is [array] -or $x -is [Collections.IList]) { Walk $x ($depth + 1) } } }
}

foreach ($r in $j['records']) {
    $lab = $r['label']
    if ($lab -is [Collections.IDictionary]) {
        Add-Name ([string]$lab['en']) ([string]$lab['ko'])
        if ($r['kind'] -eq 'item' -and $r['id']) { $seg = ([string]$r['id'] -split '/')[-1]; if ($lab['ko'] -and -not $ids.ContainsKey($seg)) { $ids[$seg] = [string]$lab['ko'] } }
    }
    $d = $r['data']
    if ($r['kind'] -eq 'item' -and ([string]$r['id']) -match '/Gems?/' -and $lab -is [Collections.IDictionary] -and $lab['ko'] -and $d -is [Collections.IDictionary] -and $d['desc'] -is [Collections.IDictionary] -and $d['desc']['ko']) {
        $tg = @(@($d['gemTags']) | Where-Object { $_ -is [Collections.IDictionary] -and $_['ko'] } | ForEach-Object { Plain ([string]$_['ko']) }) -join ' · '
        $gk = [string]$lab['ko']; if (-not $gems.ContainsKey($gk)) { $gems[$gk] = @($tg, (Plain ([string]$d['desc']['ko']))) }
    }
    if ($r['kind'] -eq 'keyword' -and $lab -is [Collections.IDictionary] -and $lab['ko'] -and $d -is [Collections.IDictionary] -and $d['def'] -is [Collections.IDictionary] -and $d['def']['ko']) { $kk = [string]$lab['ko']; if (-not $kw.ContainsKey($kk)) { $kw[$kk] = Plain ([string]$d['def']['ko']) } }
    # 지도: 아이디 → [한글 이름, 보스(한글), 환경(한글)]  (게임 위 엔드게임 안내 창)
    if ($r['kind'] -eq 'map' -and $lab -is [Collections.IDictionary] -and $d -is [Collections.IDictionary]) { $maps[[string]$r['id']] = @([string]$lab['ko'], ((@($d['bosses']) | Where-Object { $_ -is [Collections.IDictionary] } | ForEach-Object { [string]$_['ko'] }) -join ' · '), ((@($d['biomes']) | Where-Object { $_ -is [Collections.IDictionary] } | ForEach-Object { [string]$_['ko'] }) -join ' · ')) }
    # 아틀라스 패시브: 아이디 → [한글 이름, 영어 이름, 종류, 효과(한글, " / "로 이음), 고르기 [[이름, 효과]...], 연결 수]
    if ($r['kind'] -eq 'atlasPassive' -and $lab -is [Collections.IDictionary] -and $d -is [Collections.IDictionary]) {
        $ch = New-Object Collections.ArrayList
        foreach ($c in @($d['choices'])) { if ($c -is [Collections.IDictionary]) { $cn = ''; if ($c['names'] -is [Collections.IDictionary]) { $cn = [string]$c['names']['ko'] } elseif ($c['names']) { $cn = [string]$c['names'] }; $cl = ''; if ($c['lines'] -is [Collections.IDictionary]) { $cl = (@($c['lines']['ko']) | ForEach-Object { Plain ([string]$_) }) -join ' / ' }; [void]$ch.Add(@($cn, $cl)) } }
        $al = ''; if ($d['lines'] -is [Collections.IDictionary]) { $al = (@($d['lines']['ko']) | ForEach-Object { Plain ([string]$_) }) -join ' / ' }
        $atlas[[string]$r['id']] = @([string]$lab['ko'], [string]$lab['en'], [string]$d['nodeKind'], $al, $ch.ToArray(), @($d['connections']).Count)
    }    if ($r['kind'] -eq 'passive' -and $d -is [Collections.IDictionary] -and $d['tree'] -is [Collections.IDictionary]) {
        $h = [string]$d['tree']['hash']; $sk = [string]$d['tree']['skill']
        if ($h -and $sk) { $pskill[$sk.ToLower()] = $h }
        if ($h -and $lab -is [Collections.IDictionary] -and $lab['ko']) { $pko[$h] = [string]$lab['ko'] }
    }
    if ($d -is [Collections.IDictionary]) {
        if ($d['text'] -is [Collections.IDictionary]) { Add-Lines $d['text']['en'] $d['text']['ko'] }
        if ($d['lines'] -is [Collections.IDictionary]) { Add-Lines $d['lines']['en'] $d['lines']['ko'] }
        if ($d['term'] -is [Collections.IDictionary]) { Add-Name ([string]$d['term']['en']) ([string]$d['term']['ko']) }
        if ($d['ascendancyNames'] -is [Collections.IDictionary]) { Add-Name ([string]$d['ascendancyNames']['en']) ([string]$d['ascendancyNames']['ko']) }
        Walk $d 0
        foreach ($k in 'stats', 'implicits', 'explicits', 'mods') {
            if ($d[$k] -is [Collections.IDictionary] -and $d[$k]['en']) { Add-Lines $d[$k]['en'] $d[$k]['ko'] }
        }
    }
}

$outObj = @{ revision = [string]$cur.revision; built = (Get-Date).ToString('s'); names = $names; ids = $ids; mods = $mods; passiveIds = $pskill; passiveKo = $pko; gems = $gems; kw = $kw; atlas = $atlas; maps = $maps }
$json = $ser.Serialize($outObj)
[IO.File]::WriteAllText($Out, $json, (New-Object Text.UTF8Encoding($true)))
"names=$($names.Count) ids=$($ids.Count) mods=$($mods.Count) gems=$($gems.Count) kw=$($kw.Count) atlas=$($atlas.Count) maps=$($maps.Count)"
