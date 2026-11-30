# SPDX-License-Identifier: MIT
"""Calamares job: turn on the features picked on the installer's Features page.

The Features page is a netinstall instance (netinstall@victorios) whose "packages" are
feature ids. This job runs before the packages module: it takes those ids out of the
package operations (so apt never sees them) and runs `victorios-features apply` in the new
system. Features that need the internet wait in the queue when it isn't reachable, and are
turned on after the first boot (victorios-features-pending.timer)."""
import libcalamares

SOURCE = "netinstall@victorios"


def pretty_name():
    return "Setting up VictoriOS features"


def _names(entries):
    for e in entries or []:
        yield e["package"] if isinstance(e, dict) else str(e)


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
    libcalamares.utils.debug(f"VictoriOS features chosen: {chosen}")
    if not chosen:
        return None
    rc = libcalamares.utils.target_env_call(["victorios-features", "apply", "--queue-offline"] + chosen)
    if rc != 0:
        # Not fatal: the system is installed. Failed features are queued and retried after
        # the first boot, and the VictoriOS Hub shows what is on.
        libcalamares.utils.warning(f"victorios-features exited {rc}; failed features are queued")
    return None
