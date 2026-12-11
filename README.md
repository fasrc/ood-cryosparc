# ood-cryosparc

## Overview

ood-cryosparc is an Open OnDemand Batch Connect app that launches [CryoSPARC](https://cryosparc.com/) as an interactive web server session on a Slurm-managed HPC compute node. It is designed for cryo-EM researchers who need browser-based access to a single-node CryoSPARC master/worker.

The CryoSPARC master can be accessed from a browser inside an OOD Remote Desktop session, or from a local browser with SSH port forwarding through the cluster login node.

- Upstream project: [CryoSPARC](https://cryosparc.com/)

## Screenshots

<!-- TODO: Add screenshots after deployment. Place images in docs/ or screenshots/. -->

![CryoSPARC running in a browser](docs/screenshot.png)

## Features

- Launches CryoSPARC master and worker processes on a single compute node
- Supports CPU and GPU allocations through Slurm
- Provides launch-form controls for partition, memory, cores, GPUs, wall time, reservation, and Slurm account
- Uses a Apptainer image built from the CryoSPARC master and worker tarballs
- Supports a persistent user-selected CryoSPARC database path
- Backs up and upgrades a database last used by CryoSPARC v4, and reports the backup's location and size on the session page until it's deleted
- Shows connection instructions for OOD Remote Desktop and local SSH tunneling workflows
- Creates or updates the CryoSPARC user account for the active OOD user

## Requirements

### Compute Node Software

- [Apptainer](https://apptainer.org/)
- Slurm environment variables available to the job
- CryoSPARC master and worker installed in the container image
- A writable shared filesystem path for each user's CryoSPARC database and run directories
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
| `database_folder` | Directory for CryoSPARC database and run directories | User-entered | A shared filesystem path writable by users |
| `cryosparc_user_password` | Password for the user's CryoSPARC session | User-entered | Keep user-entered, or adapt for local auth policy |
| `bc_queue` | Slurm partition | `"test"` | Your default Slurm partition |
| `custom_memory_per_node` | Memory per node in GB | `32` | Your preferred default, min, and max memory |
| `custom_num_cores` | CPU cores per task | `4` | Your preferred default, min, and max cores |
| `custom_num_gpus` | GPUs requested with `--gpus` | `1` | Your preferred default and max GPUs |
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
| `apptainer_image` | `/n/sw/apptainer_images/OOD/cryosparc/cryosparc_v5.1.3.sif` | Absolute path to your built CryoSPARC SIF image |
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

### Upgrading a CryoSPARC v4 database

CryoSPARC v5 won't start on a database last used by CryoSPARC v4 until `cryosparcm upgrade` migrates it, and the migration is one-way. On the first launch with such a database, the app:

1. Backs up the database with `cryosparcm database backup` to `cryosparc_v4_backup/` in the selected database folder.
2. Runs `cryosparcm upgrade --yes`. This launch takes longer than usual, depending on the database size.

The session page and `output.log` show the backup's path and size on every launch until the backup is deleted. It's only needed to go back to CryoSPARC v4. If the upgrade fails (e.g., the database fails CryoSPARC's validation), the session ends, the backup is kept, and `output.log` shows CryoSPARC's errors.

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
3. Check `output.log` for `cryosparcm createuser`, `resetpassword`, or `updateuser` errors.

If the first login after a launch returns to the login page but the second one works, check the CryoSPARC database folder's `run/app.log` for `App session not found`. CryoSPARC's login code doesn't wait for the new session to be saved to the database before it checks for it, and the first write after the database starts can be slow on network storage. `template/script.sh.erb` writes a dummy session at startup to absorb that delay; `output.log` shows how long the `app_sessions warm-up write`s took.

## Testing

<!-- TODO: Replace this table with verified deployment details. -->

| Site | Operating System* | OOD Version | Scheduler | Status |
|------|-------------------|-------------|-----------|--------|
| Harvard FASRC | [TODO] | [TODO] | Slurm | [TODO: Tested/Untested] |

> [!NOTE]
> \*Operating system of compute nodes.

To verify a deployment with CryoSPARC's test data:

1. Download the test data set to a filesystem accessible from all compute nodes.

   ```bash
   apptainer exec --env CRYOSPARC_DB_PATH=/ --env CRYOSPARC_BASE_PORT=1 cryosparc.sif cryosparcm downloadtest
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
