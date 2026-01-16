#!/usr/bin/env sh
set -eu

# ------------------------------------------------------------
# build_flash.sh - ATmega328P (Arduino UNO) / ATmega32U4 (LEONARDO) bare-metal build+flash
#
# Advanced logging + better visibility (no silent "hangs")
#
# Requirements:
# - avr-gcc, avr-objcopy, avr-size
# - avrdude ("the Dude")
#
# Usage:
#   ./build_flash.sh --uno
#   ./build_flash.sh --leonardo
#   ./build_flash.sh --board uno
#   ./build_flash.sh --board leonardo
#   ./build_flash.sh --uno -p /dev/cu.usbmodemXXXX
#   ./build_flash.sh --board leonardo -p /dev/cu.usbmodemXXXX
#
# Notes:
# - Supports both Arduino UNO (ATmega328P) and LEONARDO (ATmega32U4)
# - Programmer and baud rate vary by board
# ------------------------------------------------------------

F_CPU="16000000UL"

# Board defaults (can be overridden by args)
BOARD="${BOARD:-}"   # allowed: uno | leonardo

MCU=""
PROGRAMMER=""
BAUD=""
CDEFS=""  # preprocessor defines for C (e.g., -D BOARD_UNO)

CC="avr-gcc"
OBJCOPY="avr-objcopy"
SIZE="avr-size"
DUDE="avrdude"   # change if your binary name is different

# Sources (now split into modules)
SOURCES="main.c core/Helpers.c core/Timer.c core/Scheduler.c"
INCLUDE_DIRS="-I."
OUT_ELF="main.elf"
OUT_HEX="main.hex"

# Artifacts to clean after successful flash
CLEAN_ARTIFACTS="$OUT_ELF $OUT_HEX"

# -----------------------------
# Logging
# -----------------------------
LOG_LEVEL="${LOG_LEVEL:-info}"
LOG_FILE="${LOG_FILE:-./build_flash.log}"
# Overwrite log on each run (keep only last build)
: > "$LOG_FILE"
AVRDUDE_VERBOSE="${AVRDUDE_VERBOSE:-0}"
AVRDUDE_TIMEOUT="${AVRDUDE_TIMEOUT:-30}"

# ANSI styles (bold + colors)
BOLD="\033[1m"
RESET="\033[0m"
RED="\033[31m"
YELLOW="\033[33m"
GREEN="\033[32m"

# level ordering
_level_num() {
  case "$1" in
    debug) echo 10 ;;
    info)  echo 20 ;;
    warn)  echo 30 ;;
    error) echo 40 ;;
    *)     echo 20 ;;
  esac
}

_now() {
  # ISO-like timestamp
  date "+%Y-%m-%d %H:%M:%S"
}

_log() {
  lvl="$1"; shift
  msg="$*"

  want=$(_level_num "$LOG_LEVEL")
  have=$(_level_num "$lvl")
  [ "$have" -lt "$want" ] && return 0

  case "$lvl" in
    error) color="$RED"; tag="ERROR" ;;
    warn)  color="$YELLOW"; tag="WARN"  ;;
    info)  color="$BOLD"; tag="INFO"   ;;
    debug) color="$BOLD"; tag="DEBUG"  ;;
    *)     color="$BOLD"; tag="$lvl"   ;;
  esac

  line="[$(_now)] [$tag] $msg"

  # Console (colored + bold)
  printf "%b%s%b\n" "$BOLD$color" "$line" "$RESET" >&2

  # File (plain text, bold markers removed)
  printf "%s\n" "$line" >> "$LOG_FILE" 2>/dev/null || true
}

log_debug() { _log debug "$@"; }
log_info()  { _log info  "$@"; }
log_warn()  { _log warn  "$@"; }
log_error() { _log error "$@"; }

die() {
  log_error "$*"
  log_error "Exiting with failure. See log file: $LOG_FILE"
  exit 1
}

have() { command -v "$1" >/dev/null 2>&1; }

# Run a command with logging (shows what is being executed, captures output)
run() {
  log_info "RUN: $*"
  # Capture stdout+stderr to log, and also show live on console
  # Use a subshell so pipefail isn't required.
  ( "$@" ) 2>&1 | tee -a "$LOG_FILE"
  rc=${PIPESTATUS:-}${PIPESTATUS:+ignored}
  # POSIX sh doesn't have PIPESTATUS; use tee exit code behavior:
  # if command fails, tee still exits 0, so we detect failure by rerunning? Not good.
  # Instead, avoid pipe when strict detection matters. We'll provide run_strict for that.
  return 0
}

# Strict runner: preserves exit code without relying on bash features
run_strict() {
  log_info "RUN: $*"
  tmp_out="${TMPDIR:-/tmp}/build_flash.$$.out"
  : > "$tmp_out"
  if "$@" >"$tmp_out" 2>&1; then
    cat "$tmp_out" | tee -a "$LOG_FILE"
    rm -f "$tmp_out"
    return 0
  else
    rc=$?
    cat "$tmp_out" | tee -a "$LOG_FILE"
    rm -f "$tmp_out"
    log_error "Command failed (exit $rc): $*"
    return "$rc"
  fi
}

