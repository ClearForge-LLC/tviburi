# tests/console.sh, sourced by each guard's suite (tests/13xx/*.sh) once its $src and $work are set (TVI-WO-1322): the one
# console(), and has, the way a suite asks whether a console holds a line.
#   console <case>               the case's Renode console as the monitor printed it (scripts/monitor-output)
#   has <case> <grep options...> grep over that console, captured first
# Never pipe console into `grep -q`: under pipefail, grep -q exits at its match, monitor-output can still be writing, takes
# SIGPIPE and fails the check with the line there (1314's timer-registrations flake, 1322 step 0). tests/spike.sh's t_pipes holds
# has to a planted console, pinned to one CPU, and its lint refuses that form anywhere in tests/, scripts/ or bench/.
console() { "$src/scripts/monitor-output" "$work/$1/renode.out"; }
has() { local c; c=$(console "$1") || return; shift; grep "$@" <<<"$c"; }
