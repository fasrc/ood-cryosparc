## Wait for CryoSPARC to be ready to use: script.sh creates cryosparc_started once the web
## app is up and the user account and worker are set up (the web app's port opens before
## that, when logging in would still fail). The first launch on a CryoSPARC v4 database
## backs it up and upgrades it, which can take a while for a large database, so allow up
## to an hour; but stop waiting as soon as script.sh exits, since then startup failed.
echo "Waiting for CryoSPARC to start on port ${port}..."
echo "TIMING - Starting wait at: $(date)"
wait_start_s=${SECONDS}
until [[ -e "${BASH_SOURCE[0]%/*}/cryosparc_started" ]] && port_used "${host}:${port}"
do
  if ! kill -0 "${SCRIPT_PID}" 2>/dev/null
  then
    echo "CryoSPARC startup script exited before CryoSPARC was ready; see errors above."
    echo "TIMING - Wait ended at: $(date)"
    clean_up 1
  elif (( SECONDS - wait_start_s >= 3600 ))
  then
    echo "Timed out waiting for CryoSPARC to start!"
    echo "TIMING - Wait ended at: $(date)"
    pkill -P ${SCRIPT_PID}
    clean_up 1
  fi
  sleep 5
done
echo "CryoSPARC is ready, listening on port ${port}"
echo "TIMING - Wait ended at: $(date)"

## Show any CryoSPARC v4 database backup on the session card (conn_params in
## submit.yml.erb); script.sh writes this file before the server opens its port.
backup_dir=
backup_size=
backup_info="${BASH_SOURCE[0]%/*}/cryosparc_backup.tsv"
if [[ -r "${backup_info}" ]]
then
  IFS=$'\t' read -r backup_dir backup_size < "${backup_info}"
fi
sleep 2
