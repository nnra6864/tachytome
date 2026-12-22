#!/bin/sh
set -eu

repo="nnra6864/tachytome"
url="https://github.com/$repo"

say() {
    printf "%s\n" "$*"
}

warn() {
    printf "Warning: %s\n" "$*" >&2
}

die() {
    printf "Error: %s\n" "$*" >&2
    exit 1
}

has() {
    command -v "$1" >/dev/null 2>&1
}

as_root() {
    if [ "$(id -u)" -eq 0 ]; then
        "$@"
    elif has sudo; then
        sudo "$@"
    elif has doas; then
        doas "$@"
    else
        warn "Neither sudo nor doas found"
        return 1
    fi
}

pkg_install() {
    case "$pm" in
        brew)   brew install "$@" ;;
        pacman) as_root pacman -S --needed --noconfirm "$@" ;;
        apt)    as_root apt-get update -qq && as_root apt-get install -y "$@" ;;
        dnf)    as_root dnf install -y "$@" ;;
        zypper) as_root zypper --non-interactive install "$@" ;;
        *)      return 1 ;;
    esac
}

git_ok() {
    git --version >/dev/null 2>&1
}

sorted_tags() {
    awk '{
        t = $0
        sub(/^.*\//, "", t)
        v = t
        sub(/^v/, "", v)
        if (v !~ /^[0-9]+(\.[0-9]+)*$/) next
        n = split(v, p, ".")
        k = ""
        for (i = 1; i <= 4; i++) k = k sprintf("%06d", (i <= n ? p[i] : 0))
        printf "%s%02d %s\n", k, n, t
    }' | sort -r | cut -d " " -f 2
}

fetch_tags() {
    if git_ok; then
        git ls-remote --tags --refs "$url.git" 2>/dev/null | sorted_tags
    elif has curl; then
        curl -fsSL "$(api_url)$(tags_path)" 2>/dev/null | tr ',{' '\n\n' | sed -n 's/.*"name": *"\([^"]*\)".*/\1/p' | sorted_tags
    fi
}

web_url() {
    case "$1" in
        http://*|https://*) no_login "$1" ;;
        *)                  printf "https://%s/%s" "$(host_of "$1")" "$(path_of "$1")" ;;
    esac
}

find_forge() {
    case "$(host_of "$url")" in
        github.com) forge=github ;;
        *gitlab*)   forge=gitlab ;;
        *)
            forge=forgejo
            web=$(web_url "$url")
            root="${web%"/$(path_of "$web")"}"
            if has curl && ! curl -fsSL -o /dev/null "$root/api/v1/version" 2>/dev/null && curl -sSL "$root/api/v4/version" 2>/dev/null | grep -q '"message"'; then forge=gitlab; fi ;;
    esac
}

api_url() {
    web=$(web_url "$url")
    path=$(path_of "$web")
    root="${web%"/$path"}"
    case "$forge" in
        github) printf "https://api.github.com/repos/%s" "$path" ;;
        gitlab) printf "%s/api/v4/projects/%s" "$root" "$(printf "%s" "$path" | sed 's#/#%2F#g')" ;;
        *)      printf "%s/api/v1/repos/%s" "$root" "$path" ;;
    esac
}

tags_path() {
    case "$forge" in
        gitlab) printf "/repository/tags?per_page=100" ;;
        github) printf "/tags?per_page=100" ;;
        *)      printf "/tags?limit=100" ;;
    esac
}

archive_url() {
    web=$(web_url "$url")
    ref="refs/heads/$ref_name"
    [ "$ref_kind" = "tag" ] && ref="refs/tags/$ref_name"
    case "$forge" in
        gitlab) printf "%s/-/archive/%s/%s-%s.tar.gz" "$web" "$ref_name" "${web##*/}" "$ref_name" ;;
        *)      printf "%s/archive/%s.tar.gz" "$web" "$ref" ;;
    esac
}

release_url() {
    case "$forge" in
        gitlab) printf "%s/-/releases/%s/downloads/%s" "$1" "$2" "$3" ;;
        *)      printf "%s/releases/download/%s/%s" "$1" "$2" "$3" ;;
    esac
}

latest_release() {
    has curl || return 0
    latest=/releases/latest
    [ "$forge" = "gitlab" ] && latest=/releases/permalink/latest
    curl -fsSL "$(api_url)$latest" 2>/dev/null | sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p' | head -n 1
}

install_git() {
    say "Cloning Tachytome $ref_name into $target..."
    if [ "$ref_kind" = "tag" ]; then
        git clone -q --no-checkout "$url.git" "$1"
        git -C "$1" -c advice.detachedHead=false checkout -q "$ref_name"
    else
        git clone -q -b "$ref_name" "$url.git" "$1"
    fi
}

pretty() {
    case "$1" in
        "$HOME"/*) printf "~/%s" "${1#"$HOME"/}" ;;
        *)         printf "%s" "$1" ;;
    esac
}

host_of() {
    printf "%s" "$1" | sed -e 's#^[a-zA-Z][a-zA-Z0-9+.-]*://##' -e 's#^[^@/]*@##' -e 's#[:/].*##'
}

path_of() {
    printf "%s" "$1" | sed -e 's#^[a-zA-Z][a-zA-Z0-9+.-]*://[^/]*/##' -e 's#^[^@/:]*@[^:/]*:##' -e 's#/*$##' -e 's#\.git$##'
}

server_url() {
    if [ -n "$found_url" ] && [ "$sel_server" = "$found_server" ]; then
        printf "%s" "$found_url"
        return 0
    fi
    server=$(printf "%s" "$sel_server" | sed -e 's#/*$##' -e 's#\.git$##')
    case "$server" in
        *://*|*@*:*|/*|.*) printf "%s" "$server" ;;
        */*/*)             printf "https://%s" "$server" ;;
        */*)               printf "https://%s/%s" "$server" "${repo#*/}" ;;
        *)                 printf "https://%s/%s" "$server" "$repo" ;;
    esac
}

no_login() {
    printf "%s" "$1" | sed 's#^\(https\{0,1\}://\)[^/@]*@#\1#'
}

