# Yol Gösteren İmleç, Windows kurulumu. Windows'un kendi derleyicisini kullanır, yönetici izni istemez.
$ErrorActionPreference = "Stop"
$kaynak = if ($env:IMLEC_KAYNAK) { $env:IMLEC_KAYNAK } else { "https://raw.githubusercontent.com/GrafikBurak/yol-gosteren-imlec/main/windows" }
$yer = Join-Path $env:LOCALAPPDATA "YolGosterenImlec\uygulama"
New-Item -Force -ItemType Directory $yer | Out-Null
Get-Process YolGosterenImlec -ErrorAction SilentlyContinue | Stop-Process -Force; Start-Sleep -Milliseconds 400
foreach ($d in "YolGosterenImlec.cs", "app.manifest", "simge.ico") {
  if ($kaynak -like "http*") { Invoke-WebRequest -UseBasicParsing "$kaynak/$d" -OutFile (Join-Path $yer $d) } else { Copy-Item (Join-Path $kaynak $d) $yer -Force }
}
$csc = "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if (-not (Test-Path $csc)) { $csc = "$env:WINDIR\Microsoft.NET\Framework\v4.0.30319\csc.exe" }
Push-Location $yer
try { & $csc /nologo /target:winexe /optimize+ /codepage:65001 /win32manifest:app.manifest /win32icon:simge.ico "/resource:simge.ico,simge.ico" /out:YolGosterenImlec.exe /r:System.Web.Extensions.dll YolGosterenImlec.cs; if ($LASTEXITCODE) { throw "Derlenemedi." } } finally { Pop-Location }
$exe = Join-Path $yer "YolGosterenImlec.exe"
$k = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path ([Environment]::GetFolderPath("Programs")) "Yol Gosteren Imlec.lnk")); $k.TargetPath = $exe; $k.Save()
$claude = (Test-Path "$env:USERPROFILE\.local\bin\claude.exe") -or (Get-Command claude -ErrorAction SilentlyContinue) -or (Test-Path "$env:APPDATA\Claude\claude-code") -or (Test-Path "$env:LOCALAPPDATA\Packages\Claude_*\LocalCache\Roaming\Claude\claude-code")
if (-not $claude) { Write-Host "Claude Code bulunamadı. Önce onu kur ve giriş yap: https://claude.com/claude-code" -ForegroundColor Yellow }
Start-Process $exe
Write-Host "Hazır. Ctrl + Alt + G'ye bas ve sor. Kapatmak için Esc." -ForegroundColor Green
