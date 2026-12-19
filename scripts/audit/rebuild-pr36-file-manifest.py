#!/usr/bin/env python3
"""Rebuild the 36-PR file manifest against exact GitHub base/head trees.

The receiver SHA is recorded separately so every PR path can be classified
against the current Staging tree without rewriting the PR's own provenance.
Renames are represented as delete+add so old/new object identities stay clear.
"""
from __future__ import annotations

import datetime as dt
import hashlib
import json
import os
import pathlib
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
REPO = os.environ.get("GITHUB_REPOSITORY", "dlice8888/dlice-landing-page")
RECEIVER_SHA = os.environ.get(
    "PR36_RECEIVER_SHA", "61a099637b53a5f529e8e7dc833ad9ac103ae822"
)
PARTS = [
    ROOT / "docs/audit/PR36_CHANGED_FILE_MANIFEST_20261213_PART1.json",
    ROOT / "docs/audit/PR36_CHANGED_FILE_MANIFEST_20261213_PART2.json",
    ROOT / "docs/audit/PR36_CHANGED_FILE_MANIFEST_20261213_PART3.json",
]
OUTPUT = ROOT / "docs/audit/PR36_FILE_MANIFEST_20261219.json"


def run(args: list[str], *, input_bytes: bytes | None = None) -> bytes:
    result = subprocess.run(
        args, cwd=ROOT, input=input_bytes, stdout=subprocess.PIPE,
        stderr=subprocess.PIPE, check=False
    )
    if result.returncode:
        sys.stderr.write(result.stderr.decode("utf-8", errors="replace"))
        raise RuntimeError(f"command failed ({result.returncode}): {' '.join(args)}")
    return result.stdout


def ensure_commit(sha: str) -> None:
    if subprocess.run(
        ["git", "cat-file", "-e", f"{sha}^{{commit}}"], cwd=ROOT,
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL
    ).returncode == 0:
        return
    run(["git", "fetch", "--no-tags", "origin", sha])
    run(["git", "cat-file", "-e", f"{sha}^{{commit}}"])


def parse_raw_diff(raw: bytes) -> list[dict]:
    fields = raw.split(b"\0")
    out = []
    i = 0
    while i + 1 < len(fields):
        meta = fields[i].decode("utf-8", errors="surrogateescape")
        path = fields[i + 1].decode("utf-8", errors="surrogateescape")
        i += 2
        if not meta:
            continue
        parts = meta[1:].split()
        if len(parts) != 5:
            raise RuntimeError(f"unexpected --raw record: {meta!r}")
        old_mode, new_mode, old_sha, new_sha, status = parts
        out.append({
            "path": path,
            "status": status[0],
            "status_detail": status,
            "old_mode": old_mode,
            "new_mode": new_mode,
            "old_object_sha": None if set(old_sha) == {"0"} else old_sha,
            "new_object_sha": None if set(new_sha) == {"0"} else new_sha,
        })
    return out


def tree_object(receiver_sha: str, path: str) -> dict | None:
    spec = ":(literal)" + path
    raw = run(["git", "ls-tree", "-z", receiver_sha, "--", spec])
    if not raw:
        return None
    record = raw.split(b"\0", 1)[0]
    if not record:
        return None
    metadata = record.split(b"\t", 1)[0].decode()
    mode, object_type, sha = metadata.split()
    return {"mode": mode, "type": object_type, "sha": sha}


def blob_sizes(shas: set[str]) -> dict[str, int | None]:
    if not shas:
        return {}
    payload = ("\n".join(sorted(shas)) + "\n").encode()
    raw = run([
        "git", "cat-file",
        "--batch-check=%(objectname) %(objecttype) %(objectsize)"
    ], input_bytes=payload)
    result: dict[str, int | None] = {}
    for line in raw.decode().splitlines():
        parts = line.split()
        if len(parts) == 2 and parts[1] == "missing":
            result[parts[0]] = None
            continue
        if len(parts) != 3 or parts[1] != "blob":
            raise RuntimeError(f"expected blob object, got: {line}")
        result[parts[0]] = int(parts[2])
    return result


