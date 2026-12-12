function Install-Tachytome {
    $ErrorActionPreference = "Stop"
    $ProgressPreference    = "SilentlyContinue"
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

    $repo = "nnra6864/tachytome"
    $url  = "https://github.com/$repo"

    function Has($name) {
        [bool](Get-Command $name -ErrorAction SilentlyContinue)
    }

    function Ask($question, $default) {
        $hint   = if ($default -eq "y") { "[Y/n]" } else { "[y/N]" }
        $answer = Read-Host "$question $hint"
        if ([string]::IsNullOrWhiteSpace($answer)) { $answer = $default }
        return $answer -match "^[yY]"
    }

    function Refresh-Path {
        $env:Path = [Environment]::GetEnvironmentVariable("Path", "Machine") + ";" + [Environment]::GetEnvironmentVariable("Path", "User")
    }

    function Offer($name, $id) {
        if (-not (Ask "$name is missing, install it?" "y")) { return $false }
        if (-not (Has "winget")) {
            Write-Warning "winget not found, install App Installer from the Microsoft Store"
            return $false
        }
        winget install -e --id $id --accept-source-agreements --accept-package-agreements | Out-Host
        $ok = $LASTEXITCODE -eq 0
        Refresh-Path
        if (-not $ok) { Write-Warning "Failed to install $name" }
        return $ok
    }

    function Newest-Tag($names) {
        $tags = foreach ($name in $names) {
            $v = $name -replace "^v", ""
            if ($v -notmatch "^\d+(\.\d+)*$") { continue }
            $parts = @($v.Split(".") | ForEach-Object { [int]$_ })
            $padded = $parts + @(0, 0, 0, 0)
            $key    = (($padded[0..3] | ForEach-Object { "{0:D6}" -f $_ }) -join "") + ("{0:D2}" -f $parts.Count)
            [pscustomobject]@{ Key = $key; Name = $name }
        }
        if (-not $tags) { return $null }
        return ($tags | Sort-Object Key | Select-Object -Last 1).Name
    }

    function Latest-Release {
        try {
            return (Invoke-RestMethod "https://api.github.com/repos/$repo/releases/latest").tag_name
        } catch {
            return $null
        }
    }

    function Install-Git($target) {
        $tag = Latest-Release
        if (-not $tag) {
            $names = git ls-remote --tags --refs "$url.git" | ForEach-Object { ($_ -split "/")[-1] }
            if ($LASTEXITCODE -ne 0) { throw "Failed to list the releases of $url" }
            $tag = Newest-Tag $names
        }
        if ($tag) {
            Write-Host "Cloning Tachytome $tag into $target..."
            git clone -q --no-checkout "$url.git" $target
            if ($LASTEXITCODE -ne 0) { throw "Failed to clone $url" }
            git -C $target -c advice.detachedHead=false checkout -q $tag
            if ($LASTEXITCODE -ne 0) { throw "Failed to check out $tag" }
        } else {
            Write-Host "No release found, cloning master into $target..."
            git clone -q "$url.git" $target
            if ($LASTEXITCODE -ne 0) { throw "Failed to clone $url" }
        }
    }

    function Install-Archive($target) {
        $tag = Latest-Release
        if (-not $tag) { $tag = Newest-Tag (Invoke-RestMethod "https://api.github.com/repos/$repo/tags?per_page=100").name }
        $ref   = "refs/heads/master"
        $label = "master"
        if ($tag) {
            $ref   = "refs/tags/$tag"
            $label = $tag
        }
        Write-Host "Downloading Tachytome $label into $target..."
        $tmp = Join-Path ([IO.Path]::GetTempPath()) ("tachytome_" + [guid]::NewGuid())
        New-Item -ItemType Directory -Force -Path $tmp | Out-Null
        try {
            $zip = Join-Path $tmp "tachytome.zip"
            Invoke-WebRequest -UseBasicParsing -Uri "$url/archive/$ref.zip" -OutFile $zip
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

    $mpv     = Get-Command mpv -ErrorAction SilentlyContinue
    $mpv_dir = $null
    if ($mpv) {
        $exe_dir = Split-Path $mpv.Source
        if ($mpv.Source -match "\\scoop\\shims\\") { $exe_dir = Join-Path (Split-Path $exe_dir) "apps\mpv\current" }
        $portable = Join-Path $exe_dir "portable_config"
        if (Test-Path $portable) { $mpv_dir = $portable }
    } else {
        Write-Warning "mpv not found, install it from https://mpv.io/installation"
    }
    if (-not $mpv_dir -and $env:MPV_HOME) { $mpv_dir = $env:MPV_HOME }
    if (-not $mpv_dir) { $mpv_dir = Join-Path $env:APPDATA "mpv" }

    $target = Join-Path $mpv_dir "scripts\tachytome"

    if (Test-Path $target) {
        Write-Host "Tachytome is already installed at $target"
        if (-not (Ask "Reinstall it? The current install is moved out of the scripts dir first" "n")) {
            Write-Host "Nothing to do, use Update from the Tachytome menu to update it"
            return
        }
        $backup = Join-Path $mpv_dir ("tachytome-backup-" + (Get-Date -Format "yyyyMMddHHmmss"))
        Move-Item -Path $target -Destination $backup
        Write-Host "Moved the current install to $backup"
    }

    New-Item -ItemType Directory -Force -Path (Join-Path $mpv_dir "scripts") | Out-Null

    if ((Has "git") -or ((Offer "git" "Git.Git") -and (Has "git"))) {
        Install-Git $target
    } else {
        Write-Host "Installing without git, Update will download releases from GitHub"
        Install-Archive $target
    }

    $pack = Join-Path $mpv_dir "script-opts\tachytome\packs\tachytome"
    $from = Join-Path $target "packs\tachytome"
    if (-not (Test-Path $pack) -and (Test-Path $from) -and (Ask "Install the effects and presets that come with Tachytome?" "y")) {
        New-Item -ItemType Directory -Force -Path (Split-Path $pack) | Out-Null
        Copy-Item -Path $from -Destination $pack -Recurse
        Write-Host "Installed them at $pack"
    }

    while ($true) {
        $pack_line = Read-Host "Repo URL of a pack to install, empty to skip"
        if ([string]::IsNullOrWhiteSpace($pack_line)) { break }
        Install-Pack (Split-Path $pack) $pack_line
    }

    $user_conf = Join-Path $mpv_dir "script-opts\tachytome\user.conf"
    $picked    = (Test-Path $user_conf) -and (Select-String -Path $user_conf -Pattern "^selected_menu=" -Quiet)
    if (-not $picked -and (Ask "Use the simple menu, showing only what cutting needs?" "n")) {
        New-Item -ItemType Directory -Force -Path (Split-Path $user_conf) | Out-Null
        $text   = if (Test-Path $user_conf) { Get-Content -Raw $user_conf } else { "" }
        $prefix = if ($text -and -not $text.EndsWith("`n")) { "`n" } else { "" }
        Add-Content -Path $user_conf -Value ($prefix + "selected_menu=simple")
        Write-Host "Set selected_menu=simple in $user_conf"
    }

    if (-not (Has "ffmpeg")) {
        if (-not (Offer "FFmpeg" "Gyan.FFmpeg")) { Write-Warning "Tachytome needs FFmpeg, install it before rendering" }
    }

    if (-not (Has "yt-dlp")) {
        if (-not (Offer "yt-dlp" "yt-dlp.yt-dlp")) { Write-Host "Rendering videos from sites like YouTube needs yt-dlp" }
    }

    Write-Host ""
    Write-Host "Tachytome is installed at $target"
    Write-Host "Restart mpv and press t to open the Tachytome menu"
}

Install-Tachytome
