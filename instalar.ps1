# =====================================================================================================
#  WILDTAG STUDIO — instalador e atualizador (beta)       installer & updater · Installer & Updater · instalador
#
#  Para instalar OU atualizar, cole no PowerShell (Windows 10 ou 11):
#     irm https://raw.githubusercontent.com/brazilianwildcats/wildtag-studio-beta/main/instalar.ps1 | iex
#
#  Instala em C:\WildTag Studio (ou noutra unidade), SEM administrador e SEM o winget: Python, Node.js e ffmpeg
#  são cópias portáteis dentro da pasta do programa ("ferramentas"), baixadas das páginas oficiais.
#  Na atualização troca só os arquivos do programa: "User data" (temas; até a 0.1.4 "Dados do usuário", que fica como cópia) e "Etiquetas" nunca são tocados.
# =====================================================================================================
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}

$REPO = 'brazilianwildcats/wildtag-studio-beta'
$URL_VERSAO = "https://raw.githubusercontent.com/$REPO/main/versao.json"
$URL_ZIP = "https://github.com/$REPO/releases/latest/download/wildtag-studio.zip"
$COMANDO = "irm https://raw.githubusercontent.com/$REPO/main/instalar.ps1 | iex"
$HF_VERSAO = 'hyperframes@0.9.104'
$PY_VERSAO = '3.13.17'
$URL_PY = "https://www.python.org/ftp/python/$PY_VERSAO/python-$PY_VERSAO-embed-amd64.zip"
$URL_NODE_LISTA = 'https://nodejs.org/dist/index.json'
$URL_FFMPEG = 'https://www.gyan.dev/ffmpeg/builds/ffmpeg-release-essentials.zip'
$REG = 'HKCU:\Software\WildTag Studio'
$ESPACO_GB = 1.5

# para ensaiar sem a internet / noutra pasta (uso do autor):
#   $env:WTS_PASTA  $env:WTS_ZIP (zip local)  $env:WTS_IDIOMA = pt|en|de|es  $env:WTS_SEM_FERRAMENTAS = 1
#   $env:WTS_SEM_PERGUNTAS = 1  $env:WTS_SEM_ATALHOS = 1
$SEM_PERGUNTAS = [bool]$env:WTS_SEM_PERGUNTAS