find_submodule_url() {
    found_url=$(git -C "$target" remote get-url origin 2>/dev/null | sed -e 's#/*$##' -e 's#\.git$##')
    [ -n "$found_url" ] || return 0
    found_server=$(no_login "$found_url")
    if [ "$found_server" = "https://$(host_of "$found_url")/$repo" ]; then found_server=$(host_of "$found_url"); fi
    key=$(git config -f "$parent/.gitmodules" --get-regexp '^submodule\..*\.path$' 2>/dev/null | awk -v p="$sub_path" '{ k = $1; sub(/^[^ ]* /, ""); if ($0 == p) { print k; exit } }')
    [ -n "$key" ] || return 0
    found_raw=$(git config -f "$parent/.gitmodules" "${key%.path}.url" 2>/dev/null || true)
    case "$found_raw" in
        ./*|../*) found_relative=on ;;
    esac
}

relative_ok() {
    [ -n "$parent_remote" ] && [ "$(host_of "$parent_remote")" = "$(host_of "$url")" ]
}

relative_url() {
    if [ "$found_relative" = "on" ] && [ "$url" = "$found_url" ]; then
        printf "%s" "$found_raw"
        return 0
    fi
    up=$(path_of "$parent_remote" | awk -F/ '{ s = ""; for (i = 1; i <= NF; i++) s = s "../"; printf "%s", s }')
    printf "%s%s.git" "$up" "$(path_of "$url")"
}

gitmodules_clean() {
    if git -C "$parent" rev-parse --verify -q HEAD >/dev/null; then
        git -C "$parent" diff --quiet HEAD -- .gitmodules
    else
        [ ! -e "$parent/.gitmodules" ]
    fi
}

commit_parent() {
    message="$1"
    shift
    if [ "$clean" = false ]; then
        say "Staged in $(pretty "$parent"), not committed, .gitmodules has other changes"
    elif git -C "$parent" commit -q --only -m "$message" -- "$@"; then
        say "Committed \"$message\" in $(pretty "$parent")"
    else
        warn "Failed to commit in $(pretty "$parent"), the change is staged"
    fi
}

submodule_url() {
    if [ "$sel_relative" = "on" ] && relative_ok; then relative_url; else printf "%s.git" "$(no_login "$url")"; fi
}

url_changed() {
    [ -n "$found_url" ] || return 1
    [ "$url" = "$found_url" ] || return 0
    relative_ok && [ "$sel_relative" != "$found_relative" ]
}

add_submodule() {
    sub_url=$(submodule_url)
    clean=true
    gitmodules_clean || clean=false
    say "Adding Tachytome $ref_name as a submodule of $(pretty "$parent")..."
    if [ "$ref_kind" = "tag" ]; then
        git -C "$parent" submodule add -q "$sub_url" "$sub_path" || die "Failed to add the submodule"
        git -C "$target" -c advice.detachedHead=false checkout -q "$ref_name" || die "Failed to check out $ref_name"
        git -C "$parent" add "$sub_path"
    else
        git -C "$parent" submodule add -q -b "$ref_name" "$sub_url" "$sub_path" || die "Failed to add the submodule"
    fi
    commit_parent "Add Tachytome $ref_name" .gitmodules "$sub_path"
}

keep_unpushed() {
    refs=""
    git -C "$target" symbolic-ref -q HEAD >/dev/null || refs=HEAD
    if [ "$ref_kind" = "branch" ] && git -C "$target" show-ref -q --verify "refs/heads/$ref_name"; then refs="$refs refs/heads/$ref_name"; fi
    [ -n "$refs" ] || return 0
    count=$(git -C "$target" rev-list --count $refs --not FETCH_HEAD --remotes --tags) || count=""
    [ "$count" = "0" ] || die "$target has commits that aren't pushed, push them first"
}

update_submodule() {
    say "Switching the submodule to $ref_name..."
    from=origin
    new_url=false
    if url_changed; then
        from="$url.git"
        new_url=true
    fi
    if [ "$ref_kind" = "tag" ]; then
        git -C "$target" fetch -q "$from" "+refs/tags/$ref_name:refs/tags/$ref_name" || die "Failed to fetch $ref_name"
        keep_unpushed
        git -C "$target" -c advice.detachedHead=false checkout -q --detach "$ref_name" || die "Failed to check out $ref_name, commit or stash the changes in $target first"
    else
        git -C "$target" fetch -q "$from" "$ref_name" || die "Failed to fetch $ref_name"
        keep_unpushed
        git -C "$target" checkout -q -B "$ref_name" FETCH_HEAD || die "Failed to check out $ref_name, commit or stash the changes in $target first"
    fi
    clean=true
    git -C "$parent" add "$sub_path"
    moved=true
    if git -C "$parent" diff --cached --quiet -- "$sub_path"; then
        moved=false
        say "Already on $ref_name"
    fi
    if [ "$new_url" = true ]; then
        sub_url=$(submodule_url)
        gitmodules_clean || clean=false
        git -C "$parent" submodule --quiet set-url "$sub_path" "$sub_url" || die "Failed to change the submodule's URL to $sub_url"
        git -C "$parent" add .gitmodules
        git -C "$target" fetch -q origin || warn "Failed to fetch from $sub_url"
        say "Changed the submodule's URL to $sub_url"
        message="Change the Tachytome URL"
        if [ "$moved" = true ]; then message="Update Tachytome to $ref_name"; fi
        commit_parent "$message" .gitmodules "$sub_path"
    elif [ "$moved" = true ]; then
        commit_parent "Update Tachytome to $ref_name" "$sub_path"
    fi
}

remove_submodule() {
    clean=true
    gitmodules_clean || clean=false
    git -C "$parent" rm -q -f "$sub_path" || die "Failed to remove the submodule from $(pretty "$parent")"
    commit_parent "Remove Tachytome" .gitmodules "$sub_path"
}

find_parent() {
    dir="$1"
    if git_ok; then
        git -C "$dir" rev-parse --show-toplevel 2>/dev/null || true
        return 0
    fi
    while [ -n "$dir" ] && [ "$dir" != "/" ]; do
        if [ -e "$dir/.git" ]; then
            printf "%s" "$dir"
            return 0
        fi
        dir="${dir%/*}"
    done
}

install_archive() {
    has curl || die "curl is needed to download Tachytome"
    has tar  || die "tar is needed to extract Tachytome"
    archive=$(archive_url)
    say "Downloading Tachytome $ref_name into $target..."
    tmp=$(mktemp -d)
    if ! curl -fsSL -o "$tmp/tachytome.tar.gz" "$archive"; then
        rm -rf "$tmp"
        die "Failed to download $archive"
    fi
    mkdir -p "$1"
    if ! tar -xzf "$tmp/tachytome.tar.gz" --strip-components=1 -C "$1"; then
        rm -rf "$tmp"
        die "Failed to extract $archive"
    fi
    printf '{"url":"%s"}\n' "$(web_url "$url")" > "$1/.tachytome.json"
    hash_files "$1" > "$tmp/sums"
    if [ -s "$tmp/sums" ]; then cp "$tmp/sums" "$1/$sums_name"; fi
    rm -rf "$tmp"
}

hash_files() {
    if has sha256sum; then set -- "$1" sha256sum; else set -- "$1" shasum -a 256; fi
    (cd "$1" && shift && find . -name .git -prune -o -name ".tachytome*" -prune -o -type f -exec "$@" {} + 2>/dev/null) | sed 's|^\([0-9a-f]*\) [ *]\./|\1  |'
}

set_aside() {
    [ -e "$target" ] || return 0
    mv "$target" "$stage/old"
}

find_changed() {
    changed=false
    unsure=false
    files=""
    [ -e "$target" ] || return 0
    if [ -e "$target/.git" ]; then
        changed=true
        if git_ok && files=$(git -C "$target" status --porcelain --untracked-files=normal 2>/dev/null); then
            commits=$(git -C "$target" rev-list --count --all --not --remotes --tags 2>/dev/null || echo 1)
            if [ -z "$files" ] && [ "$commits" -eq 0 ]; then changed=false; fi
            files=$(printf "%s" "$files" | cut -c 4-)
        fi
        return 0
    fi
    hashes=$(hash_files "$target")
    if [ -z "$hashes" ] || [ ! -s "$target/$sums_name" ]; then
        unsure=true
        return 0
    fi
    files=$(printf "%s\n" "$hashes" | awk '{ path = substr($0, 67) } NR == FNR { known[path] = $1; next } known[path] != $1 { print path }' "$target/$sums_name" - | sort)
    if [ -n "$files" ]; then changed=true; fi
}

backup_path() {
    printf "%s" "$mpv_dir/tachytome-backup-$(date +%Y%m%d%H%M%S)"
}

backup_submodule() {
    backup=$(backup_path)
    git_dir=$(cd "$target" && cd "$(git rev-parse --git-dir)" && pwd -P) || die "Failed to back up $target, nothing removed"
    if ! { cp -RPp "$target" "$backup" && rm -f "$backup/.git" && cp -RPp "$git_dir" "$backup/.git"; }; then
        rm -rf "$backup"
        die "Failed to back up $target, nothing removed"
    fi
    git config -f "$backup/.git/config" --unset core.worktree || true
    say "Copied the current install to $backup"
}

remove_install() {
    find_changed
    if [ "$is_submodule" = true ] && git_ok; then
        if [ "$changed" = true ]; then backup_submodule; fi
        remove_submodule
    elif [ "$changed" = true ]; then
        backup=$(backup_path)
        mv "$target" "$backup" || die "Failed to back up $target, nothing removed"
        if [ "$is_submodule" = true ]; then rm -f "$backup/.git"; fi
        say "Moved the current install to $backup"
        return 0
    else
        rm -rf "$target"
    fi
    say "Removed $target"
}

drop_old() {
    [ -e "$stage/old" ] || return 0
    if [ "$changed" = true ]; then
        backup=$(backup_path)
        mv "$stage/old" "$backup"
        say "Moved the current install to $backup"
    else
        say "Removed the current install"
    fi
}

swap_in() {
    set_aside
    mv "$stage/new" "$target"
    drop_old
}

rollback() {
    [ -n "$stage" ] || return 0
    if [ -e "$stage/old" ]; then
        rm -rf "$target"
        mv "$stage/old" "$target"
    fi
    rm -rf "$stage"
    if [ -e "$target" ]; then say "Kept the current install at $target"; fi
}

install_pack() {
    pack_url="$1"
    rest="${pack_url#*://}"
    [ "$rest" = "$pack_url" ] && rest=$(printf "%s" "$pack_url" | sed 's/^[^@]*@//; s/:/\//')
    rest="${rest%/}"
    rest="${rest%.git}"
    path="${rest#*/}"
    case "$path" in
        */*/*|*" "*|/*|*/) warn "$pack_url isn't a repo URL"; return 0 ;;
        */*) ;;
        *) warn "$pack_url isn't a repo URL"; return 0 ;;
    esac
    name="${path##*/}"
    dest="$mpv_dir/script-opts/tachytome/packs/$name"
    if [ -e "$dest" ]; then
        warn "$name is already installed"
        return 0
    fi
    mkdir -p "$mpv_dir/script-opts/tachytome/packs"
    if git_ok; then
        git clone -q "$pack_url" "$dest" && say "Installed $name" || warn "Failed to clone $pack_url"
        return 0
    fi
    (
        url=$(printf "%s" "$pack_url" | sed -e 's#/*$##' -e 's#\.git$##')
        find_forge
        ref_kind="tag"
        ref_name=$(latest_release)
        if [ -z "$ref_name" ]; then
            ref_kind="branch"
            ref_name=$(curl -fsSL "$(api_url)" 2>/dev/null | sed -n 's/.*"default_branch": *"\([^"]*\)".*/\1/p' | head -n 1)
        fi
        if [ -z "$ref_name" ]; then
            warn "Failed to find a release or branch of $pack_url"
            exit 0
        fi
        tmp=$(mktemp -d)
        if curl -fsSL -o "$tmp/pack.tar.gz" "$(archive_url)"; then
            mkdir -p "$dest"
            tar -xzf "$tmp/pack.tar.gz" --strip-components=1 -C "$dest"
            printf '{"url":"%s","ref":"%s"}' "$pack_url" "$ref_name" > "$dest/.tachytome.json"
            say "Installed $name"
        else
            warn "Failed to download $pack_url"
        fi
        rm -rf "$tmp"
    )
}

