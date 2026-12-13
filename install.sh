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
        curl -fsSL "https://api.github.com/repos/$repo/tags?per_page=100" 2>/dev/null | sed -n 's/.*"name": *"\([^"]*\)".*/\1/p' | sorted_tags
    fi
}

latest_release() {
    has curl || return 0
    curl -fsSL "https://api.github.com/repos/$repo/releases/latest" 2>/dev/null | sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p' | head -n 1
}

install_git() {
    say "Cloning Tachytome $ref_name into $target..."
    if [ "$ref_kind" = "tag" ]; then
        git clone -q --no-checkout "$url.git" "$target"
        git -C "$target" -c advice.detachedHead=false checkout -q "$ref_name"
    else
        git clone -q -b "$ref_name" "$url.git" "$target"
    fi
}

install_archive() {
    has curl || die "curl is needed to download Tachytome"
    has tar  || die "tar is needed to extract Tachytome"
    ref="refs/heads/$ref_name"
    [ "$ref_kind" = "tag" ] && ref="refs/tags/$ref_name"
    say "Downloading Tachytome $ref_name into $target..."
    tmp=$(mktemp -d)
    if ! curl -fsSL -o "$tmp/tachytome.tar.gz" "$url/archive/$ref.tar.gz"; then
        rm -rf "$tmp"
        die "Failed to download $url/archive/$ref.tar.gz"
    fi
    mkdir -p "$target"
    tar -xzf "$tmp/tachytome.tar.gz" --strip-components=1 -C "$target"
    rm -rf "$tmp"
}

install_pack() {
    pack_url="$1"
    rest="${pack_url#*://}"
    [ "$rest" = "$pack_url" ] && rest=$(printf "%s" "$pack_url" | sed 's/^[^@]*@//; s/:/\//')
    rest="${rest%/}"
    rest="${rest%.git}"
    host="${rest%%/*}"
    host="${host##*@}"
    host="${host%%:*}"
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
    api="https://$host/api/v1/repos/$path"
    [ "$host" = "github.com" ] && api="https://api.github.com/repos/$path"
    ref=$(curl -fsSL "$api/releases/latest" 2>/dev/null | sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p' | head -n 1)
    [ -n "$ref" ] || ref=$(curl -fsSL "$api" 2>/dev/null | sed -n 's/.*"default_branch": *"\([^"]*\)".*/\1/p' | head -n 1)
    if [ -z "$ref" ]; then
        warn "Failed to find a release or branch of $pack_url"
        return 0
    fi
    tmp=$(mktemp -d)
    if curl -fsSL -o "$tmp/pack.tar.gz" "https://$host/$path/archive/$ref.tar.gz"; then
        mkdir -p "$dest"
        tar -xzf "$tmp/pack.tar.gz" --strip-components=1 -C "$dest"
        printf '{"url":"%s","ref":"%s"}' "$pack_url" "$ref" > "$dest/.tachytome.json"
        say "Installed $name"
    else
        warn "Failed to download $pack_url"
    fi
    rm -rf "$tmp"
}

conf_get() {
    v=$(sed -n "s/^$1=//p" "$user_conf" 2>/dev/null | tail -n 1)
    printf "%s" "${v:-$2}"
}

conf_set() {
    [ "$2" = "$(conf_get "$1" "$3")" ] && return 0
    mkdir -p "${user_conf%/*}"
    if [ -f "$user_conf" ]; then
        grep -v "^$1=" "$user_conf" > "$user_conf.tmp" || true
        mv "$user_conf.tmp" "$user_conf"
    fi
    if [ -s "$user_conf" ] && [ -n "$(tail -c 1 "$user_conf")" ]; then printf "\n" >> "$user_conf"; fi
    printf "%s=%s\n" "$1" "$2" >> "$user_conf" && say "Set $1=$2 in $user_conf" || warn "Failed to write $user_conf"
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
        en) printf "English" ;;
        sr) printf "Srpski" ;;
        ru) printf "Русский" ;;
        *)  printf "%s" "$1" ;;
    esac
}

row_label() {
    case "$1" in
        version)  printf "Version" ;;
        updates)  printf "Updates" ;;
        language) printf "Language" ;;
        menu)     printf "Menu" ;;
        presets)  printf "Presets" ;;
        packs)    printf "Packs" ;;
        ffmpeg)   printf "FFmpeg" ;;
        ytdlp)    printf "yt-dlp" ;;
        trash)    printf "Trash" ;;
        clip)     printf "Clipboard" ;;
        *)        printf "%s" "$1" ;;
    esac
}

pack_names() {
    printf "%s\n" "$packs" | sed 's/\/*$//; s/\.git$//; s/.*[\/:]//' | paste -sd "," - | sed 's/,/, /g'
}

row_value() {
    case "$1" in
        version)
            if [ "$sel_version" = "latest" ] && [ -n "$latest_tag" ]; then printf "latest (%s)" "$latest_tag"; else printf "%s" "$sel_version"; fi ;;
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
            printf "\033[H\033[2J%s\n\n" "$1"
            i=1
            printf "%s\n" "$2" | while IFS= read -r line; do
                if [ "$i" -eq "$at" ]; then printf "\033[7m> %s\033[0m\n" "$line"; else printf "  %s\n" "$line"; fi
                i=$((i + 1))
            done
            printf "\nUp/Down move  Enter pick  Esc back\n"
        } >/dev/tty
        read_key
        case "$key" in
            up)    if [ "$at" -gt 1 ]; then at=$((at - 1)); fi ;;
            down)  if [ "$at" -lt "$count" ]; then at=$((at + 1)); fi ;;
            enter) picked=$(printf "%s\n" "$2" | sed -n "${at}p" | cut -d " " -f 1); return 0 ;;
            back|q) return 1 ;;
        esac
    done
}

