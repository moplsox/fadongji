#!/usr/bin/env python3
"""Run ARC OPS from a clean copy without touching the player's settings or saves."""
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import uuid

ROOT = Path(__file__).resolve().parents[1]
ENGINE = os.environ.get("GODOT_BIN", "godot")
CASES = [
    ("ops_shots", "OPS_SHOTS"), ("ops_arms", "OPS_ARMS"),
    ("ops_maps", "ops maps"), ("ops_powers", "POWERS"),
    ("ops_match", "OPS_MATCH"), ("ops_live", "OPS_LIVE"),
    ("ops_ui", "ARC UI FAILURES 0"), ("ops_gun_skin", "OPS_GUN_SKIN OK"),
    ("ops_custom_map", "Custom map:"), ("ops_customization", "OPS_CUSTOM"),
    ("auto_rig", "AUTORIG 19/19"), ("walk_upgrade", "WALK_UPGRADE"),
    ("character_fit", "CHARACTER_FIT failures=0"), ("rig_layers", "RIG_LAYERS 97/97"),
    ("run_cycle", "RUN_CYCLE errors=0"),
]

def run(path, env, label, args, expected=""):
    p = subprocess.run([ENGINE, "--headless", "--path", str(path), *args], cwd=path,
                       stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=env, timeout=240)
    log = p.stdout.decode("utf8", errors="replace")
    failed = any(err in log for err in ("SCRIPT ERROR:", "ERROR:", "FAIL ", "ObjectDB instances were leaked"))
    if p.returncode or failed or expected not in log:
        print(label, "failed", log[-6000:], file=sys.stderr)
        raise SystemExit(1)
    lines = [line for line in log.splitlines() if expected and expected in line]
    print(label, lines[-1] if lines else "OK", flush=True)

def main():
    with tempfile.TemporaryDirectory(prefix="fieldworks-arc-") as temp:
        project = Path(temp) / "project"
        project.mkdir()
        for directory in ("assets", "scripts", "samples", "scenes", "tests"):
            shutil.copytree(ROOT / directory, project / directory,
                            ignore=shutil.ignore_patterns("*.blend1", "*.tmp", "*.blend", "*.uid", "*.import"))
        config = (ROOT / "project.godot").read_text()
        env = os.environ.copy()
        for var in ("XDG_DATA_HOME", "XDG_CACHE_HOME", "XDG_CONFIG_HOME"):
            env[var] = str(Path(temp) / var)
            Path(env[var]).mkdir()
        # Different project names isolate user:// on macOS as well as Linux.
        for index, (name, expected) in enumerate(CASES):
            isolated = config.replace('config/name="造物场 · Fieldworks"',
                                      f'config/name="Fieldworks_QA_{uuid.uuid4().hex}"')
            if isolated == config:
                raise ValueError("Cannot isolate project settings")
            (project / "project.godot").write_text(isolated)
            if index == 0:
                run(project, env, "import", ["--editor", "--quit"])
            args = ["--fixed-fps", "120", "--script", f"res://tests/test_{name}.gd"]
            run(project, env, name, args, expected)
            if name == "ops_customization":
                run(project, env, "restart", [*args, "--", "--reload"], "OPS_CUSTOM")

if __name__ == "__main__":
    main()
