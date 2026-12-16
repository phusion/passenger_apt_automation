#!/bin/bash
# Usage: download-nginx-distro-tarball.sh <DISTRO> <OUTPUT>
# Downloads the Nginx source tarball.

set -e
ROOTDIR=`dirname "$0"`
ROOTDIR=`cd "$ROOTDIR/../.." && pwd`
source "$ROOTDIR/internal/lib/library.sh"

require_args_exact 2 "$@"

distro="$1"

if grep -q "$distro" /usr/share/distro-info/ubuntu.csv; then
    prefix="deb-src http://ports.ubuntu.com/ubuntu-ports/ jammy"
    suffixes=(" main restricted" "-updates main restricted" " universe" "-updates universe" " multiverse" "-updates multiverse" "-backports main restricted universe multiverse" "-security main restricted" "-security universe" "-security multiverse")
elif grep -q "$distro" /usr/share/distro-info/debian.csv; then
    prefix="deb-src http://deb.debian.org/debian"
    suffixes=(" bullseye main" "-security bullseye-security main" " bullseye-updates main")
else
    echo "ERROR: $distro not found in /usr/share/distro-info/{debian,ubuntu}.csv" >&2
    exit 1
fi
pushd "$(mktemp -d -p /work)"
mkdir -p "/work/lists/partial"
chown -R "$USER" "/work/lists"
printf "${prefix}%s\n" "${suffixes[@]}" > "/work/sources.list"
# Ignore the build container's own repositories (sources.list.d): this script
# only needs the ones listed above, and fetching unrelated indexes makes it
# fail whenever one of those mirrors is mid-sync.
apt -o "Dir::Etc::sourcelist=/work/sources.list" -o "Dir::Etc::sourceparts=-" -o "Dir::State::Lists=/work/lists" -o "Dir::Cache=/work/cache" -o "APT::Default-Release=n=$distro" update
apt -o "Dir::Etc::sourcelist=/work/sources.list" -o "Dir::Etc::sourceparts=-" -o "Dir::State::Lists=/work/lists" -o "Dir::Cache=/work/cache" -o "APT::Default-Release=n=$distro" source --download-only nginx
# The resulting tarball is used as the orig tarball of our nginx source
# package, whose debian/patches are applied again whenever it's unpacked. So
# it must contain the unpatched sources. Since dpkg 1.21.1ubuntu2.7
# (CVE-2026-91094), dpkg-source ignores any .pc state in the orig tarball, so
# patches that were already applied fail to apply a second time.
dpkg-source -x --skip-patches nginx_*.dsc
awk -i inplace -v RS='' -v ORS='\n\n' '$0 !~ /^Files: debian\/modules\/http-lua/' nginx-*/debian/copyright
tar -czf "$2" ./nginx-*
