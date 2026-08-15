# Fonts for the share card

Three static TrueType files, read by ImageMagick when it draws the 1200x630
PNG behind `og:image` on a public profile. See `app/services/share_card.rb`.

```
Domine-Regular.ttf    the eyebrow, the rank line, the stat labels
Domine-Bold.ttf       the wordmark, the character name, the stat values
Caveat-Regular.ttf    the tagline, and nothing else
```

They are the same two families the site renders in, and they are here rather
than reused from `app/assets/fonts` because those are woff2, which no
rasteriser reads. Both families are [SIL Open Font License 1.1][ofl], the same
licence and the same source as the web copies; `app/assets/fonts/README.md` is
where that history is written down.

[ofl]: https://openfontlicense.org/

## Regenerating them

The web copies are variable across weights 400 to 700 and split into a `latin`
and a `latin-ext` subset. ImageMagick wants neither: it renders a variable font
at its default instance, so a bold cut has to be a file of its own, and it has
no notion of picking a second file up for an accented character, so the two
subsets have to be one font.

This needs `fonttools` and `brotli`, and is a one-off:

```sh
pip install --user fonttools brotli
python3 - <<'PY'
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont
from fontTools.merge import Merger

def static(src, weight, out):
    font = TTFont(src)
    instantiateVariableFont(font, {"wght": weight}, inplace=True)
    font.save(out)
    return out

for family, weight, out in [("domine", 400, "vendor/fonts/Domine-Regular.ttf"),
                            ("domine", 700, "vendor/fonts/Domine-Bold.ttf"),
                            ("caveat", 400, "vendor/fonts/Caveat-Regular.ttf")]:
    latin = static(f"app/assets/fonts/{family}-latin.woff2", weight, "/tmp/latin.ttf")
    ext = static(f"app/assets/fonts/{family}-latin-ext.woff2", weight, "/tmp/ext.ttf")
    Merger().merge([latin, ext]).save(out)
PY
```

Replacing the web fonts means running this again. The card and the page drawing
in two different faces is not something anybody would notice until somebody
posted a link.

## What is not here

GreenGoth, the display face. It is not committed anywhere (see
`app/assets/fonts/README.md`), so the card is drawn in Domine Bold, which is
what the site falls back to as well. When the file lands, convert it the same
way, drop `GreenGoth.ttf` in this directory, and point `ShareCard::HEAVY` at
it. Nothing else changes, and bumping `ShareCard::VERSION` in the same commit
is what redraws every card that already exists.
