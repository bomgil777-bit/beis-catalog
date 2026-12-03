# Catalog editor local server (Windows PowerShell 5.1+)
#  - serves the editor at http://localhost:8787/
#  - /beis?path=/equipments...  : fetches pages from beis.or.kr (equipment pages only)
#  - /img?url=...               : fetches equipment photos (zeus.go.kr / beis.or.kr only)
#  - /data  GET / PUT           : reads / saves catalog-data.json next to this script
param([switch]$NoBrowser)
$ErrorActionPreference = 'Stop'
$port = 8787
$root = $PSScriptRoot
$dataFile = Join-Path $root 'catalog-data.json'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add("http://localhost:$port/")
try { $listener.Start() } catch {
  Write-Host "Port $port is already in use. The editor may already be running: http://localhost:$port/" -ForegroundColor Yellow
  Start-Process "http://localhost:$port/"
  exit 1
}
Write-Host ""
Write-Host "  Catalog editor:  http://localhost:$port/" -ForegroundColor Cyan
Write-Host "  Data file:       $dataFile"
Write-Host "  Close this window to stop the editor."
Write-Host ""
if (-not $NoBrowser) { Start-Process "http://localhost:$port/" }

$mime = @{ '.html'='text/html; charset=utf-8'; '.js'='text/javascript; charset=utf-8'; '.css'='text/css; charset=utf-8';
           '.json'='application/json; charset=utf-8'; '.png'='image/png'; '.jpg'='image/jpeg'; '.jpeg'='image/jpeg';
           '.gif'='image/gif'; '.webp'='image/webp'; '.svg'='image/svg+xml'; '.pdf'='application/pdf'; '.ico'='image/x-icon' }

function Get-Remote([string]$url) {
  $wc = New-Object System.Net.WebClient
  $wc.Headers.Add('User-Agent', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) CatalogEditor/1.0')
  try { return ,$wc.DownloadData($url) } finally { $wc.Dispose() }
}

while ($listener.IsListening) {
  $ctx = $listener.GetContext()
  $req = $ctx.Request; $res = $ctx.Response
  try {
    $path = $req.Url.AbsolutePath
    $type = 'text/plain; charset=utf-8'
    if ($path -eq '/beis') {
      $p = $req.QueryString['path']
      if (-not $p -or -not $p.StartsWith('/equipments')) { $res.StatusCode = 400; throw 'path not allowed' }
      $bytes = Get-Remote ("https://beis.or.kr" + $p)
      $type = 'text/html; charset=utf-8'
      Write-Host ("beis  " + $p)
    }
    elseif ($path -eq '/img') {
      $u = [Uri]$req.QueryString['url']
      if ($u.Scheme -ne 'https' -or $u.Host -notmatch '(^|\.)(zeus\.go\.kr|beis\.or\.kr)$') { $res.StatusCode = 400; throw 'image host not allowed' }
      $bytes = Get-Remote $u.AbsoluteUri
      $ext = [IO.Path]::GetExtension($u.AbsolutePath).ToLower()
      $type = if ($mime[$ext]) { $mime[$ext] } else { 'image/jpeg' }
    }
    elseif ($path -eq '/data') {
      if ($req.HttpMethod -eq 'PUT') {
        $ms = New-Object IO.MemoryStream
        $req.InputStream.CopyTo($ms)
        $tmp = "$dataFile.tmp"
        [IO.File]::WriteAllBytes($tmp, $ms.ToArray())
        Move-Item -LiteralPath $tmp -Destination $dataFile -Force
        $bytes = [Text.Encoding]::UTF8.GetBytes('ok')
      } elseif (Test-Path -LiteralPath $dataFile) {
        $bytes = [IO.File]::ReadAllBytes($dataFile); $type = $mime['.json']
      } else { $res.StatusCode = 404; $bytes = [Text.Encoding]::UTF8.GetBytes('no data') }
    }
    else {
      $rel = if ($path -eq '/') { 'index.html' } else { [Uri]::UnescapeDataString($path.TrimStart('/')) }
      $full = [IO.Path]::GetFullPath((Join-Path $root $rel))
      if (-not $full.StartsWith($root) -or -not (Test-Path -LiteralPath $full -PathType Leaf)) {
        $res.StatusCode = 404; $bytes = [Text.Encoding]::UTF8.GetBytes('not found')
      } else {
        $bytes = [IO.File]::ReadAllBytes($full)
        $ext = [IO.Path]::GetExtension($full).ToLower()
        if ($mime[$ext]) { $type = $mime[$ext] } else { $type = 'application/octet-stream' }
      }
    }
    $res.Headers.Add('Cache-Control', 'no-store')
    $res.ContentType = $type
    $res.ContentLength64 = $bytes.Length
    $res.OutputStream.Write($bytes, 0, $bytes.Length)
  } catch {
    if ($res.StatusCode -eq 200) { $res.StatusCode = 502 }
    $msg = [Text.Encoding]::UTF8.GetBytes("$_")
    Write-Host ("error " + $req.Url.PathAndQuery + " : " + $_) -ForegroundColor Red
    try { $res.OutputStream.Write($msg, 0, $msg.Length) } catch {}
  } finally { try { $res.Close() } catch {} }
}
