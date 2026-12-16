"""Crash-recoverable file replacements and conservative KConfig rollback."""
from __future__ import annotations

import fcntl
import hashlib
import json
import os
import shutil
import subprocess
import tempfile
import uuid
from contextlib import contextmanager
from pathlib import Path

from .marketplace import StoreError


@contextmanager
def exclusive(data: Path):
    data.mkdir(parents=True, exist_ok=True, mode=0o700)
    with (data / ".install.lock").open("a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError as exc:
            raise StoreError("Another Setup Store installation is running.") from exc
        yield


def atomic_write(path: Path, data: bytes) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as tmp:
        tmp.write(data)
        tmp.flush()
        os.fsync(tmp.fileno())
    try:
        if path.is_file():
            shutil.copymode(path, tmp.name)
        Path(tmp.name).replace(path)
    finally:
        Path(tmp.name).unlink(missing_ok=True)


def copy(source: Path, target: Path) -> None:
    if source.is_symlink():
        raise StoreError(f"Refusing to copy a symbolic link as a package root: {source}")
    if source.is_dir():
        shutil.copytree(source, target, symlinks=True)
    elif source.is_file():
        shutil.copy2(source, target)
    else:
        raise StoreError(f"Missing regular file or folder: {source}")


def replace(target: Path, source: Path | None):
    """Finish the copy on the destination filesystem before moving the original."""
    if target.is_symlink():
        raise StoreError(f"Refusing to replace a symlink: {target}")
    if source is None and not target.exists():
        return
    target.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".setup-store-", dir=target.parent) as tmp:
        new, old = Path(tmp) / "new", Path(tmp) / "old"
        if source is not None:
            copy(source, new)
        if target.exists():
            target.rename(old)
        try:
            if source is not None:
                new.rename(target)
        except OSError:
            if old.exists():
                old.rename(target)
            raise


def inventory(path: Path) -> dict:
    """List every file, including aliases. Never dereference a package's internal symlinks."""
    if path.is_symlink():
        raise StoreError(f"Refusing to follow {path}")
    members = []
    digest = hashlib.sha256()
    def add(p, name):
        members.append(name)
        digest.update(os.fsencode(name) + b"\0")
        if p.is_symlink():
            digest.update(b"link:" + os.fsencode(os.readlink(p)))
        elif p.is_file():
            with p.open("rb") as file:
                digest.update(hashlib.file_digest(file, "sha256").digest())
        else:
            raise StoreError(f"Unexpected special file: {p}")
    if path.is_dir():
        for parent, dirs, files in os.walk(path):
            dirs.sort()
            for name in sorted(files + [d for d in dirs if (Path(parent) / d).is_symlink()]):
                member = Path(parent) / name
                add(member, str(member.relative_to(path)))
    else:
        add(path, ".")
    return {"members": members, "digest": digest.hexdigest()}


class Journal:
    """Write the undo record before mutating any managed path. One journal per operation."""

    def __init__(self, data: Path, log):
        self.data, self.log = data, log
        self.directory = data / "transaction"
        self.record = self.directory / "undo.json"
        self.entries = {}
        self.layout = False
        self.wallpaper = None
        self.paused = []
        self.callbacks = []
        self.backups = data / "backups" / uuid.uuid4().hex

    def _save(self):
        atomic_write(self.record, json.dumps({"paths": self.entries, "layout": self.layout, "paused": self.paused,
                                             "wallpaper": self.wallpaper}).encode())

    def monitor_wallpaper(self, desktops):
        if self.wallpaper is None:
            self.wallpaper = desktops
            self._save()

    def pause(self, unit, service):
        """Suspend a component's active KConfig watcher until the transaction commits."""
        try:
            check = subprocess.run(["systemctl", "--user", "is-active", "--quiet", unit],
                                   capture_output=True, timeout=10)
        except FileNotFoundError:
            return False
        if check.returncode:
            return False
        self.paused.append(unit)
        self._save()
        subprocess.run(["systemctl", "--user", "stop", unit], check=True, timeout=20)
        if service:
            subprocess.run(["systemctl", "--user", "stop", service], check=True, timeout=20)
        return True

    def monitor(self, target: Path):
        if str(target) in self.entries:
            return
        if target.is_symlink():
            raise StoreError(f"Refusing to modify symlink {target}")
        snapshot = str(len(self.entries)) if target.exists() else None
        if snapshot:
            copy(target, self.directory / snapshot)
        self.entries[str(target)] = snapshot
        self._save()

    def put(self, target: Path, source: Path | None):
        self.monitor(target)
        replace(target, source)

    def write(self, target: Path, data: bytes):
        self.monitor(target)
        atomic_write(target, data)

    def backup(self, path: Path) -> str | None:
        if not path.exists():
            return None
        self.backups.mkdir(mode=0o700, parents=True, exist_ok=True)
        target = self.backups / f"{uuid.uuid4().hex[:12]}-{path.name}"
        copy(path, target)
        return str(target)

    def recover(self):
        if not self.record.exists():
            return False
        self.log("Rolling back managed changes…")
        record = json.loads(self.record.read_text())
        if record["layout"]:
            from .panels import shell, wait_ready
            shell("stop")
        try:
            for path, snapshot in reversed(record["paths"].items()):
                replace(Path(path), self.directory / snapshot if snapshot else None)
        finally:
            if record["layout"]:
                shell("start")
                wait_ready()
        if record.get("wallpaper"):
            from . import panels, wallpaper
            if not record["layout"]:
                panels.wait_ready()
            wallpaper.write(record["wallpaper"])
        if record.get("paused"):
            try:
                subprocess.run(["systemctl", "--user", "daemon-reload"], check=True, timeout=15)
                subprocess.run(["systemctl", "--user", "start", *record["paused"]], check=True, timeout=15)
            except (OSError, subprocess.SubprocessError):
                self.log("Sign out and back in to restart the restored user services.")
        self.record.unlink()
        shutil.rmtree(self.directory, ignore_errors=True)
        self.log("Restored the previous files and settings.")
        return True

    def __enter__(self):
        if self.record.exists():
            raise StoreError("An interrupted operation needs recovery. Run setup-store rollback first.")
        if self.directory.exists():
            shutil.rmtree(self.directory)
        self.directory.mkdir(mode=0o700, parents=True)
        return self

    def __exit__(self, kind, error, trace):
        if kind is not None:
            for callback in reversed(self.callbacks):
                try:
                    callback()
                except Exception as exc:
                    self.log(f"Legacy rollback failed: {exc}")
            try:
                self.recover()
            except Exception as exc:
                raise StoreError(f"{error}. Recovery incomplete: {exc}. Run setup-store rollback.") from error
        self.record.unlink(missing_ok=True)
        shutil.rmtree(self.directory, ignore_errors=True)


