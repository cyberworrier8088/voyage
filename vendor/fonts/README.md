# Fonts for the share card

Two static TrueType files, read by ImageMagick when it draws the 1200x630
PNG behind `og:image` on a public profile. See `app/services/share_card.rb`.

```
Fredoka-Regular.ttf   the eyebrow, the address, the stat labels
Fredoka-Bold.ttf      the wordmark, the tagline, the name, the rank line, the stat values
```

They are the same family the site renders in, and they are here rather than
reused from `app/assets/fonts` because those are woff2, which no rasteriser
reads. Fredoka is [SIL Open Font License 1.1][ofl], the same licence and the
same source as the web copies.

[ofl]: https://openfontlicense.org/

## Regenerating them

The web copy is variable across weights 300 to 700. ImageMagick renders a
variable font at its default instance, so each weight the card uses has to be a
static file of its own. Both cuts are instanced from Google's
`Fredoka[wdth,wght].ttf` with `fonttools`:

```sh
pip install --user fonttools brotli
fonttools varLib.instancer "Fredoka[wdth,wght].ttf" wght=400 wdth=100 -o vendor/fonts/Fredoka-Regular.ttf
fonttools varLib.instancer "Fredoka[wdth,wght].ttf" wght=700 wdth=100 -o vendor/fonts/Fredoka-Bold.ttf
```

Replacing the web font means running this again, or the card and the page draw
in two different faces.