def main() -> None:
    if not (ROOT / ".git").exists():
        raise RuntimeError("repository checkout not found")
    ids: set[int] = set()
    for path in PARTS:
        with path.open(encoding="utf-8") as handle:
            part = json.load(handle)
        ids.update(int(value) for value in part["pull_requests"])
    pr_ids = sorted(ids)
    ensure_commit(RECEIVER_SHA)

    manifest = {
        "generated_at": dt.datetime.now(dt.timezone.utc).isoformat(),
        "repository": REPO,
        "receiver": {"ref": "staging", "sha": RECEIVER_SHA},
        "cohort_size": len(pr_ids),
        "comparison": "each PR current base SHA -> current head SHA; receiver object identity is recorded against the exact Staging receiver tree",
        "rename_detection": "disabled; renames are represented as one delete and one add",
        "fingerprint_algorithm": "SHA-256 of git diff --binary --no-ext-diff --no-renames for the individual path",
        "object_note": "For gitlinks (mode 160000), blob SHA and byte size are null; the gitlink commit SHA is recorded separately.",
        "pull_requests": [],
    }

    for pr_number in pr_ids:
        metadata = json.loads(run([
            "gh", "api", f"repos/{REPO}/pulls/{pr_number}"
        ]).decode())
        base_sha = metadata["base"]["sha"]
        head_sha = metadata["head"]["sha"]
        ensure_commit(base_sha)

        ref = f"refs/remotes/origin/pr36-head/{pr_number}"
        run(["git", "fetch", "--no-tags", "origin", f"refs/pull/{pr_number}/head:{ref}"])
        fetched_head = run(["git", "rev-parse", ref]).decode().strip()
        if fetched_head != head_sha:
            raise RuntimeError(
                f"PR #{pr_number} head changed during snapshot: API={head_sha}, fetched={fetched_head}"
            )

        raw = run([
            "git", "diff", "--raw", "--no-abbrev", "--no-renames", "-z",
            base_sha, head_sha
        ])
        entries = parse_raw_diff(raw)
        receiver_objects = {
            entry["path"]: tree_object(RECEIVER_SHA, entry["path"])
            for entry in entries
        }

        blob_shas: set[str] = set()
        for entry in entries:
            for side in ("old", "new"):
                mode = entry[f"{side}_mode"]
                sha = entry[f"{side}_object_sha"]
                if sha and mode != "160000":
                    blob_shas.add(sha)
            receiver = receiver_objects[entry["path"]]
            if receiver and receiver["type"] == "blob":
                blob_shas.add(receiver["sha"])

        sizes = blob_sizes(blob_shas)
        missing_blobs = [sha for sha, size in sizes.items() if size is None]
        if missing_blobs:
            raise RuntimeError(
                "blob objects unavailable (not gitlinks): " + ", ".join(missing_blobs[:10])
            )

        for entry in entries:
            path = entry["path"]
            for side in ("old", "new"):
                mode = entry[f"{side}_mode"]
                sha = entry[f"{side}_object_sha"]
                is_gitlink = mode == "160000" and sha is not None
                entry[f"{side}_blob_sha"] = None if is_gitlink else sha
                entry[f"{side}_gitlink_sha"] = sha if is_gitlink else None
                entry[f"{side}_size_bytes"] = (
                    None if is_gitlink or sha is None else sizes[sha]
                )

            receiver = receiver_objects[path]
            entry["receiver_blob_sha"] = (
                receiver["sha"] if receiver and receiver["type"] == "blob" else None
            )
            entry["receiver_gitlink_sha"] = (
                receiver["sha"] if receiver and receiver["type"] == "commit" else None
            )
            entry["receiver_size_bytes"] = (
                sizes.get(receiver["sha"])
                if receiver and receiver["type"] == "blob" else None
            )
            receiver_object_sha = receiver["sha"] if receiver else None
            if receiver_object_sha == entry["new_object_sha"]:
                entry["receiver_relation"] = "SAME_AS_PR_HEAD"
            elif receiver is None:
                entry["receiver_relation"] = "ABSENT_FROM_STAGING"
            else:
                entry["receiver_relation"] = "DIFFERS_FROM_PR_HEAD"

            patch = run([
                "git", "--literal-pathspecs", "diff", "--binary",
                "--no-ext-diff", "--no-renames", base_sha, head_sha, "--", path
            ])
            entry["patch_sha256"] = hashlib.sha256(patch).hexdigest()

        manifest["pull_requests"].append({
            "number": pr_number,
            "state": metadata["state"],
            "merged": metadata.get("merged_at") is not None,
            "title": metadata["title"],
            "base_ref": metadata["base"]["ref"],
            "base_sha": base_sha,
            "head_ref": metadata["head"]["ref"],
            "head_sha": head_sha,
            "github_changed_files": metadata.get("changed_files"),
            "file_count": len(entries),
            "files": entries,
        })
        print(f"PR #{pr_number}: {len(entries)} exact base/head file deltas")

    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    total = sum(pr["file_count"] for pr in manifest["pull_requests"])
    print(f"Wrote {OUTPUT.relative_to(ROOT)}: {len(pr_ids)} PRs, {total} path deltas")


if __name__ == "__main__":
    main()
