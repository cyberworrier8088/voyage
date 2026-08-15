# Fonts

## GreenGoth (display / titles)

Blackletter-inspired face by Dimitri Antonov, listed by Fontesk as **free for
commercial use**, which permits self-hosting.

The binary is **not committed**: the Fontesk download sits behind a button
that could not be resolved programmatically, and we would rather not commit a
font we did not fetch ourselves.

### Installing it

1. Download from <https://fontesk.com/greengoth-font/>
2. Drop the files into this directory, named exactly:
   - `greengoth.woff2` (preferred; convert the TTF at
     <https://www.fontsquirrel.com/tools/webfont-generator> if the download has
     no woff2)
   - `greengoth.ttf` (fallback)
3. `bin/rails tailwindcss:build`, and propshaft picks the files up automatically;
   the `@font-face` rule in `app/assets/tailwind/application.css` already
   points at these names.

### Without it

The app renders correctly. `--font-display` falls back to a serif stack
(Cinzel → Iowan Old Style → Palatino → Georgia), so titles stay distinct from
body copy, just less gothic.

### Where it is used

Display only: the wordmark, page titles, `h1` through `h3`. Blackletter at paragraph
sizes is genuinely hard to read, so body copy runs on a second face. If you
swap the face, change `--font-display` in `app/assets/tailwind/application.css`
and nothing else.

## Domine (body) and Caveat (the hand)

Both are **committed**, both are **served from this origin**, and both are here
in this directory:

```
domine-latin.woff2       28K   body copy
domine-latin-ext.woff2   15K   accented glyphs, fetched only if a page shows one
caveat-latin.woff2       73K   the lord's letter, and nothing else
caveat-latin-ext.woff2   29K
```

Both are [SIL Open Font License 1.1][ofl], which is what makes self-hosting
legal as well as sensible; the full text and the copyright lines travel with
each family's Google Fonts listing. Both are **variable** across weights
400 to 700, so one file per subset covers every weight the design uses instead of
four static cuts.

[ofl]: https://openfontlicense.org/

They used to come from Google Fonts, through an
`@import url("https://fonts.googleapis.com/…")` at the top of
`app/assets/tailwind/application.css`. That was wrong twice over: it broke the
"no external asset hosts" rule this project states in both `README.md` and
`PRODUCT.md`, and an `@import` is the slowest possible way to ask for a font.
The browser cannot even discover the URL until it has fetched and parsed a
render-blocking stylesheet, so the request is a second round trip stacked
behind the first. `test/integration/authentication_test.rb` now asserts that no
page and no stylesheet reaches another host.

### Replacing or updating them

The `@font-face` rules and their `unicode-range` splits are at the top of
`app/assets/tailwind/application.css`, and propshaft resolves the bare
filenames in `url()` against this directory, so a swap is: drop the new
`.woff2` in, keep the name or change it in both places, `bin/rails
tailwindcss:build`. The `unicode-range` values are copied verbatim from
Google's own CSS for these families; if you re-subset the fonts yourself,
re-copy the ranges to match or glyphs will silently fall back.

There is no sans-serif anywhere in this design. The stack falls back through
Iowan Old Style → Charter → Palatino → Georgia, every step a serif, so a
blocked or failed font request degrades to another serif rather than to a
system sans.

`--font-sans` is deliberately redefined to the same serif stack. Tailwind ships
a sans-serif default for it, and leaving that in place would mean a single
stray `font-sans` utility could quietly reintroduce one.