# ----------------------------------------------------------------------------------------------- textos
$script:L = 'pt'
function T([string]$pt, [string]$en, [string]$de, [string]$es) {
    switch ($script:L) { 'en' { $en } 'de' { $de } 'es' { $es } default { $pt } }
}
function Linha { Write-Host ('=' * 72) -ForegroundColor DarkYellow }
function Titulo { param($pt, $en, $de, $es) Write-Host ''; Write-Host ('>> ' + (T $pt $en $de $es)) -ForegroundColor Yellow }
function Diz { param($pt, $en, $de, $es) Write-Host ('   ' + (T $pt $en $de $es)) }
function Ok { param($pt, $en, $de, $es) Write-Host ('   OK  ' + (T $pt $en $de $es)) -ForegroundColor Green }
function Aviso { param($pt, $en, $de, $es) Write-Host ('   !   ' + (T $pt $en $de $es)) -ForegroundColor DarkYellow }
function Para {
    param($pt, $en, $de, $es)
    Write-Host ''; Write-Host ('   X   ' + (T $pt $en $de $es)) -ForegroundColor Red
    Write-Host ''
    Write-Host ('   ' + (T 'A instalação parou. Nada do que você já tinha foi apagado. Para tentar de novo, cole o mesmo comando:' `
        'Installation stopped. Nothing you already had was deleted. To try again, paste the same command:' `
        'Die Installation wurde angehalten. Nichts von deinen Daten wurde gelöscht. Um es erneut zu versuchen, füge denselben Befehl ein:' `
        'La instalación se detuvo. No se borró nada de lo que ya tenías. Para intentarlo de nuevo, pega el mismo comando:'))
    Write-Host ('   ' + $COMANDO) -ForegroundColor Cyan
    throw 'parou'
}
function Pergunta([string]$txt, [bool]$padraoSim = $true) {
    if ($SEM_PERGUNTAS) { return $padraoSim }
    $s = T 's' 'y' 'j' 's'
    $op = if ($padraoSim) { "[$($s.ToUpper())/n]" } else { "[$s/N]" }
    $r = Read-Host ('   ' + $txt + ' ' + $op)
    if ([string]::IsNullOrWhiteSpace($r)) { return $padraoSim }
    return $r.Trim().ToLower().StartsWith($s)
}
function Baixa([string]$url, [string]$destino, [string]$nome) {
    for ($i = 1; $i -le 3; $i++) {
        try { Invoke-WebRequest $url -OutFile $destino -UseBasicParsing; return }
        catch { if ($i -lt 3) { Aviso "falhou ao baixar $nome, tentando de novo ($($i + 1)/3)…" "download of $nome failed, retrying ($($i + 1)/3)…" "Download von $nome fehlgeschlagen, neuer Versuch ($($i + 1)/3)…" "falló la descarga de $nome, reintentando ($($i + 1)/3)…"; Start-Sleep -Seconds 5 } }
    }
    Para "Não consegui baixar $nome. Confira a internet e tente de novo." "I couldn't download $nome. Check the internet connection and try again." "$nome konnte nicht heruntergeladen werden. Prüfe die Internetverbindung und versuche es erneut." "No pude descargar $nome. Revisa la conexión a internet e inténtalo de nuevo."
}
function Sha256([string]$p) {
    $sha = [Security.Cryptography.SHA256]::Create()
    $fs = [IO.File]::OpenRead($p)
    try { -join ($sha.ComputeHash($fs) | ForEach-Object { $_.ToString('x2') }) } finally { $fs.Dispose() }
}
function Extrai([string]$zip, [string]$destino) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    if (Test-Path $destino) { Remove-Item -Recurse -Force $destino }
    [IO.Compression.ZipFile]::ExtractToDirectory($zip, $destino)
}
function PastaInstalada {
    if ($env:WTS_PASTA) { if (Test-Path (Join-Path $env:WTS_PASTA 'versao.json')) { return $env:WTS_PASTA } else { return $null } }
    try { $p = (Get-ItemProperty -Path $REG -Name 'Pasta' -ErrorAction Stop).Pasta } catch { $p = $null }
    if ($p -and (Test-Path (Join-Path $p 'versao.json'))) { return $p }
    return $null
}
function EscolhePasta {
    if ($env:WTS_PASTA) { New-Item -ItemType Directory -Force $env:WTS_PASTA | Out-Null; return $env:WTS_PASTA }
    $uns = @(Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' | Sort-Object DeviceID)
    $livre = { param($d) [math]::Round($d.FreeSpace / 1GB, 1) }
    $boas = @($uns | Where-Object { (& $livre $_) -ge $ESPACO_GB })
    if (-not $boas) { Para "Nenhuma unidade tem $ESPACO_GB GB livres." "No drive has $ESPACO_GB GB free." "Kein Laufwerk hat $ESPACO_GB GB frei." "Ninguna unidad tiene $ESPACO_GB GB libres." }
    $sug = $boas | Where-Object { $_.DeviceID -eq 'C:' } | Select-Object -First 1
    if (-not $sug) { $sug = $boas | Sort-Object FreeSpace -Descending | Select-Object -First 1 }
    $n = [array]::IndexOf($boas, $sug) + 1
    if ($boas.Count -gt 1 -and -not $SEM_PERGUNTAS) {
        Write-Host ''
        Diz 'Em qual unidade instalar?' 'Which drive should it go on?' 'Auf welchem Laufwerk installieren?' '¿En qué unidad instalar?'
        for ($k = 0; $k -lt $boas.Count; $k++) {
            $d = $boas[$k]
            $marca = if ($d -eq $sug) { T '   <- sugerida' '   <- suggested' '   <- empfohlen' '   <- sugerida' } else { '' }
            Write-Host ("     $($k + 1) = $($d.DeviceID)\WildTag Studio · $(& $livre $d) GB" + (T ' livres' ' free' ' frei' ' libres') + $marca)
        }
        $r = (Read-Host ('   ' + (T 'Número da unidade' 'Drive number' 'Nummer des Laufwerks' 'Número de la unidad') + " [$n]")).Trim()
        if ($r -match '^\d+$' -and [int]$r -ge 1 -and [int]$r -le $boas.Count) { $n = [int]$r }
    }
    $pasta = Join-Path ($boas[$n - 1].DeviceID + '\') 'WildTag Studio'
    try {
        New-Item -ItemType Directory -Force $pasta | Out-Null
        $t = Join-Path $pasta '.teste'; Set-Content -LiteralPath $t -Value 'ok'; Remove-Item -LiteralPath $t -Force
    } catch { Para "Não consegui criar a pasta $pasta." "I couldn't create the folder $pasta." "Der Ordner $pasta konnte nicht erstellt werden." "No pude crear la carpeta $pasta." }
    return $pasta
}

# ----------------------------------------------------------------------------------------------- 0. idioma
Clear-Host
Linha
Write-Host '   WILDTAG STUDIO  ·  beta' -ForegroundColor Yellow
Linha
if ($env:WTS_IDIOMA) { $script:L = $env:WTS_IDIOMA }
else {
    Write-Host ''
    Write-Host '   1 = Português'
    Write-Host '   2 = English'
    Write-Host '   3 = Deutsch'
    Write-Host '   4 = Español'
    $r = (Read-Host '   Idioma / Language / Sprache / Idioma [1]').Trim()
    $script:L = @{ '2' = 'en'; '3' = 'de'; '4' = 'es' }[$r]
    if (-not $script:L) { $script:L = 'pt' }
}

try {
    if ([Environment]::OSVersion.Version.Major -lt 10 -or -not [Environment]::Is64BitOperatingSystem) {
        Para 'O WildTag Studio precisa do Windows 10 ou 11 de 64 bits.' 'WildTag Studio needs 64-bit Windows 10 or 11.' 'WildTag Studio braucht Windows 10 oder 11 (64 Bit).' 'WildTag Studio necesita Windows 10 u 11 de 64 bits.'
    }
    # ------------------------------------------------------------------------------------------- 1. o que vai acontecer
    $PASTA = PastaInstalada
    $atual = if ($PASTA) { (Get-Content (Join-Path $PASTA 'versao.json') -Raw -Encoding UTF8 | ConvertFrom-Json).versao } else { $null }
    $nova = $null
    if (-not $env:WTS_ZIP) {
        try { $nova = Invoke-RestMethod $URL_VERSAO -UseBasicParsing }
        catch { Para 'Não consegui falar com o GitHub. Confira a internet.' "I couldn't reach GitHub. Check the internet connection." 'GitHub ist nicht erreichbar. Prüfe die Internetverbindung.' 'No pude conectar con GitHub. Revisa internet.' }
    }
    Write-Host ''
    if ($atual) {
        Diz "WildTag Studio já instalado (versão $atual):" "WildTag Studio is already installed (version $atual):" "WildTag Studio ist schon installiert (Version $atual):" "WildTag Studio ya está instalado (versión $atual):"
        Diz "   $PASTA" "   $PASTA" "   $PASTA" "   $PASTA"
        if ($nova) {
            Diz "Versão nova: $($nova.versao)  ($($nova.data))" "New version: $($nova.versao)  ($($nova.data))" "Neue Version: $($nova.versao)  ($($nova.data))" "Versión nueva: $($nova.versao)  ($($nova.data))"
            $nov = $nova.novidades.($script:L); if (-not $nov) { $nov = $nova.novidades.en }
            Write-Host ('   ' + $nov)
            if ($nova.versao -eq $atual -and -not (Pergunta (T 'Você já tem esta versão. Instalar de novo (conserta arquivos faltando)?' 'You already have this version. Install again (repairs missing files)?' 'Du hast diese Version schon. Erneut installieren (repariert fehlende Dateien)?' 'Ya tienes esta versión. ¿Instalar de nuevo (repara archivos que falten)?') $false)) {
                Write-Host ''; Ok 'Nada a fazer: já está na versão mais nova.' 'Nothing to do: already up to date.' 'Nichts zu tun: schon aktuell.' 'Nada que hacer: ya está actualizado.'
                return
            }
        }
        Diz 'Seus temas e suas etiquetas ficam como estão.' 'Your themes and labels stay as they are.' 'Deine Themen und Labels bleiben, wie sie sind.' 'Tus temas y etiquetas se quedan como están.'
    } else {
        Diz 'Este instalador prepara o WildTag Studio neste computador. Ele explica cada passo.' 'This installer sets up WildTag Studio on this computer. It explains every step.' 'Dieser Installer richtet WildTag Studio auf diesem Computer ein und erklärt jeden Schritt.' 'Este instalador prepara WildTag Studio en esta computadora. Explica cada paso.'
        $PASTA = EscolhePasta
        Diz "Pasta: $PASTA" "Folder: $PASTA" "Ordner: $PASTA" "Carpeta: $PASTA"
    }
    Write-Host ''
    Diz 'O que pode ser baixado (só o que faltar; tudo gratuito, das páginas oficiais, sem administrador):' 'What may be downloaded (only what is missing; all free, from the official sources, no admin rights):' 'Was heruntergeladen werden kann (nur was fehlt; alles kostenlos, von den offiziellen Seiten, ohne Administrator):' 'Lo que se puede descargar (solo lo que falte; todo gratis, de las páginas oficiales, sin administrador):'
    Diz '  • Python .............. python.org (~11 MB)' '  • Python .............. python.org (~11 MB)' '  • Python .............. python.org (~11 MB)' '  • Python .............. python.org (~11 MB)'
    Diz '  • Node.js ............. nodejs.org (~35 MB)' '  • Node.js ............. nodejs.org (~35 MB)' '  • Node.js ............. nodejs.org (~35 MB)' '  • Node.js ............. nodejs.org (~35 MB)'
    Diz '  • ffmpeg .............. gyan.dev (~120 MB)' '  • ffmpeg .............. gyan.dev (~120 MB)' '  • ffmpeg .............. gyan.dev (~120 MB)' '  • ffmpeg .............. gyan.dev (~120 MB)'
    Diz '  • Chrome do HyperFrames (desenha as animações, ~150 MB)' "  • HyperFrames' Chrome (draws the animations, ~150 MB)" '  • Chrome von HyperFrames (zeichnet die Animationen, ~150 MB)' '  • Chrome de HyperFrames (dibuja las animaciones, ~150 MB)'
    Diz '  • O programa WildTag Studio (~10 MB)' '  • The WildTag Studio program (~10 MB)' '  • Das Programm WildTag Studio (~10 MB)' '  • El programa WildTag Studio (~10 MB)'
    Diz 'Leva de 3 a 15 minutos, conforme a internet.' 'It takes 3 to 15 minutes, depending on the internet.' 'Dauert 3 bis 15 Minuten, je nach Internet.' 'Tarda de 3 a 15 minutos, según la conexión.'
    if (-not (Pergunta (T 'Continuar?' 'Continue?' 'Weiter?' '¿Continuar?'))) { Diz 'Cancelado.' 'Cancelled.' 'Abgebrochen.' 'Cancelado.'; return }

    $FER = Join-Path $PASTA 'ferramentas'
    New-Item -ItemType Directory -Force $FER | Out-Null
    $tmp = Join-Path $env:TEMP ('wildtag-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Force $tmp | Out-Null

    # ------------------------------------------------------------------------------------------- 2. ferramentas portáteis
    if (-not $env:WTS_SEM_FERRAMENTAS) {
        Titulo '1/5  Python' '1/5  Python' '1/5  Python' '1/5  Python'
        $py = Join-Path $FER 'python\python.exe'
        if (Test-Path $py) { Ok 'já está na pasta' 'already in the folder' 'schon im Ordner' 'ya está en la carpeta' }
        else {
            Baixa $URL_PY (Join-Path $tmp 'py.zip') 'Python'
            Extrai (Join-Path $tmp 'py.zip') (Join-Path $FER 'python')
            Ok "Python $PY_VERSAO" "Python $PY_VERSAO" "Python $PY_VERSAO" "Python $PY_VERSAO"
        }

        Titulo '2/5  Node.js' '2/5  Node.js' '2/5  Node.js' '2/5  Node.js'
        $node = Join-Path $FER 'node\node.exe'
        if (Test-Path $node) { Ok "já está na pasta ($(& $node --version))" "already in the folder ($(& $node --version))" "schon im Ordner ($(& $node --version))" "ya está en la carpeta ($(& $node --version))" }
        else {
            try { $lista = Invoke-RestMethod $URL_NODE_LISTA -UseBasicParsing } catch { Para 'Não consegui falar com nodejs.org.' "I couldn't reach nodejs.org." 'nodejs.org ist nicht erreichbar.' 'No pude conectar con nodejs.org.' }
            $v = ($lista | Where-Object { $_.lts -and ($_.files -contains 'win-x64-zip') } | Select-Object -First 1).version
            $nomeZip = "node-$v-win-x64.zip"
            Baixa "https://nodejs.org/dist/$v/$nomeZip" (Join-Path $tmp $nomeZip) 'Node.js'
            $somas = (Invoke-WebRequest "https://nodejs.org/dist/$v/SHASUMS256.txt" -UseBasicParsing).Content
            $esperado = (($somas -split "`n") | Where-Object { $_ -match [regex]::Escape($nomeZip) } | Select-Object -First 1).Split(' ')[0]
            if ((Sha256 (Join-Path $tmp $nomeZip)) -ne $esperado) { Para 'O Node.js baixado veio estragado. Tente de novo.' 'The downloaded Node.js is damaged. Try again.' 'Das heruntergeladene Node.js ist beschädigt. Versuche es erneut.' 'El Node.js descargado está dañado. Inténtalo de nuevo.' }
            Extrai (Join-Path $tmp $nomeZip) (Join-Path $tmp 'node')
            if (Test-Path (Join-Path $FER 'node')) { Remove-Item -Recurse -Force (Join-Path $FER 'node') }
            Move-Item (Get-ChildItem (Join-Path $tmp 'node') -Directory | Select-Object -First 1).FullName (Join-Path $FER 'node')
            Ok "Node.js $v" "Node.js $v" "Node.js $v" "Node.js $v"
        }

        Titulo '3/5  ffmpeg' '3/5  ffmpeg' '3/5  ffmpeg' '3/5  ffmpeg'
        $ff = Join-Path $FER 'ffmpeg\bin\ffmpeg.exe'
        if (Test-Path $ff) { Ok 'já está na pasta' 'already in the folder' 'schon im Ordner' 'ya está en la carpeta' }
        else {
            Baixa $URL_FFMPEG (Join-Path $tmp 'ffmpeg.zip') 'ffmpeg'
            $esperado = ((Invoke-WebRequest "$URL_FFMPEG.sha256" -UseBasicParsing).Content -as [string]).Trim().Split(' ')[0]
            if ($esperado -and (Sha256 (Join-Path $tmp 'ffmpeg.zip')) -ne $esperado.ToLower()) { Para 'O ffmpeg baixado veio estragado. Tente de novo.' 'The downloaded ffmpeg is damaged. Try again.' 'Das heruntergeladene ffmpeg ist beschädigt. Versuche es erneut.' 'El ffmpeg descargado está dañado. Inténtalo de nuevo.' }
            Extrai (Join-Path $tmp 'ffmpeg.zip') (Join-Path $tmp 'ffmpeg')
            $bin = (Get-ChildItem (Join-Path $tmp 'ffmpeg') -Recurse -Filter 'ffmpeg.exe' | Select-Object -First 1).DirectoryName
            New-Item -ItemType Directory -Force (Join-Path $FER 'ffmpeg\bin') | Out-Null
            foreach ($e in 'ffmpeg.exe', 'ffprobe.exe') { Copy-Item (Join-Path $bin $e) (Join-Path $FER 'ffmpeg\bin') -Force }
            Get-ChildItem (Join-Path $tmp 'ffmpeg') -Recurse -Filter 'LICENSE*' | Select-Object -First 1 | Copy-Item -Destination (Join-Path $FER 'ffmpeg') -ErrorAction SilentlyContinue
            Ok 'ffmpeg' 'ffmpeg' 'ffmpeg' 'ffmpeg'
        }
    }

    # ------------------------------------------------------------------------------------------- 3. o programa
    Titulo '4/5  WildTag Studio' '4/5  WildTag Studio' '4/5  WildTag Studio' '4/5  WildTag Studio'
    $zip = Join-Path $tmp 'wildtag-studio.zip'
    if ($env:WTS_ZIP) { Copy-Item $env:WTS_ZIP $zip } else { Baixa $URL_ZIP $zip 'WildTag Studio' }
    $novoDir = Join-Path $tmp 'novo'
    Extrai $zip $novoDir
    $manNovo = Get-Content (Join-Path $novoDir 'manifesto.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $arqNovos = @($manNovo.arquivos.PSObject.Properties.Name)
    foreach ($f in $arqNovos) {
        $p = Join-Path $novoDir $f
        if (-not (Test-Path -LiteralPath $p)) { Para "Pacote incompleto ($f)." "Incomplete package ($f)." "Unvollständiges Paket ($f)." "Paquete incompleto ($f)." }
        if ((Sha256 $p) -ne $manNovo.arquivos.$f) { Para "Pacote estragado ($f)." "Damaged package ($f)." "Beschädigtes Paket ($f)." "Paquete dañado ($f)." }
    }
    Ok "pacote conferido ($($arqNovos.Count) arquivos, versão $($manNovo.versao))" "package checked ($($arqNovos.Count) files, version $($manNovo.versao))" "Paket geprüft ($($arqNovos.Count) Dateien, Version $($manNovo.versao))" "paquete revisado ($($arqNovos.Count) archivos, versión $($manNovo.versao))"
    $manVelhoP = Join-Path $PASTA 'manifesto.json'
    $arqVelhos = @()
    if (Test-Path $manVelhoP) {
        $manVelho = Get-Content $manVelhoP -Raw -Encoding UTF8 | ConvertFrom-Json
        $arqVelhos = @($manVelho.arquivos.PSObject.Properties.Name)
        $guarda = Join-Path $PASTA ('Versões anteriores\' + $manVelho.versao)
        foreach ($f in $arqVelhos) {
            $src = Join-Path $PASTA $f
            if (Test-Path -LiteralPath $src) { $dst = Join-Path $guarda $f; New-Item -ItemType Directory -Force (Split-Path $dst) | Out-Null; Copy-Item -LiteralPath $src -Destination $dst -Force }
        }
        Get-ChildItem (Join-Path $PASTA 'Versões anteriores') -Directory | Where-Object { $_.Name -ne $manVelho.versao } | Remove-Item -Recurse -Force
    }
    foreach ($f in $arqNovos) {
        if ($f.StartsWith('User data/') -or $f.StartsWith('Dados do usu') -or $f.StartsWith('Etiquetas/') -or $f.StartsWith('ferramentas/')) { continue }
        $dst = Join-Path $PASTA $f
        New-Item -ItemType Directory -Force (Split-Path $dst) | Out-Null
        Copy-Item -LiteralPath (Join-Path $novoDir $f) -Destination $dst -Force
    }
    Copy-Item -LiteralPath (Join-Path $novoDir 'manifesto.json') -Destination $manVelhoP -Force
    $setNovos = New-Object 'System.Collections.Generic.HashSet[string]' (, [string[]]$arqNovos)
    foreach ($f in $arqVelhos) {   # arquivos que saíram do programa (nunca o que a pessoa criou)
        if (-not $setNovos.Contains($f) -and -not $f.StartsWith('User data/') -and -not $f.StartsWith('Dados do usu') -and -not $f.StartsWith('Etiquetas/')) {
            $p = Join-Path $PASTA $f; if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force }
        }
    }
    foreach ($d in 'User data\Themes', 'Etiquetas') { New-Item -ItemType Directory -Force (Join-Path $PASTA $d) | Out-Null }
    if (-not $env:WTS_PASTA) { New-Item -Path $REG -Force | Out-Null; Set-ItemProperty -Path $REG -Name 'Pasta' -Value $PASTA }
    Ok "programa em $PASTA" "program in $PASTA" "Programm in $PASTA" "programa en $PASTA"

    # ------------------------------------------------------------------------------------------- 4. Chrome do HyperFrames
    if (-not $env:WTS_SEM_FERRAMENTAS) {
        Titulo '5/5  Chrome do HyperFrames (desenha as animações)' "5/5  HyperFrames' Chrome (draws the animations)" '5/5  Chrome von HyperFrames (zeichnet die Animationen)' '5/5  Chrome de HyperFrames (dibuja las animaciones)'
        $env:Path = (Join-Path $FER 'node') + ';' + (Join-Path $FER 'ffmpeg\bin') + ';' + $env:Path
        Push-Location (Join-Path $PASTA 'programa\motor')
        try { & (Join-Path $FER 'node\npx.cmd') --yes $HF_VERSAO browser ensure; $okChrome = ($LASTEXITCODE -eq 0) } catch { $okChrome = $false }
        Pop-Location
        if ($okChrome) { Ok 'pronto' 'ready' 'fertig' 'listo' }
        else { Aviso 'será baixado na primeira etiqueta (precisa de internet).' 'it will be downloaded with the first label (needs internet).' 'wird beim ersten Label heruntergeladen (braucht Internet).' 'se descargará con la primera etiqueta (necesita internet).' }
    }
    Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue

    # ------------------------------------------------------------------------------------------- 5. atalhos
    $abrir = Join-Path $PASTA 'Abrir WildTag Studio.bat'
    $icone = Join-Path $PASTA 'programa\static\icone.ico'
    $atualizar = Join-Path $PASTA 'Atualizar WildTag Studio.bat'
    Set-Content -LiteralPath $atualizar -Encoding ASCII -Value @('@echo off', 'title WildTag Studio', "powershell -NoProfile -ExecutionPolicy Bypass -Command `"$COMANDO`"", 'pause')
    if (-not $env:WTS_SEM_ATALHOS) {
        $sh = New-Object -ComObject WScript.Shell
        $menu = Join-Path ([Environment]::GetFolderPath('Programs')) 'WildTag Studio'
        New-Item -ItemType Directory -Force $menu | Out-Null
        $nomeAtualizar = T 'Atualizar WildTag Studio' 'Update WildTag Studio' 'WildTag Studio aktualisieren' 'Actualizar WildTag Studio'
        foreach ($atalho in @(@([Environment]::GetFolderPath('Desktop'), 'WildTag Studio', $abrir), @($menu, 'WildTag Studio', $abrir), @($menu, $nomeAtualizar, $atualizar))) {
            $k = $sh.CreateShortcut((Join-Path $atalho[0] ($atalho[1] + '.lnk')))
            $k.TargetPath = $atalho[2]; $k.WorkingDirectory = (Split-Path $atalho[2]); $k.IconLocation = $icone; $k.WindowStyle = 1; $k.Save()   # janela normal, como o Editor Trail Cam
        }
        Ok 'atalho na área de trabalho e no menu Iniciar' 'shortcut on the desktop and in the Start menu' 'Verknüpfung auf dem Desktop und im Startmenü' 'acceso directo en el escritorio y en el menú Inicio'
    }

    Write-Host ''
    Linha
    Write-Host ('   ' + (T "PRONTO! WildTag Studio $($manNovo.versao) instalado." "DONE! WildTag Studio $($manNovo.versao) installed." "FERTIG! WildTag Studio $($manNovo.versao) ist installiert." "¡LISTO! WildTag Studio $($manNovo.versao) instalado.")) -ForegroundColor Green
    Linha
    Diz 'Para abrir: dois cliques em "WildTag Studio" na área de trabalho.' 'To open: double-click "WildTag Studio" on the desktop.' 'Zum Öffnen: Doppelklick auf „WildTag Studio“ auf dem Desktop.' 'Para abrir: doble clic en "WildTag Studio" en el escritorio.'
    Diz 'Para atualizar: cole o mesmo comando de novo.' 'To update: paste the same command again.' 'Zum Aktualisieren: denselben Befehl erneut einfügen.' 'Para actualizar: pega el mismo comando de nuevo.'
    if (-not $SEM_PERGUNTAS -and (Pergunta (T 'Abrir o programa agora?' 'Open the program now?' 'Programm jetzt öffnen?' '¿Abrir el programa ahora?'))) { Start-Process $abrir -WorkingDirectory $PASTA }
}
catch {
    if ($_.Exception.Message -ne 'parou') {
        Write-Host ''
        Write-Host ('   X   ' + (T 'Erro inesperado: ' 'Unexpected error: ' 'Unerwarteter Fehler: ' 'Error inesperado: ') + $_.Exception.Message) -ForegroundColor Red
        Write-Host ('   ' + (T 'Nada do que você já tinha foi apagado. Mande uma foto desta tela para quem te passou o programa.' 'Nothing you already had was deleted. Send a picture of this screen to whoever gave you the program.' 'Nichts wurde gelöscht. Schicke ein Foto dieses Bildschirms an die Person, die dir das Programm gegeben hat.' 'No se borró nada. Manda una foto de esta pantalla a quien te pasó el programa.'))
    }
}
