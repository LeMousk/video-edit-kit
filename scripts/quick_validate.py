#!/usr/bin/env python3
"""quick_validate.py — fast smoke test for the video editor pipeline.

Usage:
    python scripts/quick_validate.py                    # validate all projects + run smoke tests
    python scripts/quick_validate.py projects/2026-05-06_foo  # validate one project
    python scripts/quick_validate.py --schema-only      # just validate JSON schemas exist + parse

Exit code 0 if everything passes, non-zero otherwise.
"""

from __future__ import annotations
import json
import sys
import subprocess
import tempfile
import shutil
import os
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
SCHEMAS = REPO / "schemas"
TOOLS = REPO / "scripts"
PROJECTS = REPO / "projects"

GREEN = "\033[92m"
YELLOW = "\033[93m"
RED = "\033[91m"
RESET = "\033[0m"


def info(msg: str) -> None:
    print(f"  {msg}")


def ok(msg: str) -> None:
    print(f"  {GREEN}[OK]{RESET} {msg}")


def warn(msg: str) -> None:
    print(f"  {YELLOW}[WARN]{RESET} {msg}")


def fail(msg: str) -> None:
    print(f"  {RED}[FAIL]{RESET} {msg}")


# ── 1. JSON schemas load and are valid ───────────────────────────────────────
def check_schemas() -> tuple[bool, dict, dict]:
    print("\n[1/4] Loading JSON schemas")
    project_schema_path = SCHEMAS / "project.schema.json"
    beats_schema_path = SCHEMAS / "beats_plan.schema.json"

    if not project_schema_path.exists():
        fail(f"Missing: {project_schema_path}")
        return False, {}, {}
    if not beats_schema_path.exists():
        fail(f"Missing: {beats_schema_path}")
        return False, {}, {}

    try:
        project_schema = json.loads(project_schema_path.read_text(encoding="utf-8"))
        beats_schema = json.loads(beats_schema_path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as e:
        fail(f"Schema parse error: {e}")
        return False, {}, {}

    try:
        import jsonschema
    except ImportError:
        warn("jsonschema not installed — pip install -r scripts/requirements.txt")
        return False, project_schema, beats_schema

    try:
        jsonschema.Draft7Validator.check_schema(project_schema)
        jsonschema.Draft7Validator.check_schema(beats_schema)
    except jsonschema.SchemaError as e:
        fail(f"Schema is invalid: {e.message}")
        return False, project_schema, beats_schema

    ok("project.schema.json valid")
    ok("beats_plan.schema.json valid")
    return True, project_schema, beats_schema


# ── 2. Validate every project's project.json + beats_plan.json ───────────────
def validate_project(project_dir: Path, project_schema: dict, beats_schema: dict) -> bool:
    import jsonschema

    project_json = project_dir / "project.json"
    beats_json = project_dir / "beats_plan.json"
    all_ok = True

    if not project_json.exists():
        fail(f"{project_dir.name}: missing project.json")
        return False
    try:
        data = json.loads(project_json.read_text(encoding="utf-8"))
        jsonschema.validate(data, project_schema)
        ok(f"{project_dir.name}/project.json")
    except json.JSONDecodeError as e:
        fail(f"{project_dir.name}/project.json: parse error: {e}")
        all_ok = False
    except jsonschema.ValidationError as e:
        fail(f"{project_dir.name}/project.json: {e.message} at {list(e.path)}")
        all_ok = False

    if beats_json.exists():
        try:
            data = json.loads(beats_json.read_text(encoding="utf-8"))
            jsonschema.validate(data, beats_schema)
            ok(f"{project_dir.name}/beats_plan.json")
        except json.JSONDecodeError as e:
            fail(f"{project_dir.name}/beats_plan.json: parse error: {e}")
            all_ok = False
        except jsonschema.ValidationError as e:
            fail(f"{project_dir.name}/beats_plan.json: {e.message} at {list(e.path)}")
            all_ok = False
    else:
        info(f"{project_dir.name}: beats_plan.json not present (ok for cut-only)")

    return all_ok


def check_all_projects(project_schema: dict, beats_schema: dict, target: Path | None) -> bool:
    print("\n[2/4] Validating projects against schemas")
    if target:
        if not target.exists():
            fail(f"Project not found: {target}")
            return False
        return validate_project(target, project_schema, beats_schema)

    if not PROJECTS.exists():
        info("No projects/ directory — nothing to validate")
        return True

    projects = [p for p in PROJECTS.iterdir() if p.is_dir() and not p.name.startswith("_")]
    if not projects:
        info("No projects to validate")
        return True

    all_ok = True
    for p in projects:
        all_ok = validate_project(p, project_schema, beats_schema) and all_ok
    return all_ok


# ── 3. PowerShell syntax check on all .ps1 files ─────────────────────────────
def check_powershell_syntax() -> bool:
    print("\n[3/4] PowerShell syntax check")
    if not shutil.which("powershell") and not shutil.which("pwsh"):
        warn("PowerShell not on PATH; skipping")
        return True

    ps1_files = list(TOOLS.glob("*.ps1"))
    if not ps1_files:
        info("No .ps1 files found")
        return True

    ps_exe = shutil.which("pwsh") or shutil.which("powershell")
    all_ok = True
    for f in ps1_files:
        check = (
            f"$tokens=$null;$errors=$null;"
            f"[System.Management.Automation.Language.Parser]::ParseFile("
            f"'{str(f).replace(chr(39), chr(39)+chr(39))}',[ref]$tokens,[ref]$errors)|Out-Null;"
            "if($errors.Count -gt 0){$errors|ForEach-Object{Write-Host $_.Message};exit 1}else{exit 0}"
        )
        try:
            result = subprocess.run(
                [ps_exe, "-NoProfile", "-NonInteractive", "-Command", check],
                capture_output=True, text=True, timeout=30,
            )
            if result.returncode == 0:
                ok(f"{f.name}")
            else:
                fail(f"{f.name}: {result.stdout.strip() or result.stderr.strip()}")
                all_ok = False
        except subprocess.TimeoutExpired:
            warn(f"{f.name}: parser timeout")
            all_ok = False
    return all_ok


# ── 4. Smoke test: create + update a synthetic project ───────────────────────
def smoke_test_project_lifecycle(project_schema: dict) -> bool:
    print("\n[4/4] Smoke test: create + update project state")
    import jsonschema

    tmp = Path(tempfile.mkdtemp(prefix="ve_smoke_"))
    try:
        # Build a minimal valid project.json by hand (no need to invoke .ps1 in this test)
        sample = {
            "version": 1,
            "slug": "smoke-test",
            "name": "2026-05-06_smoke-test",
            "created_at": "2026-05-06T12:00:00Z",
            "source": {
                "original_name": "test.mp4",
                "path": "source/test.mp4",
                "absolute_path": str(tmp / "source" / "test.mp4"),
                "hash_sha256": "0" * 64,
                "size_bytes": 1024,
            },
            "media": {
                "width": 1920, "height": 1080,
                "fps": 30, "duration": 10.0, "aspect": "16:9",
            },
            "mode": "cut-only",
            "subtitles": {"enabled": False, "style": None},
            "transcription": {"provider": "elevenlabs", "fallback_used": False},
            "metrics": {
                "api_cost_usd": 0, "transcribe_seconds": 0, "cut_seconds": 0,
                "render_seconds": 0, "raw_duration": 10.0,
                "edited_duration": None, "final_duration": None,
            },
            "events": [{"ts": "2026-05-06T12:00:00Z", "phase": "init", "level": "info", "message": "smoke"}],
            "checklist": {
                "duration_verified": False, "audio_present": False,
                "silences_reviewed": False, "overlays_present": False,
                "alpha_verified": False, "subtitles_synced_or_skipped": False,
                "verify_frames_extracted": False, "codec_verified": False,
                "files_in_project_folder": True, "temp_paths_documented": False,
            },
        }
        try:
            jsonschema.validate(sample, project_schema)
            ok("synthetic project.json validates against schema")
        except jsonschema.ValidationError as e:
            fail(f"synthetic project failed: {e.message}")
            return False

        # Round-trip: write, read, mutate, validate again
        pj = tmp / "project.json"
        pj.write_text(json.dumps(sample, indent=2), encoding="utf-8")
        loaded = json.loads(pj.read_text(encoding="utf-8"))
        loaded["checklist"]["alpha_verified"] = True
        loaded["events"].append({"ts": "2026-05-06T12:01:00Z", "phase": "render", "level": "info", "message": "test"})
        try:
            jsonschema.validate(loaded, project_schema)
            ok("mutated project.json still validates")
        except jsonschema.ValidationError as e:
            fail(f"mutation broke schema: {e.message}")
            return False

        return True
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


# ── main ─────────────────────────────────────────────────────────────────────
def main() -> int:
    args = sys.argv[1:]
    schema_only = "--schema-only" in args
    target = None
    for a in args:
        if not a.startswith("--"):
            target = Path(a).resolve()

    print("Video Editor Kit — Quick Validation")
    print("=" * 40)

    schemas_ok, project_schema, beats_schema = check_schemas()
    if not schemas_ok:
        return 1

    if schema_only:
        print(f"\n{GREEN}Schema-only validation passed.{RESET}")
        return 0

    projects_ok = check_all_projects(project_schema, beats_schema, target)
    ps_ok = check_powershell_syntax()
    smoke_ok = smoke_test_project_lifecycle(project_schema)

    print("\n" + "=" * 40)
    if schemas_ok and projects_ok and ps_ok and smoke_ok:
        print(f"{GREEN}All checks passed.{RESET}")
        return 0
    print(f"{RED}Some checks failed.{RESET}")
    return 1


if __name__ == "__main__":
    sys.exit(main())
