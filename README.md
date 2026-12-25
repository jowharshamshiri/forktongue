# forktongue

International domain names for Rattle programs: a name in any script turned into the ASCII form that DNS takes, and back into the form that people read, with the
checks of Unicode's UTS #46. And Punycode alone. At Unicode 18.0.0.

```rattle
use forktongue::{IdnaError, to_ascii, to_unicode};

/// The name to ask DNS for, from what a person typed: `xn--bcher-kva.example` for `Bücher.example`.
fn name_to_ask(typed: &str) -> Result<String, IdnaError> {
    let name = typed.trim();
    // A final dot says that the name is complete. `to_ascii` refuses it.
    to_ascii(name.strip_suffix('.').unwrap_or(name))
}

/// The name to show to a person: `bücher.example` for `xn--bcher-kva.example`, and `name` itself if it is not right. `name` is in
/// ASCII, as DNS or a certificate has it. Text from elsewhere goes through `to_ascii` first, or what was refused would be shown.
fn name_to_show(name: &str) -> String {
    to_unicode(name).unwrap_or_else(|_| String::from(name))
}
```

## Interface

```rattle
pub const UNICODE_VERSION: (u8, u8, u8);                               // (18, 0, 0)

pub fn to_ascii(domain: &str) -> Result<String, IdnaError>;            // with Options::new()
pub fn to_unicode(domain: &str) -> Result<String, IdnaError>;          // the same

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Options;
impl Options {
    pub fn new() -> Options;                                           // for a program that looks up a host
    pub fn hyphens(self, rule: Hyphens) -> Options;
    pub fn host_characters(self, only: bool) -> Options;
    pub fn dns_lengths(self, check: bool) -> Options;
    pub fn to_ascii(&self, domain: &str) -> Result<String, IdnaError>;
    pub fn to_unicode(&self, domain: &str) -> Result<String, IdnaError>;
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Hyphens { Any, NotAtEnds, Standard }

pub mod punycode {
    pub const MAX_ENCODE: usize;                                       // 1,000 characters
    pub const MAX_DECODE: usize;                                       // 2,000 bytes
    pub fn encode(text: &str) -> Result<String, IdnaError>;
    pub fn decode(text: &str) -> Result<String, IdnaError>;
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum IdnaError {                                                   // Display, std::error::Error
    DisallowedCharacter, NotHostCharacter, InvalidPunycode, NotNormalized, LeadingMark, InvalidHyphen, InvalidJoiner, InvalidBidi,
    EmptyLabel, LabelTooLong, DomainTooLong,
}
```

## What each does

**`to_ascii`** puts the name in lowercase and in normalization form C, checks each label, and writes a label that is not ASCII as `xn--` and its Punycode. A label is what
stands between two dots, and `。` is a dot too. **`to_unicode`** does the same but decodes the `xn--` labels, and does not check DNS's lengths. Both take a name in either form, and also one
that is ASCII in some labels only. Both give an error for a name with any label that is wrong, and no part of it.

**The options** are the checks that UTS #46 leaves to the program:

| | UTS #46 calls it | `Options::new()` |
|---|---|---|
| `hyphens` | CheckHyphens | `NotAtEnds`: no label begins or ends with one. `Standard` also refuses hyphens both third and fourth, which names in use have: `r3---sn-example`. `Any` checks nothing |
| `host_characters` | UseSTD3ASCIIRules | On: of ASCII only letters, digits and hyphens. Turn it off for names that are not of hosts, such as `_dmarc.example`. A name can then have spaces, slashes and control characters |
| `dns_lengths` | VerifyDnsLength | On, for `to_ascii`: labels of 1 to 63 bytes, and names up to 253 |

The rules for joiners and for right-to-left text always hold.

| Error | When |
|---|---|
| `DisallowedCharacter` | No domain name may have the character, or an `xn--` label stands for one that mapping would change or drop: `xn--8i7caa`, which is `ｗｗｗ` |
| `NotHostCharacter` | Another ASCII character than `host_characters` lets in, a colon or a space among them. It may come from mapping |
| `InvalidPunycode` | What follows `xn--` is no Punycode, or stands for nothing (`xn--`) or for ASCII alone (`xn--abc-`) |
| `NotNormalized` | An `xn--` label stands for text that is not in form C: `xn--u-ccb`, which is `u` and a separate accent |
| `LeadingMark` | A label begins with a combining mark |
| `InvalidHyphen` | A hyphen where `hyphens` lets none be, or an `xn--` label that stands for one that begins with `xn--` |
| `InvalidJoiner` | A zero width joiner or non-joiner where it does not change how the letters around it are written (RFC 5892, appendix A) |
| `InvalidBidi` | A name with right-to-left characters has a label whose parts could be seen in another order (RFC 5893) |
| `EmptyLabel` | With `dns_lengths`: two dots together, a dot at either end, or nothing at all |
| `LabelTooLong` | With `dns_lengths`, more than 63 bytes. Always, a label over the limits of `punycode` |
| `DomainTooLong` | With `dns_lengths`, more than 253 bytes |

An error never holds any of the name.

**`punycode::encode` and `decode`** are the bare encoding of RFC 3492: no `xn--`, no dots and no checks, so `decode` can give any text at all. For a name, use the functions above.

## Two mistakes

