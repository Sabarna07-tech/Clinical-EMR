"""Pluggable file storage for report uploads.

Report bytes must survive container redeploys, so uploads go behind a small
``StorageBackend`` abstraction instead of the ephemeral local disk:

* ``LocalStorage`` — writes under ``uploads/reports/`` (unchanged dev behavior).
* ``SupabaseStorage`` — writes to a Supabase Storage (S3-compatible) bucket.

Stored references are opaque strings kept in ``ReportRecord.file_path``:

* object refs are scheme-prefixed ``supabase:<bucket>/<key>``;
* local refs stay **bare filesystem paths** — byte-identical to what older rows
  already hold, so legacy rows keep downloading via the local backend.

``get_storage()`` returns a :class:`DispatchStorage` that *writes* via the
configured backend (``STORAGE_BACKEND``) but *reads/deletes* by routing on the
ref's scheme, so switching prod to object storage never orphans old local rows.
It is a FastAPI dependency, so tests can inject a fake backend via
``app.dependency_overrides``.

PHI note: downloads stream through the app behind the existing auth checks; we
deliberately do not hand out signed URLs. Never log refs or file contents.
"""
from __future__ import annotations

import os
from abc import ABC, abstractmethod
from functools import lru_cache
from pathlib import Path
from typing import Callable

# Object refs look like ``supabase:<bucket>/<key>``. Anything else (a bare path
# or a legacy value) is treated as local — this also dodges the Windows
# drive-letter colon (``C:\...``) that a naive ``split(":")`` would mis-scheme.
OBJECT_SCHEME = "supabase"

# Matches the historical UPLOAD_DIR in routers/reports.py (backend/api/uploads/reports).
DEFAULT_LOCAL_ROOT = Path(__file__).resolve().parents[1] / "uploads" / "reports"


class StorageBackend(ABC):
    """Persist and retrieve opaque file blobs by a backend-specific ref."""

    @abstractmethod
    def save(self, key: str, content: bytes, content_type: str | None = None) -> str:
        """Store ``content`` under ``key`` and return an opaque stored ref."""

    @abstractmethod
    def load(self, ref: str) -> bytes:
        """Return the bytes previously stored at ``ref``."""

    @abstractmethod
    def delete(self, ref: str) -> None:
        """Remove the object at ``ref`` (idempotent / best-effort)."""

    def local_path(self, ref: str) -> str | None:
        """Return a readable filesystem path for ``ref``, or None if remote.

        Lets the router serve local files with ``FileResponse`` (unchanged
        behavior) while object storage streams through the app.
        """
        return None


class LocalStorage(StorageBackend):
    """Filesystem-backed storage rooted at ``uploads/reports/`` (dev default)."""

    def __init__(self, root: Path | None = None) -> None:
        self.root = Path(root) if root else DEFAULT_LOCAL_ROOT

    def _path(self, ref: str) -> str:
        # New refs are bare paths; tolerate an explicit ``local:`` prefix too.
        return ref[len("local:"):] if ref.startswith("local:") else ref

    def save(self, key: str, content: bytes, content_type: str | None = None) -> str:
        self.root.mkdir(parents=True, exist_ok=True)
        path = self.root / key
        path.write_bytes(content)
        return str(path)

    def load(self, ref: str) -> bytes:
        return Path(self._path(ref)).read_bytes()

    def delete(self, ref: str) -> None:
        try:
            os.remove(self._path(ref))
        except FileNotFoundError:
            pass

    def local_path(self, ref: str) -> str | None:
        path = self._path(ref)
        return path if os.path.exists(path) else None


class SupabaseStorage(StorageBackend):
    """Supabase Storage (S3-compatible) backend.

    The bucket is embedded in the ref (``supabase:<bucket>/<key>``) so reads keep
    working even if the configured default bucket later changes.
    """

    def __init__(self, bucket: str, client=None) -> None:
        self.bucket = bucket
        self._client = client if client is not None else _make_supabase_client()

    @staticmethod
    def _split(ref: str) -> tuple[str, str]:
        body = ref[len(OBJECT_SCHEME) + 1:]  # strip "supabase:"
        bucket, _, key = body.partition("/")
        return bucket, key

    def save(self, key: str, content: bytes, content_type: str | None = None) -> str:
        self._client.storage.from_(self.bucket).upload(
            path=key,
            file=content,
            file_options={"content-type": content_type or "application/octet-stream"},
        )
        return f"{OBJECT_SCHEME}:{self.bucket}/{key}"

    def load(self, ref: str) -> bytes:
        bucket, key = self._split(ref)
        return self._client.storage.from_(bucket).download(key)

    def delete(self, ref: str) -> None:
        bucket, key = self._split(ref)
        self._client.storage.from_(bucket).remove([key])


class DispatchStorage(StorageBackend):
    """Writes via the configured backend; reads/deletes route by ref scheme.

    This is what keeps legacy local rows readable after prod switches to object
    storage: a ``supabase:`` ref goes to the object backend, everything else to
    the local backend.
    """

    def __init__(
        self,
        write: StorageBackend,
        *,
        local: StorageBackend,
        object_factory: Callable[[], StorageBackend],
    ) -> None:
        self._write = write
        self._local = local
        self._object_factory = object_factory
        self._object: StorageBackend | None = None

    def _object_backend(self) -> StorageBackend:
        if self._object is None:
            self._object = self._object_factory()
        return self._object

    def _for_ref(self, ref: str) -> StorageBackend:
        if ref.startswith(f"{OBJECT_SCHEME}:"):
            return self._object_backend()
        return self._local

    def save(self, key: str, content: bytes, content_type: str | None = None) -> str:
        return self._write.save(key, content, content_type)

    def load(self, ref: str) -> bytes:
        return self._for_ref(ref).load(ref)

    def delete(self, ref: str) -> None:
        self._for_ref(ref).delete(ref)

    def local_path(self, ref: str) -> str | None:
        return self._for_ref(ref).local_path(ref)


def _make_supabase_client():
    """Construct a Supabase client from env; raise clearly if unconfigured."""
    url = os.getenv("SUPABASE_URL")
    key = os.getenv("SUPABASE_KEY")
    if not url or not key:
        raise RuntimeError(
            "SUPABASE_URL and SUPABASE_KEY are required for STORAGE_BACKEND=supabase"
        )
    from supabase import create_client  # imported lazily — dev never needs it

    return create_client(url, key)


@lru_cache(maxsize=1)
def _build_object_storage() -> StorageBackend:
    """Configured object backend (cached so we reuse one client)."""
    bucket = os.getenv("STORAGE_BUCKET")
    if not bucket:
        raise RuntimeError("STORAGE_BUCKET is required for object storage")
    return SupabaseStorage(bucket=bucket)


def get_storage() -> StorageBackend:
    """FastAPI dependency: the storage facade for report file I/O.

    ``STORAGE_BACKEND`` selects the *write* backend (``local`` default,
    ``supabase``/``s3`` for object storage); reads always route by ref scheme.
    """
    local = LocalStorage()
    backend = os.getenv("STORAGE_BACKEND", "local").lower()
    write = _build_object_storage() if backend in ("supabase", "s3") else local
    return DispatchStorage(write, local=local, object_factory=_build_object_storage)
