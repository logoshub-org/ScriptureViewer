# The iOS viewer's fixtures

- `*.ebtx`: chapters as encoded text (`ScriptureText(encoded:)`), made by the host's library, eBiblia, from our own text and the
  KJV's Psalm 23: `cargo run --release -p ebtext --example encoded_fixtures -- <this repository>` in eBiblia writes them here
  (and the Kotlin parity tests' in `Transpile/Tests/ScriptureTextTests/Resources`). The example holds the OSIS they are made from.
  - `chapter_basic`: the invented chapter with one of everything (`ChapterFixture.chapter()`).
  - `psalm23_titles`, `lexical_words`, `lexical_two_words`: the styler's tests of titles and of tagged words.
- `chapter_basic.attributes.golden.txt`: the styler's attributes for `chapter_basic`, the golden file (`RECORD_GOLDEN=1` rewrites it).
