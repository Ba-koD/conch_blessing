"""Build every registered plan and classify its evidence without playing it."""
from collections import Counter
import csv
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch
from io import StringIO
import contextlib
import record_bench
import sys
import unittest

import test_item_bench
from record_bench import append, withdraw
from bench_evidence import marker, memory, ring_flicker, ring_rgb, select_frames, windows


def inventory():
    t = test_item_bench.BenchTests()
    t.setUp()
    t.run_lua("""
        registered = {}
        local register = bench.register
        function bench.register(def)
            register(def)
            registered[def.command] = def
        end
    """)
    t.load_item_probe()
    # Placeholder enum values are only for constructing plans. No game
    # callback, mutation or predicate is run by this inventory.
    t.run_lua("""
        ConchBlessing.originalMod=ConchBlessing
        function ConchBlessing:AddPriorityCallback(id, priority, fn) self:AddCallback(id,fn) end
        local n=200
        setmetatable(ModCallbacks,{__index=function(t,k) n=n+1;t[k]=n;return n end})
        CallbackPriority={LATE=100,EARLY=-100}
        Isaac.GetItemIdByName=function() return 2000 end
        Isaac.GetTrinketIdByName=Isaac.GetItemIdByName
        ButtonAction={ACTION_SHOOTRIGHT=5,ACTION_SHOOTLEFT=4}
        Vector=setmetatable({Zero={X=0,Y=0}},{__call=function(_,x,y) return {X=x,Y=y} end})
        ConchBlessing.kronos={_test={TRANSFER_TOTAL=1,VALUE_TOTAL=1}}
        RoomType={};FamiliarVariant={};CacheFlag={}; CollectibleType={COLLECTIBLE_TECHNOLOGY=68,COLLECTIBLE_TECH_X=395,COLLECTIBLE_BRIMSTONE=118,COLLECTIBLE_MONSTROS_LUNG=229}; PlayerType={}; ActiveSlot={}; EntityType={};
    """)
    for path in sorted((test_item_bench.ROOT / 'scripts/dev').glob('*_probe.lua')):
        if path.stem not in ('rng_probe', 'stat_rounding_probe'):  # immediate commands, no plans
            t.lua.eval("require")("scripts.dev." + path.stem)
    g = t.lua.globals()
    suite = set(g.probe.suiteCommands(g.probe['keys']).values())
    assert not suite - set(g.registered.keys())
    for cmd in sorted(g.registered.keys()):
        ops = g.bench.describe(cmd)
        counts = Counter()
        for op in ops.values():
            kind = op.kind
            if kind in ('check', 'require', 'guard', 'note', 'act', 'until'):
                assert callable(op.fn), (cmd, kind)
            if kind in ('require', 'guard', 'check', 'note'):
                assert op.label and op.label.strip(), cmd
            if kind in ('wait', 'until'):
                assert isinstance(op.n, (int, float)) and op.n > 0, (cmd, kind, op.n)
            assert kind in ('section', 'wait', 'until', 'act', 'note', 'check', 'require', 'guard'), (cmd, kind)
            counts[kind] += 1
            if op.manual:
                assert not op.look and not op.hasTime, cmd
                counts['manual'] += 1
            if op.look or (kind == 'note' and op.visual):
                if op.look:
                    assert op.hasTime, (cmd, op.title)
                counts['visual'] += 1
        assert counts, cmd
        yield dict(command=cmd, automatic=cmd in suite, checks=counts['check'],
                   prerequisites=counts['require'], guards=counts['guard'],
                   notes=counts['note'], visual=counts['visual'], manual=counts['manual'])


