# Fonts

## GreenGoth (display / titles)

Blackletter-inspired face by Dimitri Antonov, listed by Fontesk as **free for
commercial use**, which permits self-hosting.

The binary is **not committed** — the Fontesk download sits behind a button
that could not be resolved programmatically, and we would rather not commit a
font we did not fetch ourselves.

### Installing it

1. Download from <https://fontesk.com/greengoth-font/>
2. Drop the files into this directory, named exactly:
   - `greengoth.woff2` (preferred — convert the TTF at
     <https://www.fontsquirrel.com/tools/webfont-generator> if the download has
     no woff2)
   - `greengoth.ttf` (fallback)
3. `bin/rails tailwindcss:build` — propshaft picks the files up automatically;
   the `@font-face` rule in `app/assets/tailwind/application.css` already
   points at these names.

### Without it

The app renders correctly. `--font-display` falls back to a serif stack
(Cinzel → Iowan Old Style → Palatino → Georgia), so titles stay distinct from
body copy — just less gothic.

### Where it is used

Display only: the wordmark, page titles, `h1`–`h3`. Blackletter at paragraph
sizes is genuinely hard to read, so body copy stays on the sans stack. If you
swap the face, change `--font-display` in `app/assets/tailwind/application.css`
and nothing else.
