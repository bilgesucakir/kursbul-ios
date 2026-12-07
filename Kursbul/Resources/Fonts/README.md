# Fonts

Put the **Alegreya Sans** files here (not in git yet; the owner adds them):

- `AlegreyaSans-Regular.ttf`
- `AlegreyaSans-Medium.ttf`
- `AlegreyaSans-Bold.ttf`
- `OFL.txt` (the SIL Open Font License that comes with the font; it must ship next to the files)

Source: the official Alegreya Sans release (Huerta Tipográfica, Google Fonts). The names above are listed under
`UIAppFonts` in `Kursbul/Info.plist` and used by `Design/KursbulFont.swift`.

Until the files are here, `KursbulFont` falls back to the system font of the same text style, so the app builds and runs
without them (Dynamic Type works either way).

This README is excluded from the app bundle in `project.yml`.
