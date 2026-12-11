"""Run with python3 -m unittest discover -s tests -p test_release.py."""
from pathlib import Path
import tempfile
import unittest
from zipfile import ZipFile

from release.assets import compose
from release.common import INSTALLED, MANIFEST, TARGET, digest, dump, fingerprint, scan
from release.import_fighters import decode, encode
from release.items import export as export_items
from release.install import install_package, recover, register


class ReleaseTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.share = self.root / "share"
        self.port = self.share / "roms/ports/lf2-all-in-ultimate-dev"
        self.state = self.share / "saves/ports/lf2-all-in-ultimate-dev"

    def package(self, number, files, base=None, removed=(), channel="dev"):
        package = self.root / f"v{number}"
        payload = package / "payload"
        payload.mkdir(parents=True)
        for name, content in files.items():
            path = payload / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(content)
        inventory = scan(payload)
        final = dict(base[1]["files"]) if base else {}
        final.update(inventory)
        for name in removed:
            del final[name]
        manifest = {"schema": 1, "target": TARGET, "revision": "a" * 40,
                    "channel": channel, "version": f"1.0.{number}",
                    "kind": "update" if base else "full", "payload": inventory,
                    "files": final, "base": digest(base[0] / MANIFEST) if base else None}
        dump(package / MANIFEST, manifest)
        return package, manifest

    def install(self, package, validator=lambda _: None):
        install_package(package[0], self.share, validator=validator)

    def test_full_update_and_rollback_preserve_user_files(self):
        base = self.package(1, {"launch.py": b"old", "runtime/scripts/old.lua": b"obsolete"})
        self.install(base)
        config = self.state / "config.json"
        config.write_bytes(b'{"campaigns":{"seal":{"chapter":4}}}')
        music = self.state / "music/track.ogg"
        music.parent.mkdir()
        music.write_bytes(b"private music")
        extra = self.port / "user-file"
        extra.write_text("unmanaged")
        update = self.package(2, {"launch.py": b"new", "runtime/scripts/new.lua": b"added"},
                              base, ("runtime/scripts/old.lua",))

        def fail(port):
            self.assertEqual((port / "launch.py").read_bytes(), b"new")
            self.assertFalse((port / "runtime/scripts/old.lua").exists())
            raise RuntimeError("injected validation failure")

        with self.assertRaisesRegex(RuntimeError, "injected"):
            self.install(update, fail)
        self.assertEqual((self.port / "launch.py").read_bytes(), b"old")
        self.assertEqual((self.port / "runtime/scripts/old.lua").read_bytes(), b"obsolete")
        self.assertFalse((self.port / "runtime/scripts/new.lua").exists())
        self.assertEqual(digest(self.port / INSTALLED), digest(base[0] / MANIFEST))
        self.install(update)
        self.assertEqual((self.port / "launch.py").read_bytes(), b"new")
        self.assertFalse((self.port / "runtime/scripts/old.lua").exists())
        self.assertEqual(config.read_bytes(), b'{"campaigns":{"seal":{"chapter":4}}}')
        self.assertEqual(music.read_bytes(), b"private music")
        self.assertEqual(extra.read_text(), "unmanaged")

    def test_rejects_wrong_base_tampering_and_production(self):
        base = self.package(1, {"launch.py": b"old"})
        update = self.package(2, {"launch.py": b"new"}, base)
        with self.assertRaisesRegex(ValueError, "base"):
            self.install(update)
        self.install(base)
        (update[0] / "payload/launch.py").write_bytes(b"tampered")
        with self.assertRaisesRegex(ValueError, "checksum"):
            self.install(update)
        production = self.package(3, {"launch.py": b"prod"}, channel="production")
        with self.assertRaisesRegex(ValueError, "explicit approval"):
            self.install(production)
        self.assertFalse((self.port.parent / "lf2-all-in-ultimate").exists())

    def test_legacy_upgrade_pins_old_inventory(self):
        self.port.mkdir(parents=True)
        (self.port / "SOURCE-REVISION").write_bytes(b"legacy")
        (self.port / "assets.zip").touch()
        artifact, metadata = self.package(1, {"SOURCE-REVISION": b"updated"})
        original = {name: fingerprint(self.port / name)
                    for name in ("SOURCE-REVISION", "assets.zip")}
        metadata.update(kind="update", legacy_base=original)
        metadata["files"]["assets.zip"] = original["assets.zip"]
        dump(artifact / MANIFEST, metadata)
        self.install((artifact, metadata))
        self.assertEqual((self.port / "SOURCE-REVISION").read_bytes(), b"updated")
        self.assertTrue((self.port / INSTALLED).is_file())

    def test_dat_round_trip_and_item_dependencies(self):
        frame = "<frame> 0 fly\nstate: 1000\nitr:\n<frame_end>\n"
        frame += "<frame> 1 rest\nstate: 1004\nbdy:\noid: 77\n<frame_end>\n"
        text = "<bmp_begin>\nfile(0-9): sprite/sys/test.bmp\n<bmp_end>\n" + frame
        dat = encode(text, bytes(123))
        self.assertEqual(decode(dat), text)
        assets = self.root / "item-assets.zip"
        with ZipFile(assets, "w") as archive:
            archive.writestr("data/data.txt", "<object>\nid: 7 type: 4 file: data/test.dat\n<object_end>")
            archive.writestr("data/test.dat", dat)
        output = self.root / "items.json"
        export_items(assets, output)
        import json
        item = json.loads(output.read_text())["items"][0]
        self.assertEqual(item["missing_dependencies"], ["sprite/sys/test.bmp", "oid:77"])
        self.assertTrue(item["capabilities"]["resting_pickup_body_declared"])
        self.assertTrue(item["capabilities"]["attack_interaction_declared"])

    def test_archive_replacement_protects_custom_music(self):
        original = self.root / "original.zip"
        with ZipFile(original, "w") as archive:
            archive.writestr("bgm/main.wma", b"user track")
        base = self.package(1, {"assets.zip": original.read_bytes()})
        self.install(base)
        changed = self.root / "modified.zip"
        with ZipFile(changed, "w") as archive:
            archive.writestr("bgm/main.wma", b"different track")
        update = self.package(2, {"assets.zip": changed.read_bytes()}, base)
        with self.assertRaisesRegex(ValueError, "replace existing music"):
            self.install(update)
        self.assertEqual(digest(self.port / "assets.zip"), digest(original))

    def test_interrupted_transaction_recovery(self):
        base = self.package(1, {"launch.py": b"old"})
        self.install(base)
        transaction = self.root / "transaction"
        (transaction / "backup").mkdir(parents=True)
        (self.port / "launch.py").rename(transaction / "backup/launch.py")
        (self.port / "launch.py").write_bytes(b"new")
        dump(transaction / "journal.json", {"launch.py": True})
        recover(self.port, transaction)
        self.assertEqual((self.port / "launch.py").read_bytes(), b"old")
        self.assertFalse(transaction.exists())

    def test_dev_registration_preserves_existing_system(self):
        self.install(self.package(1, {"launch.py": b"old"}))
        config = self.share / "system/.emulationstation/systemlist.xml"
        config.parent.mkdir(parents=True)
        original = b'<systemList>\n<system name="existing"/>\n</systemList>'
        config.write_bytes(original)
        register(self.share, "dev")
        new = config.read_bytes()
        self.assertIn(original.split(b"</systemList>")[0], new)
        self.assertIn(b"lf2-all-in-ultimate-dev/launch.py", new)
        register(self.share, "dev")
        self.assertEqual(config.read_bytes(), new)

    def test_expansion_appends_records_and_rejects_conflicts(self):
        base = self.root / "assets.zip"
        source = b"<object>\nid: 1 type: 0 file: data/old.txt\n<object_end>\n"
        source += b"<background>\nid: 2 file: bg/old.txt\n<background_end>\n"
        with ZipFile(base, "w") as archive:
            archive.writestr("data/data.txt", source)
            archive.writestr("data/old.txt", b"original")
        pack = self.root / "pack"
        (pack / "payload/data").mkdir(parents=True)
        (pack / "payload/bg").mkdir()
        (pack / "payload/data/new.txt").write_bytes(b"new character")
        (pack / "payload/bg/new.txt").write_bytes(b"new map")
        manifest = {
            "entries": {"objects": [{"id": 3, "path": "data/new.txt"}],
                        "backgrounds": [{"id": 4, "path": "bg/new.txt"}]},
            "files": scan(pack / "payload"),
        }
        output = self.root / "expanded.zip"
        compose(base, [(pack, manifest)], output)
        with ZipFile(output) as archive:
            catalog = archive.read("data/data.txt")
            self.assertIn(b"id: 1 type: 0 file: data/old.txt\nid: 3 type: 0 file: data/new.txt", catalog)
            self.assertIn(b"id: 2 file: bg/old.txt\nid: 4 file: bg/new.txt", catalog)
            self.assertEqual(archive.read("data/old.txt"), b"original")
            self.assertIsNone(archive.testzip())
        with self.assertRaisesRegex(ValueError, "only be added"):
            compose(base, [(pack, manifest), (pack, manifest)], self.root / "invalid.zip")
        manifest["entries"]["objects"][0]["id"] = 1
        with self.assertRaisesRegex(ValueError, "already registered"):
            compose(base, [(pack, manifest)], self.root / "conflict.zip")
