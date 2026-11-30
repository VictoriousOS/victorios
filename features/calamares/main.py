# SPDX-License-Identifier: MIT
"""Calamares job: carry out the installer's Features page.

The Features page is a netinstall instance (netinstall@victorios) whose "packages" are
feature ids. This job runs before the packages module: it takes those ids out of the
package operations (so apt never sees them) and runs `victorios-features apply` in the new
system. Features that need the internet wait in the queue when it isn't reachable, and are
turned on after the first boot (victorios-features-pending.timer).

The page also replaces Kubuntu's own install options page. Its "installer:updates" and
"installer:minimal" entries run the commands from this module's configuration
(victoriosfeatures.conf), which hooks/55-features.sh copies from Kubuntu's page, so they
do exactly what Kubuntu's options did."""
import libcalamares

SOURCE = "netinstall@victorios"


def pretty_name():
    return "Setting up VictoriOS features"


def _names(entries):
    for e in entries or []:
        yield e["package"] if isinstance(e, dict) else str(e)


def _run_commands(key):
    for cmd in (libcalamares.job.configuration or {}).get(key, []):
        libcalamares.utils.debug(f"installer option {key}: {cmd}")
        rc = libcalamares.utils.target_env_call(["sh", "-c", cmd])
        if rc != 0:
            libcalamares.utils.warning(f"{key}: '{cmd}' exited {rc}")


def run():
    gs = libcalamares.globalstorage
    ops = gs.value("packageOperations") or []
    chosen, keep = [], []
    for op in ops:
        if op.get("source") == SOURCE:
            chosen += list(_names(op.get("install"))) + list(_names(op.get("try_install")))
        else:
            keep.append(op)
    gs.insert("packageOperations", keep)
    options = [c for c in chosen if c.startswith("installer:")]
    features = [c for c in chosen if not c.startswith("installer:")]
    libcalamares.utils.debug(f"VictoriOS options {options}, features {features}")
    if "installer:minimal" in options:
        _run_commands("minimal")
    if features:
        rc = libcalamares.utils.target_env_call(["victorios-features", "apply", "--queue-offline"] + features)
        if rc != 0:
            # Not fatal: the system is installed. Failed features are queued and retried
            # after the first boot, and the VictoriOS Hub shows what is on.
            libcalamares.utils.warning(f"victorios-features exited {rc}; failed features are queued")
    if "installer:updates" in options:
        _run_commands("updates")
    return None