ask_line() {
    stty "$tty_mode" </dev/tty
    printf "\033[?25h\n%s" "$1" >/dev/tty
    read -r line </dev/tty || line=""
    stty -icanon -echo min 1 time 0 </dev/tty
    printf "\033[?25l" >/dev/tty
}

row_at() {
    set -- $rows
    eval "row=\${$cur}"
    rows_count=$#
}

change() {
    case "$row" in
        version)  if pick "Version" "$version_items" "$sel_version"; then sel_version=$picked; fi ;;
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
            esac ;;
    esac
}

draw() {
    hint="Up/Down move  Enter change"
    if [ "$row" = "packs" ] && [ -n "$packs" ]; then hint="Up/Down move  Enter add  d clear"; fi
    hint="$hint  i install"
    if [ -e "$target" ]; then hint="$hint  u uninstall"; fi
    hint="$hint  q quit"
    {
        printf "\033[H\033[2JTachytome installer\n\n"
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
    } >/dev/tty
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

uninstall() {
    pick "Uninstall Tachytome?" "keep    Keep your config
remove  Remove your config too, ${user_conf%/*} and $state_dir
cancel  Cancel" keep || return 0
    [ "$picked" = "cancel" ] && return 0
    stty "$tty_mode" </dev/tty
    printf "\033[?25h\033[H\033[2J" >/dev/tty
    rm -rf "$target"
    say "Removed $target"
    if [ "$picked" = "remove" ]; then
        rm -rf "${user_conf%/*}" "$state_dir"
        say "Removed ${user_conf%/*} and $state_dir"
    fi
    exit 0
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

mpv_found=false
if has mpv || { [ "$platform" = "macos" ] && [ -d "/Applications/mpv.app" ]; }; then mpv_found=true; fi

if [ -n "${MPV_HOME:-}" ]; then
    mpv_dir="$MPV_HOME"
elif [ "$platform" = "linux" ] && [ "$mpv_found" = false ] && has flatpak && flatpak info io.mpv.Mpv >/dev/null 2>&1; then
    mpv_dir="$HOME/.var/app/io.mpv.Mpv/config/mpv"
    mpv_found=true
else
    mpv_dir="${XDG_CONFIG_HOME:-$HOME/.config}/mpv"
fi

target="$mpv_dir/scripts/tachytome"
user_conf="$mpv_dir/script-opts/tachytome/user.conf"
pack="$mpv_dir/script-opts/tachytome/packs/tachytome"
esc=$(printf "\033")
state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/tachytome"
[ "$platform" = "macos" ] && state_dir="$HOME/Library/Application Support/tachytome"

interactive=false
if ( : </dev/tty ) 2>/dev/null; then interactive=true; fi

note=""
changed=false
if [ -e "$target" ]; then
    if [ -e "$target/.git" ]; then
        changed=true
        if git_ok && git -C "$target" status --porcelain >/dev/null 2>&1; then
            files=$(git -C "$target" status --porcelain | wc -l)
            commits=$(git -C "$target" rev-list --count HEAD --not --remotes --tags 2>/dev/null || echo 1)
            [ "$files" -eq 0 ] && [ "$commits" -eq 0 ] && changed=false
        fi
    fi
    if [ "$interactive" = false ]; then
        say "Tachytome is already installed at $target, use Update from the Tachytome menu"
        exit 0
    fi
    note="Already installed at $target, installing replaces it"
    [ "$changed" = true ] && note="Already installed at $target, it has local changes, installing backs it up first"
fi

say "Fetching versions..."
tags=$(fetch_tags)
latest_tag=$(latest_release)
[ -n "$latest_tag" ] || latest_tag=$(printf "%s\n" "$tags" | sed -n 1p)
version_items="latest  ${latest_tag:-no release yet}
master  branch, unreleased changes"
[ -z "$tags" ] || version_items="$version_items
$tags"
language_items="auto  system language
en    English
sr    Srpski
ru    Русский"
clip_items="wl-clipboard  Wayland
xclip         X11
off           skip"

sel_version=$(conf_get version latest)
sel_language=$(conf_get language auto)
sel_menu=$(conf_get selected_menu default)
sel_updates="on"
[ "$(conf_get update_check yes)" = "no" ] && sel_updates="off"
sel_presets="on"
[ -e "$pack" ] && sel_presets="installed"
packs=""

has_git=false
git_ok && has_git=true
has_trash=false
{ has gio || has trash-put || has trash; } && has_trash=true

dep_init mpv "$mpv_found"
dep_init ffmpeg "$(has ffmpeg && echo true || echo false)"
dep_init ytdlp "$(has yt-dlp && echo true || echo false)"
dep_init git "$has_git"
rows="version updates language menu presets packs mpv ffmpeg ytdlp git"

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
    rows="$rows trash clip"
fi
sel_clip="${sel_clip:-found}"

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

if [ -e "$target" ]; then
    if [ "$changed" = true ]; then
        backup="$mpv_dir/tachytome-backup-$(date +%Y%m%d%H%M%S)"
        mv "$target" "$backup"
        say "Moved the current install to $backup"
    else
        rm -rf "$target"
        say "Removed the current install"
    fi
fi

install_packages

resolve_ref
mkdir -p "$mpv_dir/scripts"
if git_ok; then
    install_git
else
    say "Installing without git, Update will download releases from GitHub"
    install_archive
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
