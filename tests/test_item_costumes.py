"""Native costume identity follows generated item IDs, never a hardcoded ID."""
import contextlib
import io
from pathlib import Path
import tempfile
import unittest
import xml.etree.ElementTree as ET

import generate_xml

ROOT = Path(__file__).resolve().parents[1]
COSTUME = 'characters/conch_neglect_toggle.anm2'


class ItemCostumeTests(unittest.TestCase):
    def test_registry_and_committed_costume_binding_match(self):
        with contextlib.redirect_stdout(io.StringIO()):
            items = generate_xml.parse_lua_file(str(ROOT / 'scripts/conch_blessing_items.lua'))
        self.assertEqual(items['HEMISPATIAL_NEGLECT']['costume'], COSTUME)
        self.assertEqual(items['HEMISPATIAL_NEGLECT']['costume_priority'], -1)
        native = ET.parse(ROOT / 'content/items.xml').getroot()
        item = next(row for row in native if row.get('name') == 'Hemispatial Neglect')
        costumes = ET.parse(ROOT / 'content/costumes2.xml').getroot()
        self.assertEqual(costumes.get('anm2root'), 'gfx/')
        row = next(row for row in costumes if row.get('anm2path') == COSTUME)
        self.assertEqual((row.get('id'), row.get('type')), (item.get('id'), item.tag))
        self.assertEqual(row.get('priority'), '-1')

    def test_reordering_and_multiple_item_types_keep_exact_local_binding(self):
        types = ['trinket', 'passive', 'familiar', 'active']
        for order in (types, list(reversed(types))):
            items = {'FIRST': {'type': 'passive', 'name': 'No costume'}}
            items.update({kind: {'type': kind, 'name': kind, 'costume': COSTUME} for kind in order})
            with tempfile.TemporaryDirectory() as folder, contextlib.redirect_stdout(io.StringIO()):
                itemfile, costumes = Path(folder) / 'items.xml', Path(folder) / 'costumes2.xml'
                generate_xml.create_items_xml(items, str(itemfile))
                generate_xml.create_costumes_xml(items, str(costumes))
                first = costumes.read_bytes()
                generate_xml.create_costumes_xml(items, str(costumes))
                self.assertEqual(first, costumes.read_bytes())
                for item, costume in zip(list(ET.parse(itemfile).getroot())[1:], ET.parse(costumes).getroot()):
                    self.assertEqual((item.get('id'), item.tag), (costume.get('id'), costume.get('type')))

    def test_null_costumes_follow_the_items_and_thor_wears_its_look(self):
        costumes = ET.parse(ROOT / 'content/costumes2.xml').getroot()
        nulls = [row for row in costumes if row.get('type') == 'none']
        self.assertEqual([(row.get('id'), row.get('anm2path'), row.get('priority'), row.get('isFlying')) for row in nulls],
                         [(str(i), row[0], str(row[1]), 'true' if len(row) > 2 and row[2].get('flying') else None)
                          for i, row in enumerate(generate_xml.NULL_COSTUMES, 1)])
        # the set flies: a flying player's body layers go only to isFlying costumes
        thor_row = next(row for row in nulls if row.get('anm2path') == 'characters/conch_thor.anm2')
        self.assertEqual(thor_row.get('isFlying'), 'true')
        self.assertEqual(list(costumes)[-len(nulls):], nulls)
        thor = (ROOT / 'scripts/items/sets/thor.lua').read_text(encoding='utf-8')
        self.assertIn('Costume = "gfx/characters/conch_thor.anm2"', thor)

    def test_thor_costume_plays_the_players_own_frames(self):
        """The look sits where the engine draws the player: every Head and Walk
        animation's frames are the player's own head-layer and body-layer
        frames (only the crops, and the head's taller rows for the braid,
        differ), and the eye nulls the code asks the engine for exist in every
        head frame (hidden where no eye shows). The cape is behind the body
        ("glow": drawn first, but a head layer, so the head's animations play
        it) except facing up, where it goes over it with the armour ("body1")."""
        player = ET.parse(ROOT.parent.parent / 'extracted_resources/resources/gfx/001.000_player.anm2').getroot() \
            if (ROOT.parent.parent / 'extracted_resources').exists() else None
        root = ET.parse(ROOT / 'resources/gfx/characters/conch_thor.anm2').getroot()
        layers = {l.get('Id'): l.get('Name') for l in root.findall('./Content/Layers/Layer')}
        self.assertEqual(sorted(layers.values()), ['body1', 'glow', 'head5'])
        self.assertEqual([n.get('Name') for n in root.findall('./Content/Nulls/Null')], ['ConchThorEyeL', 'ConchThorEyeR'])
        anims = {a.get('Name'): a for a in root.findall('./Animations/Animation')}
        heads = {'HeadDown', 'HeadUp', 'HeadLeft', 'HeadRight'}
        walks = {'WalkDown', 'WalkUp', 'WalkLeft', 'WalkRight'}
        self.assertEqual(set(anims), heads | walks)
        keys = ('XPivot', 'YPivot', 'XPosition', 'YPosition', 'XScale', 'YScale', 'Delay')
        for name, anim in anims.items():
            tracks = {layers[t.get('LayerId')]: t.findall('Frame') for t in anim.findall('./LayerAnimations/LayerAnimation')}
            if name in heads:
                self.assertEqual(set(tracks), {'head5'} if name == 'HeadUp' else {'head5', 'glow'}, name)
                self.assertTrue(all(f.get('Height') == '40' for frames in tracks.values() for f in frames), name)
                for null in anim.findall('./NullAnimations/NullAnimation'):
                    self.assertEqual(len(null.findall('Frame')), len(tracks['head5']), name)
            else:
                self.assertEqual(set(tracks), {'body1'}, name)
            if player is None:
                continue
            source = next(a for a in player.findall('./Animations/Animation') if a.get('Name') == name)
            own = next(t for t in source.findall('./LayerAnimations/LayerAnimation')
                       if t.get('LayerId') == ('4' if name in heads else '1'))
            for layer, frames in tracks.items():
                self.assertEqual([[f.get(k) for k in keys] for f in frames],
                                 [[f.get(k) for k in keys] for f in own.findall('Frame')], (name, layer))
                if layer == 'head5':
                    self.assertEqual([(f.get('XCrop'), f.get('YCrop')) for f in frames],
                                     [(f.get('XCrop'), f.get('YCrop')) for f in own.findall('Frame')], name)
            self.assertEqual(anim.get('FrameNum'), source.get('FrameNum'))

    def test_costume_layers_play_in_the_animations_the_engine_plays_them_in(self):
        """The engine plays each player layer with one animation group: the head
        layers with the Head animations, the body layers with the Walk ones. A
        layer animated in the other group never shows: the Thor cape on "glow"
        in the Walk animations was invisible in game, though the layer map gave
        "glow" to the costume. The groups are the engine's (GetCostumeLayerMap's
        isBodyLayer) and every vanilla costume's: all 26 that draw on "glow" do
        it in Head animations, none in Walk ones. "extra" and "ghost" are not
        measured, so a costume using them must measure them first."""
        head_layers = {'glow', 'head', 'head0', 'head1', 'head2', 'head3', 'head4', 'head5', 'back'}
        body_layers = {'body', 'body0', 'body1', 'top0'}
        unmeasured = {'extra', 'ghost'}
        costumes = ET.parse(ROOT / 'content/costumes2.xml').getroot()
        paths = sorted({row.get('anm2path') for row in costumes})
        self.assertIn('characters/conch_thor.anm2', paths)
        for path in paths:
            root = ET.parse(ROOT / 'resources/gfx' / path).getroot()
            layers = {l.get('Id'): l.get('Name') for l in root.findall('./Content/Layers/Layer')}
            for anim in root.findall('./Animations/Animation'):
                name = anim.get('Name')
                group = head_layers if name.startswith('Head') else body_layers if name.startswith('Walk') else None
                for track in anim.findall('./LayerAnimations/LayerAnimation'):
                    layer = layers[track.get('LayerId')]
                    if group is None or layer in unmeasured or not track.findall('Frame'):
                        continue
                    with self.subTest(costume=path, animation=name, layer=layer):
                        self.assertIn(layer, head_layers | body_layers, 'a player layer the engine knows')
                        self.assertIn(layer, group, 'animated where the engine never plays it')

    def test_thor_costume_is_costume_py_output(self):
        """The committed costume is exactly what costume.py builds from the
        preview's drawing, so the game and the preview cannot drift apart."""
        if not (ROOT.parent.parent / 'extracted_resources').exists():
            self.skipTest('extracted_resources missing')
        import importlib.util
        from PIL import Image, ImageChops
        spec = importlib.util.spec_from_file_location('thor_costume', ROOT / 'docs/previews/thor-set/costume.py')
        costume = importlib.util.module_from_spec(spec)
        with contextlib.redirect_stdout(io.StringIO()):
            spec.loader.exec_module(costume)
        head, middles = costume.head_sheet()
        folder = ROOT / 'resources/gfx/characters'
        for name, built in ((costume.HEAD_SHEET, head), (costume.BODY_SHEET, costume.body_sheet())):
            with Image.open(folder / name) as committed:
                self.assertEqual(committed.size, built.size, name)
                self.assertIsNone(ImageChops.difference(committed.convert('RGBA'), built).getbbox(), name)
        self.assertEqual((folder / costume.ANM2).read_text(encoding='utf-8'), costume.costume_anm2(middles) + '\n')

    def test_invalid_binding_fails_before_writing(self):
        with tempfile.TemporaryDirectory() as folder:
            output = Path(folder) / 'costumes2.xml'
            for path in ('characters/missing.anm2', '../outside.anm2', 'characters/../file.anm2',
                         'characters\\file.anm2', 'characters/bad.png', 42):
                with self.subTest(path=path), self.assertRaises(ValueError):
                    generate_xml.create_costumes_xml({'TEST': {'costume': path}}, str(output))
            self.assertFalse(output.exists())

    def test_control_costume_cannot_cover_or_tint_native_layers(self):
        from PIL import Image
        root = ET.parse(ROOT / 'resources/gfx' / COSTUME).getroot()
        layers = root.findall('./Content/Layers/Layer')
        sheets = root.findall('./Content/Spritesheets/Spritesheet')
        self.assertEqual(len(layers), 1)
        self.assertEqual(layers[0].get('Name'), 'extra')
        self.assertEqual(layers[0].get('SpritesheetId'), sheets[0].get('Id'))
        with Image.open(ROOT / 'resources/gfx/characters' / sheets[0].get('Path')) as image:
            self.assertEqual(image.mode, 'RGBA')
            self.assertIsNone(image.getchannel('A').getbbox(), 'control texture must be fully transparent')
        names = {a.get('Name') for a in root.findall('./Animations/Animation')}
        self.assertEqual(names, {'HeadDown', 'HeadUp', 'HeadLeft', 'HeadRight'})
        for anim in root.findall('./Animations/Animation'):
            tracks = anim.findall('./LayerAnimations/LayerAnimation')
            self.assertEqual(len(tracks), 1)
            self.assertEqual(tracks[0].get('LayerId'), layers[0].get('Id'))
            self.assertEqual(anim.find('./RootAnimation/Frame').get('AlphaTint'), '255')

    def test_native_crash_regression_rejects_layerless_and_broken_costumes(self):
        source = ROOT / 'resources/gfx' / COSTUME
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / 'test.anm2'
            for broken in ('layers', 'sheet', 'reference', 'track', 'duration', 'default'):
                with self.subTest(broken=broken):
                    tree = ET.parse(source)
                    sheet = tree.find('./Content/Spritesheets/Spritesheet')
                    sheet.set('Path', str((source.parent / sheet.get('Path')).resolve()))
                    if broken == 'layers': tree.find('./Content/Layers').clear()
                    elif broken == 'sheet': sheet.set('Path', 'missing.png')
                    elif broken == 'reference': tree.find('./Content/Layers/Layer').set('SpritesheetId', '99')
                    elif broken == 'track': tree.find('./Animations/Animation/LayerAnimations').clear()
                    elif broken == 'duration': tree.find('./Animations/Animation/LayerAnimations/LayerAnimation/Frame').set('Delay', '0')
                    elif broken == 'default': tree.find('./Animations').set('DefaultAnimation', 'missing')
                    tree.write(path)
                    with self.assertRaises(ValueError):
                        generate_xml.validate_costume_anm2(str(path))


if __name__ == '__main__':
    unittest.main()
