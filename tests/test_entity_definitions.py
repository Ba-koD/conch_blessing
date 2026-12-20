"""Custom entity XML survives generation without changing familiar identity."""
import contextlib
import io
from pathlib import Path
import tempfile
import unittest
import xml.etree.ElementTree as ET

import generate_xml
import lua_data


class EntityDefinitionsTests(unittest.TestCase):
    def test_suppressed_tear_has_native_idle_and_no_visible_frame(self):
        from PIL import Image
        row = lua_data.load('scripts/entities/definitions.lua')['NEGLECT_TEAR']
        entity = ET.parse('content/entities2.xml').find(f".//entity[@name='{row['name']}']")
        self.assertEqual(entity.get('anm2path'), row['anm2path'])
        path = Path('resources/gfx') / row['anm2path']
        actor = ET.parse(path)
        self.assertEqual(actor.find('Animations').get('DefaultAnimation'), 'Idle')
        idle = actor.find(".//Animation[@Name='Idle']")
        self.assertIsNotNone(idle)
        self.assertGreater(int(idle.get('FrameNum')), 0)
        self.assertEqual(idle.get('Loop'), 'true')
        for layer in actor.findall('.//Spritesheet'):
            with Image.open(path.parent / layer.get('Path')) as sheet:
                self.assertIsNone(sheet.convert('RGBA').getchannel('A').getbbox())
        self.assertEqual(entity.get('collisionDamage'), '0')

    def test_marker_and_familiar_survive_two_generations(self):
        definitions = lua_data.load('scripts/entities/definitions.lua')
        items = {'TIME_MONEY': {'type': 'familiar', 'name': 'Time = Money',
                               'entity': {'variant': 777}, 'anm2': 'time_money.anm2'}}
        with tempfile.TemporaryDirectory() as folder, contextlib.redirect_stdout(io.StringIO()):
            path = Path(folder) / 'entities2.xml'
            generate_xml.create_entities2_xml(items, str(path), definitions, {})
            first = path.read_bytes()
            generate_xml.create_entities2_xml(items, str(path), definitions, {})
            self.assertEqual(first, path.read_bytes())
            rows = ET.parse(path).getroot().findall('entity')
            self.assertEqual(len(rows), 22)
            # The Thor set's field, on which its footprints are drawn.
            field = rows[11]
            self.assertEqual((field.get('name'), field.get('id'), field.get('variant'), field.get('shadowSize')),
                             (definitions['THOR_FIELD']['name'], '1000', '7793', '0'))
            self.assertTrue((Path('resources/gfx') / field.get('anm2path')).is_file())
            # 시리얼's number cereal: real pickups, one row a digit (2026-11-24).
            for d, row in enumerate(rows[12:22]):
                self.assertEqual((row.get('name'), row.get('id'), row.get('variant'), row.get('subtype')),
                                 (definitions['CEREAL_%d' % d]['name'], '5', '7792', str(d)))
                self.assertTrue((Path('resources/gfx') / row.get('anm2path')).is_file())
            self.assertEqual((rows[0].get('id'), rows[0].get('variant')), ('3', '777'))
            marker = rows[1]
            ox = rows[2]
            self.assertEqual((ox.get('name'), ox.get('id')), (definitions['OX']['name'], '1000'))
            self.assertEqual(ox.get('variant'), '7783', 'an effect without a variant is left at 0')
            self.assertEqual(ox.get('anm2path'), 'effects/conch_ox.anm2')
            self.assertTrue((Path('resources/gfx') / ox.get('anm2path')).is_file())
            furrow = rows[3]
            self.assertEqual((furrow.get('name'), furrow.get('variant'), furrow.get('shadowSize')),
                             (definitions['OX_FURROW']['name'], '7784', '0'))
            rice = rows[4]
            self.assertEqual((rice.get('name'), rice.get('variant'), rice.get('shadowSize')),
                             (definitions['OX_RICE']['name'], '7785', '0'))
            self.assertTrue((Path('resources/gfx') / rice.get('anm2path')).is_file())
            # 장승's statues and the earth in front of them (2026-11-10).
            statue, ground = rows[5], rows[6]
            self.assertEqual((statue.get('name'), statue.get('variant')), (definitions['JANGSEUNG']['name'], '7786'))
            self.assertEqual((ground.get('name'), ground.get('variant'), ground.get('shadowSize')),
                             (definitions['JANGSEUNG_GROUND']['name'], '7787', '0'))
            for row in (statue, ground):
                self.assertTrue((Path('resources/gfx') / row.get('anm2path')).is_file())
            # 묘's rabbit tracks into its hidden rock (2026-11-10).
            tracks = rows[7]
            self.assertEqual((tracks.get('name'), tracks.get('variant'), tracks.get('shadowSize')),
                             (definitions['RABBIT_TRACKS']['name'], '7788', '0'))
            # 전우치 arriving where a stolen item will stand (2026-11-13).
            thief = rows[8]
            self.assertEqual((thief.get('name'), thief.get('variant'), thief.get('shadowSize')),
                             (definitions['JEON_WOOCHI']['name'], '7789', '0'))
            self.assertTrue((Path('resources/gfx') / thief.get('anm2path')).is_file())
            # 지뢰's mine on the floor (2026-11-15).
            mine = rows[9]
            self.assertEqual((mine.get('name'), mine.get('variant'), mine.get('shadowSize')),
                             (definitions['LANDMINE']['name'], '7790', '0'))
            self.assertTrue((Path('resources/gfx') / mine.get('anm2path')).is_file())
            # 장승's 금줄 between the pair, its tag's icon in the SubType (2026-11-15).
            rope = rows[10]
            self.assertEqual((rope.get('name'), rope.get('variant'), rope.get('shadowSize')),
                             (definitions['JANGSEUNG_ROPE']['name'], '7791', '0'))
            self.assertTrue((Path('resources/gfx') / rope.get('anm2path')).is_file())
            self.assertTrue((Path('resources/gfx') / tracks.get('anm2path')).is_file())
            self.assertEqual(marker.get('id'), '2')
            self.assertEqual(marker.get('name'), definitions['NEGLECT_TEAR']['name'])
            self.assertNotIn('variant', marker.attrib)  # engine allocates it
            self.assertEqual(marker.get('collisionRadius'), '0')
            self.assertEqual(marker.get('shadowSize'), '0')

    def test_rejects_ambiguous_or_invalid_definitions(self):
        good = lua_data.load('scripts/entities/definitions.lua')['NEGLECT_TEAR']
        invalid = [dict(good, id=0), dict(good, name='vanilla'),
                   dict(good, mystery=1), dict(good, anm2path='../bad.anm2')]
        with tempfile.TemporaryDirectory() as folder:
            path = str(Path(folder) / 'entities2.xml')
            for definition in invalid:
                with self.assertRaises(ValueError):
                    generate_xml.create_entities2_xml({}, path, {'BAD': definition})
            with self.assertRaises(ValueError):
                generate_xml.create_entities2_xml({}, path, {'A': good, 'B': good})


if __name__ == '__main__':
    unittest.main()
