<#
  beis.or.kr 장비 정보를 data/equipment.json 으로 동기화합니다.
  GitHub Actions(pwsh 7)에서 매일 실행되며, 로컬 PowerShell 5.1에서도 소량 테스트가 가능합니다.

  - 목록 페이지(최신 등록순)를 읽어 새 장비를 찾고, 상세 페이지에서 사양을 가져옵니다.
  - 평소에는 새 장비가 없는 페이지가 나오면 목록 확인을 멈춥니다.
  - 일요일이나 -Full 이면 목록 전체를 확인해 beis에서 삭제된 장비를 정리합니다.
  - 기존 장비는 오래된 순으로 -Refresh 개씩 다시 읽어 수정 내용을 반영합니다.
#>
param(
  [string]$Out = 'data/equipment.json',
  [int]$MaxDetails = 1500,   # 이번 실행에서 새로 읽을 상세 페이지 최대 수
  [int]$Refresh = 150,       # 기존 장비 중 다시 읽을 수
  [int]$MaxPages = 0,        # 목록 페이지 제한 (0 = 제한 없음, 테스트용)
  [int]$DelayMs = 250,       # 요청 간격 (beis 서버 부담 줄이기)
  [switch]$Full
)
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.Net.Http
$http = New-Object System.Net.Http.HttpClient
$http.Timeout = [TimeSpan]::FromSeconds(40)
[void]$http.DefaultRequestHeaders.UserAgent.TryParseAdd('Mozilla/5.0 (compatible; BEIS-Catalog-Sync/1.0)')
$base = 'https://beis.or.kr'

function Get-Html([string]$path) {
  for ($i = 1; $i -le 3; $i++) {
    try { return [Text.Encoding]::UTF8.GetString($http.GetByteArrayAsync($base + $path).GetAwaiter().GetResult()) }
    catch { if ($i -eq 3) { throw }; Start-Sleep -Seconds (3 * $i) }
  }
}

# HTML 조각 → 텍스트 (<br>만 줄바꿈, '-' 는 빈 값)
function Clean([string]$h) {
  if (-not $h) { return '' }
  $t = [regex]::Replace($h, '<a[^>]*map-info-icon[^>]*>.*?</a>', '', 'Singleline')
  $t = [regex]::Replace($t, '\s+', ' ')
  $t = [regex]::Replace($t, '<br\s*/?>', "`n", 'IgnoreCase')
  $t = [regex]::Replace($t, '<[^>]+>', '')
  $t = [Net.WebUtility]::HtmlDecode($t)
  $t = (($t -split "`n") | ForEach-Object { ($_ -replace '[\s ]+', ' ').Trim() }) -join "`n"
  $t = ([regex]::Replace($t, "`n{3,}", "`n`n")).Trim()
  if ($t -eq '-') { return '' } else { return $t }
}
function Grab([string]$text, [string]$pattern) { [regex]::Match($text, $pattern, 'Singleline').Groups[1].Value }

function Read-ListPage([int]$p) {
  $h = Get-Html "/equipments?order=id&asc=desc&page_no=$p"
  $total = Grab $h 'class="total">.*?<strong[^>]*>([\d,]+)</strong>'
  $items = @()
  foreach ($m in [regex]::Matches($h, '<div class="item">(.*?)</a>', 'Singleline')) {
    $blk = $m.Groups[1].Value
    $id = Grab $blk "viewData\('/equipments',\s*(\d+)\)"
    if (-not $id) { continue }
    $items += @{ id = $id; name = (Clean (Grab $blk '<h4[^>]*>(.*?)</h4>')); org = (Clean (Grab $blk '<div class="location">(.*?)</div>')); thumb = (Grab $blk '<img src="([^"]+)"') }
  }
  return @{ total = [int]('0' + ($total -replace ',', '')); items = $items }
}

function Read-Detail([string]$id) {
  $h = Get-Html "/equipments?command=view&id=$id"
  $h = [regex]::Replace($h, '<!--.*?-->', '', 'Singleline')
  $h3 = Grab $h '<div class="equipment-view-cont">\s*<h3>(.*?)</h3>'
  if (-not $h3) { return $null }
  $dl = @{}; foreach ($m in [regex]::Matches($h, '<dt>(.*?)</dt>\s*<dd>(.*?)</dd>', 'Singleline')) { $dl[(Clean $m.Groups[1].Value)] = Clean $m.Groups[2].Value }
  $tb = @{}; foreach ($m in [regex]::Matches($h, '<th scope="row">(.*?)</th>\s*<td>(.*?)</td>', 'Singleline')) { $tb[(Clean $m.Groups[1].Value)] = Clean $m.Groups[2].Value }
  $mm = ([string]$tb['제작사명 / 모델명']) -split ' / ', 2
  $place = [string]$tb['설치장소']
  $address = ($place -replace '\s*\(층:.*$', '').Trim()
  $fm = [regex]::Match($place, '\(층:\s*([^/)]*)/?\s*(?:호실:\s*([^)]*))?\)')
  $loc = if ($fm.Success) { (@($fm.Groups[1].Value.Trim(), $fm.Groups[2].Value.Trim()) | Where-Object { $_ -and $_ -ne '-' }) -join ' ' } else { $address }
  return @{
    name = (Clean ([regex]::Replace($h3, '<span>.*?</span>', '', 'Singleline'))); nameEn = (Clean (Grab $h3 '<span>(.*?)</span>'))
    org = [string]$dl['보유기관명']; category = [string]$dl['표준분류']; method = [string]$dl['이용방법']
    scope = [string]$dl['활용범위']; target = [string]$dl['활용대상']; phone = [string]$dl['장비문의처']; regNo = [string]$dl['시설장비등록번호']
    maker = ([string]$mm[0]).Trim(); model = $(if ($mm.Count -gt 1) { $mm[1].Trim() } else { '' })
    address = $address; location = $loc; usage = [string]$tb['사용용도']; desc = [string]$tb['장비설명']; specs = [string]$tb['구성 및 성능']; example = [string]$tb['사용 예시']
    image = (Grab $h '<div class="equipment-view-head">\s*<figure>\s*<img src="([^"]+)"')
  }
}

