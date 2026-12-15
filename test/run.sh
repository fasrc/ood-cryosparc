#!/usr/bin/env bash
# End-to-end test of this OOD app with real CryoSPARC, run from a login node.
#
# Builds session directories from the current templates (the files OOD would generate, with
# test/ood_wrapper.sh.in as OOD's job script), submits them to Slurm one at a time against
# a new database, and checks each session from outside, as a user would:
#
#   1 fresh     new database; runs a job on the worker; stopped with scancel, like the
#               Delete button
#   2 walltime  restart on the same database (new ports); stopped by the time-limit signal
#   3 instance  restart forced into Apptainer instance mode (APPTAINER_USERNS); Delete
#   4 recover   restart after 3's unclean database shutdown; Delete
#
# Usage: test/run.sh [-l OOD_SESSION_SCRIPT] TEST_ROOT
#   TEST_ROOT  new or empty directory on storage that compute nodes can see
#   -l FILE    read the CryoSPARC license ID from an OOD session's script.sh instead of
#              $CRYOSPARC_LICENSE_ID. The ID is never printed, but sessions' output.log
#              files contain it (script.sh runs with xtrace), as in OOD sessions.
# Environment: IMAGE (default: apptainer_image in template/script.sh.erb), PARTITION
# (test), CPUS (4), MEM (32G), GPUS (0).
#
# Only one CryoSPARC instance may use a license ID at a time, so don't run this while a
# CryoSPARC session with the same license is running. Waits on files in TEST_ROOT rather
# than polling Slurm; takes ~20-30 min plus queue time. Prints TAP; exits 1 if a check fails.

set -o errexit -o nounset -o pipefail

usage() {
  sed -n '/^# Usage:/,/^# Environment:/p' "$0" | sed 's/^# \{0,1\}//' >&2
  exit 2
}

readonly repo=$(cd "$(dirname "$0")/.." && pwd)
license_file=
while getopts l: opt
do
  case ${opt} in
    l) license_file=${OPTARG} ;;
    *) usage ;;
  esac
done
shift $((OPTIND - 1))
[ $# -eq 1 ] || usage

: "${PARTITION:=test}" "${CPUS:=4}" "${MEM:=32G}" "${GPUS:=0}" "${IMAGE:=}"
export IMAGE
umask 077
mkdir -p "$1"
readonly root=$(cd "$1" && pwd)
if [ -n "$(ls -A "${root}")" ]
then
  echo "error: ${root} isn't empty" >&2
  exit 2
fi

if [ -n "${license_file}" ]
then
  CRYOSPARC_LICENSE_ID=$(sed -n 's/^export APPTAINERENV_CRYOSPARC_LICENSE_ID="\(.*\)"$/\1/p' "${license_file}")
fi
if [ -z "${CRYOSPARC_LICENSE_ID:-}" ]
then
  echo "error: no license ID (set CRYOSPARC_LICENSE_ID or use -l)" >&2
  exit 2
fi
export CRYOSPARC_LICENSE_ID
TEST_PASSWORD=$(python3 -c 'import secrets; print(secrets.token_urlsafe(15))')
export TEST_PASSWORD
email_domain=$(sed -n 's/^readonly email="${APPTAINERENV_USER}\(@[^"]*\)".*/\1/p' "${repo}/template/script.sh.erb")
readonly email=$(id -un)${email_domain}
readonly database_folder=${root}/db
readonly database_log=${database_folder}/run/database.log
# How long Slurm waits between SIGTERM (e.g., Delete) and SIGKILL
kill_wait_s=$(scontrol show config | sed -n 's/^KillWait *= *\([0-9][0-9]*\) sec.*/\1/p' || true)
readonly kill_wait_s=${kill_wait_s:-30}

### TAP output
checks=0
failed=0
ok() { checks=$((checks + 1)); echo "ok ${checks} - $*"; }
not_ok() { checks=$((checks + 1)); failed=$((failed + 1)); echo "not ok ${checks} - $*"; }
note() { echo "# $*"; }
check() { # description command...
  local -r description=$1
  shift
  if "$@"; then ok "${description}"; else not_ok "${description}"; fi
}
# Show the end of a session's output.log, minus lines that may contain secrets.
show_log_tail() {
  grep -v -i -E 'license|password' "$1/output.log" 2>/dev/null | tail -n 25 | sed 's/^/#   /'
}

### Sessions
# Render a session directory like OOD would. Options:
#   userns  force Apptainer's unprivileged (user namespace) mode, so script.sh falls back
#           to an Apptainer instance
#   launch  before `cryosparcm test install`, also run CryoSPARC's worker launch test: a
#           job launched by CryoSPARC's scheduler on this session's worker, in a new project
render_session() { # name [option...]
  local -r session=${root}/$1
  shift
  local userns= launch= option
  for option
  do
    case ${option} in
      userns) userns=1 ;;
      launch) launch=1 ;;
      *) echo "error: unknown session option ${option}" >&2; exit 2 ;;
    esac
  done
  # Any failure here stops the run (exit 2), like the errors below: start_session is called
  # in if conditions, where errexit doesn't apply.
  mkdir "${session}" || exit 2
  sed "s#@SESSION_DIR@#${session}#g" "${repo}/test/ood_wrapper.sh.in" > "${session}/job_script.sh" ||
    exit 2
  cp "${repo}/template/before.sh.erb" "${session}/before.sh" || exit 2
  cp "${repo}/template/after.sh" "${repo}/template/clean.sh" "${session}/" || exit 2
  # mark when clean_up has stopped script.sh (or found it already gone)
  echo 'touch "${BASH_SOURCE[0]%/*}/clean_done"' >> "${session}/clean.sh" || exit 2
  DATABASE_FOLDER=${database_folder} USERNS=${userns} LAUNCH=${launch} python3 - \
    "${repo}/template/script.sh.erb" "${session}/script.sh" <<'EOF' || exit 2