conf_get() {
    v=$(sed -n "s/^$1=//p" "$user_conf" 2>/dev/null | tail -n 1)
    printf "%s" "${v:-$2}"
}

conf_set() {
    [ "$2" = "$(conf_get "$1" "$3")" ] && return 0
    text=""
    if [ -e "$user_conf" ]; then
        text=$(LC_ALL=C sed "/^$1=/d" "$user_conf") || { warn "Failed to read $user_conf, it's unchanged"; return 0; }
    fi
    text="${text:+$text
}$1=$2"
    if mkdir -p "${user_conf%/*}" && printf "%s\n" "$text" > "$user_conf.tmp" && [ "$(cat "$user_conf.tmp")" = "$text" ] && mv -f "$user_conf.tmp" "$user_conf"; then
        say "Set $1=$2 in $user_conf"
    else
        rm -f "$user_conf.tmp"
        warn "Failed to write $1=$2 to $user_conf, it's unchanged"
    fi
}

pkg_name() {
    case "$1" in
        ytdlp) printf "yt-dlp" ;;
        trash) printf "trash-cli" ;;
        *)     printf "%s" "$1" ;;
    esac
}

dep_init() {
    if [ "$2" = true ]; then
        eval "dep_$1=found"
    elif [ -n "$pm" ]; then
        eval "dep_$1=on"
    else
        eval "dep_$1=none"
    fi
}

dep_text() {
    case "$1" in
        found) printf "found" ;;
        on)    printf "install (%s)" "$pm" ;;
        off)   printf "skip" ;;
        none)  printf "missing, no package manager" ;;
        *)     printf "%s" "$1" ;;
    esac
}

lang_name() {
    case "$1" in
        en)      printf "English" ;;
        sr)      printf "Српски" ;;
        sr-Latn) printf "Srpski (latinica)" ;;
        ru)      printf "Русский" ;;
        *)       printf "%s" "$1" ;;
    esac
}

row_label() {
    case "$1" in
        version)   printf "Version" ;;
        dir)       printf "mpv dir" ;;
        method)    printf "Method" ;;
        server)    printf "Server" ;;
        relative)  printf "Relative" ;;
        daemon)    printf "Daemon" ;;
        autostart) printf "Autostart" ;;
        updates)   printf "Updates" ;;
        language)  printf "Language" ;;
        menu)      printf "Menu" ;;
        presets)   printf "Presets" ;;
        packs)     printf "Packs" ;;
        ffmpeg)    printf "FFmpeg" ;;
        ytdlp)     printf "yt-dlp" ;;
        trash)     printf "Trash" ;;
        clip)      printf "Clipboard" ;;
        *)         printf "%s" "$1" ;;
    esac
}

