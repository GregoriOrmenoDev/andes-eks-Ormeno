param(
  [string]$RepoRoot = (Resolve-Path "$PSScriptRoot\..").Path
)

$ErrorActionPreference = "Stop"
$outDir = Join-Path $RepoRoot "docs\evidencias"
$edge = @(
  "$env:ProgramFiles (x86)\Microsoft\Edge\Application\msedge.exe",
  "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe"
) | Where-Object { Test-Path $_ } | Select-Object -First 1

if (-not $edge) { throw "No se encontro Microsoft Edge" }

function ConvertTo-HtmlText {
  param([string]$Text)
  return $Text.Replace("&", "&amp;").Replace("<", "&lt;").Replace(">", "&gt;")
}

$files = Get-ChildItem -Path $outDir -Filter "*.txt" | Sort-Object Name
foreach ($file in $files) {
  $name = [System.IO.Path]::GetFileNameWithoutExtension($file.Name)
  $content = Get-Content $file.FullName -Raw
  $escaped = ConvertTo-HtmlText $content

  $lines = 0
  foreach ($line in ($content -split "`n")) {
    $lines += [Math]::Max(1, [Math]::Ceiling($line.Length / 165))
  }
  $height = [Math]::Min(16000, 110 + ($lines * 21))

  $html = @"
<!doctype html><html><head><meta charset="utf-8"><style>
html,body{margin:0;padding:0;background:#0b1220;}
.card{width:1560px;padding:22px 26px 30px;background:linear-gradient(180deg,#101a2e,#0b1220);}
.bar{display:flex;align-items:center;gap:10px;margin-bottom:14px;}
.dot{width:12px;height:12px;border-radius:50%;}
.t{font-family:'Segoe UI',Arial,sans-serif;color:#9fb3d9;font-size:15px;letter-spacing:.06em;}
h1{font-family:'Segoe UI',Arial,sans-serif;color:#e8eefc;font-size:20px;margin:0 0 6px;}
.meta{font-family:Consolas,monospace;color:#45d6a8;font-size:14px;margin-bottom:14px;}
pre{font-family:Consolas,'Courier New',monospace;font-size:16px;line-height:21px;color:#dbe7ff;white-space:pre-wrap;word-break:break-word;margin:0;}
</style></head><body><div class="card">
<div class="bar"><span class="dot" style="background:#ff5f57"></span><span class="dot" style="background:#febc2e"></span><span class="dot" style="background:#28c840"></span><span class="t">andes-eks-ormeno · us-east-1 · PowerShell</span></div>
<h1>$name</h1><div class="meta">Evidencia S09-AP7 · salida real de comandos · $(Get-Date -Format 'yyyy-MM-dd HH:mm')</div>
<pre>$escaped</pre></div></body></html>
"@

  $tmpHtml = Join-Path $env:TEMP "evidencia-$name.html"
  Set-Content -Path $tmpHtml -Value $html -Encoding utf8
  $png = Join-Path $outDir "$name.png"
  & $edge --headless=new --disable-gpu --hide-scrollbars --window-size=1600,$height --screenshot="$png" "file:///$($tmpHtml.Replace('\','/'))" 2>$null | Out-Null
  if (Test-Path $png) { Write-Host "[png] $name ($([Math]::Round((Get-Item $png).Length/1kb)) KB)" }
  else { Write-Host "[err] $name" }
}
