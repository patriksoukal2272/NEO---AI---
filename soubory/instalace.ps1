# Instalace Neo na novy pocitac. Vsechno stahuje z oficialnich zdroju (winget, npm, PyPI, Ollama).
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$zip = Join-Path $PSScriptRoot 'neo.zip'
$navod = Join-Path (Split-Path -Parent $PSScriptRoot) 'Navod.html'
$cil = Join-Path $env:USERPROFILE 'OpenUltron'
$utf8 = New-Object System.Text.UTF8Encoding($false)

function Krok($n, $t) { Write-Host ''; Write-Host "[$n z 8] $t" -ForegroundColor Magenta }
function Cesty {
  $env:Path = (@(
    [Environment]::GetEnvironmentVariable('Path', 'Machine'), [Environment]::GetEnvironmentVariable('Path', 'User'),
    "$env:LOCALAPPDATA\Microsoft\WinGet\Links", "$env:ProgramFiles\nodejs", "$env:APPDATA\npm", "$env:LOCALAPPDATA\Programs\Ollama", "$env:USERPROFILE\.local\bin"
  ) | Where-Object { $_ }) -join ';'
}
function Ma($p) { Cesty; return [bool](Get-Command $p -CommandType Application -ErrorAction SilentlyContinue) }
function Program($id, $jmeno, $prikaz, $web) {
  if ($prikaz -and (Ma $prikaz)) { Write-Host "  $jmeno už tu je."; return }
  Write-Host "  Instaluji $jmeno. Když se Windows zeptá na povolení, dej Ano."
  & winget install --id $id --exact --source winget --silent --accept-package-agreements --accept-source-agreements | Out-Host
  if ($prikaz -and -not (Ma $prikaz)) { throw "$jmeno se nenainstaloval. Nainstaluj ho ručně z $web a spusť instalaci znovu." }
}
function Zkousej($co, $popis) {
  for ($i = 1; $i -le 3; $i++) {
    $global:LASTEXITCODE = 0
    & $co
    if ($LASTEXITCODE -eq 0) { return }
    if ($i -lt 3) { Write-Host "  Nepovedlo se napoprvé, zkouším to znovu ($i)..." -ForegroundColor Yellow; Start-Sleep -Seconds 5 }
  }
  throw "$popis se nepovedlo. Zkontroluj internet a spusť instalaci znovu, bude pokračovat."
}
function NovySoubor($cesta, $text) {
  if (Test-Path -LiteralPath $cesta) { return }
  New-Item -ItemType Directory -Path (Split-Path -Parent $cesta) -Force | Out-Null
  [IO.File]::WriteAllText($cesta, $text, $utf8)
}

