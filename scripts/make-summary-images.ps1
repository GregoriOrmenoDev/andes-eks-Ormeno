param(
  [string]$RepoRoot = (Resolve-Path "$PSScriptRoot\..").Path
)

$ErrorActionPreference = "Continue"
$srcDir = Join-Path $RepoRoot "docs\evidencias\resumen"
$outDir = Join-Path $RepoRoot "docs\evidencias"
$edge = @(
  "$env:ProgramFiles (x86)\Microsoft\Edge\Application\msedge.exe",
  "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe"
) | Where-Object { Test-Path $_ } | Select-Object -First 1

if (-not $edge) { throw "No se encontro Microsoft Edge" }
if (-not (Test-Path $srcDir)) { throw "No existe $srcDir" }

function ConvertTo-HtmlText {
  param([string]$Text)
  return $Text.Replace("&", "&amp;").Replace("<", "&lt;").Replace(">", "&gt;")
}

$files = Get-ChildItem -Path $srcDir -Filter "*.txt" | Sort-Object Name
foreach ($file in $files) {
  $name = [System.IO.Path]::GetFileNameWithoutExtension($file.Name)
  $content = Get-Content $file.FullName -Raw
  $escaped = ConvertTo-HtmlText $content

  $lines = 0
  foreach ($line in ($content -split "`n")) {
    $lines += [Math]::Max(1, [Math]::Ceiling($line.Length / 120))
  }
  $height = [Math]::Min(4000, 96 + ($lines * 24))

  $html = @"
<!doctype html><html><head><meta charset="utf-8"><style>
html,body{margin:0;padding:0;background:#0b1220;}
.card{width:1500px;padding:18px 24px 24px;background:linear-gradient(180deg,#101a2e,#0b1220);}
.bar{display:flex;align-items:center;gap:9px;margin-bottom:10px;}
.dot{width:11px;height:11px;border-radius:50%;}
.t{font-family:'Segoe UI',Arial,sans-serif;color:#9fb3d9;font-size:14px;letter-spacing:.05em;}
h1{font-family:'Segoe UI',Arial,sans-serif;color:#e8eefc;font-size:19px;margin:0 0 4px;}
.meta{font-family:Consolas,monospace;color:#45d6a8;font-size:13px;margin-bottom:10px;}
pre{font-family:Consolas,'Courier New',monospace;font-size:16px;line-height:24px;color:#dbe7ff;white-space:pre-wrap;word-break:break-word;margin:0;}
</style></head><body><div class="card">
<div class="bar"><span class="dot" style="background:#ff5f57"></span><span class="dot" style="background:#febc2e"></span><span class="dot" style="background:#28c840"></span><span class="t">andes-eks-ormeno · us-east-1</span></div>
<h1>$name</h1><div class="meta">Evidencia resumida S09-AP7 · salida real de comandos</div>
<pre>$escaped</pre></div></body></html>
"@

  $tmpHtml = Join-Path $env:TEMP "resumen-$name.html"
  Set-Content -Path $tmpHtml -Value $html -Encoding utf8
  $png = Join-Path $outDir "resumen-$name.png"
  & $edge --headless --disable-gpu --hide-scrollbars --window-size=1540,$height --screenshot="$png" "file:///$($tmpHtml.Replace('\','/'))" 2>&1 | Out-Null
  if (Test-Path $png) { Write-Host "[png] resumen-$name ($([Math]::Round((Get-Item $png).Length/1kb)) KB)" }
  else { Write-Host "[err] resumen-$name" }
}
