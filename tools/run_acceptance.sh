#!/bin/sh
set -eu
PROJECT_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
GODOT_BIN=${GODOT_BIN:-godot}
QA_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/fieldworks-qa.XXXXXX")
export XDG_DATA_HOME="$QA_ROOT/data"
export XDG_CONFIG_HOME="$QA_ROOT/config"
export XDG_CACHE_HOME="$QA_ROOT/cache"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
python3 - "$PROJECT_ROOT" "$QA_ROOT/project" <<'PY'
import pathlib, shutil, sys, uuid
source, dest = sys.argv[1:]
shutil.copytree(source, dest, ignore=shutil.ignore_patterns('.git', '.godot', '*.blend1', '.qa'))
project = pathlib.Path(dest) / 'project.godot'
text = project.read_text()
text = text.replace('config/name="造物场 · Fieldworks"', 'config/name="Fieldworks_QA_' + uuid.uuid4().hex + '"', 1)
project.write_text(text)
PY
cd "$QA_ROOT/project"
"$GODOT_BIN" --headless --path . --editor --quit > "$QA_ROOT/import.log" 2>&1
"$GODOT_BIN" --headless --path . --fixed-fps 120 --script tests/test_checkpoint_flow.gd > "$QA_ROOT/checkpoint-create.log" 2>&1
"$GODOT_BIN" --headless --path . --fixed-fps 120 --script tests/test_checkpoint_flow.gd -- --checkpoint-reload > "$QA_ROOT/checkpoint-reload.log" 2>&1
"$GODOT_BIN" --headless --path . -- --acceptance > evidence/acceptance_initial.log 2>&1
"$GODOT_BIN" --headless --path . -- --acceptance --acceptance-reload > evidence/acceptance_restart.log 2>&1
python3 tests/make_import_fixtures.py
"$GODOT_BIN" --headless --path . --script res://tests/test_import_fixtures.gd > evidence/import_fixtures.log 2>&1
cp evidence/acceptance_*.json evidence/acceptance_*.log evidence/import_fixtures.log "$PROJECT_ROOT/evidence/"
"$GODOT_BIN" --headless --path . --fixed-fps 120 --script tests/test_role_entry.gd > "$QA_ROOT/role-entry.log" 2>&1
"$GODOT_BIN" --headless --path . --fixed-fps 120 --script tests/test_role_entry.gd -- --restore-roles > "$QA_ROOT/role-restart.log" 2>&1
"$GODOT_BIN" --headless --path . --fixed-fps 120 --script tests/model_fit.gd -- "$PWD/samples/models/gawr_gura.glb" "$PWD/samples/models/latias.glb" > "$QA_ROOT/model-fit.log" 2>&1
for suite in flight melee npc motion_pack walk_upgrade player_camera avatar rig_mapping social theater sports park_entry park futsal match_audio save_roles save_slots save_ui loadout_ui gun gun_fx kart library_subtypes save_modules; do
    "$GODOT_BIN" --headless --path . --fixed-fps 120 --script "tests/test_$suite.gd" > "$QA_ROOT/$suite.log" 2>&1
done
"$GODOT_BIN" --headless --path . --fixed-fps 120 --script tests/test_sport_volleyball.gd -- --report > "$QA_ROOT/sport_volleyball.log" 2>&1
"$GODOT_BIN" --headless --path . --fixed-fps 120 --script tests/test_locations.gd -- --park > "$QA_ROOT/locations.log" 2>&1
cp evidence/locations.json evidence/park_entry.json evidence/park.json evidence/sports.json evidence/futsal.json evidence/sport_volleyball.json "$QA_ROOT/match_audio.log" "$PROJECT_ROOT/evidence/"
cp evidence/role_entry.json evidence/role_restart.json evidence/model_fit.json evidence/flight.json evidence/melee.json evidence/npc_system.json evidence/motion_pack.json "$PROJECT_ROOT/evidence/"
cp evidence/player_camera.json evidence/avatar.json evidence/rig_mapping.json evidence/social.json evidence/theater.json "$PROJECT_ROOT/evidence/"
cp "$QA_ROOT/walk_upgrade.log" "$PROJECT_ROOT/evidence/walk_upgrade.log"
cp "$QA_ROOT/save_roles.log" "$PROJECT_ROOT/evidence/save_roles.log"
"$GODOT_BIN" --headless --path . --fixed-fps 120 --script tests/test_player_restore.gd > "$QA_ROOT/player-write.log" 2>&1
"$GODOT_BIN" --headless --path . --fixed-fps 120 --script tests/test_player_restore.gd -- --read > "$QA_ROOT/player-read.log" 2>&1
cp evidence/checkpoint_create.json evidence/checkpoint_reload.json evidence/player_restore_write.json evidence/player_restore_read.json evidence/save_slots_ui.json evidence/loadout_ui.json "$PROJECT_ROOT/evidence/"
cp "$QA_ROOT/save_slots.log" "$PROJECT_ROOT/evidence/save_slots_result.log"
"$GODOT_BIN" --headless --path . --fixed-fps 120 --script tests/test_driving_loadout.gd > "$QA_ROOT/driving-loadout.log" 2>&1
"$GODOT_BIN" --headless --path . --fixed-fps 120 --script tests/test_driving_loadout.gd -- --reload > "$QA_ROOT/driving-loadout-restart.log" 2>&1
cp evidence/gun.json evidence/gun_fx.json evidence/kart.json evidence/library_subtypes.json evidence/save_modules.json evidence/driving_loadout*.json "$PROJECT_ROOT/evidence/"
printf 'PASS: see evidence/; isolated user data: %s\n' "$QA_ROOT"