pack_names() {
    printf "%s\n" "$packs" | sed 's/\/*$//; s/\.git$//; s/.*[\/:]//' | paste -sd "," - | sed 's/,/, /g'
}

row_value() {
    case "$1" in
        version)
            if [ "$sel_version" = "latest" ] && [ -n "$latest_tag" ]; then printf "latest (%s)" "$latest_tag"; else printf "%s" "$sel_version"; fi ;;
        dir)      pretty "$mpv_dir" ;;
        method)
            if [ "$sel_method" = "submodule" ]; then printf "submodule of %s" "$(pretty "$parent")"; else printf "%s" "$sel_method"; fi ;;
        server)   no_login "$sel_server" ;;
        daemon)
            case "$sel_daemon" in
                user)   printf "for you, %s" "$(pretty "$user_bin")" ;;
                system) printf "for everyone, %s, needs sudo" "$system_bin" ;;
                found)  printf "found" ;;
                *)      printf "not at all, only this machine renders" ;;
            esac ;;
        autostart) printf "%s" "$sel_autostart" ;;
        relative) if [ "$sel_relative" = "on" ]; then printf "on, %s" "$(relative_url)"; else printf "off"; fi ;;
        updates)  printf "%s" "$sel_updates" ;;
        language) lang_name "$sel_language" ;;
        menu)     printf "%s" "$sel_menu" ;;
        presets)  printf "%s" "$sel_presets" ;;
        packs)    if [ -z "$packs" ]; then printf "none"; else pack_names; fi ;;
        clip)     dep_text "$sel_clip" ;;
        *)        eval "dep_text \"\$dep_$1\"" ;;
    esac
}

read_key() {
    raw=$(dd bs=8 count=1 2>/dev/null </dev/tty) || raw=""
    case "$raw" in
        "${esc}[A"|"${esc}OA"|k) key=up ;;
        "${esc}[B"|"${esc}OB"|j) key=down ;;
        ""|" ")                key=enter ;;
        "$esc")                key=back ;;
        *)                     key="$raw" ;;
    esac
}

pick() {
    count=$(printf "%s\n" "$2" | wc -l)
    at=1
    i=1
    while [ "$i" -le "$count" ]; do
        if [ "$(printf "%s\n" "$2" | sed -n "${i}p" | cut -d " " -f 1)" = "$3" ]; then at=$i; fi
        i=$((i + 1))
    done
    while :; do
        {
            printf "%s\n\n" "$1"
            i=1
            printf "%s\n" "$2" | while IFS= read -r line; do
                if [ "$i" -eq "$at" ]; then printf "\033[7m> %s\033[0m\n" "$line"; else printf "  %s\n" "$line"; fi
                i=$((i + 1))
            done
            printf "\nUp/Down move  Enter pick  Esc back\n"
        } | frame
        read_key
        case "$key" in
            up)    if [ "$at" -gt 1 ]; then at=$((at - 1)); fi ;;
            down)  if [ "$at" -lt "$count" ]; then at=$((at + 1)); fi ;;
            enter) picked=$(printf "%s\n" "$2" | sed -n "${at}p" | cut -d " " -f 1); return 0 ;;
            back|q) return 1 ;;
        esac
    done
}

dir_items() {
    {
        if [ -n "${MPV_HOME:-}" ]; then printf "%s\tMPV_HOME\n" "$MPV_HOME"; fi
        printf "%s\t\n" "$xdg_dir"
        if [ "$mpv_flatpak" = true ]; then printf "%s\tFlatpak\n" "$flat_dir"; fi
    } | awk -F "\t" '!seen[$1]++'
}

