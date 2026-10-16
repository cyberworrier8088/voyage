# Fonts for the share card and og.jpg

Static TrueType files read by ImageMagick: by `app/services/share_card.rb` for
the 1200x630 PNG behind `og:image` on a public profile, and by `bin/rails
og:build` for the site-wide `public/og.jpg`. They live here rather than being
reused from `app/assets/fonts` because those are woff2, which no rasteriser
reads.

```
NationalPark-Regular.ttf   share card: the summary line
NationalPark-Bold.ttf      share card: the name, the level line, the achievements heading
BadgeGlyphs.ttf            share card: the six badge glyphs on the pinned-badge chips
BalsamiqSans-Bold.ttf      og.jpg: the tagline pill
```

All are [SIL Open Font License 1.1](https://openfontlicense.org/), cut from
the same files the page serves.

## National Park

The web copy is variable across weights 200 to 800. ImageMagick renders a
variable font at its default instance, so each weight the card uses is a static
cut of the Latin web file:

```sh
pip install --user fonttools brotli
fonttools ttLib.woff2 decompress app/assets/fonts/national-park-latin.woff2 -o np.ttf
fonttools varLib.instancer np.ttf wght=400 -o vendor/fonts/NationalPark-Regular.ttf
fonttools varLib.instancer np.ttf wght=700 -o vendor/fonts/NationalPark-Bold.ttf
```

## Balsamiq Sans

The Latin bold web file decompressed:

```sh
fonttools ttLib.woff2 decompress app/assets/fonts/balsamiq-sans-bold-latin.woff2 -o vendor/fonts/BalsamiqSans-Bold.ttf
```

Replacing a web font means running the matching step again, or the image and
the page draw in two different faces.

## BadgeGlyphs

A 3K subset: U+2691 and U+2694 from Noto Sans Symbols, U+270E, U+2714, U+2726
and U+2739 from Noto Sans Symbols 2, merged with `fonttools merge`. National
Park has none of these code points, so a new glyph in `Badges::ENTRIES` needs
adding to the subset:

```sh
fonttools varLib.instancer "NotoSansSymbols[wght].ttf" wght=400 -o sym1.ttf
pyftsubset sym1.ttf --unicodes=U+2691,U+2694 --output-file=a.ttf
pyftsubset NotoSansSymbols2-Regular.ttf --unicodes=U+270E,U+2714,U+2726,U+2739 --output-file=b.ttf
fonttools merge a.ttf b.ttf --output-file=vendor/fonts/BadgeGlyphs.ttf
```