# Best-effort timeout wrapper
# - On GNU systems: uses `timeout`
# - On macOS with coreutils: uses `gtimeout`
# - Otherwise: runs normally but logs a warning
with_timeout() {
  seconds="$1"; shift
  if have timeout; then
    run_strict timeout "$seconds" "$@"
  elif have gtimeout; then
    run_strict gtimeout "$seconds" "$@"
  else
    log_warn "No timeout tool found (timeout/gtimeout). Running without timeout: $*"
    run_strict "$@"
  fi
}

leonardo_touch_reset() {
  # Best-effort Caterina bootloader trigger: open port at 1200 bps then close.
  # This may cause the device to re-enumerate on a different /dev/cu.* path.
  p="$1"
  log_info "Leonardo touch reset (1200 bps) on $p (best-effort)"

  if have stty; then
    # stty needs a tty device; suppress errors.
    stty -f "$p" 1200 2>/dev/null || stty -F "$p" 1200 2>/dev/null || true
  fi

  # Give macOS/Linux time to detach/attach
  sleep 1

  # Try to find the newest matching port (common behavior on 32u4)
  newest="$(ls -t /dev/cu.usbmodem* /dev/cu.usbserial* 2>/dev/null | head -n 1 || true)"
  if [ -n "${newest:-}" ] && [ -e "$newest" ]; then
    log_info "After touch reset, using port: $newest"
    echo "$newest"
  else
    log_warn "After touch reset, could not auto-detect new port. Keeping: $p"
    echo "$p"
  fi
}

cleanup() {
  code="$?"
  if [ "$code" -ne 0 ]; then
    log_error "Script failed with exit code $code"
    log_error "Log file: $LOG_FILE"
  else
    printf "%b[%s] Script finished successfully%b\n" "$BOLD$GREEN" "SUCCESS" "$RESET" >&2
    log_info "Log file: $LOG_FILE"
  fi
}
trap cleanup EXIT
trap 'die "Interrupted (SIGINT)"' INT
trap 'die "Terminated (SIGTERM)"' TERM

print_help() {
  cat >&2 <<'EOF'
Usage:
  ./build_flash.sh [--uno|--leonardo|--board <uno|leonardo>] [-p|--port <serial-port>]

Examples:
  ./build_flash.sh --uno
  ./build_flash.sh --leonardo
  ./build_flash.sh --board uno
  ./build_flash.sh --board leonardo -p /dev/cu.usbmodem1101

Environment:
  BOARD=uno|leonardo              (optional)
  LOG_LEVEL=debug|info|warn|error
  LOG_FILE=path/to/log
  AVRDUDE_VERBOSE=1
  AVRDUDE_TIMEOUT=30
EOF
}

PORT_ARG=""

parse_args() {
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --help|-h)
        print_help
        exit 0
        ;;
      --uno)
        BOARD="uno"
        shift
        ;;
      --leonardo)
        BOARD="leonardo"
        shift
        ;;
      --board)
        [ -n "${2:-}" ] || die "--board requires a value: uno|leonardo"
        BOARD="$2"
        shift 2
        ;;
      -p|--port)
        [ -n "${2:-}" ] || die "$1 requires a serial port path"
        PORT_ARG="$2"
        shift 2
        ;;
      *)
        # Backward-compatible: if a single positional arg is given, treat it as port
        if [ -z "$PORT_ARG" ] && [ -e "$1" ]; then
          PORT_ARG="$1"
          shift
        else
          die "Unknown argument: $1 (try --help)"
        fi
        ;;
    esac
  done
}

log_info "Starting build_flash.sh"
log_info "Working directory: $(pwd)"
log_info "Log file: $LOG_FILE"

parse_args "$@"

if [ -z "${BOARD:-}" ]; then
  die "No board selected. Use --uno, --leonardo, or set BOARD=uno|leonardo"
fi

case "$BOARD" in
  uno)
    MCU="atmega328p"
    PROGRAMMER="arduino"
    BAUD="115200"
    CDEFS="-D BOARD_UNO"
    ;;
  leonardo)
    MCU="atmega32u4"
    PROGRAMMER="avr109"
    BAUD="57600"
    CDEFS="-D BOARD_LEONARDO"
    ;;
  *)
    die "Invalid BOARD: $BOARD (allowed: uno|leonardo)"
    ;;
esac

log_info "Board selected: $BOARD"
log_info "MCU=$MCU PROGRAMMER=$PROGRAMMER BAUD=$BAUD CDEFS=$CDEFS"

# Apply board-specific compiler flags
CFLAGS="-mmcu=$MCU -DF_CPU=$F_CPU $CDEFS $INCLUDE_DIRS -Os -std=c11 -Wall -Wextra -ffunction-sections -fdata-sections"
LDFLAGS="-Wl,--gc-sections"

