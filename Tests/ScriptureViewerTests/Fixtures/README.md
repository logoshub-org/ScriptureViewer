# The viewers' fixtures

- `*.json`: chapters as eBiblia's text JSON (`EbScriptureText(json:)` on iOS, `EbScriptureText.fromJson` on Android), the stable form
  of eBiblia's text, made by eBiblia from our own text and the KJV (`TestModules/`). Its `viewer_fixtures` example (after 0.8.0) holds
  the OSIS and USFM they are made from and writes them again: `cargo run --release -p ebtext --example viewer_fixtures --
  ~/source/ScriptureViewer` in eBiblia. They were encoded text until 0.7.0; the encoded text is eBiblia's own form and may change
  between its releases.
  - `chapter_basic`: the invented chapter with one of everything (`ChapterFixture.chapter()`).
  - `psalm23_titles`, `lexical_words`, `lexical_two_words`, `usfm_roles`: the styler's tests of titles, tagged words and USFM roles.
  - `psalm119_default`, `psalm119_markers`: Psalm 119 of the KJV with headings, and with Strong's and morphology markers: the Android
    demo and the Android viewer's tests (`Android/shared/kotlin/scripture/viewer/sample/SampleChapter.kt`).
- `chapter_basic.attributes.golden.txt`: the iOS styler's attributes for `chapter_basic`, the golden file (`RECORD_GOLDEN=1` rewrites it).
