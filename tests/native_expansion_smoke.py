"""Run expanded-roster AArch64 smoke tests with a temporary instrumented script tree."""
import argparse
import json
from pathlib import Path
import re
import resource
import shutil
import subprocess
import tempfile

QA = '''
    local objects = require("base/game/objects")
    local object_data = require("base/game/object_data")
    local frame_rules = require("base/game/frame_rules")
    local fighters, slots = catalog.load(), {}
    local ids = {FIGHTERS}
    local support = {SUPPORT}
    local wanted, found = {}, {}
    for i, id in ipairs(ids) do wanted[id] = i end
    for index, fighter in ipairs(fighters) do
        local i = wanted[fighter.id]
        if i then
            assert(catalog.selectable(fighter), fighter.name .. ": unavailable in picker")
            assert(#engine.read_resource(fighter.portrait) > 26, fighter.name .. ": missing portrait")
            slots[i-1] = {kind="human", fighter=index, team=i}
            found[fighter.id] = true
        end
    end
    for _, id in ipairs(ids) do assert(found[id], "missing fighter " .. id) end
    state.match = require("base/ui/match_screen").create({
        mode=constants.modes.versus, difficulty=constants.difficulties.normal,
        background=99, stage_level=0, slots=slots, fighters=fighters, backgrounds=catalog.backgrounds(),
    })
    state.active = "match"
    local current = state.match.match
    for _, id in ipairs(support) do assert(objects.record(current, id), "missing support " .. id) end
    for i, id in ipairs(ids) do
        local value = assert(current.items[i-1], "missing slot " .. id)
        local record = value.record
        assert(record.id == id, "wrong fighter selected")
        local sheet = assert(object_data.picture(record.data, 0), "missing standing sheet " .. id)
        assert(#engine.read_resource(sheet) > 26, "missing standing resource " .. id)
        local transitions = control.describe_moves(record)
        for _, move in ipairs(transitions) do assert(record.frames[move.frame], "broken combo " .. id) end
        local tested_spawn = false
        for number, frame in pairs(record.frames) do
            if frame.state >= 8000 and frame.state < 9000 then
                local probe = {record=record, frame=number}
                frame_rules.before_advance(current, i-1, probe)
                assert(probe.record.id == frame.state - 8000, "bad transformation " .. id)
            end
            if frame.state == 9995 and record.path == "mega_pack/data/louis.dat" then
                local probe = {record=record, frame=number}
                frame_rules.before_advance(current, i-1, probe)
                assert(probe.record.path == "mega_pack/data/louisex.dat", "Mega Louis chose the wrong form")
            end
            local point = frame.opoint
            if not tested_spawn and point.kind == 1 and point.oid >= 400 and point.oid < 998 then
                assert(objects.record(current, point.oid), "missing summon " .. id)
                local previous_frame, previous_wait = value.frame, value.wait_counter
                value.frame, value.wait_counter = number, 0
                assert(objects.spawn_from_frame(current, i-1, value), "summon failed " .. id)
                value.frame, value.wait_counter = previous_frame, previous_wait
                tested_spawn = true
            end
        end
    end
'''


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--port", type=Path, required=True)
    cli.add_argument("--assets", type=Path, required=True)
    cli.add_argument("--scripts", type=Path, required=True)
    cli.add_argument("--pack", action="append", type=Path, required=True)
    args = cli.parse_args()
    packs = [json.loads((path / "expansion.json").read_text()) for path in args.pack]
    records = [entry for pack in packs for entry in pack["objects"]]
    fighters = [row["id"] for row in records if row["type"] == 0]
    support = [row["id"] for row in records if row["type"] != 0]
    runtime = args.port / "runtime"
    base = ["/lib/ld-linux-aarch64.so.1", "--library-path", runtime / "libs.aarch64",
            runtime / "openlf2.aarch64", "--installer", args.port / "defaults/LF2_v2.0a.exe",
            "--assets-zip", args.assets, "--seed", "123"]
    with tempfile.TemporaryDirectory(prefix="lf2-native-expansion-") as temporary:
        scratch = Path(temporary)
        scripts = scratch / "scripts"
        shutil.copytree(args.scripts, scripts)
        fonts = scripts / "base/fonts"
        for font in (runtime / "scripts/base/fonts").glob("*.ttf"):
            if not (fonts / font.name).is_file():
                shutil.copyfile(font, fonts / font.name)
        flow = scripts / "base/ui/flow.lua"
        original = flow.read_text()
        given = "    return state\nend\nlocal function with_recording"
        if original.count(given) != 1:
            raise ValueError("Unrecognized flow entry point")
        for offset in range(0, len(fighters), 4):
            group = fighters[offset:offset + 4]
            if len(group) == 1:
                group = [*group, fighters[0]]
            ids = ",".join(map(str, group))
            auxiliaries = ",".join(map(str, support if offset == 0 else []))
            probe = QA.replace("FIGHTERS", ids).replace("SUPPORT", auxiliaries)
            flow.write_text(original.replace(given, probe + given))
            trace = "*8,f/f/f/f,,r/r/r/r,,c/c/c/c,*30"
            run = subprocess.run([*base, "--scripts", scripts, "--config-dir", scratch,
                                  "--input-trace", trace], text=True, capture_output=True, timeout=90)
            if run.returncode or not re.search(r"^screen=match frame=\d+", run.stdout, re.M):
                raise RuntimeError(f"Native smoke failure for {ids}:\n{run.stdout}\n{run.stderr}")
            print(f"PASS {ids}", flush=True)
    print(f"{len(fighters)} fighters, {len(support)} supporting definitions; "
          f"peak child RSS {resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss} KiB")


if __name__ == "__main__":
    main()
