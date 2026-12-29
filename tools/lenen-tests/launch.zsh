#!/bin/zsh
set -eu
code=@GAME@
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/Applications/Wine Stable.app/Contents/Resources/wine/bin"
resources="$(cd "$(dirname "$0")/../Resources" && pwd -P)"
data="$HOME/Library/Application Support/Boss Rush HD/LenEn/$code"
testmode=0
if [[ "$#" = 2 && "$1" = "--window-test" ]]; then
    data="$2"
    testmode=1
fi
mkdir -p "$data"
data="$(cd "$data" && pwd -P)"
tmp="$(cd "$TMPDIR" && pwd -P)"
export WINEPREFIX="$data/wine" WINEDEBUG=-all MVK_CONFIG_LOG_LEVEL=0 WINEDLLOVERRIDES='mscoree,mshtml='
cd "$data"
if [[ ! -d game ]]; then
    localcopy="$(mktemp -d "$data/game.XXXXXXXX")"
    /usr/bin/ditto "$resources/game" "$localcopy"
    mv "$localcopy" game
fi
cd game
mkdir -p save_dat
if (( testmode )); then
    export WINEDEBUG=-all,trace+d3d9 WINEDLLOVERRIDES='mscoree,mshtml,winecoreaudio.drv='
    set -- ../window.exe "$code.exe"
else
    set -- "$code.exe"
fi
exec /usr/bin/sandbox-exec -D USER_HOME="$HOME" -D DATA_ROOT="$data" -D RESOURCES="$resources" \
    -D PREFERENCES="$HOME/Library/Preferences" -D TEMP_ROOT="$tmp" -D WINE_SERVER="/private/tmp/.wine-$(id -u)" \
    -f "$resources/game.sb" "$(command -v wine)" "$@"