**Comparing names as people read them.** Look up, store and compare what `to_ascii` gives. What `to_unicode` gives is for showing. It is not what a person typed (`BÜCHER.example`), and it can be a
name too long for DNS. Two names that look the same can be different ones: `аpple.example` with a Cyrillic `а` passes every check, and is not `apple.example`. forktongue does not look for that
(UTS #39 is about it), so where trust hangs on a name, show the ASCII form too.

**Giving more than a name.** `to_ascii` knows no ports, addresses or URLs. With `Options::new()`:

| Given | It gives |
|---|---|
| `example.com:443` | `NotHostCharacter` |
| `example.com.` | `EmptyLabel`. `to_unicode` leaves the dot |
| `127.0.0.1` | `127.0.0.1`: it passes as a name of four labels. So does `１２７。0。0。1`, as `127.0.0.1` |
| `::1`, `[::1]` | `NotHostCharacter` |

So take off the port first, and look for an address both before and in what `to_ascii` gives.

**In a URL** the rules are others. The URL Standard only lowercases a domain that is ASCII already, whatever its `xn--` labels stand for, and turns off each check that can be:

```rattle
fn domain_in_url(domain: &str) -> Result<String, IdnaError> {
    if domain.is_ascii() {
        return Ok(domain.to_ascii_lowercase());
    }
    Options::new().hyphens(Hyphens::Any).host_characters(false).dns_lengths(false).to_ascii(domain)
}
```

After that, the standard has a URL parser refuse an empty name and characters such as `/` and `:`, and look for an IPv4 address.

## Limits

| | |
|---|---|
| A label that is not ASCII | 1,000 characters, and in ASCII 2,000 bytes after `xn--`, also with `dns_lengths` off. More is `LabelTooLong`. Punycode's time grows with the square of a label's length, and these bound it |
| A name | None with `dns_lengths` off: bound what you read before you call. With it on, the name is still mapped and normalized before its length is known |
| Memory | Linear in the name. Normalizing takes the most: up to 16 bytes for each byte of the mapped name, which is mostly as long as the given one, and at most 11 times as long. Then 4 for each character and about 50 for each label |
| Time | Linear in the name, beside the square of a label up to its limit, and n log n in a run of marks. Measured on one machine: 0.8 ms for the worst label to encode (1,000 characters), under 0.1 ms for the worst tried to decode (2,000 bytes), and for a name of 1 MB with `dns_lengths` off 16 ms if its labels are `a`, 200 ms if they are as long as can be, and 300 ms if they are that in Punycode. With `dns_lengths` on, 1 MB is refused after 6 ms |
| Size of a program | The mapping table is 51 KB. unicoil's tables for normalization, classes and joining come to it |

## What is proved

`rack build` checks these claims, with Rattle toolchain 0.3.58.

- **Total:** every function ends and does not panic, for every input, `IdnaError`'s `Display` among them, so `to_string` of an error never fails. That does not cover running out of memory.
- **In bounds:** every index, slice and sum.
- **Nothing beside their results:** the functions allocate, and read and write no file, clock or device (`specs/Allows.antt`). A crate that proves such a limit of
  itself can call them.
- **One version of Unicode:** forktongue's table and unicoil's are of the same one. With a unicoil of another version, the proof fails, and so does the build.
  In a program built with proofs off, each call of `to_ascii` and `to_unicode` panics instead

**Only tested:** that the answers are those of UTS #46. The repository's `conformance/` runs

- every one of the 1,112,064 values of a `char`, against Unicode's IdnaMappingTable.txt. No name can have U+FDFA or U+FDFB, so the can's own tests have what those two are mapped to
- 6,394 of the 6,396 cases of Unicode's IdnaTestV2.txt, both ways and under three sets of options. The other two have a surrogate, which no `&str` can hold
- for each of those names that passes, that `to_ascii` of the result gives the same name again, and so does `to_ascii` of what `to_unicode` gives
- 83 cases of web-platform-tests

Rattle is experimental research software: a proof is checked by that toolchain, under the assumptions that the toolchain's proof report
states. A program built with proofs off has only the tests.

## Standard

[UTS #46](https://www.unicode.org/reports/tr46/) revision 36, for Unicode 18.0.0: ToASCII and ToUnicode with nontransitional processing. [RFC 3492](https://www.rfc-editor.org/rfc/rfc3492) for Punycode, the ContextJ
rules of [RFC 5892](https://www.rfc-editor.org/rfc/rfc5892) and the Bidi rule of [RFC 5893](https://www.rfc-editor.org/rfc/rfc5893).

It differs in this: ToUnicode of the standard gives a text also for a name that is wrong, and `to_unicode` gives only the error. `Hyphens::NotAtEnds` and the limit of a label without
`dns_lengths` are not of the standard.

A later Unicode can change answers, mostly for code points that had no character before.

## What it does not do

- Find names that look alike, or that mix scripts.
- Transitional processing, which turned `ß` into `ss` and which the standard deprecates.
- The stricter list of characters of IDNA 2008 (RFC 5892), and its rules for characters such as the middle dot (ContextO). `☕.example` passes.
- Addresses, ports, URLs, public suffixes, and asking DNS.

## Licence

Apache-2.0. The mapping table is made from Unicode's file, whose licence is in `NOTICE`. The test cases in the repository's `conformance/wpt/` are under the 3-Clause BSD
licence and are not part of the can.
