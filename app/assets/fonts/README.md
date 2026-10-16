# Fonts

Three faces, self-hosted from this directory. **Fredoka** is the body face
(`--font-sans`: copy and dialogue). **National Park** is the display face
(`--font-display`: buttons, keys, labels, the dock and header). **Balsamiq
Sans** is the heading face (`--font-heading`).

```
balsamiq-sans-latin.woff2           31K   regular, everything Latin
balsamiq-sans-latin-ext.woff2       41K   regular, accented glyphs
balsamiq-sans-bold-latin.woff2      28K   bold, everything Latin
balsamiq-sans-bold-latin-ext.woff2  40K   bold, accented glyphs
fredoka-latin.woff2                 29K   variable 300–700, everything Latin
fredoka-latin-ext.woff2              5K   variable 300–700, accented glyphs
national-park-latin.woff2           38K   variable 200–800, everything Latin
national-park-latin-ext.woff2       31K   variable 200–800, accented glyphs
```

All three are [SIL Open Font License 1.1](https://openfontlicense.org/). Fredoka
and National Park are variable, so one file per subset covers every weight. Balsamiq Sans
ships as two static weights, 400 and 700, so a heading at 600 snaps to the
bold file. The `-ext` files are fetched only when a page
shows a glyph in their `unicode-range`. The files and the splits are the ones
Google Fonts serves for each family; they are copied here rather than imported
so no page reaches another host (`test/integration/authentication_test.rb`
asserts that).

The `@font-face` rules are at the top of `app/assets/tailwind/application.css`
and propshaft resolves the bare filenames in `url()` against this directory.
To swap a face: drop the new `.woff2` in, change the name in both places, and
`bin/rails tailwindcss:build`. The fallback stack runs through Nunito, Varela
Round and the system rounded sans, so a blocked font request degrades to
another rounded face rather than to a serif.