import os, re, sys
text = open(sys.argv[1]).read()
for key, value in {
    "cryosparc_license": os.environ["CRYOSPARC_LICENSE_ID"],
    "database_folder": os.environ["DATABASE_FOLDER"],
    "cryosparc_user_password": os.environ["TEST_PASSWORD"],
}.items():
    text = text.replace(f"<%= context.{key} %>", value)
if os.environ["IMAGE"]:
    text, n = re.subn(r"^readonly apptainer_image=\S+",
                      lambda m: "readonly apptainer_image=" + os.environ["IMAGE"], text,
                      count=1, flags=re.M)
    assert n == 1, "apptainer_image line not found in script.sh.erb"
if os.environ["USERNS"]:
    text, n = re.subn(r"^(set -o .*)$", r"\1\nexport APPTAINER_USERNS=true", text,
                      count=1, flags=re.M)
    assert n == 1, "set -o line not found in script.sh.erb"
if os.environ["LAUNCH"]:
    launch_test = r'''# test/run.sh: run CryoSPARC's worker launch test in a new project in this directory
test_project_dir=$(dirname "$0")
test_project_dir=${test_project_dir//\\/\\\\} # as a Python string literal
test_project_dir=${test_project_dir//\'/\\\'}
test_project=$(cryosparcm cli "api.projects.create(title='ood-cryosparc test', parent_dir='${test_project_dir}').uid" | grep -o 'P[0-9]\+' | tail -n 1)
APPTAINERENV_TERM=dumb cryosparcm test workers "${test_project}" --test launch
'''
    text, n = re.subn(r"^(APPTAINERENV_TERM=dumb cryosparcm test install)$",
                      lambda m: launch_test + m.group(1), text, count=1, flags=re.M)
    assert n == 1, "cryosparcm test install line not found in script.sh.erb"
assert "<%" not in text, "script.sh.erb has ERB tags this test doesn't render"
open(sys.argv[2], "w").write(text)
EOF
  chmod 700 "${session}/script.sh" || exit 2
  if grep -q '<%' "${session}/before.sh"
  then
    echo "error: before.sh.erb has ERB tags this test doesn't render" >&2
    exit 2
  fi
  local file
  for file in job_script.sh before.sh after.sh clean.sh script.sh
  do
    bash -n "${session}/${file}" || exit 2
  done
}