class EvidenceTests(unittest.TestCase):
    def test_registered_plans(self):
        rows = {row['command']: row for row in inventory()}
        self.assertEqual(sum(row['automatic'] for row in rows.values()), 584)
        self.assertEqual(rows['cb test time_power combined_growth']['checks'], 5)
        self.assertEqual(rows['cb test kronos transfer_dust']['visual'], 1)
        self.assertFalse(rows['cb test mjolnir techblood']['automatic'])
        self.assertEqual(rows['cb test mjolnir techblood']['visual'], 2)
        self.assertEqual(rows['cb test ox lost']['visual'], 1)
        self.assertEqual(rows['cb test locale']['manual'], 1)
        self.assertEqual(rows['cb test mjolnir swingbox']['checks'], 0)
        self.assertGreater(rows['cb test mjolnir techlink']['checks'], 0)
        self.assertTrue(all(not row['automatic'] or row['checks'] or row['notes']
                            or row['prerequisites'] for row in rows.values()))

    def test_visual_ledger_deduplicates_frames_and_rejects_missing_or_stale_evidence(self):
        lines = [' VISUAL 8 BEGIN case | moving', '   LOOK: stays blue', ' VISUAL 8 END frames=3']
        pixels = [(240, 8, 245) if bit == '1' else (8, 248, 6) for bit in f'{0xB6000801:032b}']
        self.assertEqual(marker(pixels), (8, 1))
        pixels[2] = (80, 74, 60)
        self.assertIsNone(marker(pixels))
        tags = [(0, (8, 0)), (1, (8, 0)), (2, (8, 1)), (3, (8, 2))]
        row = select_frames(windows(lines), tags, 9)[8]
        self.assertEqual(row['indices'], [0, 2, 3])
        self.assertFalse(row['gaps'])
        self.assertTrue(select_frames(windows(lines), tags[2:], 9)[8]['gaps'])
        for bad in ([], lines[:-1], lines*2):
            with self.assertRaises(ValueError):
                windows(bad)
        for bad in ([], [(1, (7, 1))]):
            with self.assertRaises(ValueError):
                select_frames(windows(lines), bad, 9)

    def test_blood_pixels_detect_alternating_tint_a_single_flash_and_lost_evidence(self):
        import numpy as np
        clean = {i:(150,181,208) if i%2 else (151,179,207) for i in range(40)}
        self.assertTrue(ring_flicker(clean)[0])
        for bad in ((150,162,188), (181,145,156)):
            alternating = {i: bad if i%2 else rgb for i,rgb in clean.items()}
            self.assertFalse(ring_flicker(alternating)[0])
            self.assertFalse(ring_flicker(clean | {19:bad})[0])
        self.assertFalse(ring_flicker(clean | {19:(172,136,147)})[0])
        for missing in (clean | {9:None}, {i:v for i,v in clean.items() if i%2}):
            with self.assertRaises(ValueError):
                ring_flicker(missing)
        image = np.zeros((270,480,3),dtype=np.uint8)
        image[:35] = 255  # bright banner alone
        self.assertIsNone(ring_rgb(image.tobytes()))
        image[90:130,110:150] = (148,181,209)
        self.assertEqual(ring_rgb(image.tobytes()), (148,181,209))

    def test_recording_preserves_the_save_and_does_not_take_another_queue(self):
        with TemporaryDirectory() as root:
            save = Path(root) / 'save.dat'
            original = b'{"slots":[1]}'
            mine = b'\n__CBQ__MSG|me\n__CBQ__CMD|cb test ox lost\n'
            save.write_bytes(original)
            self.assertEqual(append(save, mine), original)
            self.assertTrue(withdraw(save, original, mine))
            self.assertEqual(save.read_bytes(), original)
            changed = original + mine + b'__CBQ__MSG|someone else\n'
            save.write_bytes(changed)
            self.assertFalse(withdraw(save, original, mine))
            with self.assertRaises(RuntimeError):
                append(save, mine)
            self.assertEqual(save.read_bytes(), changed)
            save.write_bytes(b'broken')
            with self.assertRaises(ValueError):
                append(save, mine)
            self.assertEqual(save.read_bytes(), b'broken')

    def test_live_queue_requires_fresh_tag_and_refuses_memory_faults(self):
        with TemporaryDirectory() as root:
            log = Path(root) / 'game.log'
            save = Path(root) / 'save'
            command = 'cb test sample case'
            end = '== ' + command + ' END: 1 PASS, 0 FAIL, 0 SKIP =='
            old = 'Successfully reserved 1048576 bytes of memory for Lua\nLua mem usage: 11 KB\n' + end + '\n'
            trace = '[CB runtime] Executing command: ' + command + '\n' + end + '\n'

            def tick(_):
                tag = save.read_text().split('MSG|')[1].split()[0]
                with log.open('a') as f:
                    if matched:
                        f.write('[CB runtime] ' + tag + '\n')
                    f.write(trace)

            with patch.object(record_bench, 'LOG', log), patch.object(record_bench, 'SAVE', save), \
                    patch('record_bench.time.sleep', tick), contextlib.redirect_stdout(StringIO()):
                for matched in (True, False):
                    save.write_bytes(b'{}')
                    log.write_text(old)
                    output = StringIO()
                    if matched:
                        self.assertEqual(record_bench.queue(command, output, 3), end)
                        self.assertEqual(output.getvalue().count(end), 1)
                    else:
                        with self.assertRaisesRegex(RuntimeError, 'Ambiguous'):
                            record_bench.queue(command, output, 3)
                        self.assertEqual(save.read_bytes(), b'{}')
                log.write_text(old + 'not enough memory')
                with self.assertRaisesRegex(RuntimeError, 'Lua headroom'):
                    record_bench.queue(command, StringIO(), 3)
                self.assertEqual(save.read_bytes(), b'{}')

    def test_zero_frame_unavailable_wrong_order_and_rollover(self):
        lines = [' VISUAL 8 BEGIN case | motion', '   LOOK: blue', ' VISUAL 8 END frames=257']
        tags = [(n, (8, n % 256)) for n in range(257)]
        self.assertFalse(select_frames(windows(lines), tags, 9)[8]['gaps'])
        for invalid in (lines[:2] + [' VISUAL 8 END frames=0'], lines[:1]+lines[2:],
                        lines[:2] + [' VISUAL 8 UNAVAILABLE error'] + lines[2:]):
            with self.assertRaises(ValueError):
                select_frames(windows(invalid), tags, 9)
        with self.assertRaises(ValueError):
            select_frames(windows(lines), list(reversed(tags)), 9)
        with self.assertRaises(ValueError):
            windows([' VISUAL 0 BEGIN invalid'])

    def test_lua_headroom_is_relative_to_the_real_heap_and_session(self):
        heap = ['Successfully reserved 1048576 bytes of memory for Lua']
        clean = heap + ['Lua mem usage: 100 KB']
        self.assertTrue(memory(clean)[0])
        for lines in (heap, [], heap + ['Lua mem usage: 717 KB'], clean + ['not enough memory']):
            self.assertFalse(memory(lines)[0])
        self.assertTrue(memory(['not enough memory', 'Logging started at'] + clean)[0])


if __name__ == '__main__':
    if sys.argv[1:] == ['--inventory']:
        rows = list(inventory())
        writer = csv.DictWriter(sys.stdout, fieldnames=rows[0].keys(), lineterminator='\n')
        writer.writeheader()
        writer.writerows(rows)
    else:
        unittest.main()
