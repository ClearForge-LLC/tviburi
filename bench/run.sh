#!/usr/bin/env bash
# run.sh — the Nucleo bench kit's one command (TVI-WO-1313): runs model/bench-checks.tsv's rows on a NUCLEO-H753ZI through
# probe-rs, from rows.tsv beside it, and prints one result line per row in bench-checks.tsv's result format.
#
#   ./run.sh ROW...                       the rows named, e.g. ./run.sh B1 (asks before a power cycle or a RESET press;
#                                         a scope row says where to probe, waits for the scope, and asks what it showed)
#   ./run.sh --group 1 [--unattended] [--allow-erase]
#                                         every row of the group, in rows.tsv's order. --unattended: no question is asked;
#                                         a row that needs a hand (a power cycle, RESET) or runs out of envelope is skipped
#                                         and listed. In every mode F2/F3 (they erase bank 2 sector 7) run only with
#                                         --allow-erase, and an out-of-envelope row (F1, P4, R12) is asked y/n first and
#                                         stops the run unless a power cycle is confirmed after it. Exit 0 only if every row
#                                         that ran confirms and the run was not stopped.
#   ./run.sh --list                       the rows, their groups and ELFs
#
# Needs bash, coreutils (sha256sum, date, sleep, stty, od) and probe-rs 0.32 (checked against its v0.32.0 source and its
# --help: `download`, `write` and `reset` attach and leave the core halted, `read` attaches, which halts the core, reads,
# then resumes it). No tty is assumed: a question reads one line from stdin, and no answer (end of input) is no answer,
# never a guess.
# Environment: PROBE_RS (the binary, default probe-rs), PROBE_RS_CHIP (default STM32H753ZITx), BENCH_ELF (the ELFs, default
# ./elf beside this script), BENCH_RESULTS (the results file's directory, default beside this script), BENCH_TTY (the
# ST-LINK's virtual COM port, USART3, default /dev/ttyACM0: a step that listens to it or echoes through it sets it to
# 115200 8N1 raw). probe-rs's own variables pass through (PROBE_RS_PROBE to pick a probe, PROBE_RS_CONNECT_UNDER_RESET=true
# for a board whose firmware stops the debug connection).
#
# Each step: the ELF's sha256 checked against rows.tsv (a mismatch is refused); `probe-rs download --verify`; the marker, the
# capture words and the step's other RAM words zeroed by `probe-rs write`; `probe-rs reset`; then the step's RESET press, if
# any. Before a power cycle there is no reset: the core stays halted, the words are zeroed and RCC_RSR's flags cleared, so the
# marker and PORRSTF read after it can only come from that power-on; the settle time; a scope row's questions (y/n); the marker read first, then the step's addresses. A
# step whose ELF, actions, settle time, reads and questions equal an earlier step's in the same run reuses that step's
# read-back: one run serves two rows (R1 and B6, R2 and B7), as the work order asks. A run whose marker is not
# 0xAF7E0002 never reached its end, and is unclear. Verdict: unclear if a step's requirement fails or both its confirms and
# its refutes hold; else refutes if any step's refutes holds; confirms if every step's confirms holds; unclear otherwise.
set -uo pipefail

dir=$(cd "$(dirname "$0")" && pwd)
ROWS=$dir/rows.tsv
ELF_DIR=${BENCH_ELF:-$dir/elf}
PROBE=${PROBE_RS:-probe-rs}
# A user install (cargo, or probe-rs's installer) puts it in ~/.local/bin, which a non-interactive shell may not have on PATH.
command -v "$PROBE" >/dev/null 2>&1 || { [ -z "${PROBE_RS:-}" ] && [ -x "$HOME/.local/bin/probe-rs" ] && PROBE=$HOME/.local/bin/probe-rs; }
CHIP=${PROBE_RS_CHIP:-STM32H753ZITx}
DATE=$(date -u +%F)
RESULTS=${BENCH_RESULTS:-$dir}/results-$DATE.tsv
CLEAR_FROM=0x20000100 # STAGE, MARK, C0..C7 and the fault handler's five words (bench/fw/bench.rs)
CLEAR_WORDS=15

