# Batida Gótica: instala e atualiza sozinho. Nunca apaga mundos, teclas, shaders, texturas nem mods que a pessoa colocou.
param([string]$Destino = "$env:APPDATA\.minecraft", [string]$Lista = 'https://raw.githubusercontent.com/ArtMelloZed/batida-gotica/main/versao.json', [switch]$Teste, [string]$Falhar = '')
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.IO.Compression.FileSystem
$jogo = "$Destino\instancias\batida_neoforge"
$at = "$jogo\atualizador"
$utf8 = New-Object Text.UTF8Encoding $false

function Passo($t) { Write-Host "-> $t" -ForegroundColor Cyan }
function Fechar($t, $codigo) { Write-Host ''; Write-Host $t -ForegroundColor Yellow; if (-not $Teste) { Read-Host 'Aperte Enter para fechar' | Out-Null }; exit $codigo }
function Resumo($f) { (Get-FileHash -LiteralPath $f -Algorithm SHA256).Hash.ToLower() }
function Baixar($url, $para, $sha) {
    if ($url -notmatch '^https://' -and -not ($Teste -and $url -match '^file:///')) { throw "Endereço recusado: $url" }
    for ($i = 1; $i -le 3; $i++) {
        try {
            if ($url -match '^file:///') { Copy-Item -LiteralPath ([Uri]$url).LocalPath -Destination $para -Force }
            else { Invoke-WebRequest -Uri $url -OutFile $para -UseBasicParsing -TimeoutSec 600 -UserAgent 'BatidaGotica-Atualizador' }
            if (-not $sha -or (Resumo $para) -eq $sha) { return }
            $erro = 'arquivo diferente do esperado'
        } catch { $erro = $_.Exception.Message }
        Start-Sleep -Seconds 2
    }
    throw "Não consegui baixar $(Split-Path -Leaf $para): $erro"
}
function IdsDoMod($jar) {
    $z = $null
    try {
        $z = [IO.Compression.ZipFile]::OpenRead($jar)
        $e = $z.GetEntry('META-INF/neoforge.mods.toml'); if (-not $e) { return @() }
        $r = New-Object IO.StreamReader $e.Open(); $t = $r.ReadToEnd(); $r.Close()
        return @($t -split '\[\[' | Where-Object { $_ -like 'mods]]*' } | ForEach-Object { if ($_ -match 'modId\s*=\s*["'']([^"'']+)') { $Matches[1] } })
    } catch { return @() } finally { if ($z) { $z.Dispose() } }
}
function AbrirLauncher {
    if ($Teste) { return }
    $exe = @("${env:ProgramFiles(x86)}\Minecraft Launcher\MinecraftLauncher.exe", "$env:ProgramFiles\Minecraft Launcher\MinecraftLauncher.exe") | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
    if ($exe) { Start-Process -FilePath $exe }
    elseif (Test-Path -LiteralPath "$env:LOCALAPPDATA\Packages\Microsoft.4297127D64EC6_8wekyb3d8bbwe") { Start-Process 'explorer.exe' 'shell:AppsFolder\Microsoft.4297127D64EC6_8wekyb3d8bbwe!Minecraft' }
    else { Fechar 'Tudo certo. Abra o launcher do Minecraft e jogue pelo perfil "Batida Gótica".' 0 }
}

