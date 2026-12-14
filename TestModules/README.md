# Test modules

Real module files, in the on-disk format SWORD uses. Until 0.3.3 the package's own parsers were tested on them here. From
0.4.0 the package parses nothing (the host's library does), and these are the source of the tests' texts: eBiblia's
`encoded_fixtures` example reads the KJV, TFG and the USFM KJV from this folder and writes the chapters the fixtures were made from
(`Tests/ScriptureViewerTests/Fixtures`, eBiblia's text JSON from 0.7.0). No test reads them directly.

| Folder | Module | Driver and markup | Licence stated in its `.conf` | Notes |
|---|---|---|---|---|
| `KJV/` | King James Version (1769) with Strong's numbers and morphology, v2.9 | zText, OSIS | "General public license for distribution for any purpose" | The same module the app ships; its search index is left out. The conf notes that the Crown of England holds the rights to the base text. |
| `YLT/` | Young's Literal Translation (1898), v1.1 | zText, GBF | Public Domain | |
| `Weymouth/` | Weymouth New Testament (1912), v1.1 | zText, GBF | Public Domain | New Testament only |
| `DTN/` | Darby Translation Notes, v1.0 | RawCom, GBF | Public Domain | |
| `TFG/` | The Fourfold Gospel and Commentary on Acts (McGarvey and Pendleton), v1.5 | RawCom, GBF | Public Domain | New Testament only |
| `USFM/eng-kjv2006/` | King James Version (1769) with Strong's numbers, from eBible.org | USFM 3, three book files (Genesis, Psalms, John) | Public Domain (`copr.htm`, kept beside them) | Not a SWORD module: the USFM parser's fixture, checked verse by verse against `KJV/` (plan Track V4). eBible's text is CrossWire's KJV; the same UK Crown-patent note applies |

Source: CrossWire's module repository (`rawzip` packages), unzipped. Only public-domain modules, and the KJV the app
already ships, belong here. **Do not add** a module whose conf says "Copyrighted" even when CrossWire may distribute it
(RusVZh, LXX, Azeri and the Chinese Strong's modules are examples): the licence to CrossWire is not a licence to this
repository.

## Larger, restricted data

Until 0.3.3 some tests ran over more modules than can be committed (the corpus tests, `SCRIPTURE_CORPUS_DIR` and the
like). They left with the parsers: the library checks every chapter and entry of a local corpus instead, against its
accepted reading, established from 0.3.3 (eBiblia's `docs/ARCHITECTURE.md` §8), and this package's decoder against it
(eBiblia's `crates/ebtext/tools/parity_decoder.sh`).

Each folder is a SWORD module root (`mods.d/<name>.conf` and `modules/…`), so a folder can also be given to a SWORD
library for a real-SWORD test.
