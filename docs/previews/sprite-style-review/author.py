"""Author four native-grid polish proposals and render their review sheet."""

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
ITEMS = ROOT / 'resources' / 'gfx' / 'items'
INK = '#080000'
ART = {
    'power_training': ('collectibles', 'Power Training'),
    'wrong_answer_note': ('trinkets', 'Wrong Answer Note'),
    'time_power': ('trinkets', 'Time = Power'),
    'time_luck': ('trinkets', 'Time = Luck'),
}


def original(key):
    folder, _ = ART[key]
    with Image.open(ITEMS / folder / f'{key}.png') as image:
        return image.convert('RGBA')


def paint_rows(image, origin, rows, colors):
    left, top = origin
    draw = ImageDraw.Draw(image)
    for y, row in enumerate(rows, top):
        for x, symbol in enumerate(row, left):
            if symbol != '.':
                draw.point((x, y), colors[symbol])


def power_training(source):
    # Keep the source's hard silhouette, grip and two rounded plates as the base.
    image = source.copy()
    draw = ImageDraw.Draw(image)
    for y in range(32):
        for x in range(32):
            r, g, b, a = image.getpixel((x, y))
            if a < 150:
                color = (0, 0, 0, 0)
            else:
                color = INK if (r, g, b) == (0, 0, 0) else '#393b40'
            draw.point((x, y), color)

    steel = {'s': '#55595e', 'm': '#848b90', 'l': '#bcc2c5', 'h': '#e7e9e5'}
    # Flat faces and short speculars, with different shapes on the rims and grip.
    paint_rows(image, (5, 10), (
        '...ssm', '..smllm', '.smhllms', '.smllmss',
        '.smlmsss', '.smmss.s', '.smsss.s', '.ssss..s',
        '.sss...s', '..ss..s', '...sss',
    ), steel)
    paint_rows(image, (18, 10), (
        '...smm', '..smllm', '.smlllmss', 'smmllmsss',
        'smmms.ss', 'smms..ss', 'smss..ss', 'sss...ss',
        '.ss...ss', '.ss..ss', '..ssss',
    ), steel)
    paint_rows(image, (11, 15), (
        'smmllllmms', 'ssmmmmmmss',
    ), steel)
    return image


def wrong_answer_note(source):
    image = source.copy()
    draw = ImageDraw.Draw(image)
    bindings = {7, 10, 13, 16, 19, 22}
    for y in bindings:
        draw.point((9, y), '#9494a0')
        draw.point((9, y + 1), '#515668')
    for y in range(32):
        for x in range(32):
            if source.getpixel((x, y)) == (30, 22, 26, 255):
                draw.point((x, y), INK)

    # One shadow plane where the clasp and page block sit behind the blue cover.
    draw.line((25, 20, 25, 26), '#b6aa92')
    draw.line((21, 27, 25, 27), '#b6aa92')
    return image


def hourglass(sand, deep_sand):
    image = Image.new('RGBA', (32, 32))
    colors = {'o': INK, 'd': '#50392a', 'w': '#a46c45', 'l': '#c59162',
              'g': '#b7bdad', 'h': '#eee4b9', 's': sand, 'r': deep_sand}
    # The original's two rails, pinched glass, and colored upper and lower sand.
    paint_rows(image, (10, 7), (
        'oooooooooooo', 'owllllllllwo', 'ooddddddddoo', '.ooggggggoo.',
        '.oghhhggggo.', '..ogsssrgo..', '..ogsssrgo..', '...ogsrgo...',
        '....ogso....', '....ogso....', '....ogro....', '...oghggo...',
        '..oghgrrgo..', '..oghssrgo..', '.oghssssrgo.', '.oogsssrgoo.',
        'ooddddddddoo', 'owllllllllwo', 'oooooooooooo',
    ), colors)
    return image


