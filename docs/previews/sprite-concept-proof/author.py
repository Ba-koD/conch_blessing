"""Original concept-only icons painted on blank 32×32 grids."""

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont, ImageOps


HERE = Path(__file__).resolve().parent
INK = '#080000'


def rows(image, x, y, palette, lines):
    draw = ImageDraw.Draw(image)
    for row, line in enumerate(lines, y):
        for column, letter in enumerate(line, x):
            if letter != '.':
                draw.point((column, row), palette[letter])


def ink_bottle():
    image = Image.new('RGBA', (32, 32))
    draw = ImageDraw.Draw(image)
    palette = {
        'o': INK, 't': '#c99561', 'w': '#7d503e',
        's': '#485b65', 'g': '#8baca9', 'h': '#dbe6d1',
        'i': '#513550', 'q': '#312337', 'v': '#7b597b',
    }
    # The spill has settled beside the upright bottle.
    rows(image, 16, 25, palette, (
        '.......oooo',
        '.....ooiiiooo',
        '...ooiiiivvvqoo',
        '...ooqiqqoooo',
        '.....oooooo',
    ))
    # Short neck, square shoulders, and a faceted foot define a desk inkwell.
    rows(image, 4, 4, palette, (
        '........oooooo',
        '.......ootttwoo',
        '.......ottwwwoo',
        '.......otwwwoo',
        '......ooooooooo',
        '......oohgsssoo',
        '......oogggsoo',
        '.....oooggsssooo',
        '...ooohggggssssooo',
        '..oohhhgggggsssssoo',
        '.oohhgggggggsssssoo',
        '.oohggggggggsssssoo',
        '.oohggggggggsssssoo',
        '.oogggggggggsssssoo',
        '.oosgiiiiiigsssssoo',
        '.oosiiiiiiiisqsssoo',
        '.oosiiiiiiiisqqssoo',
        '.oosiiiqqqqisqqssoo',
        '.oosqqqqqqqqsqqssoo',
        '..ooggggssssssssoo',
        '..oogggsssssssooo',
        '...ooooooooooooo',
        '.....ooooooooo',
    ))
    # A forked crack opens into a tiny missing piece of the side wall.
    draw.line([(18, 14), (20, 16), (19, 17), (22, 18)], fill=INK)
    draw.line([(20, 16), (22, 15)], fill=INK)
    draw.point((20, 17), fill=palette['h'])
    draw.point((22, 17), fill=palette['h'])
    draw.point((23, 17), fill=(0, 0, 0, 0))
    draw.line([(16, 22), (19, 22)], fill=palette['s'])
    return image


def tooth_whistle():
    image = Image.new('RGBA', (32, 32))
    palette = {
        'o': INK, 'd': '#444a4d', 'm': '#757f84', 'l': '#abb7b9',
        'h': '#e2e9dc', 't': '#f2d9a3', 's': '#bd8b67', 'r': '#84413a',
    }
    rows(image, 3, 8, palette, (
        '.........ooooooo',
        '.......oooollloooo',
        '......oolhhhhllloooo',
        '.....oolhllmmmllmlooooooo',
        '.....oollmoooolllllllmmlooo',
        '....oollmmooooodllmmmlmoodoo',
        '....oollmmoodddmllmmmloooodo',
        '..ooooollmmmmmmmmmmllooooooo',
        '.oomooooommmmmmmmmmmdodrttdo',
        'ool..ooolmmmllmmmmmmdootttoo',
        'omd..oodmlmmmmmddddooooottso',
        'oomddooddmmmmdddddoooo..otso',
        '.ooooooodddmdmddooodo...oso',
        '...ooo.ooddddddooo......o',
        '........oodddoooo',
        '.........oooooo',
    ))
    rows(image, 25, 16, palette, (
        'orhtto', 'otttto', 'otttso', 'ososso', 'os.oso', '.o..o',
    ))
    return image