full_path() {
    case "$1" in
        "~")   p="$HOME" ;;
        "~/"*) p="$HOME/${1#"~/"}" ;;
        /*)    p="$1" ;;
        *)     p="$PWD/$1" ;;
    esac
    while [ "$p" != "/" ] && [ "${p%/}" != "$p" ]; do p="${p%/}"; done
    printf "%s" "$p"
}

pick_dir() {
    items=$(dir_items)
    count=$(printf "%s\n" "$items" | wc -l)
    field=$((count + 1))
    at=$field
    buf=$(pretty "$mpv_dir")
    i=1
    while [ "$i" -le "$count" ]; do
        if [ "$(printf "%s\n" "$items" | sed -n "${i}p" | cut -f 1)" = "$mpv_dir" ]; then
            at=$i
            buf=""
        fi
        i=$((i + 1))
    done
    list=$(printf "%s\n" "$items" | while IFS="$tab" read -r p d; do printf "%s\t%s\n" "$(pretty "$p")" "$d"; done | awk -F "\t" '
        { w[NR] = $1; d[NR] = $2; if (length($1) > m) m = length($1) }
        END { for (i = 1; i <= NR; i++) { line = sprintf("%-" m "s  %s", w[i], d[i]); sub(/ +$/, "", line); print line } }')
    while :; do
        {
            printf "mpv dir\n\n"
            i=1
            printf "%s\n" "$list" | while IFS= read -r line; do
                if [ "$i" -eq "$at" ]; then printf "\033[7m> %s\033[0m\n" "$line"; else printf "  %s\n" "$line"; fi
                i=$((i + 1))
            done
            if [ "$at" -eq "$field" ]; then
                printf "\033[7m> Path: %s_\033[0m\n\nUp move  Enter pick  Ctrl+U clear  Esc back\n" "$buf"
            else
                if [ -n "$buf" ]; then printf "  Path: %s\n" "$buf"; else printf "  Path: type one\n"; fi
                printf "\nUp/Down move  Enter pick  Esc back\n"
            fi
        } | frame
        read_key
        if [ "$at" -eq "$field" ]; then
            case "$raw" in
                "${esc}[A"|"${esc}OA") at=$count ;;
                "$esc")                return 1 ;;
                "$esc"*)               ;;
                "")
                    if [ -n "$buf" ]; then
                        picked=$(full_path "$buf")
                        return 0
                    fi ;;
                "$del"|"$bs")          buf=$(printf "%s" "$buf" | sed 's/.$//') ;;
                "$ctrl_u")             buf="" ;;
                *)                     buf="$buf$(printf "%s" "$raw" | tr -d '\000-\037\177')" ;;
            esac
        else
            case "$key" in
                up)     if [ "$at" -gt 1 ]; then at=$((at - 1)); fi ;;
                down)   at=$((at + 1)) ;;
                enter)  picked=$(printf "%s\n" "$items" | sed -n "${at}p" | cut -f 1); return 0 ;;
                back|q) return 1 ;;
            esac
        fi
    done
}

frame() {
    out=$(sed "s/\$/$esc[K/")
    printf "\033[H%s\n\033[J" "$out" >/dev/tty
}

ask_line() {
    stty "$tty_mode" </dev/tty
    printf "\033[?25h\n%s" "$1" >/dev/tty
    read -r line </dev/tty || line=""
    stty -icanon -echo min 1 time 0 </dev/tty
    printf "\033[?25l" >/dev/tty
}

rows_now() {
    rows="version dir method"
    if [ "$is_submodule" = false ] || [ -n "$found_url" ]; then
        rows="$rows server"
        if [ "$sel_method" = "submodule" ] && relative_ok; then rows="$rows relative"; fi
    fi
    rows="$rows daemon"
    if [ "$sel_daemon" != "off" ]; then rows="$rows autostart"; fi
    rows="$rows $base_rows"
}

git_will() {
    git_ok || [ "${dep_git:-}" = "on" ]
}

pick_method() {
    items="clone      git clone"
    [ -n "$parent" ] && items="$items
submodule  part of $(pretty "$parent")"
    items="$items
archive    no git, downloads releases"
    pick "Method" "$items" "$sel_method" || return 0
    if [ "$is_submodule" = true ] && [ "$picked" != "submodule" ]; then
        msg="Already a submodule of $(pretty "$parent")"
    elif [ "$picked" != "archive" ] && ! git_will; then
        msg="Needs git"
    elif [ "$picked" = "submodule" ] && [ "$tracked" = true ]; then
        msg="$(pretty "$parent") tracks $sub_path, remove it there first"
    else
        sel_method=$picked
        load_versions
    fi
}

pick_server() {
    current=other
    width=${#found_server}
    if [ "$width" -lt 10 ]; then width=10; fi
    items=$(printf "%-${width}s  default" github.com)
    if [ -n "$found_server" ] && [ "$found_server" != "github.com" ]; then
        items="$items
$found_server  in use"
    fi
    items="$items
$(printf "%-${width}s  type a host, host/user or repo URL" other)"
    case "$sel_server" in
        github.com|"$found_server") current=$sel_server ;;
    esac
    pick "Server" "$items" "$current" || return 0
    if [ "$picked" = "other" ]; then
        ask_line "Host, host/user or repo URL, empty to cancel: "
        [ -n "$line" ] || return 0
        sel_server=$line
    else
        sel_server=$picked
    fi
    load_versions
}

load_versions() {
    new_url=$(server_url)
    [ "$new_url" = "$url" ] && [ -n "${versions_loaded:-}" ] && return 0
    url=$new_url
    versions_loaded=yes
    find_forge
    tags=$(fetch_tags)
    latest_tag=$(latest_release)
    [ -n "$latest_tag" ] || latest_tag=$(printf "%s\n" "$tags" | sed -n 1p)
    version_items="master branch, unreleased changes
latest ${latest_tag:-no release yet}"
    [ -z "$tags" ] || version_items="$version_items
$tags"
}

row_at() {
    rows_now
    set -- $rows
    eval "row=\${$cur}"
    rows_count=$#
}

change() {
    case "$row" in
        version)  if pick "Version" "$version_items" "$sel_version"; then sel_version=$picked; fi ;;
        dir)      if pick_dir && [ "$picked" != "$mpv_dir" ]; then use_dir "$picked"; load_versions; fi ;;
        method)   pick_method ;;
        server)   pick_server ;;
        relative) if [ "$sel_relative" = "on" ]; then sel_relative=off; else sel_relative=on; fi ;;
        daemon)
            if [ "$sel_daemon" = "found" ]; then
                msg="Already installed at $(command -v tachytome)"
            elif pick "Daemon" "user    for you, $(pretty "$user_bin")
system  for everyone, $system_bin, needs sudo
off     not at all, only this machine renders" "$sel_daemon"; then
                sel_daemon=$picked
            fi ;;
        autostart) if [ "$sel_autostart" = "on" ]; then sel_autostart=off; else sel_autostart=on; fi ;;
        language) if pick "Language" "$language_items" "$sel_language"; then sel_language=$picked; fi ;;
        clip)
            case "$sel_clip" in
                found) msg="Already installed" ;;
                none)  msg="No package manager found" ;;
                *)     if pick "Clipboard" "$clip_items" "$sel_clip"; then sel_clip=$picked; fi ;;
            esac ;;
        updates)  if [ "$sel_updates" = "on" ]; then sel_updates=off; else sel_updates=on; fi ;;
        menu)     if [ "$sel_menu" = "simple" ]; then sel_menu=default; else sel_menu=simple; fi ;;
        presets)
            case "$sel_presets" in
                on)  sel_presets=off ;;
                off) sel_presets=on ;;
                *)   msg="Already installed" ;;
            esac ;;
        packs)
            ask_line "Pack repo URL, empty to cancel: "
            if [ -n "$line" ]; then packs=$(printf "%s\n%s" "$packs" "$line" | sed '/^$/d'); fi ;;
        *)
            eval "state=\$dep_$row"
            case "$state" in
                on)    eval "dep_$row=off" ;;
                off)   eval "dep_$row=on" ;;
                found) msg="Already installed" ;;
                none)  msg="No package manager found" ;;
            esac
            if [ "$row" = "git" ] && [ "$sel_method" != "archive" ] && ! git_will; then
                sel_method=archive
                msg="Method is archive without git"
                load_versions
            fi ;;
    esac
}

draw() {
    hint="Up/Down move  Enter change"
    if [ "$row" = "packs" ] && [ -n "$packs" ]; then hint="Up/Down move  Enter add  d clear"; fi
    hint="$hint  i install"
    if [ -e "$target" ]; then hint="$hint  u uninstall"; fi
    hint="$hint  q quit"
    {
        printf "Tachytome installer\n\n"
        if [ -n "$note" ]; then printf "%s\n\n" "$note"; fi
        i=1
        for id in $rows; do
            if [ "$i" -eq "$cur" ]; then
                printf "\033[7m> %-10s %s\033[0m\n" "$(row_label "$id")" "$(row_value "$id")"
            else
                printf "  %-10s %s\n" "$(row_label "$id")" "$(row_value "$id")"
            fi
            i=$((i + 1))
        done
        printf "\n"
        if [ -n "$msg" ]; then printf "%s\n" "$msg"; fi
        printf "%s\n" "$hint"
    } | frame
}

screen() {
    tty_mode=$(stty -g </dev/tty)
    trap 'stty "$tty_mode" </dev/tty; printf "\033[?25h" >/dev/tty' EXIT
    trap 'exit 130' INT TERM
    stty -icanon -echo min 1 time 0 </dev/tty
    printf "\033[?25l" >/dev/tty
    cur=1
    msg=""
    while :; do
        row_at
        draw
        msg=""
        read_key
        case "$key" in
            up)     if [ "$cur" -gt 1 ]; then cur=$((cur - 1)); fi ;;
            down)   if [ "$cur" -lt "$rows_count" ]; then cur=$((cur + 1)); fi ;;
            enter)  change ;;
            d)      if [ "$row" = "packs" ]; then packs=""; fi ;;
            i)      break ;;
            u)      if [ -e "$target" ]; then uninstall; fi ;;
            q|back)
                printf "\033[H\033[2J" >/dev/tty
                say "Nothing installed"
                exit 0 ;;
        esac
    done
    stty "$tty_mode" </dev/tty
    printf "\033[?25h\033[H\033[2J" >/dev/tty
}

close_firewall() {
    [ "$platform" = "linux" ] || return 0
    if [ -e "$ufw_profile" ]; then
        script="ufw delete allow tachytome && rm -f $ufw_profile"
    elif [ -e "$state_dir/firewall" ]; then
        port=$(sed -n 's/^firewalld \([0-9][0-9]*\)$/\1/p' "$state_dir/firewall")
        if [ -z "$port" ]; then rm -f "$state_dir/firewall"; return 0; fi
        script="firewall-cmd --permanent --remove-service=tachytome; firewall-cmd --remove-service=tachytome 2>/dev/null; firewall-cmd --remove-port=$port/tcp; firewall-cmd --permanent --delete-service=tachytome"
    else
        return 0
    fi
    say "Removing Tachytome's firewall rule..."
    if as_root sh -c "$script"; then
        rm -f "$state_dir/firewall"
    else
        warn "Failed to remove the firewall rule, run: sudo sh -c '$script'"
    fi
}

rendering() {
    [ -n "$(daemon_pids "$user_bin"; daemon_pids "$system_bin")" ] || return 1
    tr '{' '\n' 2>/dev/null < "$state_dir/daemon/devices.json" | grep -Eq '"name":"local",.*"state":"busy"|"job":"'
}

uninstall_title() {
    printf "Uninstall Tachytome?"
    if rendering; then printf "\nThe daemon is rendering, uninstalling stops it"; fi
    if [ "$unsure" = true ]; then printf "\nCan't tell if you changed or added files in it, they're deleted too"; fi
    if [ "$changed" = true ]; then printf "\nIt has local changes, backs it up first"; fi
    [ -n "$files" ] || return 0
    printf "%s\n" "$files" | awk '{ if (NR <= 10) printf "\n  %s", $0 } END { if (NR > 10) printf "\n  and %d more", NR - 10 }'
}

uninstall() {
    find_changed
    pick "$(uninstall_title)" "keep    Keep your config
remove  Remove your config too, ${user_conf%/*} and $state_dir
cancel  Cancel" keep || return 0
    [ "$picked" = "cancel" ] && return 0
    stty "$tty_mode" </dev/tty
    printf "\033[?25h\033[H\033[2J" >/dev/tty
    remove_install
    remove_daemon
    close_firewall
    if [ "$picked" = "remove" ]; then
        rm -rf "${user_conf%/*}" "$state_dir"
        say "Removed ${user_conf%/*} and $state_dir"
    fi
    exit 0
}

sha_of() {
    if has sha256sum; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d " " -f 1
}

daemon_tag() {
    major=$(sed -n 's/^ *current *= *"\([0-9]*\).*/\1/p' "$target/src/version.lua")
    printf "%s\n" "$1" | awk -F. -v m="$major" '{ v = $1; sub(/^v/, "", v); if (v == m || v == 0) { print; exit } }'
}

