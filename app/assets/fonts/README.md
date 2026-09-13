# Fonts

One face, **Fredoka**, self-hosted from this directory. It is the display face
(titles, buttons, labels) and the body face, so the whole UI reads as one
rounded, game-like voice.

```
fredoka-latin.woff2       30K   everything Latin
fredoka-latin-ext.woff2    5K   accented glyphs, fetched only when a page shows one
```

Fredoka is [SIL Open Font License 1.1](https://openfontlicense.org/) and
variable across weights 300 to 700, so one file per subset covers every weight
the design uses. The files and the `unicode-range` splits are the ones Google
Fonts serves for the family; they are copied here rather than imported so no
page reaches another host (`test/integration/authentication_test.rb` asserts
that).

The `@font-face` rules are at the top of `app/assets/tailwind/application.css`
and propshaft resolves the bare filenames in `url()` against this directory.
To swap the face: drop the new `.woff2` in, change the name in both places, and
`bin/rails tailwindcss:build`. The fallback stack runs through Nunito, Varela
Round and the system rounded sans, so a blocked font request degrades to
another rounded face rather than to a serif.