say() { printf '%s\n' "$*"; printf '# %s\n' "$*" >>"$RESULTS"; }
die() { printf 'run.sh: %s\n' "$*" >&2; exit 2; }

[ -f "$ROWS" ] || die "no rows.tsv beside run.sh ($ROWS)"
mode=; target=; group=; unattended=0; allow_erase=0
while [ $# -gt 0 ]; do
  case $1 in
    --list) [ "$mode" = row ] && die "--list with a row id"; mode=list ;;
    --group) [ "$mode" = row ] && die "--group with a row id"; mode=group; group=${2:-}; shift ;;
    --unattended) unattended=1 ;;
    --allow-erase) allow_erase=1 ;;
    -h|--help) sed -n '2,/^set -uo/p' "$0" | sed '$d'; exit 0 ;;
    -*) die "unknown option $1" ;;
    *) [ "$mode" = list ] || [ "$mode" = group ] && die "a row id with --list or --group"; mode=row; target="$target${target:+ }$1" ;;
  esac
  shift
done
[ -n "$mode" ] || die "usage: run.sh ROW | --group N [--unattended] [--allow-erase] | --list"

# rows.tsv's lines, comments dropped, as arrays of fields.
declare -a L_ID L_STEP L_GROUP L_ELF L_SHA L_BEFORE L_SETTLE L_CLEAR L_READS L_REQ L_CONF L_REF L_TWIN L_PROBE L_ASK L_WHY
n=0
while IFS=$'\t' read -r -a f; do
  [ ${#f[@]} -gt 0 ] || continue
  case ${f[0]} in \#*) continue ;; esac
  [ ${#f[@]} -eq 16 ] || die "rows.tsv: a line with ${#f[@]} fields, not 16: ${f[0]} ${f[1]:-}"
  L_ID[n]=${f[0]}; L_STEP[n]=${f[1]}; L_GROUP[n]=${f[2]}; L_ELF[n]=${f[3]}; L_SHA[n]=${f[4]}; L_BEFORE[n]=${f[5]}
  L_SETTLE[n]=${f[6]}; L_CLEAR[n]=${f[7]}; L_READS[n]=${f[8]}; L_REQ[n]=${f[9]}; L_CONF[n]=${f[10]}; L_REF[n]=${f[11]}
  L_TWIN[n]=${f[12]}; L_PROBE[n]=${f[13]}; L_ASK[n]=${f[14]}; L_WHY[n]=${f[15]}
  n=$((n + 1))
done <"$ROWS"

ids() { # the row ids in order, once each (of group $1, or all)
  local i seen=" "
  for ((i = 0; i < n; i++)); do
    [ -z "${1:-}" ] || [ "${L_GROUP[i]}" = "$1" ] || continue
    case $seen in *" ${L_ID[i]} "*) ;; *) seen="$seen${L_ID[i]} "; printf '%s\n' "${L_ID[i]}" ;; esac
  done
}
steps() { local i; for ((i = 0; i < n; i++)); do [ "${L_ID[i]}" = "$1" ] && printf '%s\n' "$i"; done; }

if [ "$mode" = list ]; then
  for ((i = 0; i < n; i++)); do printf '%s\tstep %s\tgroup %s\t%s\t%s\n' "${L_ID[i]}" "${L_STEP[i]}" "${L_GROUP[i]}" "${L_ELF[i]}" "${L_BEFORE[i]}"; done
  exit 0
fi

# --- probe-rs -------------------------------------------------------------------------------------------------------------
# probe CMD ARGS...: `probe-rs CMD --chip CHIP ARGS...`, the order verified on the bench machine; its stderr kept in $tmp/err.
probe() { local c=$1; shift; "$PROBE" "$c" --chip "$CHIP" "$@" </dev/null 2>"$tmp/err"; }
err() { tail -n 1 "$tmp/err" 2>/dev/null | tr -d '\r'; }
read_word() { # read_word ADDRESS: prints 0xXXXXXXXX, or nothing on a failure. probe-rs 0.32's default output is its hex
  # table, "<address>: <word>" (read.rs write_hex_table); a bare "<word>" line is taken too. The word is the line's last field.
  local out w
  out=$(probe read b32 "$1" 1) || return 1
  w=$(printf '%s\n' "$out" | tr -d '\r' | grep -E '^([0-9a-fA-F]{8}: )?[0-9a-fA-F]{8} *$' | tail -n 1)
  w=${w%% }; w=${w##* }
  [ ${#w} -eq 8 ] || return 1
  printf '0x%s\n' "${w^^}"
}
zero_words() { # zero_words: the marker, STAGE and C0..C7, then each address given
  local zeros a
  zeros=$(printf '0 %.0s' $(seq "$CLEAR_WORDS"))
  probe write b32 "$CLEAR_FROM" $zeros >/dev/null || return 1
  for a in "$@"; do probe write b32 "$a" 0 >/dev/null || return 1; done
}
RCC_RSR=0x580244D0
before_power() { # before_power WORDS...: before a power cycle, with the core halted (probe-rs write leaves it so): the words
  # zeroed and RCC_RSR's flags cleared (RMVF set, then reset: RM0433 Rev 9 p450-451), so PORRSTF and the marker read after it
  # are this power-on's. A power cycle that did not happen leaves the marker 0 (unclear), never an earlier boot's proof.
  zero_words "$@" && probe write b32 "$RCC_RSR" 0x00010000 >/dev/null && probe write b32 "$RCC_RSR" 0 >/dev/null
}

# answers QUESTIONS: each NAME=text of a ';;'-separated list asked; y is 1, n is 0, into V and the read-back; 1 on no answer
answers() {
  local q name tries
  local IFS=$'\n'
  for q in $(printf '%s\n' "$1" | sed 's/;;/\n/g'); do
    name=${q%%=*}
    for tries in 1 2 3; do
      ask ">>> ${q#*=}" || { step_note="no answer to $name (end of input)"; return 1; }
      case ${answer,,} in
        y|yes) V[$name]=0x00000001; answer=y; break ;;
        n|no) V[$name]=0x00000000; answer=n; break ;;
        skip) step_note="$name skipped"; return 1 ;;
        *) echo "  (answer y, n or skip)"; [ $tries = 3 ] && { step_note="no y/n answer to $name"; return 1; } ;;
      esac
    done
    step_readback="$step_readback${step_readback:+ }$name=$answer"
  done
  return 0
}

# --- the VCP (USART3 through the ST-LINK) --------------------------------------------------------------------------------
TTY=${BENCH_TTY:-/dev/ttyACM0}
serial_pid=; serial_sent=1
serial_start() { # 115200 8N1 raw, what is buffered drained, then everything the board sends captured to $tmp/rx
  serial_err=
  [ -r "$TTY" ] && [ -w "$TTY" ] || { serial_err="$TTY not readable and writable by $(id -un)"; return 1; }
  stty -F "$TTY" 115200 cs8 -cstopb -parenb raw -echo 2>"$tmp/err" || { serial_err="stty: $(err)"; return 1; }
  timeout 0.5 cat "$TTY" >/dev/null 2>&1
  : >"$tmp/rx"; : >"$tmp/tx"; serial_sent=1
  cat "$TTY" >"$tmp/rx" 2>/dev/null &
  serial_pid=$!
}
serial_send() { # 20 lines, 0.3 s apart, from 1 s after the reset: what the echo rows send; a failed write sends no more
  local k
  sleep 1
  for k in $(seq 20); do
    printf 'TVI1313-%02d-ABCDEFGHIJKLMNOP\n' "$k" >"$TTY" 2>/dev/null || { serial_sent=0; return; }
    printf 'TVI1313-%02d-ABCDEFGHIJKLMNOP\n' "$k" >>"$tmp/tx"
    sleep 0.3
  done
}
serial_stop() {
  [ -n "$serial_pid" ] || return 0
  sleep 0.5; kill "$serial_pid" 2>/dev/null; wait "$serial_pid" 2>/dev/null; serial_pid=
}
serial_values() { # RX (bytes received), TX (bytes sent), ECHO (y if what came back is what was sent), RXHEX (the first 8)
  local rx tx hex
  rx=$(wc -c <"$tmp/rx"); tx=$(wc -c <"$tmp/tx")
  V[RX]=$(printf '0x%08X' "$rx"); V[TX]=$(printf '0x%08X' "$tx")
  hex=$(head -c 8 "$tmp/rx" | od -An -tx1 | tr -d ' \n')
  step_readback="$step_readback${step_readback:+ }RX=$rx TX=$tx RXHEX=${hex:-none}"
  [ "$serial_sent" = 1 ] || step_readback="$step_readback SEND=failed"
  if [ "$tx" -gt 0 ] && [ "$serial_sent" = 1 ]; then
    if cmp -s "$tmp/rx" "$tmp/tx"; then V[ECHO]=0x00000001; step_readback="$step_readback ECHO=y"; else V[ECHO]=0x00000000; step_readback="$step_readback ECHO=n"; fi
  fi
}

ask() { # ask PROMPT: one line from stdin into $answer; 1 on end of input
  printf '%s ' "$1"
  answer=
  IFS= read -r answer || return 1
  return 0
}

# --- terms ----------------------------------------------------------------------------------------------------------------
declare -A V DONE_RUN DONE_ID
CUR_ID=
term() { # term SPEC: NAME[&MASK](=|!=)VALUE against V
  local t=$1 name mask op want val
  [[ $t =~ ^([A-Z0-9_]+)(\&([0-9A-Fa-f]+))?(!?=)([0-9A-Fa-f]+)$ ]] || { echo "run.sh: rows.tsv: bad term '$t'" >&2; return 1; }
  name=${BASH_REMATCH[1]}; mask=${BASH_REMATCH[3]:-FFFFFFFF}; op=${BASH_REMATCH[4]}; want=${BASH_REMATCH[5]}
  val=${V[$name]:-}
  [[ $val =~ ^0x[0-9A-F]{8}$ ]] || return 1 # no value read: the term does not hold either way
  if [ "$op" = "=" ]; then (( (val & 0x$mask) == (0x$want & 0x$mask) )); else (( (val & 0x$mask) != (0x$want & 0x$mask) )); fi
}
holds() { # holds SPEC: any alternative (|) whose terms (,) all hold; "-" never holds. Sets $which to the alternative.
  local alt t ok
  which=
  [ "$1" = - ] && return 1
  IFS='|' read -r -a alts <<<"$1"
  for alt in "${alts[@]}"; do
    ok=1
    IFS=',' read -r -a ts <<<"$alt"
    for t in "${ts[@]}"; do term "$t" || { ok=0; break; }; done
    [ $ok = 1 ] && { which=$alt; return 0; }
  done
  return 1
}

# --- one step ---------------------------------------------------------------------------------------------------------------
# run_step INDEX: sets step_readback, step_state (confirms | refutes | neither | unclear), step_note.
run_step() {
  local i=$1 elf sha act a nv name addr v
  step_readback=; step_state=unclear; step_note=
  V=()
  local key="${L_ELF[i]}|${L_BEFORE[i]}|${L_SETTLE[i]}|${L_CLEAR[i]}|${L_READS[i]}|${L_ASK[i]}|${L_PROBE[i]}"
  # Only another row's run is reused, and never a step with a hand in it: each power cycle or RESET press is its own run
  # (P1's ten power-ons share every column but their step).
  local hand=0; case ",${L_BEFORE[i]}," in *,power,*|*,button,*) hand=1 ;; esac
  if [ -n "${DONE_RUN[$key]:-}" ] && [ "${DONE_ID[$key]}" != "$CUR_ID" ] && [ $hand = 0 ]; then
    # the same procedure ran earlier in this invocation: its read-back, judged by this row's terms
    step_readback=${DONE_RUN[$key]}
    for nv in $step_readback; do v=${nv#*=}; case $v in y) v=0x00000001 ;; n) v=0x00000000 ;; esac; V[${nv%%=*}]=$v; done
    step_note="(the run of ${DONE_ID[$key]}) "
    judge "$i"
    return
  fi
  elf=$ELF_DIR/${L_ELF[i]}
  [ -f "$elf" ] || { step_note="no ELF $elf"; return; }
  sha=$(sha256sum "$elf" | cut -d' ' -f1)
  [ "$sha" = "${L_SHA[i]}" ] || { step_note="REFUSED: ${L_ELF[i]} sha256 $sha, rows.tsv wants ${L_SHA[i]}"; return; }
  IFS=',' read -r -a acts <<<"${L_BEFORE[i]}"
  for act in "${acts[@]}"; do
    case $act in
      flash)
        echo "  flashing ${L_ELF[i]} (sha256 ${sha:0:16}...)"
        probe download --verify "$elf" >/dev/null || { step_note="probe-rs download failed: $(err)"; return; }
        a=${L_CLEAR[i]}; [ "$a" = - ] && a=
        # A power cycle next: no reset first. The firmware's first run is that power-on, with the flags cleared before it.
        case ",${L_BEFORE[i]}," in
          *,flash,power,*) before_power ${a//,/ } || { step_note="probe-rs write (zeroing the marker, clearing RCC_RSR) failed: $(err)"; return; }; continue ;;
        esac
        zero_words ${a//,/ } || { step_note="probe-rs write (zeroing the marker) failed: $(err)"; return; }
        if [ "${L_PROBE[i]}" != - ]; then
          # the core is halted (probe-rs write): the last firmware's SCK has stopped, so a trigger armed now is this run's
          echo "  SCOPE: ${L_PROBE[i]}"
          ask ">>> Set the scope as above, then press Enter to reset the board (or type 'skip'):" \
            || { step_note="no answer to the scope question (end of input)"; return; }
          [ "${answer,,}" = skip ] && { step_note="scope step skipped"; return; }
        fi
        case ",${L_BEFORE[i]}," in *,listen,*|*,echo,*) serial_start || { step_note="no serial port: $serial_err"; return; } ;; esac
        probe reset >/dev/null || { serial_stop; step_note="probe-rs reset failed: $(err)"; return; }
        case ",${L_BEFORE[i]}," in *,echo,*) serial_send ;; esac
        ;;
      power)
        # a power-on with no flash before it: the marker zeroed and the reset flags cleared first, so a run that did not power-on
        # reads as unfinished (with flash, the flash branch did both)
        case ",${L_BEFORE[i]}," in *,flash,*) ;; *) before_power || { step_note="probe-rs write (zeroing the marker, clearing RCC_RSR) failed: $(err)"; return; } ;; esac
        ask ">>> POWER CYCLE: unplug the Nucleo's USB cable, wait 5 s, plug it back in, then press Enter (or type 'skip'):" \
          || { step_note="no answer to the power-cycle question (end of input)"; return; }
        [ "${answer,,}" = skip ] && { step_note="power cycle skipped"; return; }
        sleep 2
        ;;
      button)
        ask ">>> Press RESET (the black button, B2) once, then press Enter (or type 'skip'):" \
          || { step_note="no answer to the RESET question (end of input)"; return; }
        [ "${answer,,}" = skip ] && { step_note="RESET press skipped"; return; }
        ;;
      listen|echo) ;; # with flash, above
      *) step_note="rows.tsv: unknown action '$act'"; return ;;
    esac
  done
  sleep "${L_SETTLE[i]}"
  case ",${L_BEFORE[i]}," in *,listen,*|*,echo,*) serial_stop; serial_values ;; esac
  if [ "${L_ASK[i]}" != - ]; then answers "${L_ASK[i]}" || return; fi
  for nv in ${L_READS[i]//,/ }; do
    name=${nv%%=*}; addr=${nv#*=}
    v=$(read_word "$addr") || { v=unread; step_note="probe-rs read $addr failed: $(err)"; }
    V[$name]=$v
    step_readback="$step_readback${step_readback:+ }$name=$v"
  done
  DONE_RUN[$key]=$step_readback; DONE_ID[$key]=$CUR_ID
  step_note=${step_note:+$step_note; }
  judge "$i"
}

judge() { # judge STEP: the step's verdict from V
  local i=$1
  if ! holds "${L_REQ[i]}"; then
    step_note="${step_note}requirement not met (${L_REQ[i]})"
    [ "${V[MARK]:-}" = 0xAF7E00EE ] && step_note="$step_note: a wait ran out at STAGE ${V[STAGE]:-?}"
    [ "${V[MARK]:-}" = 0x00000000 ] && step_note="$step_note: the firmware never reached its end"
    return
  fi
  local c=0 r=0 cw rw
  holds "${L_CONF[i]}" && { c=1; cw=$which; }
  holds "${L_REF[i]}" && { r=1; rw=$which; }
  if [ $c = 1 ] && [ $r = 1 ]; then step_state=unclear; step_note="${step_note}both confirms ($cw) and refutes ($rw) hold"
  elif [ $r = 1 ]; then step_state=refutes; step_note="${step_note}by $rw"
  elif [ $c = 1 ]; then step_state=confirms; step_note="${step_note}by $cw"
  else step_state=neither; step_note="${step_note}neither confirms nor refutes holds"
  fi
}

# --- one row ----------------------------------------------------------------------------------------------------------------
board=
row_verdict=
run_row() {
  local id=$1 i readback= shas= verdict=confirms notes= any_ref=0 all_conf=1 bad=0
  CUR_ID=$id
  local idx=($(steps "$id"))
  [ ${#idx[@]} -gt 0 ] || die "no row $id in rows.tsv"
  echo "=== $id: ${L_WHY[${idx[0]}]}"
  case $id in
    F2|F3) say "WARNING: $id erases bank 2 sector 7 (0x081E0000-0x081FFFFF) and programs one flash word there." ;;
    F1) say "WARNING: F1 runs the chip OUT OF ENVELOPE: 0 flash wait states at a 200 MHz AXI clock. It may fault or hang; if probe-rs then cannot attach, power-cycle the board." ;;
    P4) say "WARNING: P4 runs the chip OUT OF ENVELOPE: 400 MHz at voltage Scale 3 for 10 s. It may fault or reset; power-cycle the board after it." ;;
    R12) say "WARNING: R12 runs the chip OUT OF ENVELOPE: APB1 at 200 MHz at voltage Scale 3 for 10 s, echoing on the VCP. Power-cycle the board after it." ;;
    P5|P6) say "WARNING: $id writes PWR_CR3 = 0x03, an invalid supply configuration (LDO and bypass at once). Power-cycle the board after it; if probe-rs then cannot attach, flash the next ELF with PROBE_RS_CONNECT_UNDER_RESET=true." ;;
  esac
  for i in "${idx[@]}"; do
    [ ${#idx[@]} -gt 1 ] && echo "--- $id step ${L_STEP[i]} (${L_BEFORE[i]})"
    run_step "$i"
    echo "  step ${L_STEP[i]}: $step_state: $step_note"
    if [ ${#idx[@]} -gt 1 ]; then readback="$readback${readback:+; }step ${L_STEP[i]}: $step_readback"; else readback=$step_readback; fi
    # bench-checks.tsv's firmware column holds one sha256 (tools/tviburi-release): the first step's ELF; a later step's other
    # ELF is named in the read-back.
    if [ -z "$shas" ]; then shas=${L_SHA[i]}; elif [ "${L_SHA[i]}" != "$shas" ]; then readback="$readback (firmware ${L_ELF[i]} sha256 ${L_SHA[i]})"; fi
    notes="$notes${notes:+; }step ${L_STEP[i]} $step_note"
    case $step_state in
      unclear) bad=1 ;;
      refutes) any_ref=1 ;;
      confirms) ;;
      neither) all_conf=0 ;;
    esac
  done
  if [ $bad = 1 ]; then verdict=unclear; elif [ $any_ref = 1 ]; then verdict=refutes; elif [ $all_conf = 1 ]; then verdict=confirms; else verdict=unclear; fi
  # The result columns of model/bench-checks.tsv (board, date, firmware sha256, read-back, verdict), after the row's id.
  readback=${readback//[[:cntrl:]]/ }
  [ -n "$readback" ] || readback=none
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$id" "$board" "$DATE" "$shas" "$readback" "$verdict" | tee -a "$RESULTS"
  say "$id $verdict: $notes"
  case $id in F1|P4|R12) say "$id ran out of envelope with the owner's approval: Scotty, 2026-12-24 about 20:33Z, \"Yes to the envelope rows\". Power-cycle the board now." ;; esac
  row_verdict=$verdict
}