def read(path: Path) -> bytes:
    return path.read_bytes() if path.is_file() else b""


def keys(contents: bytes) -> dict[str, str]:
    """Use the stored (escaped) spelling of KConfig groups and keys, including nested groups."""
    group, entries = "", {}
    for line in contents.decode("utf-8").splitlines():
        if line.startswith("[") and line.endswith("]"):
            group = line
        elif "=" in line and not line.startswith(("#", ";")):
            key, value = line.split("=", 1)
            entries[group + "\n" + key] = value
    return entries


def patch(contents: bytes, updates: dict[str, str | None], original: bytes = b"") -> bytes:
    remaining = dict(updates)
    if not remaining:
        return contents
    lines = []
    group = ""
    def append_missing():
        trailing = bool(lines and not lines[-1])
        if trailing:
            lines.pop()
        for full, val in list(remaining.items()):
            header, key = full.split("\n", 1)
            if header == group:
                if val is not None:
                    lines.append(key + "=" + val)
                del remaining[full]
        if trailing:
            lines.append("")
    for line in contents.decode("utf-8").splitlines():
        if line.startswith("[") and line.endswith("]"):
            append_missing()
            group = line
        elif "=" in line:
            key, _ = line.split("=", 1)
            full = group + "\n" + key
            if full in remaining:
                val = remaining.pop(full)
                if val is None:
                    continue
                line = key + "=" + val
        lines.append(line)
    append_missing()
    for header in dict.fromkeys(k.split("\n", 1)[0] for k in remaining):
        group = header
        if any(k.startswith(group + "\n") and v is not None for k, v in remaining.items()):
            lines.extend(["", header])
        append_missing()
    # Drop an empty section only if this component introduced it. Preserve
    # pre-existing empty sections, comments and sections added by the user.
    introduced = {k.split("\n", 1)[0] for k in updates} - set(original.decode().splitlines())
    result = []
    occupied = False
    for line in reversed(lines):
        if line.startswith("[") and line.endswith("]"):
            if not occupied and line in introduced:
                if result and not result[-1]:
                    result.pop()
                continue
            occupied = False
        elif line:
            occupied = True
        result.append(line)
    return ("\n".join(reversed(result)).rstrip() + "\n").encode()


def setting_changes(before, after, previous, backup, alternatives):
    old, new = keys(before), keys(after)
    changes = dict(previous.get("changes", {}))
    for key in sorted(set(old) | set(new)):
        choices = alternatives.get(key, [])
        if old.get(key) == new.get(key) and new.get(key) not in choices:
            continue
        delta = changes.get(key, {})
        start = old.get(key)
        if delta and start in [delta["applied"], *delta.get("variants", [])]:
            start = delta["before"]
        changes[key] = {"before": start, "applied": new.get(key), "variants": choices}
    # A reconfiguration after another writer changed the file must not grant us the
    # right to restore its *original* bytes. Revert individual keys in that case.
    exact = not previous or previous.get("digest") == hashlib.sha256(before).hexdigest()
    return {"backup": previous.get("backup", backup), "changes": changes,
            "original": previous.get("original") if previous else hashlib.sha256(before).hexdigest(),
            "text": alternatives.get("$text", []),
            "digest": hashlib.sha256(after).hexdigest() if exact else ""}


def restore_settings(journal, path, record):
    current = read(path)
    backup = Path(record["backup"]) if record["backup"] else None
    if backup:
        if not backup.is_file() or backup.is_symlink():
            raise StoreError(f"Missing backup for {path}: {backup}")
        if record.get("original") and hashlib.sha256(backup.read_bytes()).hexdigest() != record["original"]:
            raise StoreError(f"Backup for {path.name} has changed. Restore {backup} before continuing.")
    if (hashlib.sha256(current).hexdigest() == record["digest"]
            or current.decode().strip() in record.get("text", [])):
        journal.put(path, backup)
        return
    # A desktop application or the user edited the file. Restore only keys we still recognize.
    values = keys(current)
    changes = {}
    for key, delta in record["changes"].items():
        if values.get(key) in [delta["applied"], *delta.get("variants", [])]:
            changes[key] = delta["before"]
        else:
            journal.log(f"Keeping your later change to {path.name} • {key.splitlines()[-1]}")
    if changes:
        original = backup.read_bytes() if backup else b""
        result = patch(current, changes, original)
        if not backup and not result.strip():
            journal.put(path, None)
        elif backup and keys(result) == keys(original) and (
                {s for s in result.decode().splitlines() if s and "=" not in s}
                == {s for s in original.decode().splitlines() if s and "=" not in s}):
            journal.put(path, backup)
        else:
            journal.write(path, result)