# ---- 기존 데이터 읽기 ----
$outPath = [IO.Path]::GetFullPath((Join-Path $PWD.Path $Out))
$byId = @{}
if (Test-Path -LiteralPath $outPath) {
  $old = [IO.File]::ReadAllText($outPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
  foreach ($o in $old.items) { $hh = @{}; foreach ($p in $o.PSObject.Properties) { $hh[$p.Name] = $p.Value }; $byId[[string]$o.id] = $hh }
}
$isFull = $Full -or $byId.Count -eq 0 -or (Get-Date).DayOfWeek -eq 'Sunday'
Write-Host "기존 $($byId.Count)건, 목록 전체 확인: $isFull"

# ---- 목록 확인 ----
$seen = New-Object 'System.Collections.Generic.HashSet[string]'
$total = 0; $added = 0
for ($page = 1; $true; $page++) {
  if ($MaxPages -and $page -gt $MaxPages) { break }
  $r = Read-ListPage $page
  if ($page -eq 1) {
    $total = $r.total; Write-Host "beis 전체 $($total)건"
    # 아직 목록이 다 모이지 않았으면(첫 실행이 중간에 끊긴 경우 등) 끝까지 확인
    if ($byId.Count -lt [math]::Floor($total * 0.95)) { $isFull = $true }
  }
  if (-not $r.items.Count) { break }
  $new = 0; $unseen = 0
  foreach ($it in $r.items) {
    if ($seen.Add($it.id)) { $unseen++ }
    if ($byId.ContainsKey($it.id)) { $e = $byId[$it.id]; $e.thumb = $it.thumb; if (-not $e.fetchedAt) { $e.name = $it.name; $e.org = $it.org } }
    else { $byId[$it.id] = $it; $new++; $added++ }
  }
  if ($page % 20 -eq 0) { Write-Host "  목록 $page 페이지…" }
  if (-not $isFull -and $new -eq 0) { break }
  # 마지막 페이지를 넘기면 beis가 같은 목록을 다시 보여주므로, 처음 보는 장비가 없거나 전체 건수를 채우면 종료
  if ($unseen -eq 0 -or ($total -and $seen.Count -ge $total)) { break }
  Start-Sleep -Milliseconds $DelayMs
}
$removed = 0
if ($isFull -and -not $MaxPages -and $seen.Count -gt 0 -and $seen.Count -ge [math]::Floor($total * 0.95)) {
  foreach ($k in @($byId.Keys)) { if (-not $seen.Contains($k)) { $byId.Remove($k); $removed++ } }
}
Write-Host "새 장비 $($added)건, 삭제 정리 $($removed)건"

# ---- 상세 페이지 읽기 (새 장비 우선, 그다음 오래된 순 재확인) ----
$pending = @($byId.Values | Where-Object { -not $_.fetchedAt } | Sort-Object { [int]$_.id } -Descending | Select-Object -First $MaxDetails)
$stale = @($byId.Values | Where-Object { $_.fetchedAt } | Sort-Object { $_.fetchedAt } | Select-Object -First $Refresh)
$todo = @($pending) + @($stale)
Write-Host "상세 읽기: 새 장비 $($pending.Count)건 + 재확인 $($stale.Count)건"
$n = 0; $fail = 0
foreach ($it in $todo) {
  $n++
  try {
    $d = Read-Detail $it.id
    if ($d) { foreach ($k in $d.Keys) { if ($d[$k] -or $k -ne 'org') { $it[$k] = $d[$k] } } }
    $it.fetchedAt = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
  } catch { $fail++; Write-Warning "ID $($it.id): $($_.Exception.Message)" }
  if ($n % 100 -eq 0) { Write-Host "  상세 $n / $($todo.Count)…" }
  Start-Sleep -Milliseconds $DelayMs
}

# ---- 저장 ----
$items = @($byId.Values | Sort-Object { [int]$_.id } -Descending)
$result = [ordered]@{
  source = $base; updatedAt = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
  total = $items.Count; detailed = @($items | Where-Object { $_.fetchedAt }).Count; items = $items
}
New-Item -ItemType Directory -Force -Path (Split-Path $outPath) | Out-Null
[IO.File]::WriteAllText($outPath, ($result | ConvertTo-Json -Depth 4 -Compress), (New-Object Text.UTF8Encoding $false))
Write-Host "저장: $outPath  (전체 $($result.total)건, 상세 완료 $($result.detailed)건, 실패 $($fail)건)"
