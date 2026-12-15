## Wait for CryoSPARC to be ready to use: script.sh creates cryosparc_started once the web
## app is up and the user account and worker are set up (the web app's port opens before
## that, when logging in would still fail). Wait until script.sh exits (startup failed) or
## the session's time limit, with no timeout of its own: the first launch on a CryoSPARC v4
## database backs it up and upgrades it, which CryoSPARC says can take hours for a large
## database, and stopping the upgrade partway would leave the database partly upgraded.
echo "Waiting for CryoSPARC to start on port ${port}..."
echo "TIMING - Starting wait at: $(date)"
until [[ -e "${BASH_SOURCE[0]%/*}/cryosparc_started" ]] && port_used "${host}:${port}"
do
  if ! kill -0 "${SCRIPT_PID}" 2>/dev/null
  then
    echo "CryoSPARC startup script exited before CryoSPARC was ready; see errors above."
    echo "TIMING - Wait ended at: $(date)"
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
backup_deletable=
backup_info="${BASH_SOURCE[0]%/*}/cryosparc_backup.tsv"
if [[ -r "${backup_info}" ]]
then
  IFS=$'\t' read -r backup_dir backup_size backup_deletable < "${backup_info}"
  # OOD's create_yml writes conn_params into connection.yml with `echo -e` and no quoting,
  # so double any \ (or echo -e would interpret e.g. \t, or end its output at \c), and make
  # the path a YAML single-quoted string with any ' doubled (otherwise e.g. a " #" in it
  # would cut it short on the session page).
  sq="'"
  backup_dir=${backup_dir//\\/\\\\}
  backup_dir="'${backup_dir//${sq}/${sq}${sq}}'"
fi
sleep 2