tmp=$(mktemp -d)
trap 'serial_stop; rm -rf "$tmp"' EXIT
command -v "$PROBE" >/dev/null 2>&1 || die "no probe-rs ($PROBE) on PATH"
v=$("$PROBE" --version 2>/dev/null | head -n 1)
idc=$(read_word 0x5C001000) || idc=unread
board="NUCLEO-H753ZI, DBGMCU_IDC $idc, ${v:-probe-rs ?}"
say "run.sh $DATE: $board; chip $CHIP; results to $RESULTS"

ENVELOPE=" F1 P4 R12 " # the rows that run the part out of its envelope: each asked first, and a power cycle after it
skip_why() { # skip_why ID: why the row is skipped (empty: it runs). F2/F3 need --allow-erase in every mode.
  local i
  case $1 in F2|F3) [ $allow_erase = 1 ] || { echo "erases bank 2 sector 7: --allow-erase"; return; } ;; esac
  [ $unattended = 1 ] || return 0
  for i in $(steps "$1"); do
    case ",${L_BEFORE[i]}," in *,power,*|*,button,*) echo "needs a hand: power cycle, RESET or an observation"; return ;; esac
    [ "${L_ASK[i]}" = - ] || { echo "needs a hand: power cycle, RESET or an observation"; return; }
  done
  case $ENVELOPE in *" $1 "*) echo "out of envelope, then a power cycle: someone at the board" ;; esac
}

