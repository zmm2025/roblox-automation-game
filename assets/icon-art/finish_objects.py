"""Apply the kit 4 silhouette and downsample the transparent product renders."""
import math
import sys
from pathlib import Path
from PIL import Image, ImageChops

folder = Path(__file__).resolve().parents[1] / "source/icons"
for path in Path(sys.argv[1]).glob("*.png"):
    im = Image.open(path).convert("RGBA")
    assert im.size == (512,512)
    mask = im.getchannel("A")
    outline = mask.copy()
    for step in range(64):
        angle = step * math.tau / 64
        outline = ImageChops.lighter(outline, ImageChops.offset(mask, round(12*math.cos(angle)), round(12*math.sin(angle))))
    under = Image.new("RGBA", im.size, "#1B1330")
    under.putalpha(outline)
    under.alpha_composite(im)
    under.resize((256,256), Image.Resampling.LANCZOS).save(folder / ("icon_" + path.name))