install_daemon() {
    case "$sel_daemon" in
        user)   bin=$user_bin ;;
        system) bin=$system_bin ;;
        off)    remove_daemon; return 0 ;;
        *)      return 0 ;;
    esac
    if [ ! -f "$target/src/daemon.lua" ]; then
        say "Tachytome $ref_name doesn't use the daemon, skipped it"
        return 1
    fi
    case "$(uname -m)" in
        x86_64|amd64)  arch=x86_64 ;;
        aarch64|arm64) arch=aarch64 ;;
        *)             warn "There's no daemon for $(uname -m)"; return 1 ;;
    esac
    tachytome_url=$url
    url="$(web_url "$url")"
    url="${url%/*}/tachytome-cli"
    cli=$url
    tag=$(daemon_tag "$(fetch_tags)")
    url=$tachytome_url
    name="tachytome-$platform-$arch"
    [ -z "$tag" ] || say "Installing the daemon $tag to $(pretty "$bin")..."
    tmp=$(mktemp -d)
    ok=false
    if ! has curl; then
        warn "curl is needed to download the daemon"
    elif [ -z "$tag" ]; then
        warn "No daemon release found at $cli"
    elif ! curl -fsSL -o "$tmp/sums" "$(release_url "$cli" "$tag" SHA256SUMS)" || ! curl -fsSL -o "$tmp/$name" "$(release_url "$cli" "$tag" "$name")"; then
        warn "Failed to download the daemon from $cli"
    elif [ "$(awk -v n="$name" '$2 == n || $2 == "*" n { print $1 }' "$tmp/sums")" != "$(sha_of "$tmp/$name")" ]; then
        warn "The daemon doesn't match SHA256SUMS, not installed"
    else
        chmod 755 "$tmp/$name"
        if [ "$sel_daemon" = "user" ]; then
            mkdir -p "${bin%/*}" && cp "$tmp/$name" "$bin.new" && mv -f "$bin.new" "$bin" && ok=true
        else
            as_root sh -c 'mkdir -p "${2%/*}" && cp "$1" "$2.new" && chmod 755 "$2.new" && mv -f "$2.new" "$2"' sh "$tmp/$name" "$bin" && ok=true
        fi
        [ "$ok" = true ] || warn "Failed to install the daemon to $bin"
    fi
    rm -rf "$tmp"
    [ "$ok" = true ] || return 1
    mkdir -p "$state_dir/daemon" && printf '{"version":1,"url":"%s"}\n' "$cli" > "$state_dir/daemon/source.json"
    if [ "$sel_daemon" = "system" ]; then rm -f "$user_bin"; fi
    case ":$PATH:" in
        *":${bin%/*}:"*) ;;
        *) say "Tachytome finds it there, to run tachytome yourself add ${bin%/*} to PATH" ;;
    esac
}

has_systemd() {
    [ "$platform" = "linux" ] && has systemctl && systemctl --user show-environment >/dev/null 2>&1
}

has_autostart() {
    [ -e "$unit" ] || [ -e "$desktop" ] || [ -e "$agent" ]
}

remove_autostart() {
    has_autostart || return 0
    if [ -e "$unit" ]; then
        systemctl --user disable --now tachytome.service >/dev/null 2>&1 || true
        rm -f "$unit"
        systemctl --user daemon-reload >/dev/null 2>&1 || true
    fi
    if [ -e "$agent" ]; then
        launchctl bootout "gui/$(id -u)" "$agent" 2>/dev/null || true
        rm -f "$agent"
    fi
    rm -f "$desktop"
    say "The daemon no longer starts with the system"
}