def time_power(source):
    image = Image.new('RGBA', source.size)
    draw = ImageDraw.Draw(image)
    draw.line([(12, 3), (19, 3), (23, 5), (26, 8), (28, 12), (28, 17), (27, 19)], '#8c3c3c')
    draw.line([(16, 29), (21, 26), (23, 24), (25, 20), (25, 17), (23, 13),
               (21, 12), (13, 12), (10, 14), (10, 17), (12, 19)], '#8c3c3c')
    draw.line([(13, 3), (10, 4), (7, 6), (5, 8), (4, 11), (4, 17),
               (5, 20), (7, 23), (10, 25), (15, 25)], '#cf483f')
    draw.line([(5, 10), (5, 15), (6, 19), (8, 22), (11, 24), (14, 24)], '#cf483f')
    image.alpha_composite(hourglass('#e03428', '#87241f'))
    return image


def time_luck(source):
    image = Image.new('RGBA', source.size)
    draw = ImageDraw.Draw(image)
    light, shade = '#62ca6b', '#33804a'
    draw.line([(15, 9), (13, 7), (11, 6), (8, 6), (6, 8), (5, 10),
               (5, 12), (6, 14), (8, 15), (14, 16)], light)
    draw.line([(15, 9), (18, 7), (21, 6), (23, 6), (26, 8), (27, 10),
               (27, 12), (26, 14), (24, 15), (17, 16)], shade)
    draw.line([(14, 16), (8, 17), (6, 18), (5, 20), (5, 23), (6, 25),
               (8, 26), (11, 26), (14, 24), (16, 22)], shade)
    draw.line([(17, 16), (24, 17), (26, 19), (27, 21), (27, 23), (26, 25),
               (24, 26), (21, 26), (18, 24), (16, 22)], light)
    draw.line([(6, 9), (6, 12), (7, 14), (9, 15)], shade)
    draw.line([(25, 9), (26, 11), (26, 12), (25, 14), (23, 15)], light)
    draw.line([(7, 18), (6, 20), (6, 23), (7, 25), (10, 25)], light)
    draw.line([(26, 20), (26, 23), (25, 25), (23, 25)], shade)
    image.alpha_composite(hourglass('#75d259', '#358046'))
    return image


def comparison(pairs):
    sheet = Image.new('RGB', (695, 618), '#f0e8d8')
    draw = ImageDraw.Draw(sheet)
    regular = ImageFont.load_default(size=14)
    small = ImageFont.load_default(size=12)
    draw.text((12, 10), "CONCH'S BLESSING   /   SPRITE STYLE REVIEW", fill='#2c2119', font=regular)
    for x, label in ((190, 'RUNTIME ORIGINAL'), (328, 'POLISH PROPOSAL'), (473, 'NATIVE SIZE'), (577, 'FOOTPRINT')):
        draw.text((x, 34), label, fill='#554536', font=small)
    for index, (key, (old, new)) in enumerate(pairs.items()):
        y = 55 + index * 138
        draw.text((12, y + 7), ART[key][1], fill='#2c2119', font=regular)
        for column, sprite in enumerate((old, new)):
            x = 190 + column * 138
            draw.rectangle((x, y, x+127, y+127), fill='#a38b71')
            enlargement = sprite.resize((128, 128), Image.Resampling.NEAREST)
            sheet.paste(enlargement, (x, y), enlargement)
            x = 473 + column * 37
            for offset, background in ((7, '#a38b71'), (47, '#4b3b38')):
                draw.rectangle((x, y+offset, x+31, y+offset+31), fill=background)
                sheet.paste(sprite, (x, y+offset), sprite)
            matte = sprite.getchannel('A').point(lambda alpha: 255 if alpha >= 96 else 0)
            x = 577 + column * 37
            draw.rectangle((x, y+7, x+31, y+38), fill='#c8b69f')
            sheet.paste('#342d2a', (x, y+7, x+32, y+39), matte)
    sheet.save(HERE / 'comparison.png')


def main():
    drafts = HERE / 'drafts'
    drafts.mkdir(exist_ok=True)
    pairs = {}
    for author in (power_training, wrong_answer_note, time_power, time_luck):
        key = author.__name__
        source = original(key)
        edited = author(source)
        assert edited.size == source.size == (32, 32) and edited.mode == 'RGBA'
        edited.save(drafts / f'{key}.png')
        pairs[key] = (source, edited)
    comparison(pairs)


if __name__ == '__main__':
    main()
