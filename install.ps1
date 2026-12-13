function Install-Tachytome {
    $ErrorActionPreference = "Stop"
    $ProgressPreference    = "SilentlyContinue"
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

    $repo = "nnra6864/tachytome"
    $url  = "https://github.com/$repo"

    function Has($name) {
        [bool](Get-Command $name -ErrorAction SilentlyContinue)
    }

    function Refresh-Path {
        $env:Path = [Environment]::GetEnvironmentVariable("Path", "Machine") + ";" + [Environment]::GetEnvironmentVariable("Path", "User")
    }

    function Sorted-Tags($names) {
        $tags = foreach ($name in $names) {
            $v = $name -replace "^v", ""
            if ($v -notmatch "^\d+(\.\d+)*$") { continue }
            $parts  = @($v.Split(".") | ForEach-Object { [int]$_ })
            $padded = $parts + @(0, 0, 0, 0)
            $key    = (($padded[0..3] | ForEach-Object { "{0:D6}" -f $_ }) -join "") + ("{0:D2}" -f $parts.Count)
            [pscustomobject]@{ Key = $key; Name = $name }
        }
        return @($tags | Sort-Object Key -Descending | ForEach-Object { $_.Name })
    }

    function Fetch-Tags {
        try {
            if (Has "git") {
                $names = git ls-remote --tags --refs "$url.git" | ForEach-Object { ($_ -split "/")[-1] }
                if ($LASTEXITCODE -eq 0) { return Sorted-Tags $names }
            }
            return Sorted-Tags (Invoke-RestMethod "https://api.github.com/repos/$repo/tags?per_page=100").name
        } catch {
            return @()
        }
    }

    function Latest-Release {
        try {
            return (Invoke-RestMethod "https://api.github.com/repos/$repo/releases/latest").tag_name
        } catch {
            return $null
        }
    }

    function Install-Git($target, $ref) {
        Write-Host "Cloning Tachytome $($ref.Name) into $target..."
        if ($ref.Tag) {
            git clone -q --no-checkout "$url.git" $target
            if ($LASTEXITCODE -ne 0) { throw "Failed to clone $url" }
            git -C $target -c advice.detachedHead=false checkout -q $ref.Name
            if ($LASTEXITCODE -ne 0) { throw "Failed to check out $($ref.Name)" }
        } else {
            git clone -q -b $ref.Name "$url.git" $target
            if ($LASTEXITCODE -ne 0) { throw "Failed to clone $url" }
        }
    }

    function Install-Archive($target, $ref) {
        $path = if ($ref.Tag) { "refs/tags/$($ref.Name)" } else { "refs/heads/$($ref.Name)" }
        Write-Host "Downloading Tachytome $($ref.Name) into $target..."
        $tmp = Join-Path ([IO.Path]::GetTempPath()) ("tachytome_" + [guid]::NewGuid())
        New-Item -ItemType Directory -Force -Path $tmp | Out-Null
        try {
            $zip = Join-Path $tmp "tachytome.zip"
            Invoke-WebRequest -UseBasicParsing -Uri "$url/archive/$path.zip" -OutFile $zip
            Expand-Archive -Path $zip -DestinationPath $tmp
            $inner = Get-ChildItem -Path $tmp -Directory | Select-Object -First 1
            New-Item -ItemType Directory -Force -Path $target | Out-Null
            Copy-Item -Path (Join-Path $inner.FullName "*") -Destination $target -Recurse -Force
        } finally {
            Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
        }
    }

    function Install-Pack($packs, $pack_url) {
        $rest = $pack_url.Trim() -replace "^[a-zA-Z][\w+.-]*://", ""
        if ($rest -eq $pack_url.Trim()) { $rest = $rest -replace "^[^@]*@", "" -replace ":", "/" }
        $rest = $rest.TrimEnd("/") -replace "\.git$", ""
        $host_name = ($rest -split "/")[0] -replace "^.*@", "" -replace ":\d+$", ""
        $path      = $rest.Substring($rest.IndexOf("/") + 1)
        if ($rest.IndexOf("/") -lt 0 -or $path -notmatch "^[^/\s]+/[^/\s]+$") {
            Write-Warning "$pack_url isn't a repo URL"
            return
        }
        $name = ($path -split "/")[1]
        $dest = Join-Path $packs $name
        if (Test-Path $dest) {
            Write-Warning "$name is already installed"
            return
        }
        New-Item -ItemType Directory -Force -Path $packs | Out-Null
        if (Has "git") {
            git clone -q $pack_url $dest
            if ($LASTEXITCODE -eq 0) { Write-Host "Installed $name" } else { Write-Warning "Failed to clone $pack_url" }
            return
        }
        $api = if ($host_name -eq "github.com") { "https://api.github.com/repos/$path" } else { "https://$host_name/api/v1/repos/$path" }
        $ref = $null
        try { $ref = (Invoke-RestMethod "$api/releases/latest").tag_name } catch { }
        if (-not $ref) {
            try { $ref = (Invoke-RestMethod $api).default_branch } catch { }
        }
        if (-not $ref) {
            Write-Warning "Failed to find a release or branch of $pack_url"
            return
        }
        $tmp = Join-Path ([IO.Path]::GetTempPath()) ("tachytome_pack_" + [guid]::NewGuid())
        New-Item -ItemType Directory -Force -Path $tmp | Out-Null
        try {
            $zip = Join-Path $tmp "pack.zip"
            Invoke-WebRequest -UseBasicParsing -Uri "https://$host_name/$path/archive/$ref.zip" -OutFile $zip
            Expand-Archive -Path $zip -DestinationPath $tmp
            $inner = Get-ChildItem -Path $tmp -Directory | Select-Object -First 1
            New-Item -ItemType Directory -Force -Path $dest | Out-Null
            Copy-Item -Path (Join-Path $inner.FullName "*") -Destination $dest -Recurse -Force
            Set-Content -Path (Join-Path $dest ".tachytome.json") -Value (@{ url = $pack_url; ref = $ref } | ConvertTo-Json -Compress) -NoNewline
            Write-Host "Installed $name"
        } catch {
            Write-Warning "Failed to download $pack_url"
        } finally {
            Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
        }
    }

    function Conf-Get($key, $default) {
        if (-not (Test-Path $user_conf)) { return $default }
        $line = Select-String -Path $user_conf -Pattern "^$key=(.*)$" | Select-Object -Last 1
        if ($line -and $line.Matches[0].Groups[1].Value) { return $line.Matches[0].Groups[1].Value }
        return $default
    }

    function Conf-Set($key, $value, $default) {
        if ($value -eq (Conf-Get $key $default)) { return }
        New-Item -ItemType Directory -Force -Path (Split-Path $user_conf) | Out-Null
        $lines = @()
        if (Test-Path $user_conf) { $lines = @(Get-Content $user_conf | Where-Object { $_ -notmatch "^$key=" }) }
        $lines += "$key=$value"
        Set-Content -Path $user_conf -Value $lines
        Write-Host "Set $key=$value in $user_conf"
    }

    function Read-Key {
        $k = [Console]::ReadKey($true)
        switch ($k.Key) {
            "UpArrow"   { return "up" }
            "DownArrow" { return "down" }
            "Enter"     { return "enter" }
            "Spacebar"  { return "enter" }
            "Escape"    { return "back" }
        }
        switch -CaseSensitive ([string]$k.KeyChar) {
            "k" { return "up" }
            "j" { return "down" }
        }
        return [string]$k.KeyChar
    }

    function Show-Row($text, $selected) {
        if ($selected) { Write-Host ("> " + $text) -ForegroundColor Black -BackgroundColor Gray } else { Write-Host ("  " + $text) }
    }

    function Pick($title, $items, $current) {
        $at = 0
        for ($i = 0; $i -lt $items.Count; $i++) { if ($items[$i][0] -eq $current) { $at = $i } }
        while ($true) {
            Clear-Host
            Write-Host "$title`n"
            for ($i = 0; $i -lt $items.Count; $i++) { Show-Row ("{0,-8}{1}" -f $items[$i][0], $items[$i][1]) ($i -eq $at) }
            Write-Host "`nUp/Down move  Enter pick  Esc back"
            switch (Read-Key) {
                "up"    { if ($at -gt 0) { $at-- } }
                "down"  { if ($at -lt $items.Count - 1) { $at++ } }
                "enter" { return $items[$at][0] }
                "back"  { return $null }
                "q"     { return $null }
            }
        }
    }

    function Winget-State {
        if (-not (Has "winget")) { return "install" }
        try { winget --version 2>$null | Out-Null } catch { return "repair" }
        if ($LASTEXITCODE -eq 0) { return "found" }
        return "repair"
    }

    function Install-Winget {
        Write-Host "Installing winget..."
        try {
            Install-PackageProvider -Name NuGet -Force -Scope CurrentUser | Out-Null
            Install-Module -Name Microsoft.WinGet.Client -Force -Repository PSGallery -Scope CurrentUser
            Import-Module Microsoft.WinGet.Client
            Repair-WinGetPackageManager -Force -Latest | Out-Null
        } catch {
            Write-Warning "Failed to install winget: $_"
        }
        Refresh-Path
    }

    function Dep-Text($state) {
        if ($state -ne "found" -and $wg.State -eq "off") { return "missing, no winget" }
        switch ($state) {
            "found" { return "found" }
            "on"    { return "install (winget)" }
            "off"   { return "skip" }
        }
    }

    function Row-Value($id) {
        switch ($id) {
            "version"  { if ($sel.version -eq "latest" -and $latest) { return "latest ($latest)" } else { return $sel.version } }
            "language" { if ($sel.language -eq "auto") { return "auto" }; return ($language_items | Where-Object { $_[0] -eq $sel.language } | ForEach-Object { $_[1] }) }
            "updates"  { return $sel.updates }
            "menu"     { return $sel.menu }
            "presets"  { return $sel.presets }
            "packs"    { if ($packs.Count -eq 0) { return "none" } else { return (($packs | ForEach-Object { ($_.TrimEnd("/") -replace "\.git$", "" -split "[/:]")[-1] }) -join ", ") } }
        }
        if ($id -eq "winget") {
            if ($wg.State -eq "on") { return $wg.Kind }
            if ($wg.State -eq "off") { return "skip" }
            return "found"
        }
        return Dep-Text $deps[$id].State
    }

    function Uninstall {
        $config = Split-Path $user_conf
        $picked = Pick "Uninstall Tachytome?" @(@("keep", "Keep your config"), @("remove", "Remove your config too, $config and $state_dir"), @("cancel", "Cancel")) "keep"
        if (-not $picked -or $picked -eq "cancel") { return $false }
        Clear-Host
        Remove-Item -Recurse -Force $target
        Write-Host "Removed $target"
        if ($picked -eq "remove") {
            Remove-Item -Recurse -Force $config, $state_dir -ErrorAction SilentlyContinue
            Write-Host "Removed $config and $state_dir"
        }
        return $true
    }

    function Change($id) {
        switch ($id) {
            "version"  { $v = Pick "Version" $version_items $sel.version; if ($v) { $sel.version = $v } }
            "language" { $v = Pick "Language" $language_items $sel.language; if ($v) { $sel.language = $v } }
            "updates"  { $sel.updates = if ($sel.updates -eq "on") { "off" } else { "on" } }
            "menu"     { $sel.menu = if ($sel.menu -eq "simple") { "default" } else { "simple" } }
            "presets"  {
                if ($sel.presets -eq "installed") { $script:msg = "Already installed" }
                else { $sel.presets = if ($sel.presets -eq "on") { "off" } else { "on" } }
            }
            "packs"    {
                [Console]::CursorVisible = $true
                $line = Read-Host "`nPack repo URL, empty to cancel"
                if (-not [string]::IsNullOrWhiteSpace($line)) { $packs.Add($line.Trim()) | Out-Null }
            }
            "winget"   {
                switch ($wg.State) {
                    "on"    { $wg.State = "off" }
                    "off"   { $wg.State = "on" }
                    "found" { $script:msg = "Already installed" }
                }
            }
            default    {
                if ($deps[$id].State -ne "found" -and $wg.State -eq "off") { $script:msg = "Needs winget"; return }
                switch ($deps[$id].State) {
                    "on"    { $deps[$id].State = "off" }
                    "off"   { $deps[$id].State = "on" }
                    "found" { $script:msg = "Already installed" }
                }
            }
        }
    }

    function Screen {
        $cur = 0
        while ($true) {
            $id   = $rows[$cur]
            $hint = if ($id -eq "packs" -and $packs.Count -gt 0) { "Up/Down move  Enter add  d clear" } else { "Up/Down move  Enter change" }
            $hint += "  i install"
            if (Test-Path $target) { $hint += "  u uninstall" }
            $hint += "  q quit"
            [Console]::CursorVisible = $false
            Clear-Host
            Write-Host "Tachytome installer`n"
            if (Test-Path $target) { Write-Host "$note`n" }
            for ($i = 0; $i -lt $rows.Count; $i++) { Show-Row ("{0,-11}{1}" -f $labels[$rows[$i]], (Row-Value $rows[$i])) ($i -eq $cur) }
            Write-Host ""
            if ($script:msg) { Write-Host $script:msg }
            Write-Host $hint
            $script:msg = ""
            switch (Read-Key) {
                "up"    { if ($cur -gt 0) { $cur-- } }
                "down"  { if ($cur -lt $rows.Count - 1) { $cur++ } }
                "enter" { Change $id }
                "d"     { if ($id -eq "packs") { $packs.Clear() } }
                "i"     { [Console]::CursorVisible = $true; Clear-Host; return $true }
                "u"     { if ((Test-Path $target) -and (Uninstall)) { [Console]::CursorVisible = $true; return $false } }
                "q"     { [Console]::CursorVisible = $true; Clear-Host; Write-Host "Nothing installed"; return $false }
                "back"  { [Console]::CursorVisible = $true; Clear-Host; Write-Host "Nothing installed"; return $false }
            }
        }
    }

    function Resolve-Ref {
        switch ($sel.version) {
            "latest" { if ($latest) { return @{ Name = $latest; Tag = $true } } else { return @{ Name = "master"; Tag = $false } } }
            "master" { return @{ Name = "master"; Tag = $false } }
        }
        $want = $sel.version -replace "^v", ""
        foreach ($t in $tags) {
            $v = $t -replace "^v", ""
            if ($v -eq $want -or $v.StartsWith("$want.")) { return @{ Name = $t; Tag = $true } }
        }
        return @{ Name = $sel.version; Tag = $false }
    }

    $mpv     = Get-Command mpv -ErrorAction SilentlyContinue
    $mpv_dir = $null
    if ($mpv) {
        $exe_dir = Split-Path $mpv.Source
        if ($mpv.Source -match "\\scoop\\shims\\") { $exe_dir = Join-Path (Split-Path $exe_dir) "apps\mpv\current" }
        $portable = Join-Path $exe_dir "portable_config"
        if (Test-Path $portable) { $mpv_dir = $portable }
    }
    if (-not $mpv_dir -and $env:MPV_HOME) { $mpv_dir = $env:MPV_HOME }
    if (-not $mpv_dir) { $mpv_dir = Join-Path $env:APPDATA "mpv" }

    $mpv_found   = $mpv -or (Test-Path (Join-Path $env:ProgramFiles "MPV Player\mpv.exe"))
    $target      = Join-Path $mpv_dir "scripts\tachytome"
    $user_conf   = Join-Path $mpv_dir "script-opts\tachytome\user.conf"
    $pack        = Join-Path $mpv_dir "script-opts\tachytome\packs\tachytome"
    $state_dir   = Join-Path $env:LOCALAPPDATA "tachytome"
    $interactive = -not [Console]::IsInputRedirected

    $changed = $false
    if (Test-Path (Join-Path $target ".git")) {
        $changed = $true
        if (Has "git") {
            $files = @(git -C $target status --porcelain 2>$null)
            if ($LASTEXITCODE -eq 0) {
                $commits = git -C $target rev-list --count HEAD --not --remotes --tags 2>$null
                if ($LASTEXITCODE -eq 0 -and $files.Count -eq 0 -and [int]$commits -eq 0) { $changed = $false }
            }
        }
    }
    $note = if ($changed) { "Already installed at $target, it has local changes, installing backs it up first" } else { "Already installed at $target, installing replaces it" }

    if ((Test-Path $target) -and -not $interactive) {
        Write-Host "Tachytome is already installed at $target, use Update from the Tachytome menu"
        return
    }

    Write-Host "Fetching versions..."
    $tags   = @(Fetch-Tags)
    $latest = Latest-Release
    if (-not $latest -and $tags.Count -gt 0) { $latest = $tags[0] }
    $version_items = @(@("latest", $(if ($latest) { $latest } else { "no release yet" })), @("master", "branch, unreleased changes"))
    foreach ($t in $tags) { $version_items += , @($t, "") }
    $language_items = @(@("auto", "system language"), @("en", "English"), @("sr", "Srpski"), @("ru", "Русский"))

    $sel = @{
        version  = Conf-Get "version" "latest"
        language = Conf-Get "language" "auto"
        updates  = if ((Conf-Get "update_check" "yes") -eq "no") { "off" } else { "on" }
        menu     = Conf-Get "selected_menu" "default"
        presets  = if (Test-Path $pack) { "installed" } else { "on" }
    }
    $packs  = New-Object System.Collections.ArrayList
    $kind   = Winget-State
    $wg     = @{ Kind = $kind; State = $(if ($kind -eq "found") { "found" } elseif ($interactive) { "on" } else { "off" }) }
    $deps   = [ordered]@{
        mpv    = @{ Id = "shinchiro.mpv";  Found = [bool]$mpv_found }
        ffmpeg = @{ Id = "Gyan.FFmpeg";    Found = (Has "ffmpeg") }
        ytdlp  = @{ Id = "yt-dlp.yt-dlp";  Found = (Has "yt-dlp") }
        git    = @{ Id = "Git.Git";        Found = (Has "git") }
    }
    foreach ($d in $deps.Values) {
        $d.State = if ($d.Found) { "found" } else { "on" }
        if (-not $interactive -and $d.State -eq "on") { $d.State = "off" }
    }
    $rows   = @("version", "updates", "language", "menu", "presets", "packs", "winget", "mpv", "ffmpeg", "ytdlp", "git")
    $labels = @{ version = "Version"; updates = "Updates"; language = "Language"; menu = "Menu"; presets = "Presets"; packs = "Packs"; winget = "winget"; mpv = "mpv"; ffmpeg = "FFmpeg"; ytdlp = "yt-dlp"; git = "git" }
    $script:msg = ""

    if ($interactive -and -not (Screen)) { return }

    if (Test-Path $target) {
        if ($changed) {
            $backup = Join-Path $mpv_dir ("tachytome-backup-" + (Get-Date -Format "yyyyMMddHHmmss"))
            Move-Item -Path $target -Destination $backup
            Write-Host "Moved the current install to $backup"
        } else {
            Remove-Item -Recurse -Force $target
            Write-Host "Removed the current install"
        }
    }

    if ($wg.State -eq "on") { Install-Winget }
    $winget = Has "winget"
    foreach ($name in $deps.Keys) {
        $d = $deps[$name]
        if ($d.State -ne "on" -or $wg.State -eq "off") { continue }
        if (-not $winget) {
            Write-Warning "Skipped $($labels[$name]), winget isn't available"
            continue
        }
        Write-Host "Installing $($labels[$name]) with winget..."
        winget install -e --id $d.Id --accept-source-agreements --accept-package-agreements | Out-Host
        if ($LASTEXITCODE -ne 0) { Write-Warning "Failed to install $($labels[$name])" }
    }
    Refresh-Path

    New-Item -ItemType Directory -Force -Path (Join-Path $mpv_dir "scripts") | Out-Null
    $ref = Resolve-Ref
    if (Has "git") {
        Install-Git $target $ref
    } else {
        Write-Host "Installing without git, Update will download releases from GitHub"
        Install-Archive $target $ref
    }

    $from = Join-Path $target "packs\tachytome"
    if ($sel.presets -eq "on" -and (Test-Path $from)) {
        New-Item -ItemType Directory -Force -Path (Split-Path $pack) | Out-Null
        Copy-Item -Path $from -Destination $pack -Recurse
        Write-Host "Installed the presets at $pack"
    }

    foreach ($p in $packs) { Install-Pack (Split-Path $pack) $p }

    Conf-Set "language" $sel.language "auto"
    Conf-Set "selected_menu" $sel.menu "default"
    Conf-Set "version" $sel.version "latest"
    Conf-Set "update_check" $(if ($sel.updates -eq "on") { "yes" } else { "no" }) "no"

    if (-not ((Has "mpv") -or (Test-Path (Join-Path $env:ProgramFiles "MPV Player\mpv.exe")))) { Write-Warning "mpv not found, install it from https://mpv.io/installation" }
    if (-not (Has "ffmpeg")) { Write-Warning "Tachytome needs FFmpeg, install it before rendering" }
    if (-not (Has "yt-dlp")) { Write-Host "Rendering videos from sites like YouTube needs yt-dlp" }

    Write-Host ""
    Write-Host "Tachytome is installed at $target"
    Write-Host "Restart mpv and press t to open the Tachytome menu"
}

Install-Tachytome
