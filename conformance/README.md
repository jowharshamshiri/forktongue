# Conformance

`run.sh` fetches Unicode's two files into `data/`, makes `src/tables.rt` from the first, and fails if the one in the repository differs. Then it runs
forktongue on all of the files below, and fails if one answer is another. It needs an installed Rattle toolchain 0.3.58, and `rack lock` run once in the
repository. `run.sh --table` writes `src/tables.rt` anew.

| Program | Does |
|---|---|
| `table/` | Makes the table |
| `src/main.rt` | Compares, runs the cases, takes names back and forth, and times the longest ones. It shares no code with `table/` |

| File | Cases | From |
|---|---|---|
| IdnaMappingTable.txt | the 1,112,064 characters | [Unicode 18.0.0](https://www.unicode.org/Public/18.0.0/idna/), under the Unicode licence, which `../NOTICE` has. `fetch.sh` pins it by its SHA-256 |
| IdnaTestV2.txt | 6,394 of 6,396 | The same |
| `wpt/toascii.json` | 63 of 87 | [web-platform-tests](https://github.com/web-platform-tests/wpt) at `6b199f22bf686136202e5c769181b37d5eff4fea`, folder `url/resources`, under `wpt/LICENSE.md`. `SHA256SUMS` pins it |
| `wpt/IdnaTestV2-removed.json` | 20 | The same |

Each case of IdnaTestV2.txt runs three times, as `to_ascii` and as `to_unicode`: with every check, with `Options::new()`, and without the checks that can be left
out. A status of a check that is not made is then no error.

No name can have U+FDFA or U+FDFB, whose mappings have spaces among Arabic letters. So the program sees that they are refused, and a test of the can has what they are
mapped to.

**Left out:**

- Two cases of IdnaTestV2.txt that have a surrogate, which no `&str` can hold.
- Its columns for transitional processing, which the standard deprecates and forktongue has not.
- Its status X4_2, an empty label in ToUnicode. Section 4.1 of the standard checks only labels that are not empty.
- The 24 cases of `toascii.json` whose input is ASCII. They are about the URL Standard's own rule, that such a domain is only put in lowercase.
- `IdnaTestV2.json` of web-platform-tests, which is made from IdnaTestV2.txt.

For the cases of web-platform-tests, the program itself refuses an empty name and the characters that the URL Standard forbids in a domain, as a URL parser does after
`to_ascii`.

None of this folder is part of the can.
