# ood-cryosparc

## Overview

ood-cryosparc is an Open OnDemand Batch Connect app that launches [CryoSPARC](https://cryosparc.com/) as an interactive web server session on a Slurm-managed HPC compute node. It is designed for cryo-EM researchers who need browser-based access to a single-node CryoSPARC master/worker.

The CryoSPARC master can be accessed from a browser inside an OOD Remote Desktop session, or from a local browser with SSH port forwarding through the cluster login node.

- Upstream project: [CryoSPARC](https://cryosparc.com/)

<!-- TODO: Add a Screenshots section after deployment, with images in docs/ or screenshots/:
## Screenshots

![CryoSPARC running in a browser](docs/screenshot.png)
-->

## Features

- Launches CryoSPARC master and worker processes on a single compute node
- Supports CPU and GPU allocations through Slurm
- Provides launch-form controls for partition, memory, cores, GPUs, wall time, reservation, and Slurm account
- Uses an Apptainer image built from the CryoSPARC master and worker tarballs
- Supports a persistent user-selected CryoSPARC database path
- Backs up and upgrades a database last used by CryoSPARC v4, and reports the backup's location and size on the session page until it's deleted
- Stops CryoSPARC cleanly about 5 minutes before the session's time limit (Slurm `--signal=B:USR1@300`)
- Shows connection instructions for OOD Remote Desktop and local SSH tunneling workflows
- Creates or updates the CryoSPARC user account for the active OOD user

## Requirements

### Compute Node Software

- [Apptainer](https://apptainer.org/)
- Slurm environment variables available to the job
- CryoSPARC master and worker installed in the container image
- A writable shared filesystem path for each user's CryoSPARC database and run directories, on a filesystem that supports file locking across nodes (MongoDB needs it, and the app uses it to keep two sessions from using one database folder at once)
- Apptainer configured to bind the filesystems that hold users' database folders and CryoSPARC project and data directories into containers (`bind path` in `apptainer.conf`). The app binds only its own run directory and `/tmp`.
- GPU-enabled nodes and compatible NVIDIA runtime support if users request GPUs
- Operating system: [TODO: document tested compute-node operating systems]

### Open OnDemand

- Open OnDemand [TODO: document minimum tested OOD version]
- Slurm Batch Connect support
- A configured Open OnDemand cluster ID matching the `cluster` value in [form.yml.erb](form.yml.erb)

### Optional

- OOD Remote Desktop app for browser access from inside the HPC environment
- SSH access to a login node for local browser access through port forwarding
- CryoSPARC test data for installation validation

## App Installation

Please see [Software Installation](#software-installation) for instructions on building the CryoSPARC container image used by this app.

### 1. Clone the repository

Install this app in the system app directory on the Open OnDemand host.

```bash
cd /var/www/ood/apps/sys
git clone https://github.com/fasrc/ood-cryosparc.git
cd ood-cryosparc
```

Pinning to a tagged release is recommended when releases are available.

```bash
git checkout vX.Y.Z
```

### 2. Configure for your site

#### form.yml.erb Attributes

Edit [form.yml.erb](form.yml.erb) and update these values for your cluster.

| Attribute | Description | FASRC default | Change to |
|-----------|-------------|---------------|-----------|
| `cluster` | Target OOD cluster ID | `"odyssey3"` | Your OOD cluster configuration name |
| `cryosparc_license` | User-provided CryoSPARC license ID | None | Keep user-entered, or adapt for site-managed licensing |
| `database_folder` | Directory for CryoSPARC database and run directories (an absolute path, or one starting with `~/`) | User-entered | A shared filesystem path writable by users |
| `cryosparc_user_password` | Password for the user's CryoSPARC session | User-entered | Keep user-entered, or adapt for local auth policy |
| `bc_queue` | Slurm partition | `"test"` | Your default Slurm partition |
| `custom_memory_per_node` | Memory per node in GB | `32` | Your preferred default, min, and max memory |
| `custom_num_cores` | CPU cores per task | `4` | Your preferred default, min, and max cores |
| `custom_num_gpus` | GPUs requested with `--gpus` (0 for CPU-only) | `1`, min `0` | Your preferred default, min, and max GPUs |
| `custom_time` | Slurm wall time | `"04:00:00"` | Your preferred default wall time |
| `custom_reservation` | Optional Slurm reservation | User-entered | Keep or remove based on local policy |
| `bc_account` | Optional Slurm account | User-entered | Keep or remove based on local policy |

#### manifest.yml Attributes

Edit [manifest.yml](manifest.yml) and update these values for your organization.

| Attribute | Current value | Change to |
|-----------|---------------|-----------|
| `name` | `CryoSPARC` | Your preferred app display name |
| `category` | `Interactive Apps` | Your OOD app category |
| `subcategory` | `Servers` | Your OOD app subcategory |
| `description` | FASRC-oriented CryoSPARC server description | Your site-specific description |

#### template/script.sh.erb Values

Edit [template/script.sh.erb](template/script.sh.erb) and update these site-specific values.

| Value | Current value | Change to |
|-------|---------------|-----------|
| `apptainer_image` | `/n/sw/singularity_images/OOD/cryosparc/cryosparc_v5.1.3.sif` | Absolute path to your built CryoSPARC SIF image |
| `email` domain | `${USER}@fas.rc` | Your site's CryoSPARC user email convention |

#### template/before.sh.erb Values

Edit [template/before.sh.erb](template/before.sh.erb) if your site needs a different port range.

| Value | Current value | Change to |
|-------|---------------|-----------|
| `find_port_block` range | `7000 11000` | An allowed local port range for your environment; the app needs 10 consecutive free ports (`port` through `port + 9`) within it |

#### view.html.erb Values

Edit [view.html.erb](view.html.erb) and update the login host in the generated SSH tunnel command.

| Value | Current value | Change to |
|-------|---------------|-----------|
| Login host | `login.rc.fas.harvard.edu` | Your site's SSH login host |
| User email domain | `${USER}@fas.rc` | The same email convention used in `template/script.sh.erb` |

#### Environment Variables

The app sets the following container environment variables from [template/script.sh.erb](template/script.sh.erb).

| Variable | Required | Description |
|----------|----------|-------------|
| `APPTAINERENV_CRYOSPARC_LICENSE_ID` | Yes | CryoSPARC license ID from the launch form |
| `APPTAINERENV_CRYOSPARC_DB_PATH` | Yes | User-selected database path plus `/cryosparc_db` |
| `APPTAINERENV_CRYOSPARC_BASE_PORT` | Yes | Base port selected by OOD; CryoSPARC uses this port through `port + 9` |
| `APPTAINERENV_CRYOSPARC_USE_GPU` | Yes | Set automatically from the Slurm GPU allocation |
| `APPTAINER_NV` | Yes, for GPU jobs | Enables NVIDIA passthrough when GPUs are requested |
| `APPTAINER_BIND` | Yes | Binds a temporary directory and the CryoSPARC run directory into the container |
| `APPTAINER_CLEANENV` | Yes | Runs the container with a clean environment |

### 3. Verify

No OOD restart is needed for Batch Connect apps. Visit your OOD dashboard and look for **CryoSPARC** under **Interactive Apps > Servers**.

To verify the app launches:

1. Submit the app with a valid CryoSPARC license ID and writable database directory.
2. Wait for the session to report that CryoSPARC is ready.
3. Connect through either the OOD Remote Desktop instructions or the SSH tunnel instructions shown on the session page.
4. Log in with the displayed username and the password entered in the launch form.

## Troubleshooting

### Job starts but CryoSPARC does not appear

1. Check the job's `output.log` under `~/ondemand/data/sys/ood-cryosparc/`.
2. Verify that `apptainer_image` in [template/script.sh.erb](template/script.sh.erb) points to a readable SIF image.
3. Confirm the selected database folder is writable and is available from the compute node.
4. Confirm the selected port range in [template/before.sh.erb](template/before.sh.erb) is allowed in your environment.
5. If `output.log` says the database folder is in use by another CryoSPARC session, stop that session first: only one session at a time can use a database folder.

### Upgrading a CryoSPARC v4 database

CryoSPARC v5 won't start on a database last used by CryoSPARC v4 until `cryosparcm upgrade` migrates it, and the migration is one-way. On the first launch with such a database, the app:

1. Backs up the database with `cryosparcm database backup` to `cryosparc_v4_backup/` in the selected database folder.
2. Runs `cryosparcm upgrade --yes`. This launch takes longer than usual: CryoSPARC says the upgrade typically takes less than an hour, but can take hours for a very large database or on a slow filesystem. Request enough time for it. If the session's time limit interrupts the upgrade, the database is left partly upgraded.

The session page and `output.log` show the backup's path and size on every launch until the backup is deleted. It's only needed to go back to CryoSPARC v4. `output.log` also names the backup file to restore. The database records which backup was made before its first upgrade attempt. If that record is missing or can't be read (e.g., the upgraded database was removed and a new one created), `output.log` lists the folder's backups without naming one, and both it and the session page say to keep the backup folder: it may then hold the only copy of a v4 database's data. They say the same if the folder also has backups the database has no record of.

If the upgrade fails (e.g., the database fails CryoSPARC's validation), the session ends, the backup is kept, and `output.log` shows CryoSPARC's errors. The upgrade changes the database before validating it, so the database may then be partly upgraded. The next launch retries the upgrade without backing up again, so the folder keeps only backups of the database as v4 left it. If the recorded backup is missing or empty, the launch stops before retrying. Put the backup back, or, to retry once without it, create an empty `retry_upgrade_without_backup` file in the backup folder. The launch deletes that file when it retries. Restoring a backup requires a new, empty database folder, so after a restore the next launch backs up again.

To go back to CryoSPARC v4, restore the backup with CryoSPARC v4's `cryosparcm restore` into a new, empty database folder, using a v4 image outside this app.

If the backup itself fails or is interrupted, the database isn't changed. Its partial files stay in the backup folder's `incomplete/` subfolder until the next launch makes a new backup.

### SSH tunnel command does not connect

1. Confirm the login host in [view.html.erb](view.html.erb) matches your site.
2. Confirm users can SSH to that login host from their local machine.
3. Confirm compute-node-to-login-node routing and firewall rules allow the forwarded CryoSPARC port.

### GPU jobs fail or do not see GPUs

1. Submit to a GPU-enabled Slurm partition.
2. Confirm the Slurm job received GPUs with `--gpus=N`.
3. Confirm Apptainer NVIDIA passthrough works on the node.
4. Review the optional CryoSPARC worker GPU tests in [template/script.sh.erb](template/script.sh.erb).

### CryoSPARC user cannot log in

1. Confirm the user is logging in with the email shown on the session page.
2. Confirm the password matches the value entered in the launch form.
3. Check `output.log` for `cryosparcm user exists`, `user resetpassword`, or `user create` errors.

If the first login after a launch returns to the login page but the second one works, check the CryoSPARC database folder's `run/app.log` for `App session not found`. CryoSPARC's login code doesn't wait for the new session to be saved to the database before it checks for it, and the first write after the database starts can be slow on network storage. `template/script.sh.erb` writes a dummy session at startup to absorb that delay; `output.log` shows how long the `app_sessions warm-up write`s took.

## Testing

<!-- TODO: Replace this table with verified deployment details. -->

| Site | Operating System* | OOD Version | Scheduler | Status |
|------|-------------------|-------------|-----------|--------|
| Harvard FASRC | [TODO] | [TODO] | Slurm | [TODO: Tested/Untested] |

> [!NOTE]
> \*Operating system of compute nodes.

### Automated end-to-end test

[test/run.sh](test/run.sh) checks the app's session lifecycle with real CryoSPARC, without OOD. From a login node, it builds session directories from the current templates and runs them through OOD's job script ([test/ood_wrapper.sh.in](test/ood_wrapper.sh.in)). It submits them to Slurm one at a time against a new database:

1. **fresh**: new database; runs CryoSPARC's worker launch test (a job that CryoSPARC's scheduler launches on the worker); stopped with `scancel` (like the **Delete** button)
2. **walltime**: restart on the same database, stopped by the time-limit signal
3. **instance**: restart forced into Apptainer instance mode, then **Delete**
4. **recover**: restart after the previous session's unclean database shutdown, then **Delete**
5. **leftover**: restart; leaves jobs behind as if the session had ended without warning while they were running or queued: one running (its processes killed after CryoSPARC's scheduler is stopped), one queued to the lane, and one queued to the session's node; then **Delete**
6. **relaunch**: restart on another node with those jobs left over, then **Delete**

For each session it checks that the session becomes ready, that the first login works, and that `cryosparcm test install` passes. It also checks that MongoDB shuts down cleanly at the time limit, that **Delete** gives it until Slurm's `KillWait` to shut down (outside instance mode), and that **relaunch** marks the job left running as failed and runs the jobs left queued on its own worker. Results are printed as [TAP](https://testanything.org/).

```bash
# license ID from the environment, or -l <an OOD session's script.sh>
read -rs CRYOSPARC_LICENSE_ID && export CRYOSPARC_LICENSE_ID
IMAGE=/path/to/cryosparc.sif test/run.sh /shared/storage/ood-cryosparc-test/run1
```

`IMAGE` defaults to `apptainer_image` in `template/script.sh.erb`. `PARTITION`, `CPUS`, `MEM`, and `GPUS` set the job resources (defaults: `test`, 4, 32G, 0). It takes about 20–35 minutes plus queue time, and waits on files rather than polling Slurm. A license ID can only be used by one running CryoSPARC instance at a time, so don't run it while a CryoSPARC session with the same license is running. It doesn't test the OOD form or session page, processing jobs (only CryoSPARC's test jobs), or upgrading a v4 database.

### CryoSPARC's validation workflow

To verify a deployment with CryoSPARC's test data:

1. Download the test data set to a filesystem accessible from all compute nodes.

   ```bash
   # cryosparcm writes a log under /opt/cryosparc_master/run, which is read-only in the image
   apptainer exec --bind "$(mktemp -d):/opt/cryosparc_master/run" \
     --env CRYOSPARC_DB_PATH=/ --env CRYOSPARC_BASE_PORT=1 \
     cryosparc.sif cryosparcm downloadtest
   tar -xf empiar_10025_subset.tar
   ```

2. Launch the CryoSPARC OOD app.
3. Use a database path on a shared filesystem if the database should persist after the OOD job terminates.
4. Connect to the CryoSPARC master after the session is ready.
5. Run CryoSPARC's [Extensive Validation Job](https://guide.cryosparc.com/setup-configuration-and-management/software-system-guides/tutorial-verify-cryosparc-installation-with-the-extensive-workflow-sysadmin-guide). In the **Path to Dataset Data** field, enter the absolute path to the extracted `empiar_10025_subset` directory.

Many CryoSPARC jobs require at least one GPU.

## Known Limitations

- The app launches the CryoSPARC master and worker on a single compute node.
- Multi-node CryoSPARC deployments are not configured by this app.
- The SIF image path, login host, user email domain, and OOD cluster ID are site-specific and must be changed before deployment.
- The app currently assumes Slurm for resource allocation.
- GPU execution depends on site-specific GPU partitions and Apptainer NVIDIA support.
- The session page's **Delete** button runs `scancel`, which sends SIGTERM to every process in the job at once. Whether CryoSPARC then shuts down cleanly depends on how Apptainer mounts the image, which `template/script.sh.erb` detects at startup (and reports in `output.log`):
  - **Kernel mount** (setuid Apptainer with `allow setuid-mount squashfs = yes` in `apptainer.conf`, as at FASRC): CryoSPARC runs with plain `apptainer exec`, so its services get the SIGTERM directly and start shutting down cleanly. Slurm kills whatever is left of a job as soon as its job script exits, so `template/script.sh.erb` waits for them to stop before exiting. MongoDB must still finish before Slurm's `KillWait` (30 s at FASRC) ends with SIGKILL. In testing on FASRC's netscratch, MongoDB's shutdown took anywhere from under a second to about 30 s. If it doesn't finish, it recovers from its journal on the next launch.
  - **squashfuse mount** (unprivileged Apptainer, or setuid Apptainer with the default `allow setuid-mount squashfs = iflimited`): CryoSPARC runs in an Apptainer instance, which the SIGTERM ends immediately, so MongoDB can't shut down. It recovers from its journal on the next launch, which can add a minute or two to startup. A site can make **Delete** graceful by overriding `scancel` in the OOD cluster config (`bin_overrides`) with a wrapper that, for this app's jobs, first runs `scancel --batch --signal=USR1 <job id>` (which `template/before.sh.erb` traps to stop CryoSPARC), then cancels the job if it's still running after a grace period.

## Contributing

Contributions are welcome. To contribute:

1. Fork this repository.
2. Create a feature branch (`git checkout -b feature/my-improvement`).
3. Submit a pull request with a description of your changes.

For bugs or feature requests, [open an issue](https://github.com/fasrc/ood-cryosparc/issues).

## References

- [CryoSPARC](https://cryosparc.com/) - the application launched by this OOD app
- [CryoSPARC documentation](https://guide.cryosparc.com/) - upstream installation, administration, and validation documentation
- [Open OnDemand](https://openondemand.org/) - the HPC portal framework
- [Open OnDemand Slurm documentation](https://osc.github.io/ood-documentation/latest/installation/resource-manager/slurm.html) - Slurm integration for Open OnDemand
- [Apptainer](https://apptainer.org/) - supported container runtime

### Software Installation

This app expects a CryoSPARC container image built from the CryoSPARC master and worker tarballs.

After obtaining a [CryoSPARC license](https://cryosparc.com/download), download the master and worker tarballs.

```bash
version=5.1.3
license_id=...CRYOSPARC_LICENSE_ID...
curl -o cryosparc-master_v${version}.tar.gz -L https://get.cryosparc.com/download/master-v${version}/${license_id}
curl -o cryosparc-worker_v${version}.tar.gz -L https://get.cryosparc.com/download/worker-v${version}/${license_id}
```

Build the SIF image from the same working directory as the CryoSPARC tarballs.

```bash
apptainer build cryosparc.sif Apptainer.def
```

Copy the resulting SIF image to a location readable by compute nodes, then update `apptainer_image` in [template/script.sh.erb](template/script.sh.erb).

## License

[MIT License](LICENSE)

## Acknowledgments

Kevin Dalton, Milson Munakami, and Nathan Weeks contributed to this app.
