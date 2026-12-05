# zig-font-ttf-liberation's test (recipe.yaml), with conda-forge's
# fontconfig and font-ttf-dejavu (DejaVu is what conda-forge's stock
# 60-latin.conf prefers): a config like r-zig's fonts.conf scans
# $PREFIX/fonts (DejaVu and fonts/liberation) and includes the stock
# conf.d rules, AFTER the alias file in the first case. The alias file
# must win there, and DejaVu must win without it (so the test fails when
# the aliases do nothing).
set -euo pipefail
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fonts=$PREFIX/fonts/liberation
aliases=$PREFIX/etc/fonts/conf.avail/30-zig-liberation-aliases.conf

write_conf() { # <file> <include alias file: yes|no>
  {
    echo '<?xml version="1.0"?>'
    echo '<!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">'
    echo '<fontconfig>'
    echo "  <dir>$PREFIX/fonts</dir>"
    echo "  <cachedir>$work/cache</cachedir>"
    # before conf.d: of two <prefer> lists for one family, the first
    # processed comes first (30- before 60-latin.conf)
    [ "$2" = yes ] && echo "  <include>$aliases</include>"
    echo "  <include ignore_missing=\"no\">$PREFIX/etc/fonts/conf.d</include>"
    echo '</fontconfig>'
  } > "$1"
}

fail=0
check() { # <what> <got> <want>
  if [ "$2" = "$3" ]; then echo "ok   $1: $2"; else echo "FAIL $1: got '$2', want '$3'"; fail=1; fi
}
family() { fc-match -f '%{family[0]}' "$1"; }

write_conf "$work/with.conf" yes
write_conf "$work/without.conf" no

export FONTCONFIG_FILE=$work/with.conf
check "Liberation faces" "$(fc-list : file | grep -c '/fonts/liberation/Liberation')" 12
check "DejaVu present (control)" "$(fc-list : family | grep -c '^DejaVu Sans$' || true)" 1
for f in sans-serif sans serif monospace mono; do
  case $f in
    sans-serif|sans) want="Liberation Sans" ;;
    serif) want="Liberation Serif" ;;
    *) want="Liberation Mono" ;;
  esac
  check "with aliases: $f" "$(family "$f")" "$want"
done
check "with aliases: sans bold italic" "$(fc-match -f '%{file}' 'sans:bold:italic')" "$fonts/LiberationSans-BoldItalic.ttf"
err=$(fc-match sans 2>&1 >/dev/null || true)
check "with aliases: no fontconfig messages" "$err" ""

export FONTCONFIG_FILE=$work/without.conf
check "without aliases: sans-serif (stock rules)" "$(family sans-serif)" "DejaVu Sans"
check "without aliases: monospace (stock rules)" "$(family monospace)" "DejaVu Sans Mono"
check "without aliases: Liberation Serif by name" "$(family 'Liberation Serif')" "Liberation Serif"

[ "$fail" -eq 0 ] && echo OK
exit "$fail"
