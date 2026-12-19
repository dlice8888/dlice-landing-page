#!/usr/bin/env python3
"""Build a source-to-applied migration provenance manifest from exact files."""
from __future__ import annotations

import collections
import datetime as dt
import hashlib
import json
import os
import pathlib
import re
import subprocess

ROOT = pathlib.Path(__file__).resolve().parents[2]
RECEIVER_SHA = os.environ.get(
    "PR36_RECEIVER_SHA", "61a099637b53a5f529e8e7dc833ad9ac103ae822"
)
HISTORY = ROOT / "docs/audit/SUPABASE_APPLIED_MIGRATIONS_20261219.json"
OUTPUT = ROOT / "docs/audit/SUPABASE_MIGRATION_PROVENANCE_20261219.json"
MIGRATIONS = ROOT / "supabase/migrations"

IDENT = r"([a-z_][\w$]*)(?![\w$\.])"
PATTERNS = {
    "creates_tables": re.compile(r"\bCREATE\s+(?:UNLOGGED\s+)?TABLE\s+(?:IF\s+NOT\s+EXISTS\s+)?(?:(public|auth)\.)?" + IDENT, re.I),
    "alters_tables": re.compile(r"\bALTER\s+TABLE\s+(?:IF\s+EXISTS\s+)?(?:ONLY\s+)?(?:(public|auth)\.)?" + IDENT, re.I),
    "creates_functions": re.compile(r"\bCREATE\s+(?:OR\s+REPLACE\s+)?(?:FUNCTION|PROCEDURE)\s+(?:(public|auth)\.)?" + IDENT, re.I),
    "references_tables": re.compile(r"\b(?:REFERENCES|FROM|JOIN|INSERT\s+INTO|UPDATE|DELETE\s+FROM|TRUNCATE\s+TABLE)\s+(public|auth)\.([a-z_][\w$]*)(?![\w$\.])", re.I),
    "references_functions": re.compile(r"\b(public|auth)\.([a-z_][\w$]*)\s*\(", re.I),
}