$desfazer = New-Object Collections.ArrayList; $naoLimpar = $false
try {
    Write-Host ''; Write-Host '  BATIDA GÓTICA' -ForegroundColor Magenta; Write-Host ''
    $perfis = @('launcher_profiles.json', 'launcher_profiles_microsoft_store.json') | ForEach-Object { Join-Path $Destino $_ } | Where-Object { Test-Path -LiteralPath $_ }
    if (-not $perfis) { Fechar 'Não achei o Minecraft neste PC. Instale o launcher oficial (Java Edition), abra uma vez com a sua conta, feche e rode de novo.' 1 }
    $estado = $null
    if (Test-Path -LiteralPath "$at\estado.json") { try { $estado = [IO.File]::ReadAllText("$at\estado.json") | ConvertFrom-Json } catch { } }

    Passo 'Procurando versão nova...'
    $baixa = Join-Path ([IO.Path]::GetTempPath()) ('batida_' + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $baixa | Out-Null
    try { Baixar $Lista "$baixa\versao.json" '' } catch {
        if ($estado) { Write-Host 'Sem internet ou site fora do ar. Abrindo a versão que você já tem.' -ForegroundColor Yellow; Start-Sleep 2; AbrirLauncher; exit 0 }
        throw
    }
    $m = [IO.File]::ReadAllText("$baixa\versao.json") | ConvertFrom-Json
    foreach ($a in $m.arquivos) { if ($a.caminho -notmatch '^(mods|resourcepacks|shaderpacks)/[^\\/:*?"<>|]+\.(jar|zip)$') { throw "Lista com caminho estranho: $($a.caminho)" } }

    # o próprio atualizador se troca primeiro
    if ($estado -and $PSCommandPath -eq "$at\atualizar.ps1" -and $m.script_sha256 -and (Resumo $PSCommandPath) -ne $m.script_sha256) {
        Baixar $m.script_url "$baixa\atualizar.ps1" $m.script_sha256
        Copy-Item -LiteralPath "$baixa\atualizar.ps1" -Destination $PSCommandPath -Force
        Remove-Item -LiteralPath $baixa -Recurse -Force
        & $PSCommandPath -Destino $Destino -Lista $Lista -Teste:$Teste -Falhar $Falhar
        exit $LASTEXITCODE
    }

    # o que falta: arquivos com o mesmo nome e tamanho contam como iguais no dia a dia; numa versão nova o conteúdo é conferido
    $nova = -not $estado -or $estado.versao -ne $m.versao
    $falta = @(foreach ($a in $m.arquivos) {
        $f = Join-Path $jogo $a.caminho
        if (-not (Test-Path -LiteralPath $f)) { if ($nova -or $a.caminho -like 'mods/*') { $a } }
        elseif ($a.caminho -like 'mods/*' -and ((Get-Item -LiteralPath $f).Length -ne $a.tamanho -or ($nova -and (Resumo $f) -ne $a.sha256))) { $a }
    })
    if (-not $nova -and -not $falta) {
        Write-Host "Você já está na versão $($m.versao)." -ForegroundColor Green
        Remove-Item -LiteralPath $baixa -Recurse -Force; AbrirLauncher; exit 0
    }
    Write-Host "Versão $($m.versao) disponível." -ForegroundColor Green
    if (-not $Teste) {
        while (Get-Process -Name 'MinecraftLauncher', 'Minecraft', 'javaw' -ErrorAction SilentlyContinue) {
            Write-Host 'Feche o Minecraft e o launcher dele.' -ForegroundColor Yellow
            Read-Host 'Depois de fechar, aperte Enter' | Out-Null
        }
    }

    # tudo é baixado e conferido antes de mexer em qualquer coisa
    if ($falta) { Passo ("Baixando {0} arquivo(s), {1:N0} MB..." -f $falta.Count, (($falta | Measure-Object tamanho -Sum).Sum / 1MB)) }
    New-Item -ItemType Directory -Force -Path "$baixa\novos" | Out-Null
    $n = 0
    foreach ($a in $falta) {
        $n++; $nome = Split-Path -Leaf $a.caminho
        if (-not $a.url) { throw "Falta o endereço de $nome" }
        Write-Host ("   {0}/{1} {2}" -f $n, $falta.Count, $nome)
        Baixar $a.url "$baixa\novos\$nome" $a.sha256
    }
    if ($nova) { Baixar $m.config_url "$baixa\config.zip" $m.config_sha256; [IO.Compression.ZipFile]::ExtractToDirectory("$baixa\config.zip", "$baixa\config") }

    $versao = "neoforge-$($m.neoforge)"
    if (-not $Teste -and -not (Test-Path -LiteralPath "$Destino\versions\$versao\$versao.json")) {
        $java = $null
        $lugares = @("$Destino\runtime", "$env:LOCALAPPDATA\Packages\Microsoft.4297127D64EC6_8wekyb3d8bbwe\LocalCache\Local\runtime", "${env:ProgramFiles(x86)}\Minecraft Launcher\runtime", "$env:ProgramFiles\Eclipse Adoptium", "$env:ProgramFiles\Java", "$env:ProgramFiles\Microsoft")
        foreach ($p in $lugares) {
            if (-not (Test-Path -LiteralPath $p)) { continue }
            foreach ($j in Get-ChildItem -LiteralPath $p -Recurse -Filter java.exe -ErrorAction SilentlyContinue) {
                $r = Join-Path $j.Directory.Parent.FullName 'release'
                if ((Test-Path -LiteralPath $r) -and ((Get-Content -LiteralPath $r -Raw) -match 'JAVA_VERSION="(\d+)') -and [int]$Matches[1] -ge 21) { $java = $j.FullName; break }
            }
            if ($java) { break }
        }
        if (-not $java) { Fechar 'Falta um passo: abra o launcher, jogue a versão 1.21.1 uma vez (ele baixa o Java sozinho), feche tudo e rode de novo.' 1 }
        Passo 'Instalando o NeoForge (uns 2 minutos)...'
        Baixar $m.neoforge_url "$baixa\neoforge.jar" $m.neoforge_sha256
        Push-Location -LiteralPath $baixa
        try { cmd /c "`"$java`" -jar neoforge.jar --install-client `"$Destino`" > neoforge.txt 2>&1" } finally { Pop-Location }
        if (-not (Test-Path -LiteralPath "$Destino\versions\$versao\$versao.json")) { throw "O NeoForge não instalou. Detalhes em $baixa\neoforge.txt" }
    }

    $data = Get-Date -Format 'yyyy-MM-dd_HH-mm-ss'
    $bk = "$Destino\instancias\batida_backups\$data"
    New-Item -ItemType Directory -Force -Path $bk, "$jogo\mods", "$jogo\config", "$jogo\resourcepacks", "$jogo\shaderpacks", $at | Out-Null
    if ($nova -and (Test-Path -LiteralPath "$jogo\saves")) {
        $tam = (Get-ChildItem -LiteralPath "$jogo\saves" -Recurse -File -Force | Measure-Object Length -Sum).Sum
        if ($tam) {
            $livre = (New-Object IO.DriveInfo ([IO.Path]::GetPathRoot($jogo))).AvailableFreeSpace
            if ($livre -lt $tam + 2GB) { throw ("Falta espaço para a cópia de segurança dos mundos ({0:N1} GB). Libere espaço e rode de novo." -f ($tam / 1GB)) }
            Passo ("Copiando seus mundos para a cópia de segurança ({0:N1} GB)..." -f ($tam / 1GB))
            robocopy "$jogo\saves" "$bk\saves" /E /R:1 /W:1 /XF session.lock /NFL /NDL /NJH /NJS /NP | Out-Null
            if ($LASTEXITCODE -ge 8) { throw 'A cópia de segurança dos mundos falhou.' }
        }
    }

    Passo 'Trocando os arquivos...'
    # sai só o que é nosso: o que a versão anterior pôs, ou outra versão de um mod que está na lista. O resto é da pessoa e fica.
    $ids = @{}; $certos = @{}; $nossos = @{}
    foreach ($a in $m.arquivos) { if ($a.caminho -like 'mods/*') { $certos[(Split-Path -Leaf $a.caminho)] = 1; foreach ($i in $a.ids) { $ids[$i] = 1 } } }
    if ($estado) { foreach ($x in $estado.mods) { $nossos[$x] = 1 } }
    $trocar = @($falta | ForEach-Object { Split-Path -Leaf $_.caminho })
    New-Item -ItemType Directory -Force -Path "$bk\mods" | Out-Null
    $daPessoa = @()
    foreach ($j in Get-ChildItem -LiteralPath "$jogo\mods" -File -Filter *.jar) {
        $sai = $false
        if ($certos[$j.Name]) { $sai = $trocar -contains $j.Name }
        elseif ($nossos[$j.Name]) { $sai = $true }
        else { foreach ($i in (IdsDoMod $j.FullName)) { if ($ids[$i]) { $sai = $true } }; if (-not $sai) { $daPessoa += $j.Name } }
        if ($sai) { Move-Item -LiteralPath $j.FullName -Destination "$bk\mods\$($j.Name)"; [void]$desfazer.Add(@('volta', "$bk\mods\$($j.Name)", $j.FullName)) }
    }
    foreach ($a in $falta) {
        $f = Join-Path $jogo $a.caminho
        Copy-Item -LiteralPath "$baixa\novos\$(Split-Path -Leaf $a.caminho)" -Destination $f -Force
        [void]$desfazer.Insert(0, @('apaga', $f, ''))
    }
    if ($Falhar -eq 'mods') { throw 'falha de teste' }

    if ($nova) {
        # ajustes de tela, som, mapa e shader são de cada um; as regras do jogo têm que ser iguais para todos
        $pessoal = '(?i)(^|\\)(iris|journeymap|jei|MouseTweaks|emotecraft|voicechat|ambientsounds|entity_(model|texture)_features|entityculling|notenoughanimations|legendarytooltips|controlling|jade|sodium|particlerain|fallingleaves)|client'
        foreach ($c in Get-ChildItem -LiteralPath "$baixa\config" -Recurse -File) {
            $rel = $c.FullName.Substring("$baixa\config\".Length); $f = Join-Path $jogo $rel
            if (Test-Path -LiteralPath $f) {
                if ($rel -eq 'options.txt' -or $rel -like 'shaderpacks\*' -or $rel -match $pessoal) { continue }
                $b = "$bk\$rel"; New-Item -ItemType Directory -Force -Path (Split-Path $b) | Out-Null
                Copy-Item -LiteralPath $f -Destination $b; [void]$desfazer.Add(@('volta', $b, $f))
            } else { [void]$desfazer.Insert(0, @('apaga', $f, '')) }
            New-Item -ItemType Directory -Force -Path (Split-Path $f) | Out-Null
            Copy-Item -LiteralPath $c.FullName -Destination $f -Force
        }
        # os CDs com músicas que não vão na internet: aproveita as que já estão no mod antigo desta pessoa
        $pm = "$jogo\resourcepacks\Batida Gotica - musicas"
        if (-not (Test-Path -LiteralPath $pm)) {
            foreach ($velho in Get-ChildItem -LiteralPath "$bk\mods" -Filter 'batida-mortal-*.jar') {
                $z = [IO.Compression.ZipFile]::OpenRead($velho.FullName)
                try {
                    foreach ($e in $z.Entries) {
                        if ($e.FullName -match '^assets/batidamortal/sounds/music/(cd_som|extra)_\d+\.ogg$') {
                            New-Item -ItemType Directory -Force -Path "$pm\assets\batidamortal\sounds\music" | Out-Null
                            [IO.Compression.ZipFileExtensions]::ExtractToFile($e, "$pm\assets\batidamortal\sounds\music\$($e.Name)", $true)
                        }
                    }
                } finally { $z.Dispose() }
            }
            if (Test-Path -LiteralPath $pm) { [IO.File]::WriteAllText("$pm\pack.mcmeta", '{"pack":{"pack_format":34,"description":"Batida Gótica: músicas dos CDs"}}', $utf8) }
        }
        if ((Test-Path -LiteralPath $pm) -and (Test-Path -LiteralPath "$jogo\options.txt")) {
            $o = [IO.File]::ReadAllText("$jogo\options.txt")
            if ($o -notmatch 'file/Batida Gotica - musicas') {
                Copy-Item -LiteralPath "$jogo\options.txt" -Destination "$bk\options.txt"; [void]$desfazer.Add(@('volta', "$bk\options.txt", "$jogo\options.txt"))
                $o = [regex]::Replace($o, '(?m)^resourcePacks:\[(.*)\]', { param($x) $v = $x.Groups[1].Value; 'resourcePacks:[' + $v + $(if ($v) { ',' } else { '' }) + '"file/Batida Gotica - musicas"]' })
                [IO.File]::WriteAllText("$jogo\options.txt", $o, $utf8)
            }
        }
    }

    $gb = [math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB)
    $mem = if ($gb -ge 24) { 8 } elseif ($gb -ge 14) { 6 } else { 4 }
    foreach ($f in $perfis) {
        $j = [IO.File]::ReadAllText($f) | ConvertFrom-Json
        if (-not $j.profiles) { $j | Add-Member -NotePropertyName profiles -NotePropertyValue ([pscustomobject]@{}) -Force }
        $chave = 'batida_mortal'; $antes = $null
        foreach ($x in $j.profiles.PSObject.Properties) { if ($x.Value.gameDir -eq $jogo) { $chave = $x.Name; $antes = $x.Value } }
        if ($antes -and $antes.lastVersionId -eq $versao) { continue }
        Copy-Item -LiteralPath $f -Destination "$f.antes_batida" -Force
        $nf = $j.profiles.PSObject.Properties['NeoForge']; if ($nf -and -not $nf.Value.gameDir) { $j.profiles.PSObject.Properties.Remove('NeoForge') }
        $agora = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ss.fffZ')
        $args1 = if ($antes -and $antes.javaArgs) { $antes.javaArgs } else { "-Xmx${mem}G -Xms2G -XX:+UseG1GC -XX:+ParallelRefProcEnabled -XX:MaxGCPauseMillis=200" }
        $j.profiles | Add-Member -NotePropertyName $chave -NotePropertyValue ([pscustomobject]@{ created = $agora; gameDir = $jogo; icon = 'Furnace_On'; javaArgs = $args1; lastUsed = $agora; lastVersionId = $versao; name = 'Batida Gótica'; type = 'custom' }) -Force
        [IO.File]::WriteAllText($f, ($j | ConvertTo-Json -Depth 30), $utf8)
    }

    if ($PSCommandPath -ne "$at\atualizar.ps1") { Copy-Item -LiteralPath $PSCommandPath -Destination "$at\atualizar.ps1" -Force }
    [IO.File]::WriteAllText("$at\ATUALIZAR.bat", "@echo off`r`nchcp 65001 >nul`r`ntitle Batida Gotica`r`npowershell -NoProfile -ExecutionPolicy Bypass -File `"%~dp0atualizar.ps1`"`r`n", $utf8)
    [IO.File]::WriteAllText("$at\estado.json", (@{ versao = $m.versao; mods = @($certos.Keys) } | ConvertTo-Json), $utf8)
    $desfazer.Clear() # daqui em diante está instalado
    if (-not $Teste) {
        $s = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path ([Environment]::GetFolderPath('Desktop')) 'Batida Gótica.lnk'))
        $s.TargetPath = "$at\ATUALIZAR.bat"; $s.WorkingDirectory = $at; $s.Description = 'Atualiza e abre a Batida Gótica'; $s.Save()
    }
    # antes de limpar: separa dentro de cada mundo as cópias antigas dos personagens (nada sai deste PC), para o /tumulo importar
    if ($nova -and (Test-Path -LiteralPath "$jogo\saves")) {
        $guardei = 0
        foreach ($w in Get-ChildItem -LiteralPath "$jogo\saves" -Directory) {
            if (-not (Test-Path -LiteralPath "$($w.FullName)\playerdata")) { continue }
            $origens = @(, @("antes_$data", "$($w.FullName)\playerdata"))
            foreach ($b in Get-ChildItem -LiteralPath "$Destino\instancias\batida_backups" -Directory) {
                if ($b.Name -ne $data -and $b.Name -match '^\d{4}-\d\d-\d\d_\d\d-\d\d-\d\d$') { $origens += , @("backup_$($b.Name)", "$($b.FullName)\saves\$($w.Name)\playerdata") }
            }
            foreach ($o in $origens) {
                $para = "$($w.FullName)\batida_recuperar\copias\$($o[0])"
                try {
                    if ((Test-Path -LiteralPath $para) -or -not (Test-Path -LiteralPath $o[1])) { continue }
                    New-Item -ItemType Directory -Force -Path $para | Out-Null
                    Get-ChildItem -LiteralPath $o[1] -File | Where-Object { $_.Name -match '^[0-9a-f-]{36}\.dat(_old)?$' } | ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $para; $guardei++ }
                } catch { Write-Host "Não separei a cópia $($o[0]): $($_.Exception.Message)" -ForegroundColor Yellow; $naoLimpar = $true }
            }
        }
        if ($guardei) { Passo "Separei $guardei cópia(s) antigas de personagens, para recuperar itens perdidos." }
    }
    # ficam as duas cópias de segurança mais novas que este programa fez
    if (-not $naoLimpar) { Get-ChildItem -LiteralPath "$Destino\instancias\batida_backups" -Directory | Where-Object { $_.Name -match '^\d{4}-\d\d-\d\d_\d\d-\d\d-\d\d$' } | Sort-Object Name -Descending | Select-Object -Skip 2 | ForEach-Object { Remove-Item -LiteralPath $_.FullName -Recurse -Force -ErrorAction SilentlyContinue } }
    # sobras do instalador antigo: fica só a última cópia dos mods; registros com mais de 7 dias saem. Mundos não entram.
    $tirar = @(); $limite = (Get-Date).AddDays(-7); $livrou = 0
    if (Test-Path -LiteralPath "$jogo\mods_antigos") {
        $tirar += @(Get-ChildItem -LiteralPath "$jogo\mods_antigos" -Directory | Where-Object { $_.Name -match '^\d{4}-\d\d-\d\d_\d\d-\d\d-\d\d$' } | Sort-Object Name -Descending | Select-Object -Skip 1)
        $tirar += @(Get-ChildItem -LiteralPath "$jogo\mods_antigos" -File -Filter 'batida-mortal-*.jar')
    }
    foreach ($x in @(@('logs', '*.log.gz'), @('crash-reports', 'crash-*.txt'))) { if (Test-Path -LiteralPath "$jogo\$($x[0])") { $tirar += @(Get-ChildItem -LiteralPath "$jogo\$($x[0])" -File -Filter $x[1] | Where-Object { $_.LastWriteTime -lt $limite }) } }
    foreach ($x in $tirar) {
        $tam = if ($x.PSIsContainer) { (Get-ChildItem -LiteralPath $x.FullName -Recurse -File | Measure-Object Length -Sum).Sum } else { $x.Length }
        try { Remove-Item -LiteralPath $x.FullName -Recurse -Force -Confirm:$false; $livrou += $tam } catch { }
    }
    if ($livrou -gt 1MB) { Passo ('Limpei sobras antigas: {0:N0} MB liberados.' -f ($livrou / 1MB)) }
    Remove-Item -LiteralPath $baixa -Recurse -Force -ErrorAction SilentlyContinue
    Write-Host ''; Write-Host "PRONTO! Batida Gótica $($m.versao) instalada." -ForegroundColor Green
    if ($daPessoa) { Write-Host "Mods seus que continuam: $($daPessoa -join ', '). Se o jogo não abrir, tire esses primeiro." }
    Write-Host 'No launcher, jogue pelo perfil "Batida Gótica".'
    if (-not $Teste) { Start-Sleep 4 }
    AbrirLauncher
    exit 0
} catch {
    $e = $_.Exception.Message
    if ($desfazer.Count) {
        Write-Host 'Deu erro no meio. Voltando para a versão anterior...' -ForegroundColor Yellow
        foreach ($d in $desfazer) { try { if ($d[0] -eq 'apaga') { Remove-Item -LiteralPath $d[1] -Force -ErrorAction SilentlyContinue } else { Copy-Item -LiteralPath $d[1] -Destination $d[2] -Force } } catch { Write-Host "Não voltou: $($d[2]). A cópia está em $($d[1])" -ForegroundColor Red } }
    }
    if ($baixa -and (Test-Path -LiteralPath $baixa)) { Remove-Item -LiteralPath $baixa -Recurse -Force -ErrorAction SilentlyContinue }
    Fechar "Não atualizou: $e`nSeu jogo antigo e seus mundos continuam no lugar. Tente de novo mais tarde." 1
}
