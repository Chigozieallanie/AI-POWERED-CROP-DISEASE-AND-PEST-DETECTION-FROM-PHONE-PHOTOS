"""Builds PNG brand assets from Joel's PlatCare SVGs. Run with cairosvg available."""
import re, sys
from pathlib import Path
import cairosvg

src, out, launch = Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3])
light = (src / "platcare-logo-light.svg").read_text()
defs = re.search(r"<defs>.*?</defs>", light, re.S).group(0)
mark = light[light.index("<!-- Four rounded"):light.index("<!-- Font glyphs")]

def svg(view: str, background: str = "") -> str:
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{view}">{defs}{background}{mark}</svg>'

def png(text: str, path: Path, size: int) -> None:
    cairosvg.svg2png(bytestring=text.encode(), write_to=str(path), output_width=size, output_height=size)

# The mark (corners and leaves) spans x 282-737, y 242-659; its centre is (509.5, 450.5).
png(svg("169.5 110.5 680 680"), out / "platcare_mark.png", 768)
png(light, out / "platcare_logo.png", 768)
png((src / "platcare-logo-dark.svg").read_text(), out / "platcare_logo_dark.png", 768)
white = '<rect x="-1000" y="-1000" width="3000" height="3000" fill="#FFFFFF"/>'
# Launcher: full-bleed white with the mark; adaptive foreground keeps it in the 66% safe zone.
png(svg("119.5 60.5 780 780", white), launch / "icon.png", 1024)
png(svg("-50.5 -109.5 1120 1120"), launch / "icon_foreground.png", 1024)
png(svg("9.5 -49.5 1000 1000"), launch / "splash.png", 1152)
