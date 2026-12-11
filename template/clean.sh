# Sourced by the OOD job wrapper's clean_up(): after script.sh exits, when after.sh times
# out, or on SIGTERM (trap set in before.sh.erb). If script.sh is still running, signal
# it and wait so its EXIT trap can stop CryoSPARC (and mongod) cleanly before the wrapper
# exits and Slurm kills whatever remains in the job.
if [[ -n "${SCRIPT_PID:-}" ]] && kill -TERM "${SCRIPT_PID}" 2>/dev/null
then
  wait "${SCRIPT_PID}"
fi
