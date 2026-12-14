#!/bin/bash
# How much developer junk is on your Mac? — free, read-only check from DevOwl.
# It only MEASURES. Nothing is deleted or changed.
#
#   curl -fsSL <url>/devjunk.sh | bash
#
# Works with the stock macOS bash 3.2.

H="$HOME"
total=0

size_kb() { # allocated KB of a path, 0 if missing
  [ -e "$1" ] || { echo 0; return; }
  du -sk "$1" 2>/dev/null | awk '{s+=$1} END {print s+0}'
}

human() { # KiB -> decimal units, matching Finder
  awk -v k="$1" 'BEGIN { b = k * 1024;
    if (b >= 1e9) printf "%.1f GB", b/1e9;
    else if (b >= 1e6) printf "%.0f MB", b/1e6;
    else printf "%.0f KB", b/1e3 }'
}

row() { # label, KB
  [ "$2" -gt 0 ] || return 0
  printf "  %-28s %10s\n" "$1" "$(human "$2")"
  total=$((total + $2))
}

echo
echo "🦉 Developer junk on this Mac (read-only scan)"
echo

row "Xcode DerivedData"       "$(size_kb "$H/Library/Developer/Xcode/DerivedData")"
row "Xcode device support"    "$(( $(size_kb "$H/Library/Developer/Xcode/iOS DeviceSupport") + $(size_kb "$H/Library/Developer/Xcode/watchOS DeviceSupport") ))"
row "Xcode Archives"          "$(size_kb "$H/Library/Developer/Xcode/Archives")"
row "Simulator caches"        "$(size_kb "$H/Library/Developer/CoreSimulator/Caches")"
row "npm cache"               "$(size_kb "$H/.npm/_cacache")"
row "Yarn cache"              "$(size_kb "$H/Library/Caches/Yarn")"
row "Bun cache"               "$(size_kb "$H/.bun/install/cache")"
row "pip cache"               "$(size_kb "$H/Library/Caches/pip")"
row "uv cache"                "$(size_kb "$H/.cache/uv")"
row "Homebrew downloads"      "$(size_kb "$H/Library/Caches/Homebrew")"
row "CocoaPods cache"         "$(size_kb "$H/Library/Caches/CocoaPods")"
row "Gradle caches"           "$(size_kb "$H/.gradle/caches")"

# node_modules in projects untouched for 30+ days (skips Library and hidden folders)
nm=0
while IFS= read -r dir; do
  [ -f "$(dirname "$dir")/package.json" ] || continue
  nm=$((nm + $(size_kb "$dir")))
done < <(find "$H" -maxdepth 6 \( -path "$H/Library" -o -name '.*' \) -prune -o \
           -type d -name node_modules -mtime +30 -print -prune 2>/dev/null)
row "Stale node_modules (30d+)" "$nm"

if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
  dk=$(docker system df --format '{{.Type}}|{{.Reclaimable}}' 2>/dev/null | grep -v -i volume | awk -F'|' '
    { split($2, a, " "); v=a[1]; n=v+0;
      if (v ~ /TB$/) n*=1e9; else if (v ~ /GB$/) n*=1e6; else if (v ~ /MB$/) n*=1e3; else if (v ~ /kB$/) n*=1; else n/=1e3;
      s+=n } END { printf "%d", s*1000/1024 }')
  row "Docker (unused, no volumes)" "${dk:-0}"
fi

echo "  ----------------------------------------"
printf "  %-28s %10s\n" "Total" "$(human "$total")"
free_kb=$(df -k "$H" | awk 'NR==2 {print $4}')
printf "  %-28s %10s\n" "Free space" "$(human "$free_kb")"
echo
echo "Nothing was deleted. DevOwl cleans this safely from your menu bar."
echo
