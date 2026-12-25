"""Draw the icons of the input modes for the menu bar (Resources/*.pdf): a filled square with the character cut out.

Needs fonttools. The menu bar uses only the shape, in its own color.
"""
import pathlib

from fontTools.misc.transform import Transform
from fontTools.pens.boundsPen import BoundsPen
from fontTools.pens.basePen import BasePen
from fontTools.pens.transformPen import TransformPen
from fontTools.ttLib import TTFont

ROOT = pathlib.Path(__file__).resolve().parent.parent
WIDTH, HEIGHT, RADIUS = 20, 16, 3.5
MARGIN = 1  # around the square


class PDFPen(BasePen):
    def __init__(self, glyphs):
        super().__init__(glyphs)
        self.commands = []

    def _add(self, operator, *points):
        self.commands.append(" ".join(f"{value:.3f}" for point in points for value in point) + f" {operator}")

    def _moveTo(self, point):
        self._add("m", point)

    def _lineTo(self, point):
        self._add("l", point)

    def _curveToOne(self, *points):
        self._add("c", *points)

    def _closePath(self):
        self.commands.append("h")


def square(pen):
    left, bottom, right, top = MARGIN, MARGIN, WIDTH - MARGIN, HEIGHT - MARGIN
    r, k = RADIUS, RADIUS * 0.4477
    pen.moveTo((left + r, bottom))
    pen.lineTo((right - r, bottom))
    pen.curveTo((right - k, bottom), (right, bottom + k), (right, bottom + r))
    pen.lineTo((right, top - r))
    pen.curveTo((right, top - k), (right - k, top), (right - r, top))
    pen.lineTo((left + r, top))
    pen.curveTo((left + k, top), (left, top - k), (left, top - r))
    pen.lineTo((left, bottom + r))
    pen.curveTo((left, bottom + k), (left + k, bottom), (left + r, bottom))
    pen.closePath()


def draw(character, size, path):
    font = TTFont(ROOT.parent / "Resources/Fonts/LINESeedJP-Bold.ttf")
    glyphs = font.getGlyphSet()
    glyph = glyphs[font.getBestCmap()[ord(character)]]
    bounds = BoundsPen(glyphs)
    glyph.draw(bounds)
    x0, y0, x1, y1 = bounds.bounds
    scale = size / max(x1 - x0, y1 - y0)
    pen = PDFPen(glyphs)
    square(pen)
    place = Transform().translate(WIDTH / 2, HEIGHT / 2).scale(scale).translate(-(x0 + x1) / 2, -(y0 + y1) / 2)
    glyph.draw(TransformPen(pen, place))
    # Even-odd, so that the character becomes a hole
    content = ("0 g\n" + "\n".join(pen.commands) + "\nf*\n").encode()

    objects = [
        b"<< /Type /Catalog /Pages 2 0 R >>",
        b"<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
        f"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 {WIDTH} {HEIGHT}] /Contents 4 0 R /Resources << >> >>".encode(),
        b"<< /Length %d >>\nstream\n%sendstream" % (len(content), content),
    ]
    data = b"%PDF-1.4\n"
    offsets = []
    for number, body in enumerate(objects, 1):
        offsets.append(len(data))
        data += b"%d 0 obj\n%s\nendobj\n" % (number, body)
    start = len(data)
    data += b"xref\n0 %d\n0000000000 65535 f \n" % (len(objects) + 1)
    data += b"".join(b"%010d 00000 n \n" % offset for offset in offsets)
    data += b"trailer\n<< /Size %d /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n" % (len(objects) + 1, start)
    path.write_bytes(data)


draw("あ", 10.5, ROOT / "Resources/hiragana.pdf")
draw("A", 9.5, ROOT / "Resources/roman.pdf")
