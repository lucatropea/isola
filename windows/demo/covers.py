"""Draws the two made-up album covers used in the demo recordings."""
import sys
from PIL import Image, ImageDraw, ImageFilter

SIZE = 600

def gradient(top, bottom):
    image = Image.new('RGB', (SIZE, SIZE))
    draw = ImageDraw.Draw(image)
    for y in range(SIZE):
        t = y / SIZE
        draw.line([(0, y), (SIZE, y)], fill=tuple(round(a + (b - a) * t) for a, b in zip(top, bottom)))
    return image

def sunset():
    image = gradient((255, 94, 98), (255, 195, 113))
    draw = ImageDraw.Draw(image)
    draw.ellipse((170, 150, 430, 410), fill=(255, 236, 179))
    for i in range(7):
        y = 330 + i * 40
        draw.rectangle((0, y, SIZE, y + 12 + i * 4), fill=(88, 34, 96))
    return image

def ocean():
    image = gradient((14, 30, 84), (20, 160, 170))
    glow = Image.new('RGB', (SIZE, SIZE))
    ImageDraw.Draw(glow).ellipse((330, 60, 500, 230), fill=(190, 240, 255))
    image = Image.blend(image, Image.composite(glow, image, glow.convert('L').filter(ImageFilter.GaussianBlur(22))), .85)
    draw = ImageDraw.Draw(image)
    for i, color in enumerate([(24, 94, 140), (18, 70, 118), (10, 42, 86)]):
        y = 340 + i * 80
        points = [(x, y + 26 * (1 if (x // 100 + i) % 2 else -1)) for x in range(-100, SIZE + 101, 100)]
        draw.polygon(points + [(SIZE, SIZE), (0, SIZE)], fill=color)
    return image

folder = sys.argv[1]
sunset().save(f'{folder}/cover-1.png')
ocean().save(f'{folder}/cover-2.png')