def scorched_matchbox():
    image = Image.new('RGBA', (32, 32))
    draw = ImageDraw.Draw(image)
    paper, board, cavity = '#ebcf96', '#b68c63', '#4a332d'
    red, striker, ash = '#b53128', '#783e32', '#a59b92'

    # Looking down into the tray leaves enough room for separate heads and shafts.
    draw.polygon([(4, 9), (15, 9), (18, 11), (18, 22), (16, 24),
                  (4, 24), (2, 22), (2, 11)], fill=INK)
    draw.rectangle((4, 11, 15, 21), fill=board)
    draw.rectangle((5, 12, 15, 20), fill=cavity)
    rows(image, 5, 12, {'r': red, 'w': paper, 'o': INK, 'a': ash}, (
        '.rr......',
        'rrrwwwwww',
        '.rr......',
        '.........',
        '.rr......',
        'rrrwwwwww',
        '.........',
        '.oa......',
        'oowwwww..',
    ))

    draw.polygon([(14, 8), (26, 8), (29, 11), (29, 22), (27, 25),
                  (14, 25), (12, 23), (12, 10)], fill=INK)
    draw.polygon([(14, 10), (25, 10), (27, 12), (27, 20), (14, 20)], fill=paper)
    draw.line((14, 20, 27, 20), fill=board)
    draw.polygon([(14, 21), (27, 21), (26, 23), (14, 23)], fill=striker)
    rows(image, 18, 12, {'r': red, 's': striker}, (
        '...r.', '..rr.', '.rrrr', 'rrsrr', '.rss.',
    ))
    for x in (16, 20, 24):
        draw.point((x, 22), fill=board)
    return image


def chipped_copper_coin():
    """Text brief: thick copper coin, square stamp and a chipped rim."""
    image = Image.new('RGBA', (32, 32))
    palette = {
        'o': INK, 'd': '#553426', 's': '#8b5237', 'b': '#b7794b',
        'h': '#dfaf72', 'l': '#f0d093', 'g': '#596b53',
    }
    rows(image, 6, 5, palette, (
        '.......oooooo',
        '.....oooooooooo',
        '....oohhhhhoo',
        '...oohllhhbbdo',
        '..oohllhbbbbdooo',
        '.oohhhbbbbbbbddoo',
        '.oohhbbsssssbgddoo',
        'oohhbbssddssbbddooo',
        'oohbbbsdhhdssbbddoo',
        'oohbbbsdlbdssbbddoo',
        'oobbbbsddddssbbdsoo',
        'oosbbbbssssssbbdsoo',
        'oosbbbbbbbbbbbdssoo',
        'oossbbbbbbbbsdsosoo',
        '.oossssssssdssdssoo',
        '.ooddsdsssossososoo',
        '..ooddsosobsdsdoo',
        '...ooddsdsdsdoo',
        '....oooddddooo',
        '......ooooooo',
    ))
    draw = ImageDraw.Draw(image)
    draw.polygon([(20, 5), (25, 5), (25, 11), (22, 11), (19, 8)], fill=(0, 0, 0, 0))
    draw.line([(19, 6), (18, 8), (20, 10), (22, 11)], fill=INK, width=1)
    draw.line([(17, 8), (19, 10), (22, 12)], fill=palette['h'], width=1)
    rows(image, 13, 11, palette, ('sdddss', 'dhsbsd', 'dhbbdd', 'dssddd', '.ssss.'))
    return image


def compare(icons):
    sheet = Image.new('RGB', (10 + 193 * len(icons), 252), '#eee4d4')
    draw = ImageDraw.Draw(sheet)
    regular = ImageFont.load_default(size=15)
    small = ImageFont.load_default(size=12)
    draw.text((10, 7), 'CONCEPT ONLY  /  BLANK 32 x 32 CANVAS', font=regular, fill='#2c2018')
    for i, (label, sprite) in enumerate(icons):
        x = 10 + i * 193
        y = 31
        draw.rectangle((x, y, x+127, y+127), fill='#ae9678')
        zoom = sprite.resize((128, 128), Image.Resampling.NEAREST)
        sheet.paste(zoom, (x, y), zoom)
        gray = ImageOps.grayscale(sprite).convert('RGBA')
        gray.putalpha(sprite.getchannel('A'))
        shape = Image.new('RGBA', sprite.size, '#241c18')
        shape.putalpha(sprite.getchannel('A').point(lambda alpha: 255 if alpha else 0))
        for column, (version, background) in enumerate(((sprite, '#ae9678'), (sprite, '#50403e'),
                                                        (gray, '#ae9678'), (shape, '#c0ad92'))):
            at = x + column * 36
            draw.rectangle((at, 169, at+31, 200), fill=background)
            sheet.paste(version, (at, 169), version)
        draw.text((x, 207), label, font=regular, fill='#302419')
    draw.text((10, 232), '4x above   /   1x light, dark, grayscale and silhouette below', font=small, fill='#534134')
    sheet.save(HERE / 'comparison.png')


def main():
    icons = [('Cracked Ink Bottle', ink_bottle()), ('Tooth Whistle', tooth_whistle()),
             ('Scorched Matchbox', scorched_matchbox()), ('Chipped Copper Coin', chipped_copper_coin())]
    for label, sprite in icons:
        sprite.save(HERE / (label.lower().replace(' ', '_') + '.png'))
    compare(icons)


if __name__ == '__main__':
    main()