add_autostart() {
    if [ "$sel_daemon" = "found" ]; then bin=$(command -v tachytome); fi
    if [ "$platform" = "macos" ]; then
        mkdir -p "${agent%/*}"
        cat > "$agent" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key><string>tachytome</string>
    <key>ProgramArguments</key><array><string>$bin</string></array>
    <key>EnvironmentVariables</key><dict><key>PATH</key><string>/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin</string></dict>
    <key>RunAtLoad</key><true/>
</dict>
</plist>
EOF
        launchctl bootout "gui/$(id -u)" "$agent" 2>/dev/null || true
        launchctl bootstrap "gui/$(id -u)" "$agent" || warn "The daemon starts at the next login"
    elif has_systemd; then
        mkdir -p "${unit%/*}"
        printf '[Unit]\nDescription=Tachytome daemon\n\n[Service]\nExecStart="%s"\nRestart=on-failure\nRestartSec=10\n\n[Install]\nWantedBy=default.target\n' "$bin" > "$unit"
        systemctl --user daemon-reload
        systemctl --user enable -q tachytome.service && systemctl --user restart tachytome.service || warn "Failed to enable tachytome.service"
    elif [ -n "${XDG_CURRENT_DESKTOP:-}" ]; then
        mkdir -p "${desktop%/*}"
        printf '[Desktop Entry]\nType=Application\nName=Tachytome daemon\nExec="%s"\nNoDisplay=true\n' "$bin" > "$desktop"
    else
        warn "Couldn't find what starts programs here, run this at login: $bin"
        return 0
    fi
    say "The daemon starts with the system"
}

daemon_pids() {
    if [ -d /proc/self ]; then
        real=$(readlink -f "$1") || return 0
        for proc in /proc/[0-9]*; do
            if [ "$(readlink "$proc/exe" 2>/dev/null)" = "$real" ]; then printf "%s\n" "${proc#/proc/}"; fi
        done
    else
        ps -A -o pid= -o comm= | while read -r pid comm; do
            if [ "$comm" = "$1" ]; then printf "%s\n" "$pid"; fi
        done
    fi
}

stop_daemon() {
    pids=$(daemon_pids "$1")
    [ -n "$pids" ] || return 0
    for pid in $pids; do kill "$pid" 2>/dev/null || true; done
    waited=0
    while [ -n "$(daemon_pids "$1")" ] && [ "$waited" -lt 10 ]; do
        sleep 1
        waited=$((waited + 1))
    done
    for pid in $(daemon_pids "$1"); do kill -9 "$pid" 2>/dev/null || true; done
}

remove_daemon() {
    remove_autostart
    if [ -e "$user_bin" ]; then stop_daemon "$user_bin"; fi
    if [ -e "$system_bin" ]; then stop_daemon "$system_bin"; fi
    if [ -e "$user_bin" ]; then rm -f "$user_bin" && say "Removed $(pretty "$user_bin")"; fi
    if [ -e "$system_bin" ]; then
        as_root rm -f "$system_bin" && say "Removed $system_bin" || warn "Failed to remove $system_bin"
    fi
}

install_packages() {
    list=""
    cask=false
    for id in mpv ffmpeg ytdlp git trash; do
        eval "state=\${dep_$id:-}"
        [ "$state" = "on" ] || continue
        if [ "$id" = "mpv" ] && [ "$platform" = "macos" ]; then cask=true; else list="$list $(pkg_name "$id")"; fi
    done
    case "$sel_clip" in
        wl-clipboard|xclip) list="$list $sel_clip" ;;
    esac
    if [ -n "$list" ]; then
        say "Installing$list with $pm..."
        pkg_install $list || warn "Failed to install$list"
    fi
    if [ "$cask" = true ]; then
        say "Installing mpv with brew..."
        brew install --cask stolendata-mpv || warn "Failed to install mpv"
    fi
}

resolve_ref() {
    ref_kind="tag"
    ref_name="$sel_version"
    case "$sel_version" in
        latest)
            ref_name="$latest_tag"
            if [ -z "$ref_name" ]; then
                ref_kind="branch"
                ref_name="master"
            fi ;;
        master) ref_kind="branch" ;;
        *)
            ref_name=$(printf "%s\n" "$tags" | awk -v want="$sel_version" '{ v = $0; sub(/^v/, "", v); w = want; sub(/^v/, "", w); if (v == w || index(v, w ".") == 1) { print; exit } }')
            if [ -z "$ref_name" ]; then
                ref_kind="branch"
                ref_name="$sel_version"
            fi ;;
    esac
}

case "$(uname -s)" in
    Darwin) platform="macos" ;;
    *)      platform="linux" ;;
esac

pm=""
if [ "$platform" = "macos" ]; then
    has brew && pm="brew"
elif has pacman; then
    pm="pacman"
elif has apt-get; then
    pm="apt"
elif has dnf; then
    pm="dnf"
elif has zypper; then
    pm="zypper"
fi

mpv_native=false
if has mpv || { [ "$platform" = "macos" ] && [ -d "/Applications/mpv.app" ]; }; then mpv_native=true; fi
mpv_flatpak=false
if [ "$platform" = "linux" ] && has flatpak && flatpak info io.mpv.Mpv >/dev/null 2>&1; then mpv_flatpak=true; fi
mpv_found=false
if [ "$mpv_native" = true ] || [ "$mpv_flatpak" = true ]; then mpv_found=true; fi
xdg_dir="${XDG_CONFIG_HOME:-$HOME/.config}/mpv"
flat_dir="$HOME/.var/app/io.mpv.Mpv/config/mpv"

if [ -n "${MPV_HOME:-}" ]; then
    start_dir="$MPV_HOME"
elif [ "$mpv_native" = false ] && [ "$mpv_flatpak" = true ]; then
    start_dir="$flat_dir"
else
    start_dir="$xdg_dir"
fi

esc=$(printf "\033")
tab=$(printf "\t")
del=$(printf "\177")
bs=$(printf "\010")
ctrl_u=$(printf "\025")
ufw_profile=/etc/ufw/applications.d/tachytome
sums_name=.tachytome.sums
state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/tachytome"
[ "$platform" = "macos" ] && state_dir="$HOME/Library/Application Support/tachytome"

user_bin="$HOME/.local/bin/tachytome"
system_bin=/usr/local/bin/tachytome
unit="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/tachytome.service"
desktop="${XDG_CONFIG_HOME:-$HOME/.config}/autostart/tachytome.desktop"
agent="$HOME/Library/LaunchAgents/tachytome.plist"
sel_daemon=user
if [ -e "$system_bin" ]; then
    sel_daemon=system
elif [ ! -e "$user_bin" ] && has tachytome; then
    sel_daemon=found
fi
sel_autostart=off
if has_autostart; then sel_autostart=on; fi

interactive=false
if ( : </dev/tty ) 2>/dev/null; then interactive=true; fi

conf_sels() {
    u=on
    if [ "$(conf_get update_check yes)" = "no" ]; then u=off; fi
    printf "%s|%s|%s|%s" "$(conf_get version latest)" "$(conf_get language auto)" "$(conf_get selected_menu default)" "$u"
}

