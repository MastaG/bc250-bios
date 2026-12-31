#!/bin/bash
set -u
HERE=$(dirname "$(readlink -f "$0")")
NEW=$HERE/../bios/bc250-p3.00-ftpm-meimeiv3-cu-20261231-v2.rom
read -ra PROG <<< "${PROGRAMMER:-internal:laptop=this_is_not_a_laptop}"
FR=(flashrom -p "${PROG[@]}" -c W25Q128.V)
MODE=${1:-}
usage() { echo "usage: sudo $0 check | flash | restore BACKUP.rom"; exit 1; }
case "$MODE" in check|flash|restore) ;; *) usage ;; esac
[ "$EUID" = 0 ] || [ -n "${PROGRAMMER:-}" ] || { echo "run with sudo"; exit 1; }
command -v flashrom >/dev/null && command -v python3 >/dev/null || { echo "install flashrom and python3"; exit 1; }
if [ -z "${PROGRAMMER:-}" ]; then
  if grep -qE '\[(integrity|confidentiality)\]' /sys/kernel/security/lockdown 2>/dev/null; then echo "Linux lockdown is active; turn off Secure Boot in the BIOS and boot the regular kernel to flash"; exit 1; fi
  grep -qx 'AMD BC-250' /sys/class/dmi/id/board_name || { echo "this board does not identify itself as AMD BC-250"; exit 1; }
fi
(cd "$HERE/../bios" && sha256sum -c --quiet SHA256SUMS) || { echo "the BIOS file is corrupted"; exit 1; }
DIR=${OUTPUT_DIR:-$PWD}
CURRENT=$DIR/bios-backup-$(date +%F-%H%M%S).rom
fail() {
  echo
  echo "FAILED: $1"
  [ -n "${WRITING:-}" ] && echo "DO NOT POWER OFF AND DO NOT RESTART. Run: sudo \"$0\" restore \"$CURRENT\""
  exit 1
}
read_chip() {
  "${FR[@]}" -r "$CURRENT" >/dev/null && "${FR[@]}" -r "$CURRENT.2" >/dev/null || fail "reading the chip"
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
  "${FR[@]}" -r "$CURRENT.after" >/dev/null || fail "final read"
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