try {
  Write-Host 'NEO: instalace' -ForegroundColor Magenta
  Write-Host 'Trvá to zhruba půl hodiny až hodinu podle internetu. Okno nech otevřené.'

  Krok 1 'Kontroluji počítač'
  if (-not [Environment]::Is64BitOperatingSystem -or [Environment]::OSVersion.Version.Build -lt 19041) { throw 'Neo potřebuje 64bitové Windows 10 (verze 2004) nebo novější.' }
  if (-not (Test-Path -LiteralPath $zip)) { throw 'Chybí soubor soubory\neo.zip. Zkopíruj z flešky celou složku Neo instalace.' }
  $volno = [math]::Round((New-Object IO.DriveInfo($env:USERPROFILE.Substring(0, 2))).AvailableFreeSpace / 1GB)
  Write-Host "  Volné místo: $volno GB"
  if ($volno -lt 15) { throw 'Uvolni na disku aspoň 15 GB a spusť instalaci znovu.' }
  if (-not (Ma 'winget')) { throw 'Chybí Instalátor aplikací od Microsoftu. Otevři Microsoft Store, najdi „Instalátor aplikací“ (App Installer), nainstaluj ho a spusť tohle znovu.' }
  if (Get-CimInstance Win32_Process -Filter "Name LIKE 'python%'" | Where-Object { $_.CommandLine -match 'ultron' }) { throw 'Neo teď běží. Vypni ho pravým tlačítkem na ikonce u hodin a spusť instalaci znovu.' }

  Krok 2 'Pomocné programy'
  Program 'Microsoft.VCRedist.2015+.x64' 'Knihovny Microsoft Visual C++' $null ''
  Program 'astral-sh.uv' 'uv (stáhne i Python)' 'uv' 'https://docs.astral.sh/uv/'
  if (Ma 'node') {
    $verze = [version]((& node --version).TrimStart('v') -replace '-.*$', '')
    if ($verze -lt [version]'22.22.0') {
      Write-Host '  Node.js je starý, instaluji novější.'
      & winget install --id OpenJS.NodeJS.LTS --exact --source winget --silent --accept-package-agreements --accept-source-agreements | Out-Host
      Cesty
      if ([version]((& node --version).TrimStart('v') -replace '-.*$', '') -lt [version]'22.22.0') { throw 'Node.js je pořád starý. Odinstaluj ho v Nastavení Windows a spusť instalaci znovu.' }
    } else { Write-Host '  Node.js už tu je.' }
  } else { Program 'OpenJS.NodeJS.LTS' 'Node.js' 'node' 'https://nodejs.org' }
  Program 'Ollama.Ollama' 'Ollama (záložní AI v počítači)' 'ollama' 'https://ollama.com/download'

  Krok 3 'Kopíruji Neo do počítače'
  $docasna = Join-Path $env:TEMP ('neo-' + [guid]::NewGuid().ToString('N'))
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  [IO.Compression.ZipFile]::ExtractToDirectory($zip, $docasna)
  & robocopy $docasna $cil /E /R:2 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
  $kod = $LASTEXITCODE
  Remove-Item -LiteralPath $docasna -Recurse -Force -ErrorAction SilentlyContinue
  if ($kod -ge 8) { throw 'Kopírování selhalo.' }

  Krok 4 'Python a jeho součásti (nejdelší krok)'
  $env:SETUPTOOLS_SCM_PRETEND_VERSION = '1.0.0'
  Push-Location -LiteralPath $cil
  Zkousej { & uv sync --python 3.13 --extra desktop --extra voice --extra ultron-desktop --extra browser | Out-Host } 'Stažení součástí Pythonu'
  if (-not (Test-Path -LiteralPath '.venv\Scripts\pythonw.exe')) { throw 'Python se nepřipravil správně.' }

  Krok 5 'Okno Neo'
  Push-Location -LiteralPath 'frontend'
  Zkousej { & npx.cmd -y npm@11.19.0 install --no-fund --no-audit | Out-Host } 'Příprava okna'
  Pop-Location; Pop-Location

  Krok 6 'OmniRoute (spojení s chytrou AI)'
  if (-not (Ma 'omniroute.cmd')) { Zkousej { & npm.cmd install -g omniroute@3.8.56 --no-fund --no-audit | Out-Host } 'Instalace OmniRoute' } else { Write-Host '  OmniRoute už tu je.' }
  $nahoda = New-Object byte[] 32
  $rng = [Security.Cryptography.RandomNumberGenerator]::Create(); $rng.GetBytes($nahoda); $rng.Dispose()
  NovySoubor (Join-Path $env:USERPROFILE '.omniroute\.env') ('STORAGE_ENCRYPTION_KEY=' + (($nahoda | ForEach-Object { $_.ToString('x2') }) -join '') + "`n")

  Krok 7 'Záložní AI do počítače (asi 2 až 3 GB)'
  try { $null = Invoke-WebRequest -UseBasicParsing 'http://127.0.0.1:11434/api/version' -TimeoutSec 3 }
  catch { Start-Process ollama -ArgumentList 'serve' -WindowStyle Hidden; Start-Sleep -Seconds 6 }
  Zkousej { & ollama pull qwen3.5:2b | Out-Host } 'Stažení záložní AI'

  Krok 8 'Čeština a ikonka na plochu'
  $domov = Join-Path $env:USERPROFILE '.openjarvis'
  NovySoubor (Join-Path $domov 'config.toml') "[intelligence]`ndefault_model = `"ultron-free`"`n"
  NovySoubor (Join-Path $domov 'cloud-keys.env') ((@('# Nastaveni Neo. Klice a hesla nikomu neposilej.', 'ULTRON_STT_LANGUAGE=cs', 'ULTRON_REPLY_LANGUAGE=Czech', 'ULTRON_VOICE=cs-CZ-AntoninNeural', 'ULTRON_HINDI_VOICE=cs-CZ-AntoninNeural', 'ULTRON_DESKTOP_STT=small', 'OMNIROUTE_LOCAL_FALLBACK=qwen3.5:2b', 'GMAIL_ADDRESS=', 'GMAIL_APP_PASSWORD=') -join "`r`n") + "`r`n")
  NovySoubor (Join-Path $domov 'voice.json') '{"voice": "neo-ava"}'
  & (Join-Path $cil 'prenos\ikonka.ps1')

  Write-Host ''
  Write-Host 'HOTOVO. Neo je nainstalovaný.' -ForegroundColor Green
  Write-Host 'Vývojář Neo: Soukal Patrik (základ: Open Ultron, autor Nitish)' -ForegroundColor Cyan
  Write-Host 'Teď se Neo zapne, otevře se návod a okno s nastavením, kde si zadáš vlastní e-mail a klíč.'
  Start-Process -FilePath (Join-Path $cil 'Start Ultron.cmd') -WorkingDirectory $cil
  if (Test-Path -LiteralPath $navod) { Start-Process $navod } 
  Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$cil\prenos\nastaveni.ps1`""
} catch {
  Write-Host ''
  Write-Host "ZASTAVILO SE TO: $($_.Exception.Message)" -ForegroundColor Red
  Write-Host 'Nic se nepokazilo. Po opravě spusť instalaci znovu, hotové kroky přeskočí.'
  exit 1
}
