#!/bin/bash
set -u
HERE=$(dirname "$(readlink -f "$0")")
NEW=$HERE/../bios/bc250-p3.00-ftpm-meimeiv3-cu-20261231-v2.rom
read -ra PROG <<< "${PROGRAMMER:-internal:laptop=this_is_not_a_laptop}"
FR=(flashrom -p "${PROG[@]}")
MODE=${1:-}
usage() { echo "usage: sudo $0 check | flash | restore BACKUP.rom"; exit 1; }
case "$MODE" in check|flash|restore) ;; *) usage ;; esac
[ "$EUID" = 0 ] || [ -n "${PROGRAMMER:-}" ] || { echo "run with sudo"; exit 1; }
command -v flashrom >/dev/null && command -v python3 >/dev/null || { echo "install flashrom and python3"; exit 1; }
if [ -z "${PROGRAMMER:-}" ]; then
  if grep -qE '\[(integrity|confidentiality)\]' /sys/kernel/security/lockdown 2>/dev/null; then echo "Linux lockdown is active; turn off Secure Boot in the BIOS and boot the regular kernel to flash"; exit 1; fi
  if pgrep -x flashrom >/dev/null; then echo "flashrom is already running; wait for it to finish and try again"; exit 1; fi
  grep -qx 'AMD BC-250' /sys/class/dmi/id/board_name || { echo "this board does not identify itself as AMD BC-250"; exit 1; }
fi
exec 9<"$NEW"
flock -n 9 || { echo "another copy of this script is running"; exit 1; }
(cd "$HERE/../bios" && sha256sum -c --quiet SHA256SUMS) || { echo "the BIOS file is corrupted"; exit 1; }
DIR=${OUTPUT_DIR:-$PWD}
CURRENT=$DIR/bios-backup-$(date +%F-%H%M%S).rom
fail() {
  echo
  echo "FAILED: $1"
  [ -n "${WRITING:-}" ] && echo "DO NOT POWER OFF AND DO NOT RESTART. Run: sudo \"$0\" restore \"$CURRENT\""
  exit 1
}
quiet() {
  local out
  out=$("$@" 2>&1) && return
  printf '%s\n' "$out"
  return 1
}
find_chip() {
  local out names name match=()
  out=$("${FR[@]}" 2>&1)
  names=$(sed -n 's/^Found .* flash chip "\([^"]*\)" (16384 kB.*/\1/p' <<< "$out" | sort -u)
  while read -r name; do
    case "/$name/" in
      /W25Q128.V/|*/MX25L12835F/*) match+=("$name") ;;
    esac
  done <<< "$names"
  if [ "${#match[@]}" != 1 ]; then
    grep -vE '^(Error accessing|/dev/mem mmap failed|Could not map flash chip)' <<< "$out"
    fail "no supported BIOS chip found (Winbond W25Q128.V or Macronix MX25L12835F). Nothing was written"
  fi
  FR+=(-c "${match[0]}")
  echo "BIOS chip: ${match[0]}"
}
read_to() {
  local try
  for try in 1 2 3; do
    quiet "${FR[@]}" -r "$1" && return
    rm -f "$1"
    [ "$try" = 3 ] || { echo "read failed, trying again"; sleep 3; }
  done
  return 1
}
read_chip() {
  find_chip
  read_to "$CURRENT" && read_to "$CURRENT.2" || { rm -f "$CURRENT" "$CURRENT.2"; fail "reading the chip. Nothing was written"; }
  cmp -s "$CURRENT" "$CURRENT.2" || fail "two reads of the chip gave different results"
  rm -f "$CURRENT.2"
  sync
  echo "backup of the current BIOS: $CURRENT"
}
write_chip() {
  WRITING=1
  for r in trustlet directory modules startup; do
    echo "writing $r"
    "${FR[@]}" -l "$HERE/regions.txt" -i "$r" -N -w "$1" || fail "writing $r"
    "${FR[@]}" -l "$HERE/regions.txt" -i "$r" -v "$1" || fail "verifying $r"
  done
  read_to "$CURRENT.after" || fail "final read"
  python3 -I "$HERE/image.py" compare "$CURRENT.after" "$1" || fail "the chip does not match the image"
  rm -f "$CURRENT.after"
  echo "OK. Shut down completely and power on again."
}
case "$MODE" in
  check)
    read_chip
    python3 -I "$HERE/image.py" merge "$CURRENT" "$NEW" "$NEW" "$CURRENT.new" || exit 1
    rm -f "$CURRENT.new"
    echo "Compatible. Nothing was written." ;;
  flash)
    read_chip
    python3 -I "$HERE/image.py" merge "$CURRENT" "$NEW" "$NEW" "$CURRENT.new" || exit 1
    echo "Save the backup $CURRENT on another device before you continue."
    read -r -p "Type FLASH to continue: " r
    [ "$r" = FLASH ] || { rm -f "$CURRENT.new"; echo "cancelled"; exit 1; }
    write_chip "$CURRENT.new"
    rm -f "$CURRENT.new" ;;
  restore)
    BACKUP=${2:-}
    [ -f "$BACKUP" ] || usage
    read_chip
    python3 -I "$HERE/image.py" merge "$CURRENT" "$BACKUP" "$NEW" "$CURRENT.restore" || exit 1
    write_chip "$CURRENT.restore"
    rm -f "$CURRENT.restore" ;;
esac