use_dir() {
    before=$(conf_sels)
    mpv_dir="$1"
    target="$mpv_dir/scripts/tachytome"
    user_conf="$mpv_dir/script-opts/tachytome/user.conf"
    pack="$mpv_dir/script-opts/tachytome/packs/tachytome"
    if [ "$before" = "$sel_version|$sel_language|$sel_menu|$sel_updates" ]; then
        sel_version=$(conf_get version latest)
        sel_language=$(conf_get language auto)
        sel_menu=$(conf_get selected_menu default)
        sel_updates=on
        if [ "$(conf_get update_check yes)" = "no" ]; then sel_updates=off; fi
    fi
    if [ -e "$pack" ]; then
        sel_presets="installed"
    elif [ "$sel_presets" = "installed" ]; then
        sel_presets="on"
    fi

    was_server=${found_server:-github.com}
    found_url=""
    found_server=""
    found_raw=""
    found_relative=off
    scripts_dir="$mpv_dir/scripts"
    [ -d "$scripts_dir" ] || scripts_dir="$mpv_dir"
    parent=""
    sub_path=""
    parent_remote=""
    is_submodule=false
    tracked=false
    if [ -d "$scripts_dir" ]; then
        phys=$(cd "$scripts_dir" && pwd -P)
        [ "$scripts_dir" = "$mpv_dir" ] && phys="$phys/scripts"
        parent=$(find_parent "$(cd "$scripts_dir" && pwd -P)")
    fi
    if [ -n "$parent" ]; then
        if [ "$phys" = "$parent" ]; then sub_path="tachytome"; else sub_path="${phys#"$parent"/}/tachytome"; fi
        [ -f "$target/.git" ] && is_submodule=true
        if git_ok; then
            parent_remote=$(git -C "$parent" remote get-url origin 2>/dev/null || true)
            if [ "$is_submodule" = false ] && [ -n "$(git -C "$parent" ls-files -- "$sub_path" 2>/dev/null | head -n 1)" ]; then tracked=true; fi
            if [ "$is_submodule" = true ]; then find_submodule_url; fi
        fi
    fi
    if [ "$sel_server" = "$was_server" ]; then sel_server=${found_server:-github.com}; fi
    sel_relative=on
    if [ -n "$found_raw" ] && [ "$found_relative" = "off" ] && [ "$(host_of "$found_url")" = "$(host_of "$parent_remote")" ]; then sel_relative=off; fi

    note=""
    find_changed
    if [ -e "$target" ]; then
        note="Already installed at $target, installing replaces it"
        if [ "$unsure" = true ]; then note="$note, with any files you changed or added in it"; fi
        if [ "$changed" = true ]; then note="Already installed at $target, it has local changes, installing backs it up first"; fi
        if [ "$is_submodule" = true ]; then note="Already a submodule of $(pretty "$parent"), installing switches it to the picked version"; fi
    fi

    sel_method=clone
    if [ "$is_submodule" = true ]; then sel_method=submodule; fi
    if ! git_will; then sel_method=archive; fi
    if [ "$interactive" = false ] && ! git_ok; then sel_method=archive; fi
}

language_items="auto     system language
en       English
sr       Српски
sr-Latn  Srpski (latinica)
ru       Русский"
clip_items="wl-clipboard  Wayland
xclip         X11
off           skip"

sel_version=latest
sel_language=auto
sel_menu=default
sel_updates=on
sel_presets=on
packs=""

has_git=false
git_ok && has_git=true
has_trash=false
{ has gio || has trash-put || has trash; } && has_trash=true

dep_init mpv "$mpv_found"
dep_init ffmpeg "$(has ffmpeg && echo true || echo false)"
dep_init ytdlp "$(has yt-dlp && echo true || echo false)"
dep_init git "$has_git"
base_rows="updates language menu presets packs mpv ffmpeg ytdlp git"

if [ "$platform" = "linux" ]; then
    dep_init trash "$has_trash"
    if has wl-copy || has xclip; then
        sel_clip="found"
    elif [ -z "$pm" ]; then
        sel_clip="none"
    elif [ -n "${WAYLAND_DISPLAY:-}" ] || [ "${XDG_SESSION_TYPE:-}" = "wayland" ]; then
        sel_clip="wl-clipboard"
    else
        sel_clip="xclip"
    fi
    base_rows="$base_rows trash clip"
fi
sel_clip="${sel_clip:-found}"

user_conf=""
found_server=""
sel_server=github.com
use_dir "$start_dir"
if [ -e "$target" ] && [ "$interactive" = false ]; then
    say "Tachytome is already installed at $target, use Update from the Tachytome menu"
    exit 0
fi

url=""

say "Fetching versions..."
load_versions

if [ "$interactive" = true ]; then
    screen
else
    for id in mpv ffmpeg ytdlp git trash; do
        eval "state=\${dep_$id:-}"
        [ "$state" = "on" ] && eval "dep_$id=off"
    done
    case "$sel_clip" in
        wl-clipboard|xclip) sel_clip="off" ;;
    esac
fi

install_packages

resolve_ref
mkdir -p "$mpv_dir/scripts"
if [ "$sel_method" != "archive" ] && ! git_ok; then
    [ "$sel_method" = "submodule" ] && die "git is needed to add the submodule"
    warn "git isn't available, installing the archive"
    sel_method=archive
    url=$(server_url)
fi
stage=""
if [ "$is_submodule" = false ]; then
    stage=$(mktemp -d "${target%/*}/.tachytome.XXXXXX")
    trap 'rollback' EXIT
    trap 'exit 130' INT TERM
fi
case "$sel_method" in
    clone)
        install_git "$stage/new"
        swap_in ;;
    submodule)
        if [ "$is_submodule" = true ]; then
            update_submodule
        else
            set_aside
            add_submodule
            drop_old
        fi ;;
    *)
        say "Installing without git, Update will download releases from $(host_of "$url")"
        install_archive "$stage/new"
        swap_in ;;
esac
if [ -n "$stage" ]; then
    rm -rf "$stage"
    stage=""
    trap - EXIT
fi

if install_daemon; then
    if [ "$sel_daemon" != "off" ] && [ "$sel_autostart" = "on" ]; then add_autostart; else remove_autostart; fi
fi

if [ "$sel_presets" = "on" ] && [ -d "$target/packs/tachytome" ]; then
    mkdir -p "${pack%/*}"
    cp -R "$target/packs/tachytome" "$pack" && say "Installed the presets at $pack" || warn "Failed to copy the presets to $pack"
fi

printf "%s\n" "$packs" | while IFS= read -r line; do
    [ -z "$line" ] || install_pack "$line"
done

conf_set language "$sel_language" auto
conf_set selected_menu "$sel_menu" default
conf_set version "$sel_version" latest
if [ "$sel_updates" = "on" ]; then conf_set update_check yes no; else conf_set update_check no no; fi

if ! has mpv && [ ! -d "/Applications/mpv.app" ] && [ "$mpv_found" = false ]; then warn "mpv not found, install it from https://mpv.io/installation"; fi
has ffmpeg || warn "Tachytome needs FFmpeg, install it before rendering"
has yt-dlp || say "Rendering videos from sites like YouTube needs yt-dlp"
if [ "$platform" = "linux" ]; then
    { has gio || has trash-put || has trash; } || warn "Trash Source needs gio or trash-cli"
    { has wl-copy || has xclip; } || warn "Copying screenshots needs wl-clipboard or xclip"
fi

say ""
say "Tachytome is installed at $target"
say "Restart mpv and press t to open the Tachytome menu"
