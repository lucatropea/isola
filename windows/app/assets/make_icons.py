# Disegna l'icona di Isola: un quadrato nero con un'isola bianca e cinque barrette.
from PIL import Image, ImageDraw

def icon(size):
    s = 1024
    im = Image.new('RGBA', (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((16, 16, s - 17, s - 17), radius=230, fill=(12, 12, 14, 255), outline=(70, 70, 78, 255), width=14)
    d.rounded_rectangle((192, 200, s - 192, 392), radius=96, fill=(255, 255, 255, 255))
    heights = [150, 290, 210, 330, 170]
    for i, h in enumerate(heights):
        x = 236 + i * 126
        d.rounded_rectangle((x, 660 - h // 2, x + 70, 660 + h // 2), radius=35, fill=(120, 200, 255, 255))
    return im.resize((size, size), Image.LANCZOS)

icon(256).save('icon.png')
icon(32).save('tray.png')
icon(64).save('tray@2x.png')
icon(256).save('icon.ico', sizes=[(n, n) for n in (16, 24, 32, 48, 64, 128, 256)])
