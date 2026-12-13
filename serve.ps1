# Oddiy statik server: kompyuterda http://localhost:8080
# Telefonda (shu Wi-Fi tarmog'ida): http://<kompyuter-IP>:8080  - manzil ishga tushganda yoziladi
# Ishga tushirish: powershell -ExecutionPolicy Bypass -File serve.ps1
# DIQQAT: bu faylda faqat ASCII belgilar bo'lsin (Windows PowerShell 5.1 UTF-8 ni noto'g'ri o'qiydi)
$root = [IO.Path]::GetFullPath($PSScriptRoot)
$port = 8080
$types = @{ '.html'='text/html; charset=utf-8'; '.js'='text/javascript; charset=utf-8'; '.css'='text/css'; '.png'='image/png'; '.jpg'='image/jpeg'; '.jpeg'='image/jpeg'; '.svg'='image/svg+xml'; '.json'='application/json'; '.ico'='image/x-icon'; '.webp'='image/webp' }

Write-Host "Server ishga tushmoqda..."

# Port band bo'lsa (server oldindan ishlayotgan bo'lsa) - qayta ishga tushirmaymiz
$busy = Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue
if ($busy) {
  Write-Host "Server allaqachon ishlayapti: http://localhost:$port"
  exit 0
}

# Barcha tarmoq interfeyslarida tinglaymiz (TcpListener admin huquqini talab qilmaydi)
$l = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Any, $port)
try { $l.Start() } catch {
  Write-Host "Xato: $port-portni ochib bo'lmadi - $($_.Exception.Message)"
  exit 1
}
Write-Host "Server ishlayapti: http://localhost:$port  (to'xtatish: Ctrl+C)"
Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
  Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*' } |
  ForEach-Object { Write-Host "  Telefonda oching: http://$($_.IPAddress):$port   ($($_.InterfaceAlias))" }

function Send-Response($stream, [int]$code, [string]$status, [string]$ctype, [byte[]]$body, [bool]$headOnly) {
  $h = "HTTP/1.1 $code $status`r`nContent-Type: $ctype`r`nContent-Length: $($body.Length)`r`nCache-Control: no-cache`r`nConnection: close`r`n`r`n"
  $hb = [Text.Encoding]::ASCII.GetBytes($h)
  $stream.Write($hb, 0, $hb.Length)
  if (-not $headOnly -and $body.Length -gt 0) { $stream.Write($body, 0, $body.Length) }
  $stream.Flush()
}

while ($true) {
  $client = $null
  try {
    $client = $l.AcceptTcpClient()
    $client.ReceiveTimeout = 5000; $client.SendTimeout = 30000
    $stream = $client.GetStream()
    $reader = New-Object IO.StreamReader($stream, [Text.Encoding]::ASCII, $false, 8192, $true)
    $first = $reader.ReadLine()
    while ($true) { $line = $reader.ReadLine(); if ($line -eq $null -or $line -eq '') { break } }
    if (-not $first) { continue }
    $parts = $first.Split(' ')
    $method = $parts[0]; $target = if ($parts.Length -gt 1) { $parts[1] } else { '/' }
    if ($method -ne 'GET' -and $method -ne 'HEAD') {
      Send-Response $stream 405 'Method Not Allowed' 'text/plain' ([byte[]]@()) $false; continue
    }
    $path = [Uri]::UnescapeDataString(($target.Split('?')[0]).TrimStart('/'))
    if ($path -eq '') { $path = 'index.html' }
    $file = [IO.Path]::GetFullPath((Join-Path $root $path))
    if ($file.StartsWith($root) -and (Test-Path -LiteralPath $file -PathType Leaf)) {
      $bytes = [IO.File]::ReadAllBytes($file)
      $ext = [IO.Path]::GetExtension($file).ToLower()
      $ctype = if ($types[$ext]) { $types[$ext] } else { 'application/octet-stream' }
      Send-Response $stream 200 'OK' $ctype $bytes ($method -eq 'HEAD')
    } else {
      Send-Response $stream 404 'Not Found' 'text/plain; charset=utf-8' ([Text.Encoding]::UTF8.GetBytes('404')) ($method -eq 'HEAD')
    }
  } catch {
    # brauzer so'rovni uzib qo'ysa (masalan sahifa yangilansa) server to'xtab qolmasin
  } finally {
    if ($client) { try { $client.Close() } catch {} }
  }
}