# -----------------------------
# List candidate serial ports (Linux + macOS patterns)
# -----------------------------
list_ports() {
  for p in \
    /dev/ttyACM* \
    /dev/ttyUSB* \
    /dev/cu.usbmodem* \
    /dev/cu.usbserial* \
    /dev/tty.usbmodem* \
    /dev/tty.usbserial*
  do
    [ -e "$p" ] && printf "%s\n" "$p"
  done | awk '!seen[$0]++'
}

# Ask user to pick a port from a numbered list
choose_port_interactive() {
  ports="$(list_ports || true)"

  if [ -z "${ports:-}" ]; then
    log_error "No typical USB serial ports were found."
    log_error "Tips:"
    log_error "  - Linux: check /dev/ttyACM* or /dev/ttyUSB*"
    log_error "  - macOS: check /dev/cu.usbmodem* or /dev/cu.usbserial*"
    log_error "You can pass the port manually, e.g.:"
    log_error "  ./build_flash.sh --uno -p /dev/cu.usbmodem1101"
    exit 1
  fi

  log_info "Detected serial ports:"
  i=1
  printf "%s\n" "$ports" | while IFS= read -r p; do
    echo "  [$i] $p" >&2
    i=$((i + 1))
  done

  echo "" >&2
  echo "Select a port number and press Enter (or type 'q' to quit):" >&2
  printf "> " >&2
  IFS= read -r choice || true

  if [ "${choice:-}" = "q" ] || [ "${choice:-}" = "Q" ]; then
    die "User quit"
  fi

  case "${choice:-}" in
    ''|*[!0-9]*)
      die "Invalid selection: '${choice:-}'"
      ;;
  esac

  selected="$(printf "%s\n" "$ports" | awk -v n="$choice" 'NR==n{print; exit}')"
  [ -n "${selected:-}" ] || die "Selection out of range: $choice"

  echo "$selected"
}

# -----------------------------
# Checks
# -----------------------------
log_info "Checking required tools..."
for t in "$CC" "$OBJCOPY" "$SIZE" "$DUDE"; do
  if have "$t"; then
    log_info "Found tool: $t ($(command -v "$t"))"
  else
    die "Missing tool: $t"
  fi
done

for f in $SOURCES; do
  [ -f "$f" ] || die "Source file not found: $f"
done

if [ ! -d "core" ]; then
  log_warn "Directory './core' not found. If you modularized the code, create ./core and add Core.h / *.c there."
fi

if [ ! -d "avr" ]; then
  log_warn "Directory './avr' not found. If you moved MCU headers into ./avr/, create it and add the headers there."
fi

# -----------------------------
# Choose port
# -----------------------------
PORT="$PORT_ARG"
if [ -z "$PORT" ]; then
  log_info "No port provided. Entering interactive selection..."
  PORT="$(choose_port_interactive)"
else
  log_info "Using provided port: $PORT"
fi

[ -e "$PORT" ] || die "Serial port does not exist: $PORT"
log_info "Selected port: $PORT"

# Helpful diagnostics (non-fatal)
log_info "Serial port details (best effort):"
if have ls; then
  run_strict ls -l "$PORT" || true
fi

# -----------------------------
# Build
# -----------------------------
log_info "Cleaning outputs..."
rm -f "$OUT_ELF" "$OUT_HEX"

log_info "Compiling: $SOURCES -> $OUT_ELF"
# shellcheck disable=SC2086
run_strict "$CC" $CFLAGS $LDFLAGS -o "$OUT_ELF" $SOURCES || die "Compilation failed"

log_info "Generating HEX: $OUT_ELF -> $OUT_HEX"
run_strict "$OBJCOPY" -O ihex -R .eeprom "$OUT_ELF" "$OUT_HEX" || die "objcopy failed"

log_info "Binary size:"
run_strict "$SIZE" --mcu="$MCU" -C "$OUT_ELF" || true

# -----------------------------
# Flash
# -----------------------------
log_info "Flashing via avrdude..."

if [ "$BOARD" = "leonardo" ]; then
  PORT="$(leonardo_touch_reset "$PORT")"
fi

log_info "BOARD=$BOARD MCU=$MCU PROGRAMMER=$PROGRAMMER BAUD=$BAUD PORT=$PORT"

AVRDUDE_FLAGS="-p $MCU -c $PROGRAMMER -P $PORT -b $BAUD -D -U flash:w:$OUT_HEX:i"
if [ "$AVRDUDE_VERBOSE" = "1" ]; then
  AVRDUDE_FLAGS="-v $AVRDUDE_FLAGS"
  log_info "AVRDUDE_VERBOSE enabled (-v)"
fi

# Use timeout if available to prevent "forever" hangs
# Note: some macOS installs may not have timeout/gtimeout.
# If not available, the script will still run avrdude normally.
log_info "Starting avrdude (timeout=${AVRDUDE_TIMEOUT}s best-effort)..."
# shellcheck disable=SC2086
with_timeout "$AVRDUDE_TIMEOUT" "$DUDE" $AVRDUDE_FLAGS || die "avrdude failed or timed out"

log_info "Done"

# -----------------------------
# Post-flash cleanup (success only)
# -----------------------------
log_info "Cleaning build artifacts after successful flash"
rm -f $CLEAN_ARTIFACTS || true
