function Install-Tachytome {
    $ErrorActionPreference = "Stop"
    $ProgressPreference    = "SilentlyContinue"
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

    $repo      = "nnra6864/tachytome"
    $sums_name = ".tachytome.sums"
    $ver       = @{ Url = ""; Forge = ""; Tags = @(); Latest = $null; Items = @() }

    function Has($name) {
        [bool](Get-Command $name -ErrorAction SilentlyContinue)
    }

    function Git-Quiet {
        $ErrorActionPreference = "Continue"
        git @args 2>$null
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
                $names = git ls-remote --tags --refs "$($ver.Url).git" | ForEach-Object { ($_ -split "/")[-1] }
                if ($LASTEXITCODE -eq 0) { return Sorted-Tags $names }
            }
            return Sorted-Tags (Invoke-RestMethod "$(Api-Url)$(Tags-Path)").name
        } catch {
            return @()
        }
    }

    function Latest-Release {
        try {
            return (Invoke-RestMethod "$(Api-Url)$(if ($ver.Forge -eq "gitlab") { "/releases/permalink/latest" } else { "/releases/latest" })").tag_name
        } catch {
            return $null
        }
    }

    function Install-Git($dest, $ref) {
        Write-Host "Cloning Tachytome $($ref.Name) into $target..."
        if ($ref.Tag) {
            git clone -q --no-checkout "$($ver.Url).git" $dest
            if ($LASTEXITCODE -ne 0) { throw "Failed to clone $($ver.Url)" }
            git -C $dest -c advice.detachedHead=false checkout -q $ref.Name
            if ($LASTEXITCODE -ne 0) { throw "Failed to check out $($ref.Name)" }
        } else {
            git clone -q -b $ref.Name "$($ver.Url).git" $dest
            if ($LASTEXITCODE -ne 0) { throw "Failed to clone $($ver.Url)" }
        }
    }

    function Install-Archive($dest, $ref) {
        $path = if ($ref.Tag) { "refs/tags/$($ref.Name)" } else { "refs/heads/$($ref.Name)" }
        Write-Host "Downloading Tachytome $($ref.Name) into $target..."
        $tmp = Join-Path ([IO.Path]::GetTempPath()) ("tachytome_" + [guid]::NewGuid())
        New-Item -ItemType Directory -Force -Path $tmp | Out-Null
        try {
            $zip = Join-Path $tmp "tachytome.zip"
            Invoke-WebRequest -UseBasicParsing -Uri (Archive-Url $ref $path) -OutFile $zip
            Expand-Archive -Path $zip -DestinationPath $tmp
            $inner = Get-ChildItem -Path $tmp -Directory | Select-Object -First 1
            New-Item -ItemType Directory -Force -Path $dest | Out-Null
            Copy-Item -Path (Join-Path $inner.FullName "*") -Destination $dest -Recurse -Force
            [IO.File]::WriteAllText((Join-Path $dest ".tachytome.json"), "{`"url`":`"$(Web-Url $ver.Url)`"}`n")
            [IO.File]::WriteAllText((Join-Path $dest $sums_name), ((@(Hash-Files $dest) -join "`n") + "`n"))
        } finally {
            Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
        }
    }

    function Hash-Files($dir) {
        $root = (Resolve-Path -LiteralPath $dir).ProviderPath.TrimEnd("\", "/")
        Get-ChildItem -LiteralPath $root -Recurse -File -Force | ForEach-Object {
            $path = $_.FullName.Substring($root.Length + 1).Replace("\", "/")
            if ($path -notmatch "(^|/)(\.git|\.tachytome[^/]*)(/|$)") { (Get-FileHash -Algorithm SHA256 -LiteralPath $_.FullName).Hash.ToLower() + "  " + $path }
        }
    }

    function Set-Aside($stage) {
        if (Test-Path $target) { Move-Item -Path $target -Destination (Join-Path $stage "old") }
    }

    function Find-Edits {
        $none = @{ Changed = $false; Unsure = $false; Files = @() }
        if (-not (Test-Path $target)) { return $none }
        if (Test-Path (Join-Path $target ".git")) {
            if (-not (Has "git")) { return @{ Changed = $true; Unsure = $false; Files = @() } }
            $files = @(Git-Quiet -C $target status --porcelain --untracked-files=normal)
            if ($LASTEXITCODE -ne 0) { return @{ Changed = $true; Unsure = $false; Files = @() } }
            $commits = Git-Quiet -C $target rev-list --count --all --not --remotes --tags
            $changed = $files.Count -gt 0 -or $LASTEXITCODE -ne 0 -or [int]$commits -ne 0
            return @{ Changed = $changed; Unsure = $false; Files = @($files | ForEach-Object { $_.Substring(3) }) }
        }
        try {
            $known = @{}
            foreach ($l in [IO.File]::ReadAllLines((Join-Path $target $sums_name))) { if ($l.Length -gt 66) { $known[$l.Substring(66)] = $l.Substring(0, 64) } }
            if ($known.Count -eq 0) { throw "it's empty" }
            $files = @(Hash-Files $target | Where-Object { $known[$_.Substring(66)] -ne $_.Substring(0, 64) } | ForEach-Object { $_.Substring(66) } | Sort-Object)
            return @{ Changed = $files.Count -gt 0; Unsure = $false; Files = $files }
        } catch {
            return @{ Changed = $false; Unsure = $true; Files = @() }
        }
    }

    function Backup-Path {
        return Join-Path $mpv_dir ("tachytome-backup-" + (Get-Date -Format "yyyyMMddHHmmss"))
    }

    function Backup-Submodule {
        $backup = Backup-Path
        try {
            $git_dir = Git-Quiet -C $target rev-parse --absolute-git-dir
            if ($LASTEXITCODE -ne 0) { throw "git can't read it" }
            Copy-Item -Path $target -Destination $backup -Recurse -Force
            Remove-Item -Force (Join-Path $backup ".git")
            Copy-Item -Path $git_dir -Destination (Join-Path $backup ".git") -Recurse -Force
        } catch {
            Remove-Item -Recurse -Force $backup -ErrorAction SilentlyContinue
            throw "Failed to back up $target, nothing removed, $($_.Exception.Message)"
        }
        Git-Quiet config -f (Join-Path $backup ".git/config") --unset core.worktree
        Write-Host "Copied the current install to $backup"
    }

    function Remove-Install {
        $edits = Find-Edits
        if ($sub.Existing -and (Has "git")) {
            if ($edits.Changed) { Backup-Submodule }
            Remove-Submodule
        } elseif ($edits.Changed) {
            $backup = Backup-Path
            Move-Item -Path $target -Destination $backup
            if ($sub.Existing) { Remove-Item -Force (Join-Path $backup ".git") }
            Write-Host "Moved the current install to $backup"
            return
        } else {
            Remove-Item -Recurse -Force $target
        }
        Write-Host "Removed $target"
    }

    function Drop-Old($stage) {
        $old = Join-Path $stage "old"
        if (-not (Test-Path $old)) { return }
        if ($edits.Changed) {
            $backup = Backup-Path
            Move-Item -Path $old -Destination $backup
            Write-Host "Moved the current install to $backup"
        } else {
            Write-Host "Removed the current install"
        }
    }

    function Swap-In($stage) {
        Set-Aside $stage
        Move-Item -Path (Join-Path $stage "new") -Destination $target
        Drop-Old $stage
    }

    function Restore-Old($stage) {
        $old = Join-Path $stage "old"
        if (Test-Path $old) {
            if (Test-Path $target) { Remove-Item -Recurse -Force $target }
            Move-Item -Path $old -Destination $target
        }
        Remove-Item -Recurse -Force $stage -ErrorAction SilentlyContinue
        if (Test-Path $target) { Write-Host "Kept the current install at $target" }
    }

    function Pretty($path) {
        $home_dir = $env:USERPROFILE
        if ($home_dir -and $path -and $path.StartsWith($home_dir)) { return "~" + $path.Substring($home_dir.Length) }
        return $path
    }

    function Host-Of($u) {
        return ($u -replace "^[a-zA-Z][\w+.-]*://", "" -replace "^[^@/]*@", "" -replace "[:/].*$", "")
    }

    function Path-Of($u) {
        return ($u -replace "^[a-zA-Z][\w+.-]*://[^/]*/", "" -replace "^[^@/:]*@[^:/]*:", "" -replace "/*$", "" -replace "\.git$", "")
    }

    function Web-Url($u) {
        if ($u -match "^https?://") { return No-Login $u }
        return "https://$(Host-Of $u)/$(Path-Of $u)"
    }

    function Web-Root($web) {
        return $web.Substring(0, $web.Length - (Path-Of $web).Length - 1)
    }

    function Find-Forge {
        $h = Host-Of $ver.Url
        if ($h -eq "github.com") { return "github" }
        if ($h -match "gitlab") { return "gitlab" }
        $root = Web-Root (Web-Url $ver.Url)
        try {
            Invoke-RestMethod -UseBasicParsing -Uri "$root/api/v1/version" | Out-Null
            return "forgejo"
        } catch {}
        try {
            Invoke-RestMethod -UseBasicParsing -Uri "$root/api/v4/version" | Out-Null
        } catch {
            if ($_.Exception.Response -and [int]$_.Exception.Response.StatusCode -eq 401) { return "gitlab" }
        }
        return "forgejo"
    }

    function Api-Url($web = (Web-Url $ver.Url)) {
        $path = Path-Of $web
        switch ($ver.Forge) {
            "github" { return "https://api.github.com/repos/$path" }
            "gitlab" { return "$(Web-Root $web)/api/v4/projects/$($path -replace "/", "%2F")" }
        }
        return "$(Web-Root $web)/api/v1/repos/$path"
    }

    function Tags-Path {
        switch ($ver.Forge) {
            "github" { return "/tags?per_page=100" }
            "gitlab" { return "/repository/tags?per_page=100" }
        }
        return "/tags?limit=100"
    }

    function Archive-Url($ref, $path) {
        $web = Web-Url $ver.Url
        if ($ver.Forge -eq "gitlab") { return "$web/-/archive/$($ref.Name)/$(($web -split "/")[-1])-$($ref.Name).zip" }
        return "$web/archive/$path.zip"
    }

    function Release-Url($web, $tag, $name) {
        if ($ver.Forge -eq "gitlab") { return "$web/-/releases/$tag/downloads/$name" }
        return "$web/releases/download/$tag/$name"
    }

    function Server-Url {
        if ($sub.Url -and $sel.server -eq $sub.Server) { return $sub.Url }
        $server = $sel.server -replace "/*$", "" -replace "\.git$", ""
        if ($server -match "://|@.*:|^[/.]|^[a-zA-Z]:[\\/]") { return $server }
        switch (@($server -split "/").Count) {
            1       { return "https://$server/$repo" }
            2       { return "https://$server/$(($repo -split "/")[1])" }
            default { return "https://$server" }
        }
    }

    function No-Login($u) {
        return ($u -replace "^(https?://)[^/@]*@", '$1')
    }

    function Find-Submodule-Url {
        $sub.Url = [string](Git-Quiet -C $target remote get-url origin) -replace "/*$", "" -replace "\.git$", ""
        if (-not $sub.Url) { return }
        $sub.Server = No-Login $sub.Url
        if ($sub.Server -eq "https://$(Host-Of $sub.Url)/$repo") { $sub.Server = Host-Of $sub.Url }
        $modules = Join-Path $sub.Parent ".gitmodules"
        foreach ($line in @(Git-Quiet config -f $modules --get-regexp "^submodule\..*\.path$")) {
            $key, $path = $line -split " ", 2
            if ($path -ne $sub.Path) { continue }
            $sub.Raw = [string](Git-Quiet config -f $modules ($key -replace "\.path$", ".url"))
            if ($sub.Raw -match "^\.\.?/") { $sub.Relative = "on" }
            return
        }
    }

    function Relative-Ok {
        return [bool]($sub.Remote -and (Host-Of $sub.Remote) -eq (Host-Of $ver.Url))
    }

    function Relative-Url {
        if ($sub.Relative -eq "on" -and $ver.Url -eq $sub.Url) { return $sub.Raw }
        $depth = @((Path-Of $sub.Remote) -split "/").Count
        return ("../" * $depth) + (Path-Of $ver.Url) + ".git"
    }

    function Load-Versions {
        $new = Server-Url
        if ($new -eq $ver.Url -and $ver.Items.Count -gt 0) { return }
        $ver.Url    = $new
        $ver.Forge  = Find-Forge
        $ver.Tags   = @(Fetch-Tags)
        $ver.Latest = Latest-Release
        if (-not $ver.Latest -and $ver.Tags.Count -gt 0) { $ver.Latest = $ver.Tags[0] }
        $ver.Items = @(@("master", "branch, unreleased changes"), @("latest", $(if ($ver.Latest) { $ver.Latest } else { "no release yet" })))
        foreach ($t in $ver.Tags) { $ver.Items += , @($t, "") }
    }

    function Gitmodules-Clean {
        Git-Quiet -C $sub.Parent rev-parse --verify -q HEAD | Out-Null
        if ($LASTEXITCODE -ne 0) { return -not (Test-Path (Join-Path $sub.Parent ".gitmodules")) }
        git -C $sub.Parent diff --quiet HEAD -- .gitmodules
        return $LASTEXITCODE -eq 0
    }

    function Commit-Parent($message, $clean, $paths) {
        if (-not $clean) {
            Write-Host "Staged in $(Pretty $sub.Parent), not committed, .gitmodules has other changes"
            return
        }
        git -C $sub.Parent commit -q --only -m $message -- @paths
        if ($LASTEXITCODE -eq 0) { Write-Host "Committed `"$message`" in $(Pretty $sub.Parent)" } else { Write-Warning "Failed to commit in $(Pretty $sub.Parent), the change is staged" }
    }

    function Submodule-Url {
        if ($sel.relative -eq "on" -and (Relative-Ok)) { return Relative-Url }
        return "$(No-Login $ver.Url).git"
    }

    function Url-Changed {
        if (-not $sub.Url) { return $false }
        if ($ver.Url -ne $sub.Url) { return $true }
        return (Relative-Ok) -and $sel.relative -ne $sub.Relative
    }

    function Add-Submodule($ref) {
        $sub_url = Submodule-Url
        $clean = Gitmodules-Clean
        Write-Host "Adding Tachytome $($ref.Name) as a submodule of $(Pretty $sub.Parent)..."
        if ($ref.Tag) {
            git -C $sub.Parent submodule add -q $sub_url $sub.Path
            if ($LASTEXITCODE -ne 0) { throw "Failed to add the submodule" }
            git -C $target -c advice.detachedHead=false checkout -q $ref.Name
            if ($LASTEXITCODE -ne 0) { throw "Failed to check out $($ref.Name)" }
            git -C $sub.Parent add $sub.Path
        } else {
            git -C $sub.Parent submodule add -q -b $ref.Name $sub_url $sub.Path
            if ($LASTEXITCODE -ne 0) { throw "Failed to add the submodule" }
        }
        Commit-Parent "Add Tachytome $($ref.Name)" $clean @(".gitmodules", $sub.Path)
    }

    function Keep-Unpushed($ref) {
        $refs = @()
        Git-Quiet -C $target symbolic-ref -q HEAD | Out-Null
        if ($LASTEXITCODE -ne 0) { $refs += "HEAD" }
        if (-not $ref.Tag) {
            Git-Quiet -C $target show-ref -q --verify "refs/heads/$($ref.Name)" | Out-Null
            if ($LASTEXITCODE -eq 0) { $refs += "refs/heads/$($ref.Name)" }
        }
        if ($refs.Count -eq 0) { return }
        $count = Git-Quiet -C $target rev-list --count @refs --not FETCH_HEAD --remotes --tags
        if ("$count" -ne "0") { throw "$target has commits that aren't pushed, push them first" }
    }

    function Update-Submodule($ref) {
        Write-Host "Switching the submodule to $($ref.Name)..."
        $new_url = Url-Changed
        $from    = if ($new_url) { "$($ver.Url).git" } else { "origin" }
        if ($ref.Tag) {
            git -C $target fetch -q $from "+refs/tags/$($ref.Name):refs/tags/$($ref.Name)"
            if ($LASTEXITCODE -ne 0) { throw "Failed to fetch $($ref.Name)" }
            Keep-Unpushed $ref
            git -C $target -c advice.detachedHead=false checkout -q --detach $ref.Name
        } else {
            git -C $target fetch -q $from $ref.Name
            if ($LASTEXITCODE -ne 0) { throw "Failed to fetch $($ref.Name)" }
            Keep-Unpushed $ref
            git -C $target checkout -q -B $ref.Name FETCH_HEAD
        }
        if ($LASTEXITCODE -ne 0) { throw "Failed to check out $($ref.Name), commit or stash the changes in $target first" }
        git -C $sub.Parent add $sub.Path
        git -C $sub.Parent diff --cached --quiet -- $sub.Path
        $moved = $LASTEXITCODE -ne 0
        if (-not $moved) { Write-Host "Already on $($ref.Name)" }
        if ($new_url) {
            $sub_url = Submodule-Url
            $clean   = Gitmodules-Clean
            git -C $sub.Parent submodule --quiet set-url $sub.Path $sub_url
            if ($LASTEXITCODE -ne 0) { throw "Failed to change the submodule's URL to $sub_url" }
            git -C $sub.Parent add .gitmodules
            git -C $target fetch -q origin
            if ($LASTEXITCODE -ne 0) { Write-Warning "Failed to fetch from $sub_url" }
            Write-Host "Changed the submodule's URL to $sub_url"
            $message = if ($moved) { "Update Tachytome to $($ref.Name)" } else { "Change the Tachytome URL" }
            Commit-Parent $message $clean @(".gitmodules", $sub.Path)
        } elseif ($moved) {
            Commit-Parent "Update Tachytome to $($ref.Name)" $true @($sub.Path)
        }
    }

    function Remove-Submodule {
        $clean = Gitmodules-Clean
        git -C $sub.Parent rm -q -f $sub.Path
        if ($LASTEXITCODE -ne 0) { throw "Failed to remove the submodule from $(Pretty $sub.Parent)" }
        Commit-Parent "Remove Tachytome" $clean @(".gitmodules", $sub.Path)
    }

    function Run-Admin($command) {
        $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($command))
        try {
            $p = Start-Process powershell -Verb RunAs -WindowStyle Hidden -Wait -PassThru -ArgumentList "-NoProfile", "-EncodedCommand", $encoded
            return $p.ExitCode -eq 0
        } catch {
            return $false
        }
    }

    function Place-Script($from, $to) {
        $f = $from -replace "'", "''"
        $t = $to -replace "'", "''"
        return "`$ErrorActionPreference = 'Stop'; New-Item -ItemType Directory -Force -Path (Split-Path '$t') | Out-Null; Remove-Item -Force '$t.old' -ErrorAction SilentlyContinue; if (Test-Path '$t') { Move-Item -Force '$t' '$t.old' }; Copy-Item -Force '$f' '$t'"
    }

    function Remove-Script($path) {
        $t = $path -replace "'", "''"
        return "Get-Process tachytome -ErrorAction SilentlyContinue | Where-Object { `$_.Path -eq '$t' } | Stop-Process -Force; Start-Sleep -Milliseconds 300; Remove-Item -Force '$t', '$t.old' -ErrorAction SilentlyContinue; if (Test-Path '$t') { exit 1 }"
    }

    function Remove-Autostart {
        if (-not (Test-Path $shortcut)) { return }
        Remove-Item -Force $shortcut
        Write-Host "The daemon no longer starts with the system"
    }

    function Daemon-Processes {
        return @(Get-Process tachytome -ErrorAction SilentlyContinue | Where-Object { $_.Path -and $_.Path -in @($user_bin, $system_bin) })
    }

    function Daemon-Json($name) {
        try {
            return Get-Content -Raw -Encoding UTF8 -LiteralPath (Join-Path $state_dir "daemon/$name") | ConvertFrom-Json
        } catch {
            return $null
        }
    }

    function Is-Rendering {
        if (-not (Daemon-Processes)) { return $false }
        return [bool]((Daemon-Json "devices.json").devices | Where-Object { $_.job -or ($_.name -eq "local" -and $_.state -eq "busy") })
    }

    function Stop-Daemon {
        $daemons = Daemon-Processes
        if (-not $daemons) { return }
        $children = @(Get-CimInstance Win32_Process | Where-Object { $_.ParentProcessId -in $daemons.Id })
        $daemons | Stop-Process -Force -ErrorAction SilentlyContinue
        $children | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
        Start-Sleep -Milliseconds 300
        foreach ($job in (Daemon-Json "queue.json").jobs) {
            if ($job.temp -and $job.state -in @("rendering", "paused", "downloading")) { Remove-Item -Force -LiteralPath $job.temp -ErrorAction SilentlyContinue }
        }
    }

    function Remove-Daemon {
        Remove-Autostart
        Stop-Daemon
        if (Test-Path $user_bin) {
            & ([scriptblock]::Create((Remove-Script $user_bin).Replace("exit 1", "return")))
            if (Test-Path $user_bin) { Write-Warning "Failed to remove $user_bin" } else { Write-Host "Removed $user_bin" }
        }
        if (Test-Path $system_bin) {
            if (Run-Admin (Remove-Script $system_bin)) { Write-Host "Removed $system_bin" } else { Write-Warning "Failed to remove $system_bin" }
        }
    }

    function Daemon-Tag($web) {
        $major = [int]([regex]::Match((Get-Content -Raw (Join-Path $target "src/version.lua")), 'current\s*=\s*"(\d+)').Groups[1].Value)
        $tags = @(Invoke-RestMethod -UseBasicParsing -Uri "$(Api-Url $web)$(Tags-Path)") | ForEach-Object { $_ } | ForEach-Object { $_.name }
        return $tags | Where-Object { $_ -match "^v?\d+(\.\d+)+$" } | Sort-Object { [version]($_ -replace "^v", "") } -Descending |
            Where-Object { $m = ([version]($_ -replace "^v", "")).Major; $m -eq $major -or $m -eq 0 } | Select-Object -First 1
    }

    function Install-Daemon($ref) {
        if ($sel.daemon -eq "off") {
            Remove-Daemon
            return $true
        }
        if ($sel.daemon -eq "found") { return $true }
        if (-not (Test-Path (Join-Path $target "src/daemon.lua"))) {
            Write-Host "Tachytome $($ref.Name) doesn't use the daemon, skipped it"
            return $false
        }
        $bin  = if ($sel.daemon -eq "system") { $system_bin } else { $user_bin }
        $cpu  = if ($env:PROCESSOR_ARCHITEW6432) { $env:PROCESSOR_ARCHITEW6432 } else { $env:PROCESSOR_ARCHITECTURE }
        $arch = if ($cpu -eq "ARM64") { "aarch64" } else { "x86_64" }
        $name = "tachytome-windows-$arch.exe"
        $web  = (Web-Url $ver.Url) -replace "[^/]+$", "tachytome-cli"
        $tmp  = Join-Path ([IO.Path]::GetTempPath()) ("tachytome_" + [guid]::NewGuid())
        New-Item -ItemType Directory -Force -Path $tmp | Out-Null
        try {
            $tag = Daemon-Tag $web
            if (-not $tag) { throw "no release found at $web" }
            Write-Host "Installing the daemon $tag to $bin..."
            $exe  = Join-Path $tmp $name
            $sums = Join-Path $tmp "sums"
            Invoke-WebRequest -UseBasicParsing -Uri (Release-Url $web $tag "SHA256SUMS") -OutFile $sums
            Invoke-WebRequest -UseBasicParsing -Uri (Release-Url $web $tag $name) -OutFile $exe
            $want = Get-Content $sums | Where-Object { $_ -match "^(\S+)\s+\*?$([regex]::Escape($name))$" } | ForEach-Object { ($_ -split "\s+")[0] }
            if (-not $want -or (Get-FileHash -Algorithm SHA256 $exe).Hash -ne $want) { throw "it doesn't match SHA256SUMS" }
            if ($sel.daemon -eq "system") {
                if (-not (Run-Admin (Place-Script $exe $bin))) { throw "couldn't write $bin" }
                if (Test-Path $user_bin) { Remove-Item -Force $user_bin -ErrorAction SilentlyContinue }
            } else {
                & ([scriptblock]::Create((Place-Script $exe $bin)))
            }
            New-Item -ItemType Directory -Force -Path (Join-Path $state_dir "daemon") | Out-Null
            [IO.File]::WriteAllText((Join-Path $state_dir "daemon/source.json"), "{`"version`":1,`"url`":`"$web`"}`n")
            return $true
        } catch {
            Write-Warning "Failed to install the daemon, $($_.Exception.Message)"
            return $false
        } finally {
            Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
        }
    }

    function Add-Autostart {
        $bin = switch ($sel.daemon) { "system" { $system_bin } "found" { (Get-Command tachytome).Source } default { $user_bin } }
        try {
            $link = (New-Object -ComObject WScript.Shell).CreateShortcut($shortcut)
            $link.TargetPath = $bin
            $link.Save()
            Write-Host "The daemon starts with the system"
            Start-Process explorer.exe "`"$shortcut`""
        } catch {
            Write-Warning "Failed to add the Startup shortcut, run this at login: $bin"
        }
    }

    function Find-Parent($dir) {
        if (Has "git") {
            $top = Git-Quiet -C $dir rev-parse --show-toplevel
            if ($LASTEXITCODE -ne 0 -or -not $top) { return $null }
            $prefix = Git-Quiet -C $dir rev-parse --show-prefix
            return @{ Top = [IO.Path]::GetFullPath($top); Prefix = [string]$prefix }
        }
        $d = (Resolve-Path $dir).Path
        $start = $d
        while ($d) {
            if (Test-Path (Join-Path $d ".git")) {
                $rel = $start.Substring($d.Length).TrimStart("\", "/") -replace "\\", "/"
                return @{ Top = $d; Prefix = $(if ($rel) { "$rel/" } else { "" }) }
            }
            $up = Split-Path $d
            if ($up -eq $d) { break }
            $d = $up
        }
        return $null
    }

    function Install-Pack($packs, $pack_url) {
        $rest = $pack_url.Trim() -replace "^[a-zA-Z][\w+.-]*://", ""
        if ($rest -eq $pack_url.Trim()) { $rest = $rest -replace "^[^@]*@", "" -replace ":", "/" }
        $rest = $rest.TrimEnd("/") -replace "\.git$", ""
        $path = $rest.Substring($rest.IndexOf("/") + 1)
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
        $ver       = @{ Url = ($pack_url.Trim().TrimEnd("/") -replace "\.git$", ""); Forge = "" }
        $ver.Forge = Find-Forge
        $ref       = @{ Name = (Latest-Release); Tag = $true }
        if (-not $ref.Name) {
            $ref.Tag = $false
            try { $ref.Name = (Invoke-RestMethod (Api-Url)).default_branch } catch { }
        }
        if (-not $ref.Name) {
            Write-Warning "Failed to find a release or branch of $pack_url"
            return
        }
        $tmp = Join-Path ([IO.Path]::GetTempPath()) ("tachytome_pack_" + [guid]::NewGuid())
        New-Item -ItemType Directory -Force -Path $tmp | Out-Null
        try {
            $zip = Join-Path $tmp "pack.zip"
            Invoke-WebRequest -UseBasicParsing -Uri (Archive-Url $ref "refs/$(if ($ref.Tag) { "tags" } else { "heads" })/$($ref.Name)") -OutFile $zip
            Expand-Archive -Path $zip -DestinationPath $tmp
            $inner = Get-ChildItem -Path $tmp -Directory | Select-Object -First 1
            New-Item -ItemType Directory -Force -Path $dest | Out-Null
            Copy-Item -Path (Join-Path $inner.FullName "*") -Destination $dest -Recurse -Force
            Set-Content -Path (Join-Path $dest ".tachytome.json") -Value (@{ url = $pack_url; ref = $ref.Name } | ConvertTo-Json -Compress) -NoNewline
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
        $path  = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($user_conf)
        $bytes = [Text.Encoding]::GetEncoding(28591)
        try {
            New-Item -ItemType Directory -Force -Path (Split-Path $path) | Out-Null
            $lines = @()
            if (Test-Path $path) {
                $text  = $bytes.GetString([IO.File]::ReadAllBytes($path)) -replace "^\xEF\xBB\xBF", "" -replace "(\r?\n)+$", ""
                $lines = @($text -split "\r?\n" | Where-Object { $text -and $_ -notmatch "^$key=" })
            }
            $lines += "$key=$value"
            [IO.File]::WriteAllLines("$path.tmp", [string[]]$lines, $bytes)
            if (Test-Path $path) { [IO.File]::Replace("$path.tmp", $path, [NullString]::Value) } else { [IO.File]::Move("$path.tmp", $path) }
            Write-Host "Set $key=$value in $user_conf"
        } catch {
            Remove-Item -Force "$path.tmp" -ErrorAction SilentlyContinue
            Write-Warning "Failed to write $key=$value to $user_conf, it's unchanged, $($_.Exception.Message)"
        }
    }

    function Read-Key {
        return Key-Name ([Console]::ReadKey($true))
    }

    function Key-Name($k) {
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
        $prefix = if ($selected) { "> " } else { "  " }
        $frame.Add(@(($prefix + $text), $selected)) | Out-Null
    }

    function Show-Line($text) {
        foreach ($l in ([string]$text -split "`n")) { $frame.Add(@($l, $false)) | Out-Null }
    }

    function Draw-Frame {
        $w = [Math]::Max(1, [Console]::WindowWidth - 1)
        [Console]::CursorVisible = $false
        [Console]::SetCursorPosition(0, [Console]::WindowTop)
        foreach ($l in $frame) {
            $pad = " " * [Math]::Max(0, $w - $l[0].Length)
            if ($l[1]) {
                Write-Host $l[0] -NoNewline -ForegroundColor Black -BackgroundColor Gray
                Write-Host $pad
            } else {
                Write-Host ($l[0] + $pad)
            }
        }
        $end = [Console]::WindowTop + [Console]::WindowHeight - 1
        while ([Console]::CursorTop -lt $end) { Write-Host (" " * $w) }
        [Console]::SetCursorPosition(0, [Console]::WindowTop + $frame.Count)
        $frame.Clear()
    }

    function Pick($title, $items, $current) {
        $at    = 0
        $width = 9
        for ($i = 0; $i -lt $items.Count; $i++) {
            if ($items[$i][0] -eq $current) { $at = $i }
            $width = [Math]::Max($width, $items[$i][0].Length)
        }
        while ($true) {
            Show-Line "$title`n"
            for ($i = 0; $i -lt $items.Count; $i++) { Show-Row ("{0,-$width}  {1}" -f $items[$i][0], $items[$i][1]) ($i -eq $at) }
            Show-Line "`nUp/Down move  Enter pick  Esc back"
            Draw-Frame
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
            "version"  { if ($sel.version -eq "latest" -and $ver.Latest) { return "latest ($($ver.Latest))" } else { return $sel.version } }
            "dir"      { return Pretty $mpv_dir }
            "method"   { if ($sel.method -eq "submodule") { return "submodule of $(Pretty $sub.Parent)" } else { return $sel.method } }
            "server"   { return No-Login $sel.server }
            "daemon"   {
                switch ($sel.daemon) {
                    "user"   { return "for you, $(Pretty $user_bin)" }
                    "system" { return "for everyone, $system_bin, needs admin" }
                    "found"  { return "found" }
                }
                return "not at all, only this machine renders"
            }
            "autostart" { return $sel.autostart }
            "relative" { if ($sel.relative -eq "on") { return "on, $(Relative-Url)" } else { return "off" } }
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

    function Uninstall-Title {
        $edits = Find-Edits
        $lines = @("Uninstall Tachytome?")
        if (Is-Rendering) { $lines += "The daemon is rendering, uninstalling stops it" }
        if ($edits.Unsure) { $lines += "Can't tell if you changed or added files in it, they're deleted too" }
        if ($edits.Changed) { $lines += "It has local changes, backs it up first" }
        $lines += @($edits.Files | Select-Object -First 10 | ForEach-Object { "  $_" })
        if ($edits.Files.Count -gt 10) { $lines += "  and $($edits.Files.Count - 10) more" }
        return $lines -join "`n"
    }

    function Uninstall {
        $config = Split-Path $user_conf
        $picked = Pick (Uninstall-Title) @(@("keep", "Keep your config"), @("remove", "Remove your config too, $config and $state_dir"), @("cancel", "Cancel")) "keep"
        if (-not $picked -or $picked -eq "cancel") { return $false }
        Clear-Host
        Remove-Install
        Remove-Daemon
        if ($picked -eq "remove") {
            Remove-Item -Recurse -Force $config, $state_dir -ErrorAction SilentlyContinue
            Write-Host "Removed $config and $state_dir"
        }
        return $true
    }

    function Change($id) {
        switch ($id) {
            "version"  { $v = Pick "Version" $ver.Items $sel.version; if ($v) { $sel.version = $v } }
            "dir"      { $v = Pick-Dir; if ($v) { $ui.Dir = $v } }
            "method"   { Pick-Method }
            "server"   { Pick-Server }
            "daemon"   {
                if ($sel.daemon -eq "found") {
                    $script:msg = "Already installed at $((Get-Command tachytome).Source)"
                } else {
                    $v = Pick "Daemon" @(@("user", "for you, $(Pretty $user_bin)"), @("system", "for everyone, $system_bin, needs admin"), @("off", "not at all, only this machine renders")) $sel.daemon
                    if ($v) { $sel.daemon = $v }
                }
            }
            "autostart" { $sel.autostart = if ($sel.autostart -eq "on") { "off" } else { "on" } }
            "relative" { $sel.relative = if ($sel.relative -eq "on") { "off" } else { "on" } }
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
                if ($id -eq "git" -and $sel.method -ne "archive" -and -not (Git-Will)) {
                    $sel.method = "archive"
                    $script:msg = "Method is archive without git"
                    Load-Versions
                }
            }
        }
    }

    function Git-Will {
        return (Has "git") -or $deps.git.State -eq "on"
    }

    function Rows-Now {
        $list = @("version", "dir", "method")
        if (-not $sub.Existing -or $sub.Url) {
            $list += "server"
            if ($sel.method -eq "submodule" -and (Relative-Ok)) { $list += "relative" }
        }
        $list += "daemon"
        if ($sel.daemon -ne "off") { $list += "autostart" }
        return $list + $base_rows
    }

    function Pick-Method {
        $items = @(, @("clone", "git clone"))
        if ($sub.Parent) { $items += , @("submodule", "part of $(Pretty $sub.Parent)") }
        $items += , @("archive", "no git, downloads releases")
        $v = Pick "Method" $items $sel.method
        if (-not $v) { return }
        if ($sub.Existing -and $v -ne "submodule") { $script:msg = "Already a submodule of $(Pretty $sub.Parent)" }
        elseif ($v -ne "archive" -and -not (Git-Will)) { $script:msg = "Needs git" }
        elseif ($v -eq "submodule" -and $sub.Tracked) { $script:msg = "$(Pretty $sub.Parent) tracks $($sub.Path), remove it there first" }
        else {
            $sel.method = $v
            Load-Versions
        }
    }

    function Dir-Items {
        $items = @()
        if ($exe_dir) { $items += [pscustomobject]@{ Path = (Join-Path $exe_dir "portable_config"); Note = "portable" } }
        if ($env:MPV_HOME) { $items += [pscustomobject]@{ Path = $env:MPV_HOME; Note = "MPV_HOME" } }
        $items += [pscustomobject]@{ Path = (Join-Path $env:APPDATA "mpv"); Note = "" }
        $seen = @{}
        return $items | Where-Object { -not $seen.ContainsKey($_.Path) } | ForEach-Object { $seen[$_.Path] = $true; $_ }
    }

    function Full-Path($p) {
        $p = [Environment]::ExpandEnvironmentVariables($p.Trim().Trim('"'))
        if ($p -eq "~" -or $p.StartsWith("~\") -or $p.StartsWith("~/")) { $p = $env:USERPROFILE + $p.Substring(1) }
        return [IO.Path]::GetFullPath($p).TrimEnd("\", "/")
    }

    function Pick-Dir {
        $items = @(Dir-Items)
        $field = $items.Count
        $at    = $field
        $buf   = Pretty $mpv_dir
        for ($i = 0; $i -lt $items.Count; $i++) {
            if ($items[$i].Path -eq $mpv_dir) {
                $at  = $i
                $buf = ""
            }
        }
        $width = ($items | ForEach-Object { (Pretty $_.Path).Length } | Measure-Object -Maximum).Maximum
        while ($true) {
            Show-Line "mpv dir`n"
            for ($i = 0; $i -lt $items.Count; $i++) { Show-Row (("{0,-$width}  {1}" -f (Pretty $items[$i].Path), $items[$i].Note).TrimEnd()) ($i -eq $at) }
            if ($at -eq $field) {
                Show-Row "Path: ${buf}_" $true
                Show-Line "`nUp move  Enter pick  Ctrl+U clear  Esc back"
            } else {
                Show-Row $(if ($buf) { "Path: $buf" } else { "Path: type one" }) $false
                Show-Line "`nUp/Down move  Enter pick  Esc back"
            }
            Draw-Frame
            $k = [Console]::ReadKey($true)
            if ($at -eq $field) {
                if ($k.Key -eq "UpArrow") { $at-- }
                elseif ($k.Key -eq "Escape") { return $null }
                elseif ($k.Key -eq "Enter") { if ($buf) { return Full-Path $buf } }
                elseif ($k.Key -eq "Backspace") { if ($buf) { $buf = $buf.Substring(0, $buf.Length - 1) } }
                elseif ($k.Key -eq "U" -and ($k.Modifiers -band [ConsoleModifiers]::Control)) { $buf = "" }
                elseif (-not [char]::IsControl($k.KeyChar)) { $buf += $k.KeyChar }
                continue
            }
            switch (Key-Name $k) {
                "up"    { if ($at -gt 0) { $at-- } }
                "down"  { $at++ }
                "enter" { return $items[$at].Path }
                "back"  { return $null }
                "q"     { return $null }
            }
        }
    }

    function Pick-Server {
        $items = @(, @("github.com", "default"))
        if ($sub.Server -and $sub.Server -ne "github.com") { $items += , @($sub.Server, "in use") }
        $current = if ($sel.server -eq "github.com" -or $sel.server -eq $sub.Server) { $sel.server } else { "other" }
        $items += , @("other", "type a host, host/user or repo URL")
        $v = Pick "Server" $items $current
        if (-not $v) { return }
        if ($v -eq "other") {
            [Console]::CursorVisible = $true
            $line = Read-Host "`nHost, host/user or repo URL, empty to cancel"
            if ([string]::IsNullOrWhiteSpace($line)) { return }
            $sel.server = $line.Trim()
        } else {
            $sel.server = $v
        }
        Load-Versions
    }

    function Screen {
        Clear-Host
        while ($true) {
            $rows = @(Rows-Now)
            if ($ui.Cur -ge $rows.Count) { $ui.Cur = $rows.Count - 1 }
            $cur  = $ui.Cur
            $id   = $rows[$cur]
            $hint = if ($id -eq "packs" -and $packs.Count -gt 0) { "Up/Down move  Enter add  d clear" } else { "Up/Down move  Enter change" }
            $hint += "  i install"
            if (Test-Path $target) { $hint += "  u uninstall" }
            $hint += "  q quit"
            Show-Line "Tachytome installer`n"
            if (Test-Path $target) { Show-Line "$note`n" }
            for ($i = 0; $i -lt $rows.Count; $i++) { Show-Row ("{0,-11}{1}" -f $labels[$rows[$i]], (Row-Value $rows[$i])) ($i -eq $cur) }
            Show-Line ""
            if ($script:msg) { Show-Line $script:msg }
            Show-Line $hint
            Draw-Frame
            $script:msg = ""
            switch (Read-Key) {
                "up"    { if ($cur -gt 0) { $ui.Cur-- } }
                "down"  { if ($cur -lt $rows.Count - 1) { $ui.Cur++ } }
                "enter" {
                    Change $id
                    if ($ui.Dir -ne $mpv_dir) { return "dir" }
                }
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
            "latest" { if ($ver.Latest) { return @{ Name = $ver.Latest; Tag = $true } } else { return @{ Name = "master"; Tag = $false } } }
            "master" { return @{ Name = "master"; Tag = $false } }
        }
        $want = $sel.version -replace "^v", ""
        foreach ($t in $ver.Tags) {
            $v = $t -replace "^v", ""
            if ($v -eq $want -or $v.StartsWith("$want.")) { return @{ Name = $t; Tag = $true } }
        }
        return @{ Name = $sel.version; Tag = $false }
    }

    $mpv     = Get-Command mpv -ErrorAction SilentlyContinue
    $exe_dir = $null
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
    $state_dir   = Join-Path $env:LOCALAPPDATA "tachytome"
    $interactive = -not [Console]::IsInputRedirected

    $language_items = @(@("auto", "system language"), @("en", "English"), @("sr", "Српски"), @("sr-Latn", "Srpski (latinica)"), @("ru", "Русский"))

    $sel = @{
        version   = "latest"
        language  = "auto"
        updates   = "on"
        menu      = "default"
        presets   = "on"
        server    = "github.com"
        relative  = "on"
        daemon    = "user"
        autostart = "off"
    }
    $user_bin   = Join-Path $env:LOCALAPPDATA "Programs\tachytome\tachytome.exe"
    $system_bin = Join-Path $env:ProgramFiles "tachytome\tachytome.exe"
    $shortcut   = Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs\Startup\Tachytome daemon.lnk"
    if (Test-Path $system_bin) { $sel.daemon = "system" } elseif (-not (Test-Path $user_bin) -and (Has "tachytome")) { $sel.daemon = "found" }
    if (Test-Path $shortcut) { $sel.autostart = "on" }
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
    $base_rows = @("updates", "language", "menu", "presets", "packs", "winget", "mpv", "ffmpeg", "ytdlp", "git")
    $labels = @{ version = "Version"; dir = "mpv dir"; method = "Method"; server = "Server"; relative = "Relative"; daemon = "Daemon"; autostart = "Autostart"; updates = "Updates"; language = "Language"; menu = "Menu"; presets = "Presets"; packs = "Packs"; winget = "winget"; mpv = "mpv"; ffmpeg = "FFmpeg"; ytdlp = "yt-dlp"; git = "git" }
    $script:msg = ""

    function Conf-Sels {
        $u = if ((Conf-Get "update_check" "yes") -eq "no") { "off" } else { "on" }
        return "$(Conf-Get "version" "latest")|$(Conf-Get "language" "auto")|$(Conf-Get "selected_menu" "default")|$u"
    }

    $frame     = New-Object System.Collections.ArrayList
    $ui        = @{ Dir = $mpv_dir; Cur = 0 }
    $user_conf = $null
    while ($true) {
        $before    = if ($user_conf) { Conf-Sels } else { "latest|auto|default|on" }
        $mpv_dir   = $ui.Dir
        $target    = Join-Path $mpv_dir "scripts\tachytome"
        $user_conf = Join-Path $mpv_dir "script-opts\tachytome\user.conf"
        $pack      = Join-Path $mpv_dir "script-opts\tachytome\packs\tachytome"
        if ($before -eq "$($sel.version)|$($sel.language)|$($sel.menu)|$($sel.updates)") {
            $sel.version  = Conf-Get "version" "latest"
            $sel.language = Conf-Get "language" "auto"
            $sel.updates  = if ((Conf-Get "update_check" "yes") -eq "no") { "off" } else { "on" }
            $sel.menu     = Conf-Get "selected_menu" "default"
        }
        if (Test-Path $pack) { $sel.presets = "installed" } elseif ($sel.presets -eq "installed") { $sel.presets = "on" }

        $edits = Find-Edits
        $scripts_dir = Join-Path $mpv_dir "scripts"
        $was_server = if ($sub -and $sub.Server) { $sub.Server } else { "github.com" }
        $sub = @{ Parent = $null; Path = ""; Remote = ""; Existing = $false; Tracked = $false; Url = ""; Server = ""; Raw = ""; Relative = "off" }
        $look = if (Test-Path $scripts_dir) { $scripts_dir } elseif (Test-Path $mpv_dir) { $mpv_dir } else { $null }
        $found = if ($look) { Find-Parent $look } else { $null }
        if ($found) {
            $sub.Parent   = $found.Top
            $sub.Path     = $found.Prefix + $(if ($look -eq $scripts_dir) { "tachytome" } else { "scripts/tachytome" })
            $sub.Existing = Test-Path (Join-Path $target ".git") -PathType Leaf
            if (Has "git") {
                $sub.Remote = [string](Git-Quiet -C $sub.Parent remote get-url origin)
                if (-not $sub.Existing -and (Git-Quiet -C $sub.Parent ls-files "--" $sub.Path | Select-Object -First 1)) { $sub.Tracked = $true }
                if ($sub.Existing) { Find-Submodule-Url }
            }
        }
        if ($sel.server -eq $was_server) { $sel.server = if ($sub.Server) { $sub.Server } else { "github.com" } }
        $sel.relative = if ($sub.Raw -and $sub.Relative -eq "off" -and (Host-Of $sub.Url) -eq (Host-Of $sub.Remote)) { "off" } else { "on" }

        $note = "Already installed at $target, installing replaces it"
        if ($edits.Unsure) { $note += ", with any files you changed or added in it" }
        if ($edits.Changed) { $note = "Already installed at $target, it has local changes, installing backs it up first" }
        if ($sub.Existing) { $note = "Already a submodule of $(Pretty $sub.Parent), installing switches it to the picked version" }

        if ((Test-Path $target) -and -not $interactive) {
            Write-Host "Tachytome is already installed at $target, use Update from the Tachytome menu"
            return
        }

        $sel.method = if ($sub.Existing) { "submodule" } elseif (Git-Will) { "clone" } else { "archive" }
        if (-not $ver.Url) { Write-Host "Fetching versions..." }
        Load-Versions
        if (-not $interactive) { break }
        $r = Screen
        if ("dir" -eq $r) { continue }
        if (-not $r) { return }
        break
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
    if ($sel.method -ne "archive" -and -not (Has "git")) {
        if ($sel.method -eq "submodule") { throw "git is needed to add the submodule" }
        Write-Warning "git isn't available, installing the archive"
        $sel.method = "archive"
    }
    $stage = $null
    if (-not $sub.Existing) {
        $stage = Join-Path (Split-Path $target) (".tachytome." + [guid]::NewGuid().ToString("N").Substring(0, 8))
        New-Item -ItemType Directory -Force -Path $stage | Out-Null
    }
    $done = $false
    try {
        switch ($sel.method) {
            "clone"     {
                Install-Git (Join-Path $stage "new") $ref
                Swap-In $stage
            }
            "submodule" {
                if ($sub.Existing) {
                    Update-Submodule $ref
                } else {
                    Set-Aside $stage
                    Add-Submodule $ref
                    Drop-Old $stage
                }
            }
            default     {
                Write-Host "Installing without git, Update will download releases from $(Host-Of $ver.Url)"
                Install-Archive (Join-Path $stage "new") $ref
                Swap-In $stage
            }
        }
        $done = $true
    } finally {
        if ($stage) {
            if ($done) { Remove-Item -Recurse -Force $stage } else { Restore-Old $stage }
        }
    }

    if (Install-Daemon $ref) {
        if ($sel.daemon -ne "off" -and $sel.autostart -eq "on") { Add-Autostart } else { Remove-Autostart }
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
