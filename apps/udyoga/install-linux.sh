#!/usr/bin/env bash
# Installs or updates Udyoga for the current user on x86_64 Linux (Arch, Omarchy, Ubuntu, Debian, Fedora):
#   curl -fsSL https://raw.githubusercontent.com/sudharamachandranrajeev/udyoga-career-manager/main/install-linux.sh | bash
#
# What it does:
#   1. Installs the runtime libraries with your package manager (asks for sudo).
#   2. Downloads the newest release's Linux tarball and checks it against the
#      release's SHA256SUMS.txt.
#   3. Runs that release's install.sh (app goes to ~/.local, with a menu entry).
#
# Run it again to update. Your data is never touched.
# Options: --no-deps (skip step 1), --uninstall (remove the app; your data stays).
set -euo pipefail

repo=sudharamachandranrajeev/udyoga-career-manager
name=Udyoga
say() { printf '\033[1m==>\033[0m %s\n' "$*"; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

deps=1 uninstall=0
for arg in "$@"; do
  case $arg in
    --no-deps) deps=0 ;;
    --uninstall) uninstall=1 ;;
    *) die "unknown option $arg (use --no-deps or --uninstall)" ;;
  esac
done

[[ $(uname -m) == x86_64 ]] || die "only x86_64 builds are published"
for tool in curl tar sha256sum; do
  command -v "$tool" >/dev/null || die "$tool is needed; install it and run this again"
done

sudo=; ((EUID == 0)) || sudo=sudo
pattern='-linux-x64'
if command -v pacman >/dev/null; then pattern='-linux-x64'; fi

if ((deps && !uninstall)); then
  if command -v pacman >/dev/null; then
    say "Installing the libraries $name needs (pacman)"
    $sudo pacman -S --needed --noconfirm gtk3 libsecret webkit2gtk-4.1 gnome-keyring
  elif command -v apt-get >/dev/null; then
    say "Installing the libraries $name needs (apt)"
    $sudo apt-get update -qq
    $sudo apt-get install -y libgtk-3-0t64 libsecret-1-0 libwebkit2gtk-4.1-0 gnome-keyring ||
      $sudo apt-get install -y libgtk-3-0 libsecret-1-0 libwebkit2gtk-4.1-0 gnome-keyring
  elif command -v dnf >/dev/null; then
    say "Installing the libraries $name needs (dnf)"
    $sudo dnf install -y gtk3 libsecret webkit2gtk4.1 gnome-keyring
  else
    say "Unknown package manager: install GTK 3, libsecret, WebKitGTK 4.1 and a keyring yourself"
  fi
fi

say "Finding the newest $name"
api=$(curl -fsSL "https://api.github.com/repos/$repo/releases?per_page=20")
tarball=$(grep -o "https://[^\"]*/releases/download/v[^\"]*${pattern}\.tar\.gz" <<<"$api" | head -n1)
[[ -n $tarball ]] || die "no Linux download found on the releases page"
file=${tarball##*/}

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
say "Downloading $file"
curl -fL --progress-bar -o "$tmp/$file" "$tarball"
curl -fsSL -o "$tmp/SHA256SUMS.txt" "${tarball%/*}/SHA256SUMS.txt"
(cd "$tmp" && grep " \*\?$file\$" SHA256SUMS.txt | sha256sum -c --quiet -) ||
  die "the download is damaged (checksum does not match); run this again"
tar -xzf "$tmp/$file" -C "$tmp"
src=$(find "$tmp" -mindepth 1 -maxdepth 1 -type d | head -n1)
[[ -f $src/install.sh ]] || die "the download has no install.sh"

if ((uninstall)); then
  bash "$src/install.sh" --uninstall
else
  say "Installing"
  bash "$src/install.sh"
  say "Done. Open $name from your app menu (on Omarchy: Super + Space, then type its name)."
fi
