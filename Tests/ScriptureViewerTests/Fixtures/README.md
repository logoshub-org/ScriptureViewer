# The viewers' fixtures

- `*.json`: chapters as eBiblia's text JSON (`EbScriptureText(json:)` on iOS, `EbScriptureText.fromJson` on Android), the stable form
  of eBiblia's text. They were made by eBiblia from our own text and the KJV (`TestModules/`): its `encoded_fixtures` example wrote
  them as encoded text, and from 0.7.0 they are kept as JSON, each checked to give the same encoded text back (2026-12-14, eBiblia
  0.7.1), since the encoded text is eBiblia's own form and may change between its releases. The example holds the OSIS they are made
  from.
  - `chapter_basic`: the invented chapter with one of everything (`ChapterFixture.chapter()`).
  - `psalm23_titles`, `lexical_words`, `lexical_two_words`, `usfm_roles`: the styler's tests of titles, tagged words and USFM roles.
  - `psalm119_default`, `psalm119_markers`: Psalm 119 of the KJV with headings, and with Strong's and morphology markers: the Android
    demo and the Android viewer's tests (`Android/shared/kotlin/scripture/viewer/sample/SampleChapter.kt`).
- `chapter_basic.attributes.golden.txt`: the iOS styler's attributes for `chapter_basic`, the golden file (`RECORD_GOLDEN=1` rewrites it).