# Submit a session the way OOD does (sbatch -D/-J/-o/-p/--export NONE), with the native
# options from submit.yml.erb.
submit() { # name time_limit
  local -r session=${root}/$1
  local gpus=()
  (( GPUS > 0 )) && gpus=(--gpus="${GPUS}")
  local out
  out=$(sbatch -D "${session}" -J "ood-cryosparc-test-$1" -o "${session}/output.log" \
    -p "${PARTITION}" --export NONE --mem="${MEM}" --time="$2" --cpus-per-task="${CPUS}" \
    "${gpus[@]}" --signal=B:USR1@300 --parsable < "${session}/job_script.sh") || return 1
  # --parsable prints <job id>[;<cluster>]; if the job ID can't be saved, don't leave the job
  # running untracked
  if ! echo "${out%%;*}" > "${session}/jobid"
  then
    scancel "${out%%;*}"
    return 1
  fi
  note "$1: job $(cat "${session}/jobid"), $2 limit"
}

wait_until() { # timeout_s command...
  local -r end=$((SECONDS + $1))
  shift
  until "$@"
  do
    (( SECONDS < end )) || return 1
    sleep 10
  done
}
session_ready() { [ -s "$1/connection.yml" ]; }
script_stopped() { [ -e "$1/clean_done" ] || grep -q -E 'CANCELLED AT|DUE TO TIME LIMIT' "$1/output.log" 2>/dev/null; }
ready_or_stopped() { session_ready "$1" || script_stopped "$1"; }
cancelled() { grep -q 'CANCELLED AT' "$1/output.log" 2>/dev/null; }
startup_finished() { grep -q '^+ cryosparcm status$' "$1/output.log" 2>/dev/null || script_stopped "$1"; }

### Checks on a running session
login_works() { # session
  local -r host=$(sed -n 's/^host: //p' "$1/connection.yml")
  local -r port=$(sed -n 's/^port: //p' "$1/connection.yml")
  local -r url=http://${host}:${port}
  local code
  # like the web client, which sends the password's SHA-256 hex digest
  local -r digest=$(printf '%s' "${TEST_PASSWORD}" | sha256sum | cut -d ' ' -f 1)
  # the first login after CryoSPARC starts used to return to the login page (401 below)
  code=$(printf '{"email": "%s", "password": "%s"}' "${email}" "${digest}" |
    curl -s -o "$1/login_response" -w '%{http_code}' -c "$1/cookies" \
      -H 'Content-Type: application/json' --data @- "${url}/api/auth/login") || code=none
  if [ "${code}" != 200 ]
  then
    note "POST ${url}/api/auth/login: HTTP ${code}: $(head -c 200 "$1/login_response" 2>/dev/null)"
    return 1
  fi
  code=$(curl -s -o /dev/null -w '%{http_code}' -b "$1/cookies" "${url}/api/cmd/users/me") || code=none
  if [ "${code}" != 200 ]
  then
    note "GET ${url}/api/cmd/users/me after login: HTTP ${code}"
    return 1
  fi
}

test_install_passes() { # session
  local ignore='A patch is available|An update is available'
  (( GPUS > 0 )) || ignore+='|GPU'
  local -r results=$(sed -n '/^+ cryosparcm test install$/,/^+ cryosparcm status$/p' "$1/output.log")
  if [ -z "${results}" ]
  then
    note "no cryosparcm test install output"
    return 1
  fi
  # script.sh runs with errexit, so it reaches `cryosparcm status` only if test install
  # exited successfully (it does even when checks fail; those are marked ✕)
  if ! grep -q '^+ cryosparcm status$' <<< "${results}"
  then
    note "cryosparcm test install didn't finish successfully"
    return 1
  fi
  if ! grep -q '✓' <<< "${results}"
  then
    note "cryosparcm test install reported no passing checks"
    return 1
  fi
  local -r failures=$(grep '✕' <<< "${results}" | grep -v -E "${ignore}" || true)
  [ -z "${failures}" ] || { sed 's/^/# /' <<< "${failures}"; return 1; }
}

