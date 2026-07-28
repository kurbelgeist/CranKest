#!/usr/bin/env python3
"""Generate CranKest launcher cards from the finished banner illustration.

The banner has effectively the same aspect ratio as a Playdate launcher card,
so the complete Tempest-inspired scene survives with only a negligible centre
crop.

Outputs:
  source/images/card.png
  source/images/card-pressed.png
  source/images/card-highlighted/1.png ... 10.png
  source/images/card-highlighted/animation.txt
  source/images/icon.png
  source/images/launchImage.png
  card_3x.png

Run from any directory with: python3 generate_cards.py
"""

import os

from PIL import Image, ImageOps


ROOT = os.path.dirname(os.path.abspath(__file__))
IMAGES = os.path.join(ROOT, "source", "images")
HIGHLIGHT = os.path.join(IMAGES, "card-highlighted")
BANNER = os.path.join(ROOT, "CranKest-banner.png")

CARD_W, CARD_H = 350, 155
LAUNCH_W, LAUNCH_H = 400, 240
ICON_SIZE = 32
HIGHLIGHT_FRAMES = 10
MAX_ZOOM = 0.04

# The claw riding its tube on the console screen: the one banner element whose
# silhouette still reads at 32 pixels (compared against the tube-web, gear and
# star candidates).
ICON_REGION = (0.425, 0.40, 0.535, 0.66)


def crop_to_ratio(image, ratio):
    """Return the largest centred crop of image with the requested ratio."""
    width, height = image.size
    if width / height > ratio:
        crop_width = int(height * ratio)
        left = (width - crop_width) // 2
        return image.crop((left, 0, left + crop_width, height))

    crop_height = int(width / ratio)
    top = (height - crop_height) // 2
    return image.crop((0, top, width, top + crop_height))


def prepare_banner(image):
    """Convert to full-range greyscale for Playdate's 1-bit compiler."""
    return ImageOps.autocontrast(image.convert("L"), cutoff=1)


def make_card(source):
    card = source.resize((CARD_W, CARD_H), Image.Resampling.LANCZOS)
    card.save(os.path.join(IMAGES, "card.png"))
    ImageOps.invert(card).save(os.path.join(IMAGES, "card-pressed.png"))


def make_highlight_frames(source):
    """Create the same subtle looped zoom used by the sibling games."""
    width, height = source.size
    for index in range(HIGHLIGHT_FRAMES):
        position = index / (HIGHLIGHT_FRAMES - 1)
        pulse = 1 - abs(position * 2 - 1)
        trim = MAX_ZOOM * pulse
        box = (
            int(width * trim / 2),
            int(height * trim / 2),
            int(width * (1 - trim / 2)),
            int(height * (1 - trim / 2)),
        )
        frame = source.crop(box).resize(
            (CARD_W, CARD_H), Image.Resampling.LANCZOS
        )
        frame.save(os.path.join(HIGHLIGHT, f"{index + 1}.png"))

    with open(
        os.path.join(HIGHLIGHT, "animation.txt"), "w", encoding="utf-8"
    ) as animation:
        animation.write("loopCount = 0\n")
        animation.write(
            "frames = "
            + ", ".join(str(index + 1) for index in range(HIGHLIGHT_FRAMES))
            + "\n"
        )


def make_marketing_card(source):
    preview = source.resize((CARD_W * 3, CARD_H * 3), Image.Resampling.LANCZOS)
    preview.save(os.path.join(ROOT, "card_3x.png"))


def make_icon(banner):
    """32x32 list icon from the banner's claw-on-tube element."""
    width, height = banner.size
    left, top, right, bottom = ICON_REGION
    region = banner.crop(
        (int(width * left), int(height * top),
         int(width * right), int(height * bottom))
    )
    region = prepare_banner(crop_to_ratio(region, 1.0))
    icon = region.resize((ICON_SIZE, ICON_SIZE), Image.Resampling.LANCZOS)
    icon.save(os.path.join(IMAGES, "icon.png"))


def make_launch_image(banner):
    """400x240 launch screen: the banner's centre, console and all."""
    source = prepare_banner(crop_to_ratio(banner, LAUNCH_W / LAUNCH_H))
    launch = source.resize((LAUNCH_W, LAUNCH_H), Image.Resampling.LANCZOS)
    launch.save(os.path.join(IMAGES, "launchImage.png"))


def main():
    os.makedirs(HIGHLIGHT, exist_ok=True)
    with Image.open(BANNER) as banner:
        source = prepare_banner(crop_to_ratio(banner, CARD_W / CARD_H))
        make_icon(banner)
        make_launch_image(banner)

    make_card(source)
    make_highlight_frames(source)
    make_marketing_card(source)
    print(f"wrote CranKest card assets to {IMAGES}")


if __name__ == "__main__":
    main()