def run(args: list[str]) -> str:
    result = subprocess.run(args, cwd=ROOT, text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if result.returncode:
        raise RuntimeError(result.stderr.strip() or "command failed: " + " ".join(args))
    return result.stdout.strip()


def object_names(pattern: re.Pattern, sql: str, *, default_schema: bool = False) -> list[str]:
    values = set()
    for schema, name in pattern.findall(sql):
        values.add(f"{(schema or 'public').lower()}.{name.lower()}" if default_schema else f"{schema.lower()}.{name.lower()}")
    return sorted(values)


def main() -> None:
    history_snapshot = json.loads(HISTORY.read_text(encoding="utf-8"))
    if history_snapshot["supabase_project_ref"] != "higoadrzxnhzbbwhdbmh":
        raise RuntimeError("unexpected Supabase project reference")
    applied_rows = history_snapshot["migrations"]
    applied_by_version: dict[str, list[dict]] = collections.defaultdict(list)
    for row in applied_rows:
        applied_by_version[str(row["version"])].append(row)

    files = sorted(MIGRATIONS.glob("*.sql"))
    by_version: dict[str, list[pathlib.Path]] = collections.defaultdict(list)
    raw_by_path: dict[str, bytes] = {}
    for path in files:
        version = path.name[:14]
        if not re.fullmatch(r"\d{14}", version):
            raise RuntimeError(f"invalid migration version prefix: {path.name}")
        by_version[version].append(path)
        raw_by_path[path.relative_to(ROOT).as_posix()] = path.read_bytes()

    duplicate_versions = {
        version: [p.name for p in paths]
        for version, paths in by_version.items() if len(paths) > 1
    }
    applied_versions = set(applied_by_version)
    source_versions = set(by_version)
    applied_without_source = sorted(applied_versions - source_versions)
    duplicate_sql: dict[str, list[str]] = collections.defaultdict(list)
    parsed: list[dict] = []

    for path in files:
        relative = path.relative_to(ROOT).as_posix()
        raw = raw_by_path[relative]
        sql = raw.decode("utf-8", errors="replace")
        version = path.name[:14]
        source_suffix = path.name[15:-4]
        source_stem = path.name[:-4]
        sha256 = hashlib.sha256(raw).hexdigest()
        duplicate_sql[sha256].append(relative)
        git_blob_sha = run(["git", "rev-parse", f"{RECEIVER_SHA}:{relative}"])

        creates_tables = object_names(PATTERNS["creates_tables"], sql, default_schema=True)
        alters_tables = object_names(PATTERNS["alters_tables"], sql, default_schema=True)
        creates_functions = object_names(PATTERNS["creates_functions"], sql, default_schema=True)
        references_tables = object_names(PATTERNS["references_tables"], sql)
        references_functions = object_names(PATTERNS["references_functions"], sql)
        references_functions = sorted(
            set(references_functions) - set(creates_functions) - set(references_tables)
        )

        history = applied_by_version.get(version, [])
        name_relation = None
        if len(history) > 1:
            relation = "DUPLICATE_APPLIED_VERSION"
        elif not history:
            relation = "PENDING_SOURCE_ONLY"
        else:
            history_name = history[0].get("name", "")
            if history_name == source_stem:
                name_relation = "EXACT_FULL_FILENAME_STEM"
            elif history_name == source_suffix:
                name_relation = "EXACT_SOURCE_SUFFIX"
            elif re.fullmatch(r"\d{14}_" + re.escape(source_suffix), history_name):
                name_relation = "LEGACY_TIMESTAMP_ALIAS"
            else:
                name_relation = "NAME_DIVERGENCE"
            relation = "APPLIED_VERSION_MATCH"

        parsed.append({
            "version": version,
            "source_path": relative,
            "source_name": source_suffix,
            "source_stem": source_stem,
            "git_blob_sha": git_blob_sha,
            "source_size_bytes": len(raw),
            "sql_sha256": sha256,
            "history_records": history,
            "history_relation": relation,
            "history_name_relation": name_relation,
            "applied_body_sha256_verified": False if history else None,
            "creates_tables": creates_tables,
            "alters_tables": alters_tables,
            "creates_functions": creates_functions,
            "references_tables": references_tables,
            "references_functions": references_functions,
            "constraint_statement_count": len(re.findall(r"\bADD\s+CONSTRAINT\b", sql, re.I)),
            "index_statement_count": len(re.findall(r"\bCREATE\s+(?:UNIQUE\s+)?INDEX\b", sql, re.I)),
            "grant_statement_count": len(re.findall(r"\bGRANT\b", sql, re.I)),
            "revoke_statement_count": len(re.findall(r"\bREVOKE\b", sql, re.I)),
            "rls_enable_count": len(re.findall(r"\bENABLE\s+ROW\s+LEVEL\s+SECURITY\b", sql, re.I)),
            "rls_force_count": len(re.findall(r"\bFORCE\s+ROW\s+LEVEL\s+SECURITY\b", sql, re.I)),
            "policy_statement_count": len(re.findall(r"\bCREATE\s+POLICY\b", sql, re.I)),
            "security_definer_count": len(re.findall(r"\bSECURITY\s+DEFINER\b", sql, re.I)),
            "search_path_setting_count": len(re.findall(r"\bSET\s+search_path\b", sql, re.I)),
        })

    providers: dict[tuple[str, str], str] = {}
    for entry in parsed:
        dependencies = set()
        resolved_tables = []
        resolved_functions = []
        external = []
        for name in entry["references_tables"]:
            provider = providers.get(("table", name))
            if provider and provider != entry["version"]:
                dependencies.add(provider)
                resolved_tables.append({"object": name, "provider_version": provider})
            elif not provider:
                external.append({"kind": "table", "object": name})
        for name in entry["references_functions"]:
            provider = providers.get(("function", name))
            if provider and provider != entry["version"]:
                dependencies.add(provider)
                resolved_functions.append({"object": name, "provider_version": provider})
            elif not provider:
                external.append({"kind": "function", "object": name})
        entry["resolved_table_dependencies"] = resolved_tables
        entry["resolved_function_dependencies"] = resolved_functions
        entry["depends_on_source_migration_versions"] = sorted(dependencies)
        entry["external_or_unresolved_schema_objects"] = sorted(
            external, key=lambda item: (item["kind"], item["object"])
        )
        for name in entry["creates_tables"] + entry["alters_tables"]:
            providers[("table", name)] = entry["version"]
        for name in entry["creates_functions"]:
            providers[("function", name)] = entry["version"]

    fingerprint_groups = {
        sha: paths for sha, paths in duplicate_sql.items() if len(paths) > 1
    }
    for entry in parsed:
        entry["duplicate_sql_fingerprint"] = len(duplicate_sql[entry["sql_sha256"]]) > 1
        entry["duplicate_sql_paths"] = fingerprint_groups.get(entry["sql_sha256"], [])

    pending = [entry for entry in parsed if entry["history_relation"] == "PENDING_SOURCE_ONLY"]
    matched = [entry for entry in parsed if entry["history_relation"] == "APPLIED_VERSION_MATCH"]
    name_relations = collections.Counter(
        entry["history_name_relation"] or "PENDING" for entry in parsed
    )
    manifest = {
        "generated_at": dt.datetime.now(dt.timezone.utc).isoformat(),
        "repository": os.environ.get("GITHUB_REPOSITORY", "dlice8888/dlice-landing-page"),
        "receiver_staging_sha": RECEIVER_SHA,
        "supabase_project_ref": history_snapshot["supabase_project_ref"],
        "applied_history_snapshot_date": history_snapshot["captured_at"],
        "source_file_count": len(parsed),
        "applied_history_count": len(applied_rows),
        "source_applied_version_matches": len(matched),
        "source_only_pending_count": len(pending),
        "applied_without_source_count": len(applied_without_source),
        "duplicate_source_version_count": len(duplicate_versions),
        "duplicate_sql_fingerprint_group_count": len(fingerprint_groups),
        "history_name_relation_counts": dict(name_relations),
        "applied_without_source_versions": applied_without_source,
        "duplicate_source_versions": duplicate_versions,
        "duplicate_sql_fingerprints": fingerprint_groups,
        "dependency_extraction": "best-effort schema-qualified lexical SQL identifier scan; semantic review remains authoritative",
        "applied_body_checksum_note": "Supabase migration history exposes version/name but not the applied SQL body checksum; sql_sha256 identifies current source bytes and does not prove historical body equality.",
        "migrations": parsed,
    }
    OUTPUT.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(
        f"source={len(parsed)} applied={len(applied_rows)} matched={len(matched)} "
        f"pending={len(pending)} applied_without_source={len(applied_without_source)} "
        f"duplicate_versions={len(duplicate_versions)} duplicate_sql_groups={len(fingerprint_groups)}"
    )
    print(f"history_name_relations={dict(name_relations)}")
    print(f"Wrote {OUTPUT.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