# CryoSPARC's launch test (render_session's launch option) logs each job's final status,
# e.g. "default - P1 J1: Job is in completed status." (it exits 0 either way).
launch_test_passes() { # session
  local -r results=$(sed -n '/^+ cryosparcm test workers /,/^+ cryosparcm test install$/p' "$1/output.log")
  # script.sh reaches `cryosparcm test install` only if the launch test exited successfully
  if ! grep -q '^+ cryosparcm test install$' <<< "${results}"
  then
    note "the launch test didn't run or didn't finish successfully"
    return 1
  fi
  local -r statuses=$(grep -i -o 'Job is in [^ ]* status' <<< "${results}" || true)
  if [ -z "${statuses}" ]
  then
    note "the launch test reported no job status"
    return 1
  fi
  local -r failures=$(grep -i -v 'completed' <<< "${statuses}" || true)
  [ -z "${failures}" ] || { sed 's/^/# /' <<< "${failures}"; return 1; }
}

container_mode() { # session; prints exec, instance, or unknown
  if grep -q '^Running CryoSPARC with apptainer exec' "$1/output.log"; then echo exec
  elif grep -q '^Running CryoSPARC in an Apptainer instance' "$1/output.log"; then echo instance
  else echo unknown
  fi
}

last_mongod_stopped_cleanly() {
  awk '/MongoDB starting/ { clean = 0 } /shutting down with code:0/ { clean = 1 } END { exit !clean }' \
    "${database_log}"
}
last_mongod_got_sigterm() {
  awk '/MongoDB starting/ { got = 0 } /got signal 15/ { got = 1 } END { exit !got }' "${database_log}"
}
# Seconds from a session's Delete (scancel) until supervisord's last log line: while it
# waits for CryoSPARC's services to stop, it logs "waiting for ... to die" every 3 s, so if
# Slurm killed it, about when.
supervisord_lasted_s() { # session
  local -r cancelled=$(grep -o -m 1 'CANCELLED AT [0-9T:-]*' "$1/output.log" | cut -d ' ' -f 3)
  local -r last=$(grep -E '^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9:]{8}' "${database_folder}/run/supervisord.log" |
    tail -n 1 | cut -c 1-19)
  [ -n "${cancelled}" ] && [ -n "${last}" ] || return 1
  echo $(( $(date -d "${last}" +%s) - $(date -d "${cancelled}" +%s) ))
}
# mongod stopped cleanly, or Slurm's KillWait ran out first (allowing for supervisord's
# 3 s between log lines); not killed early because the job script exited without waiting
# for it.
mongod_shutdown_not_cut_short() { # session
  last_mongod_stopped_cleanly && return 0
  local lasted
  lasted=$(supervisord_lasted_s "$1") || return 1
  note "$(basename "$1"): supervisord was killed ~${lasted} s after Delete"
  (( lasted >= kill_wait_s - 5 ))
}

# Start a session and check it once it's up.
start_session() { # name time_limit [option...] (see render_session)
  local -r name=$1 session=${root}/$1
  render_session "${name}" "${@:3}"
  if ! submit "${name}" "$2"
  then
    not_ok "${name}: sbatch accepts the session"
    return 1
  fi
  if ! wait_until 3600 ready_or_stopped "${session}" || ! session_ready "${session}"
  then
    not_ok "${name}: session becomes ready"
    show_log_tail "${session}"
    abandon_session "${name}"
    return 1
  fi
  ok "${name}: session becomes ready"
  check "${name}: first login works" login_works "${session}"
  # script.sh runs `cryosparcm test install` after telling OOD the session is ready
  wait_until 600 startup_finished "${session}" || true
  if [[ " ${*:3} " == *" launch "* ]]
  then
    check "${name}: a job launched by CryoSPARC on the worker completes" launch_test_passes "${session}"
  fi
  check "${name}: cryosparcm test install passes" test_install_passes "${session}"
  note "${name}: CryoSPARC runs with $(container_mode "${session}") mode;" \
    "$(grep -o 'app_sessions warm-up write [12]: [0-9]* ms' "${session}/output.log" | paste -sd ' ')"
}

