"""Make Kanaria Dev's app icon from Kanaria's: the same picture with the bird in blue instead of yellow.
Run from the repository root: python3 tools/make-dev-icon.py (needs Pillow)"""
from PIL import Image

SOURCE = "Sources/Assets.xcassets/AppIcon.appiconset/icon.png"
OUTPUT = "Apps/KanariaDev/Assets.xcassets/AppIconDev.appiconset/icon.png"
# Pillow's hue runs 0-255: yellow (about 35) goes to a light blue (about 145)
HUE_SHIFT = 110

hue, saturation, value = Image.open(SOURCE).convert("RGB").convert("HSV").split()
hue = hue.point([(level + HUE_SHIFT) % 256 for level in range(256)])
Image.merge("HSV", (hue, saturation, value)).convert("RGB").save(OUTPUT)