if [ "$mode" = row ]; then
  list=$target; what="rows"
else
  [[ $group =~ ^[1-4]$ ]] || die "--group wants 1, 2, 3 or 4"
  list=$(ids "$group"); what="group $group"
fi
ran=0; good=0; skipped=; failed=; stopped=
for id in $list; do
  why=$(skip_why "$id")
  [ -n "$why" ] && { skipped="$skipped $id($why)"; say "$id skipped$([ $unattended = 1 ] && echo ' (unattended)'): $why"; continue; }
  case $ENVELOPE in
    *" $id "*)
      # attended (unattended skipped it above): asked first, by name
      ask ">>> $id runs the part OUT OF ENVELOPE, then needs a power cycle. Run it? (y/n):" || answer=
      case ${answer,,} in y|yes) ;; *) skipped="$skipped $id(not run: the answer was not y)"; say "$id skipped: the answer to running it was not y"; continue ;; esac ;;
  esac
  run_row "$id"
  ran=$((ran + 1))
  if [ "$row_verdict" = confirms ]; then good=$((good + 1)); else failed="$failed $id($row_verdict)"; fi
  case $ENVELOPE in
    *" $id "*)
      # the part ran out of its envelope: nothing runs on it until a power cycle
      ask ">>> POWER CYCLE after $id: unplug the Nucleo's USB cable, wait 5 s, plug it back in, then press Enter:" && [ "${answer,,}" != skip ] \
        || { stopped=$id; say "stopped after $id: no power cycle confirmed, so no further row runs"; break; } ;;
  esac
done
say "$what: $ran ran, $good confirm${failed:+; not confirming:$failed}${skipped:+; skipped:$skipped}${stopped:+; stopped after $stopped}"
[ $ran -gt 0 ] && [ -z "$failed" ] && [ -z "$stopped" ]