# Stop a session like the Delete button, and wait out Slurm's KillWait.
delete_session() { # name
  local -r name=$1 session=${root}/$1
  scancel "$(cat "${session}/jobid")"
  wait_until 300 cancelled "${session}" || true
  sleep $((kill_wait_s + 15)) # Slurm's KillWait, and then some
  local -r mode=$(container_mode "${session}")
  # In instance mode, Slurm's SIGTERM ends the instance (and mongod) at once; otherwise
  # mongod gets it and starts a clean shutdown, which script.sh waits for (Slurm kills what's
  # left of the job once the job script exits), but which must still finish within Slurm's
  # KillWait (README, Known Limitations); on slow storage it may not, so that's only a note.
  if [ "${mode}" != instance ]
  then
    check "${name}: Delete sends mongod SIGTERM (${mode} mode)" last_mongod_got_sigterm
    check "${name}: Delete gives mongod until Slurm's KillWait to shut down" \
      mongod_shutdown_not_cut_short "${session}"
  fi
  local -r waited=$(grep -o 'Waited [0-9]* s for supervisord' "${session}/output.log" | tail -n 1)
  if last_mongod_stopped_cleanly
  then
    note "${name}: mongod shut down cleanly (${waited:-no wait logged})"
  else
    note "${name}: mongod didn't shut down cleanly (${mode} mode; ${waited:-no wait logged})"
  fi
}

# Cancel a session that's still queued or running after a failed check, so it can't overlap
# the next one (same database and license), and wait out its shutdown.
abandon_session() { # name
  local -r session=${root}/$1
  scancel "$(cat "${session}/jobid")" 2>/dev/null || true
  if [ -e "${session}/output.log" ] && ! script_stopped "${session}"
  then
    wait_until 300 cancelled "${session}" || true
    sleep $((kill_wait_s + 15))
  fi
}

# If this script stops early (e.g., Ctrl-C), don't leave a session queued or running.
cancel_sessions() {
  local -r jobids=$(cat "${root}"/*/jobid 2>/dev/null | paste -sd ' ')
  [ -z "${jobids}" ] || scancel ${jobids} 2>/dev/null || true
}
trap cancel_sessions EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

### Run
echo "TAP version 13"
note "database folder: ${database_folder}; partition ${PARTITION}, ${CPUS} CPUs, ${MEM}, ${GPUS} GPUs;" \
  "Slurm KillWait ${kill_wait_s} s"

if start_session fresh 00:30:00 launch
then
  check "fresh: no v4 backup reported" grep -q '^backup_dir: *$' "${root}/fresh/connection.yml"
  delete_session fresh
else
  echo "Bail out! The other sessions need the database the first one creates."
  exit 1
fi

# ~5 min before the 10 min limit, Slurm sends USR1 to the job script, which stops CryoSPARC
if start_session walltime 00:10:00
then
  if wait_until 900 script_stopped "${root}/walltime"
  then
    sleep 15
    check "walltime: time-limit signal stops mongod cleanly" last_mongod_stopped_cleanly
  else
    not_ok "walltime: time-limit signal stops CryoSPARC"
    show_log_tail "${root}/walltime"
    abandon_session walltime
  fi
fi

if start_session instance 00:30:00 userns
then
  check "instance: forced user namespace mode uses an Apptainer instance" \
    test "$(container_mode "${root}/instance")" = instance
  delete_session instance
fi

if start_session recover 00:30:00
then
  delete_session recover
fi

states=$(sacct -X -n -P -o JobName,State,Elapsed -j "$(cat "${root}"/*/jobid | paste -sd ,)")
note "Slurm states:"
sed 's/^/#   /' <<< "${states}"
if [ -e "${root}/walltime/jobid" ]
then
  check "walltime: job ends COMPLETED (not TIMEOUT)" \
    grep -q '^ood-cryosparc-test-walltime|COMPLETED|' <<< "${states}"
fi

echo "1..${checks}"
(( failed == 0 ))
