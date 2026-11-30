"""Writes the wave layer of the app icon: three white waves on a transparent 1024 canvas.
Own geometry (no SF Symbol: the SF Symbols license forbids them in app icons).
Usage: python3 -I tools/icon/make_waves_svg.py <output.svg>"""
import math, sys

SIZE, LEFT, RIGHT = 1024, 260, 764          # wave ends (stroke centres), cap adds half the stroke
ROWS, AMPLITUDE, STROKE, PERIODS = (384, 538, 692), 26, 46, 2

def wave(y):
    # Cubic Bezier approximation of a sine, one segment per quarter period, starting at the trough of a cosine.
    width = (RIGHT - LEFT) / (PERIODS * 4)
    k = 0.5523 * width  # control distance that makes quarter-sine segments smooth
    points = [(LEFT + i * width, y + AMPLITUDE * -math.sin(i * math.pi / 2)) for i in range(PERIODS * 4 + 1)]
    d = f"M{points[0][0]:.1f},{points[0][1]:.1f}"
    for i in range(1, len(points)):
        (x0, y0), (x1, y1) = points[i - 1], points[i]
        # Slopes at the ends: steep at the midline, flat at crests and troughs.
        s0 = -AMPLITUDE * math.pi / 2 / width * math.cos((i - 1) * math.pi / 2)
        s1 = -AMPLITUDE * math.pi / 2 / width * math.cos(i * math.pi / 2)
        c = width / 3
        d += f" C{x0 + c:.1f},{y0 + s0 * c:.1f} {x1 - c:.1f},{y1 - s1 * c:.1f} {x1:.1f},{y1:.1f}"
    return d

paths = "\n".join(f'  <path d="{wave(y)}"/>' for y in ROWS)
open(sys.argv[1], "w").write(f'''<svg xmlns="http://www.w3.org/2000/svg" width="{SIZE}" height="{SIZE}" viewBox="0 0 {SIZE} {SIZE}">
<g fill="none" stroke="#FFFFFF" stroke-width="{STROKE}" stroke-linecap="round" stroke-linejoin="round">
{paths}
</g>
</svg>
''')
