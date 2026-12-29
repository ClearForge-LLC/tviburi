//! TVI-WO-1316 (1), invariant 2: every page citation in a release's sources, held to the held texts' pages.
//!
//! Three committed files, under `tests/ci/`:
//! - `pages-hand.tsv`, the hand inputs:
//!   - `default PATH DOC`: the document of PATH's citations that name none (step 0's Q2);
//!   - `attribute PATH LINE-SHA256 ORD DOC WHY`: the document of the ORD-th citation (from 0) on the line of PATH whose text
//!     has that sha256, where the clause rule names the wrong one (ruled 2026-12-25T14:30Z Q8);
//!   - `range KIND A B C DOC PAGE FROM TO WHY`: the excerpt of a ledger row no rule finds (Q9's `no-heading`), by line.
//! - `pages.tsv`, the index, written on Furnace from the held texts by `tviburi-release pages`:
//!   - `held DOC SHA256`;
//!   - `page DOC PAGE FROM TO SHA256`: the page's lines (a page with no footer has its neighbours' range: step 0's Q3);
//!   - `excerpt KIND A B C DOC CITED PAGE FROM TO SHA256 MARK`: a ledger row's excerpt, or a computed citation's. KIND A B C
//!     is `field PERIPHERAL REGISTER FIELD`, `bench FIELD - -`, or a guard table's row (`computed`, below); CITED, the row's
//!     pages in its citation, comma-separated. PAGE is always among them: an excerpt found on another page is refused, never
//!     marked (#149's review, B1). MARK is `no-heading` when a `range` row gave the lines, else `-` (Q9).
//! - `pages.log`, the Furnace run's record, pinned by `pages.log.sha256` (R1).
//!
//! Lines are numbered from 1. Hashes are over the held text's raw bytes, line endings included; a line's sha256 in an
//! `attribute` row is over the source line's text without its ending. No held text is in any of the three files.

use crate::cites::{self, Cite};
use crate::json::{self, Value};
use crate::sha256;
use std::collections::{BTreeMap, BTreeSet};
use std::fs;
use std::path::Path;

/// The held texts: document, pages, the sha256 of the text on Furnace (RM0433 Rev 9 as tests/1203's held-text check pins it;
/// DS12117 Rev 10, `~/.cache/aet-held/ds12117-rev10.txt`), and whether page markers bound its pages (cites::pages).
pub const HELD: [(&str, u32, &str, bool); 2] = [
    ("RM0433", 3329, "8e02c0c01d35d22a69e41325a382170d03ad17ff3c36a756f5e1c77fb659cfb4", false),
    ("DS12117", 357, "e6909c5217aa93f78ebe00b7bdfb6635e1c0583411d5ef478471885dd0d5e3e6", true),
];
pub const INDEX: &str = "tests/ci/pages.tsv";
pub const HAND: &str = "tests/ci/pages-hand.tsv";
pub const LOG: &str = "tests/ci/pages.log";
pub const PIN: &str = "tests/ci/pages.log.sha256";
const LOG_HEAD: &str = "tviburi-release pages 1";

/// A ledger row's identity in the index: KIND A B C.
pub type Key = (String, String, String, String);

#[derive(Default, Debug)]
pub struct Hand {
    pub defaults: BTreeMap<String, String>,
    pub attrs: BTreeMap<(String, String, usize), String>,
    pub ranges: BTreeMap<Key, (String, u32, usize, usize)>,
}

fn rows(text: &str) -> impl Iterator<Item = (usize, Vec<&str>)> {
    text.lines().enumerate().filter(|(_, l)| !l.is_empty() && !l.starts_with('#')).map(|(i, l)| (i + 1, l.split('\t').collect()))
}

fn held(doc: &str) -> Option<u32> {
    HELD.iter().find(|h| h.0 == doc).map(|h| h.1)
}

/// Are pages FIRST-LAST of DOC a held text's pages? Else the refusal, by name, completing "citation …": checked before
/// any range is expanded or any page looked up (#154's review: a page 0, or past the last, was a panic; a range to
/// 4294967295 was 4e9 page pairs).
fn bounded(doc: &str, first: u32, last: u32) -> Result<(), String> {
    match held(doc) {
        None => Err(format!(" is to {doc}, which has no held text")),
        Some(total) if first == 0 || last > total => Err(format!(", p{first}-{last}, is past {doc}'s {total} pages")),
        Some(_) => Ok(()),
    }
}

fn num<T: std::str::FromStr>(s: &str, what: &str, at: &str) -> Result<T, String> {
    s.parse().map_err(|_| format!("{at}: {what} {s:?} is not a number"))
}

fn key(f: &[&str]) -> Key {
    (f[0].to_string(), f[1].to_string(), f[2].to_string(), f[3].to_string())
}

pub fn parse_hand(text: &str) -> Result<Hand, String> {
    let mut h = Hand::default();
    for (n, f) in rows(text) {
        let at = format!("{HAND}:{n}");
        let doc = |d: &str| held(d).map(|_| d.to_string()).ok_or(format!("{at}: {d:?} is not a held document"));
        let fresh = match f.as_slice() {
            ["default", path, d] => h.defaults.insert(path.to_string(), doc(d)?).is_none(),
            ["attribute", path, sha, ord, d, why] if !why.is_empty() => {
                h.attrs.insert((path.to_string(), sha.to_string(), num(ord, "the place", &at)?), doc(d)?).is_none()
            }
            ["range", k @ .., d, page, from, to, why] if k.len() == 4 && !why.is_empty() => {
                let (from, to) = (num(from, "a line", &at)?, num(to, "a line", &at)?);
                if from == 0 || to < from {
                    return Err(format!("{at}: lines {from}-{to} are not a range"));
                }
                h.ranges.insert(key(k), (doc(d)?, num(page, "the page", &at)?, from, to)).is_none()
            }
            _ => return Err(format!("{at}: not a default, attribute or range row, with every field")),
        };
        if !fresh {
            return Err(format!("{at}: a second row for the same file, citation or ledger row"));
        }
    }
    Ok(h)
}

/// A release source: its path and its text.
pub struct Source {
    pub path: String,
    pub text: String,
}

/// One citation, its document resolved.
#[derive(Debug, PartialEq, Eq, Clone)]
pub struct Resolved {
    pub path: String,
    pub line: usize,
    pub doc: String,
    pub first: u32,
    pub last: u32,
}

/// Every citation in SOURCES with its document: the `attribute` row's, else the one its clause names, else its file's
/// `default`. Refused: a citation with no document, a document not held, a page past its document's last, and a hand row
/// that no citation needs (an `attribute` that names the document the rule already gives, or matches no citation; a
/// `default` for a file with no citation that names no document).
pub fn resolve(sources: &[Source], hand: &Hand) -> (Vec<Resolved>, Vec<String>) {
    let (mut out, mut errs) = (Vec::new(), Vec::new());
    let (mut used_attrs, mut used_defaults) = (BTreeSet::new(), BTreeSet::new());
    for s in sources {
        let lines: Vec<&str> = s.text.lines().collect();
        let (found, bad) = cites::scan(&s.text);
        errs.extend(bad.into_iter().map(|(line, e)| format!("{}:{line}: {e}", s.path)));
        for Cite { line, ord, first, last, named } in found {
            let at = format!("{}:{line}", s.path);
            let k = (s.path.clone(), sha256::hex(lines[line - 1].as_bytes()), ord);
            let by_rule = named.clone().or_else(|| hand.defaults.get(&s.path).cloned());
            if named.is_none() && by_rule.is_some() {
                used_defaults.insert(s.path.clone());
            }
            let doc = match (hand.attrs.get(&k), by_rule) {
                (Some(d), rule) => {
                    used_attrs.insert(k.clone());
                    if rule.as_deref() == Some(d.as_str()) {
                        errs.push(format!("{at}: citation {ord}'s attribute row names {d}, which its rule already gives: not needed"));
                    }
                    d.clone()
                }
                (None, Some(d)) => d,
                (None, None) => {
                    errs.push(format!("{at}: citation {ord} names no document, and {HAND} has no default row for its file"));
                    continue;
                }
            };
            match bounded(&doc, first, last) {
                Err(e) => errs.push(format!("{at}: citation {ord}{e}")),
                Ok(()) => out.push(Resolved { path: s.path.clone(), line, doc, first, last }),
            }
        }
    }
    for k in hand.attrs.keys().filter(|k| !used_attrs.contains(*k)) {
        errs.push(format!("{HAND}: the attribute row for {} (line sha256 {}, citation {}) matches no citation: stale", k.0, k.1, k.2));
    }
    for p in hand.defaults.keys().filter(|p| !used_defaults.contains(*p)) {
        errs.push(format!("{HAND}: the default row for {p} is not needed: no citation of it names no document"));
    }
    (out, errs)
}

/// A ledger row that cites: its key, its citation's pages by document, and, for a field row, its bits.
#[derive(Debug, Clone)]
pub struct LedgerRow {
    pub key: Key,
    pub cited: Vec<(String, u32)>,
    pub bits: Option<String>,
    pub section: Option<String>,
    pub quotes: Vec<String>,
    /// A bench row's clauses, (document, section, page), and the fields its `bit` names (`RCC_AHB1ENR.DMA1EN`).
    pub clauses: Vec<(String, String, u32)>,
    pub fields: Vec<String>,
    /// A computed citation's excerpt, found on its cited page alone (`computed`); None for a ledger row.
    pub find: Option<Find>,
}

/// What a computed citation's page must hold: for a pin, its table's caption (a line that begins `Table 9.` or `Table 8.`, so a
/// Table 8 row moved to a Table 9 page, where the pin is named too, is refused), and a line that begins with the word (a Table 9
/// row's pin; the held DS12117 text
/// spells some letter by letter, `P C 0`), a line holding the pin's name (Table 8, below), the heading of those bits and that
/// field, or the phrase.
/// Table 8's text is spaced at random (`P H 2 I / O`, `PC14-` then `OSC32_IN`, `P I 1 5I / O`), so a line holds a pin when the
/// line, its spaces removed, has the name with no letter or `_` before it and, after it, the line's end, `I/O`, or neither a
/// letter, a digit nor `_` (`PA0_C` and `PA10` are not `PA0`; `SPI3` is not `PI3`). Measured on the held text: each of the
/// 168 LQFP144 rows is on its own page by this rule and on no other page of Table 8, so a page moved inside it is caught.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Find {
    Row(String, String),
    Pin(String, String),
    Heading(String, String),
    Phrase(String),
}

/// #149's review, B2: the guards' tables whose page numbers a refusal's citation is built from at run time
/// (`"Table 9 p" + cell.Page`), read here so that each feeds the index as a citation with its excerpt: (path, table, document).
/// Each table must be found in its source with a row, or the run is refused: a reader that no longer matches reads nothing.
pub const COMPUTED: [(&str, &str, &str); 4] = [
    ("model/GuardedSTM32_GPIOPort.cs", "AfTable", "DS12117"),
    ("model/GuardedSTM32_GPIOPort.cs", "Lqfp144", "DS12117"),
    ("model/GuardedSTM32H7_RCC.cs", "Oscillators", "RM0433"),
    ("model/GuardedSTM32H7_RCC.cs", "MuxDef", "RM0433"),
];

fn computed_row(table: &str, a: &str, b: &str, doc: &str, page: u32, find: Find) -> LedgerRow {
    LedgerRow {
        key: (table.into(), a.into(), b.into(), "-".into()),
        cited: vec![(doc.into(), page)],
        bits: None,
        section: None,
        quotes: vec![],
        clauses: vec![],
        fields: vec![],
        find: Some(find),
    }
}

/// One line of a C# source as the table readers see it (TVI-WO-1325):
/// - `code`, the line with its comments removed;
/// - `bare`, that with each string's and char's contents blanked, byte for byte, so a match in it is live code and its
///   offsets are `code`'s;
/// - `comment`, the text of its `//` and `/* */` comments, a block tracked across lines. A doc comment (exactly `///`, or
///   `/**` but not `/***`, a banner) is prose: it is in neither;
/// - `under_if`, whether an `#if` holds it. Under `#if` no block comment opens: C# reads a skipped section as disabled text,
///   so a `/*` there must not swallow its `#endif` (#154's review, B1). Its directives stay read, and every row is refused;
/// - `unlexed`, whether it opens a string this reader does not lex: raw (`"""`), interpolated (`$"`) or verbatim (`@"`),
///   each of which can hold a quote or a line break unescaped. The guard sources hold none; a table's source with one is
///   refused (#149's fourth review).
struct Lexed {
    code: String,
    bare: String,
    comment: String,
    under_if: bool,
    unlexed: bool,
}

fn lex(text: &str) -> Vec<Lexed> {
    let (mut out, mut block, mut depth): (Vec<Lexed>, Option<bool>, usize) = (Vec::new(), None, 0);
    for line in text.lines() {
        let d = line.trim_start().strip_prefix('#').map(str::trim_start);
        if let (None, Some(d)) = (block, d) {
            if d.starts_with("if") {
                depth += 1;
            } else if d.starts_with("endif") {
                depth = depth.saturating_sub(1);
            }
            out.push(Lexed { code: String::new(), bare: String::new(), comment: String::new(), under_if: depth > 0, unlexed: false });
            continue;
        }
        let c: Vec<char> = line.chars().collect();
        let (mut code, mut bare, mut comment, mut unlexed) = (String::new(), String::new(), String::new(), false);
        let mut i = 0;
        while i < c.len() {
            if let Some(doc) = block {
                if c[i] == '*' && c.get(i + 1) == Some(&'/') {
                    block = None;
                    i += 2;
                    continue;
                }
                if !doc {
                    comment.push(c[i]);
                }
                i += 1;
                continue;
            }
            match (c[i], c.get(i + 1).copied()) {
                ('/', Some('/')) => {
                    if !(c.get(i + 2) == Some(&'/') && c.get(i + 3) != Some(&'/')) {
                        comment.extend(&c[i + 2..]);
                    }
                    break;
                }
                ('/', Some('*')) if depth == 0 => {
                    block = Some(c.get(i + 2) == Some(&'*') && !matches!(c.get(i + 3), Some('/' | '*')));
                    i += 2;
                }
                (q @ ('"' | '\''), _) => {
                    unlexed |= q == '"' && (matches!(i.checked_sub(1).map(|k| c[k]), Some('@' | '$')) || c.get(i + 1..i + 3) == Some(&['"', '"']));
                    code.push(q);
                    bare.push(q);
                    i += 1;
                    while let Some(&x) = c.get(i) {
                        if x == q {
                            code.push(q);
                            bare.push(q);
                            i += 1;
                            break;
                        }
                        let n = if x == '\\' && i + 1 < c.len() { 2 } else { 1 };
                        for &y in &c[i..i + n] {
                            code.push(y);
                            bare.push_str(&" ".repeat(y.len_utf8()));
                        }
                        i += n;
                    }
                }
                (x, _) => {
                    code.push(x);
                    bare.push(x);
                    i += 1;
                }
            }
        }
        out.push(Lexed { code, bare, comment, under_if: depth > 0, unlexed });
    }
    out
}

/// Does BARE (code, its strings blanked) spell a name another way: `@` before an identifier (`new @MuxDef(`), or a `\u`
/// escape (`new MuxD\u0065f(`)? C# reads either as the plain name; `tokens` does not, so neither the reader nor the count
/// would see it (#154's review, B2). The guard sources hold none.
fn unnamed(bare: &str) -> bool {
    bare.contains("\\u") || bare.contains("\\U") || bare.match_indices('@').any(|(i, _)| bare[i + 1..].starts_with(|c: char| c.is_alphanumeric() || c == '_'))
}

/// TEXT's words and marks: each run of letters, digits and `_`, and each other character but a space.
fn tokens(text: &str) -> Vec<&str> {
    let mut t = Vec::new();
    let mut i = 0;
    while let Some(c) = text[i..].chars().next() {
        let n = if c.is_ascii_alphanumeric() || c == '_' { text[i..].find(|x: char| !(x.is_ascii_alphanumeric() || x == '_')).unwrap_or(text.len() - i) } else { c.len_utf8() };
        if !c.is_whitespace() {
            t.push(&text[i..i + n]);
        }
        i += n;
    }
    t
}

/// Does TEXT hold the words WANT in a row, however spaced?
fn holds(text: &str, want: &[&str]) -> bool {
    tokens(text).windows(want.len()).any(|w| w == want)
}

/// Is a row (WANT, the words that open one; PAT, the exact text the reader reads) on line L of TABLE? Refused: a row a
/// comment holds, unless the line's own row is live (a trailing comment after a well-formed row is accepted), and a row
/// under `#if`. A commented-out row is refused, never skipped: a row that should go is deleted.
fn live(table: &str, l: &Lexed, want: &[&str], pat: &str) -> Result<Option<usize>, String> {
    let row = l.bare.find(pat);
    if row.is_none() && holds(&l.comment, want) {
        return Err(refused(table, GONE, &l.comment));
    }
    if row.is_some() && l.under_if {
        return Err(refused(table, UNDER, &l.code));
    }
    Ok(row.map(|at| at + pat.len()))
}

const GONE: &str = "a commented-out row is refused, never skipped";
const UNDER: &str = "a row under #if is refused, never read";

/// A refusal of TABLE for WHAT, with the first 60 characters of the text S that earned it.
fn refused(table: &str, what: &str, s: &str) -> String {
    format!("{table}: {what}: {}", s.trim().chars().take(60).collect::<String>())
}

/// A `const string NAME = "…";` table's rows: one string, its line ending in `";` (a trailing comment aside). A table
/// split with `" +`, on its line or across lines, would read one row and pass.
fn string_rows(table: &str, lexed: &[Lexed]) -> Result<Vec<String>, String> {
    let pat = format!("const string {table} = \"");
    let mut out = Vec::new();
    for l in lexed {
        if let Some(at) = live(table, l, &["const", "string", table, "="], &pat)? {
            let whole = l.bare[at..].trim_end().strip_suffix("\";").is_some_and(|b| !b.contains('"'));
            if !whole {
                return Err(format!("{table}: its line is not one string ending in \";\", so it is not read whole"));
            }
            out.extend(l.code[at..].trim_end().trim_end_matches("\";").split(';').map(String::from));
        }
    }
    Ok(out)
}

/// The `MuxDef` constructions live code (BARE: no comment, no string) may hold: each `new` of a type named `MuxDef`
/// (`new MuxDef(`, `new Ns.MuxDef(`, `new global::MuxDef(`), and each target-typed `new(`, whose type the reader cannot
/// see. The reader reads only `new MuxDef(` rows and must read as many.
fn constructions(bare: &str) -> usize {
    let t = tokens(bare);
    (0..t.len())
        .filter(|&k| t[k] == "new")
        .filter(|&k| {
            let mut j = k + 1;
            let mut last = None;
            while let Some(&w) = t.get(j) {
                match w {
                    "." | ":" => {}
                    w if w.starts_with(|c: char| c.is_ascii_alphabetic() || c == '_') => last = Some(w),
                    _ => break,
                }
                j += 1;
            }
            t.get(j) == Some(&"(") && last.is_none_or(|w| w == "MuxDef")
        })
        .count()
}

/// The rows of one table in TEXT, read from live code alone (`lex`):
/// - `AfTable`, the string `PIN:PAGE:AF0,...;...` (DS12117 Table 9): each pin's row on its page;
/// - `Lqfp144`, the string `PIN:NUMBER:PAGE;...` (DS12117 Table 8): each pin's row on its page;
/// - `Oscillators`, the tuples `(mask, BIT, sel, "NAME", "OSC", PROSE, PAGE)`: NAME's bit heading on PAGE (§8.7.2), and on
///   PROSE the sentence the refusal quotes from §8.5.2;
/// - `MuxDef`, each `new MuxDef("REG", offset, "FIELD", LSB, WIDTH, PAGE, ...)`: FIELD's heading, its bits, on PAGE.
/// Each refuses a source it cannot read whole: no row read, a table line that does not end in `";`, a commented-out row,
/// a row under `#if`, a `MuxDef` short of its page, or a count of `MuxDef` rows read that differs from the constructions
/// in the source. A doc comment, a string and a trailing comment after a row are not rows.
pub fn computed(table: &str, doc: &str, text: &str) -> Result<Vec<LedgerRow>, String> {
    let n = |x: &str| x.trim().parse::<u32>().map_err(|_| format!("{table}: {x:?} is not a number"));
    let quoted = |x: &str| x.trim().trim_matches('"').to_string();
    let lexed = lex(text);
    if let Some(l) = lexed.iter().find(|l| l.unlexed) {
        return Err(refused(table, "a raw, interpolated or verbatim string is refused in its source, which this reader does not lex", &l.code));
    }
    if let Some(l) = lexed.iter().find(|l| unnamed(&l.bare)) {
        return Err(refused(table, "an @-name or a \\u escape outside a string is refused in its source, which this reader does not read as a name", &l.code));
    }
    let mut out = Vec::new();
    match table {
        "AfTable" => {
            for r in string_rows(table, &lexed)? {
                let f: Vec<&str> = r.split(':').collect();
                out.push(computed_row(table, f[0], "-", doc, n(f.get(1).unwrap_or(&""))?, Find::Row(f[0].into(), "Table 9.".into())));
            }
        }
        "Lqfp144" => {
            for r in string_rows(table, &lexed)? {
                let f: Vec<&str> = r.split(':').collect();
                out.push(computed_row(table, f[0], "-", doc, n(f.get(2).unwrap_or(&""))?, Find::Pin(f[0].into(), "Table 8.".into())));
            }
        }
        "Oscillators" => {
            let tuples = |s: &str| s.split('(').skip(1).map(|t| t.split(')').next().unwrap_or(t).to_string()).collect::<Vec<_>>();
            // The declaration, not a test of it (`Oscillators ==`); a second one would go unread, so it is refused.
            let decl = |b: &str| b.match_indices("Oscillators =").map(|(i, _)| i).find(|&i| !b[i + 13..].starts_with('='));
            let found: Vec<usize> = lexed.iter().enumerate().filter(|(_, l)| decl(&l.bare).is_some()).map(|(k, _)| k).collect();
            if found.len() > 1 {
                return Err(format!("{table}: declared {} times: only one table is read, so it is refused", found.len()));
            }
            let start = found.first().copied().unwrap_or(lexed.len());
            // A row commented out: a comment holding a whole 7-tuple, or, on a line with no live tuple, one that opens a tuple of
            // the table's shape, `(NAME, NUMBER` (a tuple commented out across lines). A trailing note is not one.
            let opens = |s: &str| tokens(s).windows(4).any(|w| w[0] == "(" && w[1].starts_with(|c: char| c.is_ascii_alphabetic()) && w[2] == "," && w[3].chars().all(|c| c.is_ascii_digit()));
            let mut body = String::new();
            for (k, l) in lexed.iter().enumerate().skip(start) {
                let from = if k == start { decl(&l.bare).unwrap_or(0) + "Oscillators =".len() } else { 0 };
                let to = l.bare[from..].find("};").map(|e| from + e);
                let whole = tuples(&l.comment).iter().any(|t| t.split(',').count() == 7);
                if whole || (!l.code[from..].contains('(') && opens(&l.comment)) {
                    return Err(refused(table, GONE, &l.comment));
                }
                if l.under_if {
                    return Err(refused(table, UNDER, &l.code));
                }
                body += &l.code[from..to.unwrap_or(l.code.len())];
                if to.is_some() {
                    break;
                }
            }
            for t in tuples(&body) {
                let f: Vec<&str> = t.split(',').collect();
                if f.len() != 7 {
                    return Err(format!("{table}: ({t}) is not a 7-tuple"));
                }
                let name = quoted(f[3]);
                out.push(computed_row(table, &name, "bit", doc, n(f[6])?, Find::Heading(n(f[1])?.to_string(), name.clone())));
                out.push(computed_row(table, &name, "prose", doc, n(f[5])?, Find::Phrase(format!("does not allow programming the {name} bit"))));
            }
        }
        _ => {
            let pat = "new MuxDef(";
            for l in &lexed {
                let Some(at) = live(table, l, &["new", "MuxDef", "("], pat)? else { continue };
                let f: Vec<&str> = l.code[at..].split(',').collect();
                if f.len() < 6 {
                    return Err(format!("{table}: {} has fewer than six arguments on its line", l.code.trim()));
                }
                let (field, lsb, width) = (quoted(f[2]), n(f[3])?, n(f[4])?);
                if width == 0 || lsb.checked_add(width).is_none_or(|e| e > 32) {
                    return Err(format!("{table}: {field} is {width} bits from bit {lsb}, not a field of a 32-bit register"));
                }
                let bits = if width == 1 { lsb.to_string() } else { format!("{}:{lsb}", lsb + width - 1) };
                out.push(computed_row(table, &field, "-", doc, n(f[5])?, Find::Heading(bits, field.clone())));
            }
            let made = constructions(&lexed.iter().map(|l| l.bare.as_str()).collect::<Vec<_>>().join("\n"));
            if made != out.len() {
                return Err(format!("{table}: the source constructs {made} and the reader read {}: a construction it does not match is refused", out.len()));
            }
        }
    }
    if out.is_empty() {
        return Err(format!("{table}: no row read: its reader no longer matches the source"));
    }
    for r in &out {
        for (d, p) in &r.cited {
            bounded(d, *p, *p).map_err(|e| format!("{table}: {} {}: its citation{e}", r.key.1, r.key.2))?;
        }
    }
    Ok(out)
}

/// The field and bench rows of a LEDGER.jsonl. A citation's pages take the document its clause names, else the first the
/// citation names.
pub fn ledger_rows(ledger: &str) -> Result<Vec<LedgerRow>, String> {
    let mut out = Vec::new();
    for (i, line) in ledger.lines().enumerate().skip(1) {
        let Value::Object(r) = json::parse(line).map_err(|e| format!("LEDGER.jsonl:{}: {e}", i + 1))? else { continue };
        let s = |k: &str| match r.get(k) {
            Some(Value::Str(v)) => v.clone(),
            _ => String::new(),
        };
        let key = match s("row").as_str() {
            "field" => ("field".into(), s("peripheral"), s("register"), s("field")),
            "bench" => ("bench".into(), s("field"), "-".into(), "-".into()),
            _ => continue,
        };
        let citation = s("citation");
        let (found, bad) = cites::scan(&citation);
        if let Some((_, e)) = bad.first() {
            return Err(format!("LEDGER.jsonl:{}: {} {}: {e}", i + 1, key.0, key.1));
        }
        let first = found.iter().find_map(|c| c.named.clone());
        for c in &found {
            let d = c.named.as_deref().or(first.as_deref()).unwrap_or_default();
            bounded(d, c.first, c.last).map_err(|e| format!("LEDGER.jsonl:{}: {} {}: its citation{e}", i + 1, key.0, key.1))?;
        }
        let cited: Vec<(String, u32)> = found
            .into_iter()
            .flat_map(|c| {
                let d = c.named.or(first.clone()).unwrap_or_default();
                (c.first..=c.last).map(move |p| (d.clone(), p))
            })
            .collect();
        if cited.is_empty() {
            return Err(format!("LEDGER.jsonl:{}: {} {} cites no page", i + 1, key.0, key.1));
        }
        let quotes = citation.split('"').skip(1).step_by(2).filter(|q| q.chars().count() >= 9).map(str::to_string).collect();
        let sec = |t: &str| t.split_whitespace().find_map(|w| w.strip_prefix('\u{a7}')).map(str::to_string);
        let clauses = citation
            .split(';')
            .filter_map(|c| Some((sec(c)?, cites::scan(c).0.into_iter().next()?)))
            .map(|(x, c)| (c.named.or(first.clone()).unwrap_or_default(), x, c.first))
            .collect();
        let bit = s("bit");
        let fields = bit
            .split(|c: char| !(c.is_ascii_alphanumeric() || c == '_' || c == '.'))
            .filter_map(|w| w.split_once('.').map(|(_, f)| f.to_string()))
            .filter(|f| !f.is_empty() && f.chars().all(|c| c.is_ascii_alphanumeric() || c == '_'))
            .collect();
        out.push(LedgerRow { key, cited, bits: (s("row") == "field").then(|| s("bits")), section: sec(&citation), quotes, clauses, fields, find: None });
    }
    Ok(out)
}

/// The bits a heading line lists and the name it gives, if LINE is one (`Bit 5 NAME:`, `Bits 31:28, 15:12 Reserved,`).
fn heading(line: &str) -> Option<(Vec<String>, String)> {
    let rest = line.trim_start().strip_prefix("Bit")?;
    let rest = rest.strip_prefix('s').unwrap_or(rest);
    if !rest.starts_with([' ', '\t']) {
        return None;
    }
    let mut bits = Vec::new();
    let mut words = rest.split_whitespace().peekable();
    loop {
        let w = words.next()?;
        let (b, more) = w.strip_suffix(',').map_or((w, false), |b| (b, true));
        if b.is_empty() || !b.split(':').all(|x| !x.is_empty() && x.chars().all(|c| c.is_ascii_digit())) || b.split(':').count() > 2 {
            return None;
        }
        bits.push(b.to_string());
        if !more {
            break;
        }
    }
    let w = words.next()?;
    let w = w.split(':').next().unwrap_or(w);
    let name = w.split('[').next().unwrap_or(w).trim_end_matches([',', '.', ';']);
    (!name.is_empty()).then(|| (bits, name.to_string()))
}

/// Does a heading's NAME name the guard's FIELD (exactly; `Reserved` for `Res7_6`; `OCxM` for `OC3M`; `CDMEIF` for
/// `CDMEIF4`, the manual's `CDMEIF[7:4]`)?
fn names(name: &str, field: &str) -> bool {
    let field = field.split('[').next().unwrap_or(field);
    let reserved = field.to_ascii_lowercase().starts_with("reserved") || field.strip_prefix("Res").is_some_and(|r| r.starts_with(|c: char| c.is_ascii_digit()));
    let base = field.trim_end_matches(|c: char| c.is_ascii_digit());
    let x = || {
        let parts: Vec<&str> = name.split(['x', 'X']).collect();
        let mut rest = field;
        parts.len() > 1
            && parts.iter().enumerate().all(|(i, p)| {
                let Some(r) = rest.strip_prefix(p) else { return false };
                rest = r;
                if i + 1 < parts.len() {
                    let n = rest.chars().take_while(char::is_ascii_digit).count();
                    rest = &rest[n..];
                    n > 0
                } else {
                    true
                }
            })
            && rest.is_empty()
    };
    name == field || (reserved && name.starts_with("Reserved")) || (base != field && name == base) || x()
}

fn text(lines: &[&[u8]], i: usize) -> String {
    String::from_utf8_lossy(lines[i]).trim_end_matches(['\r', '\n']).to_string()
}

/// Is LINE a section's title: a section number (`38.4.2`), then a space?
fn title(line: &str) -> Option<&str> {
    let t = line.trim_start();
    let n = t.split_whitespace().next()?;
    (n.contains('.') && n.split('.').all(|x| !x.is_empty() && x.chars().all(|c| c.is_ascii_digit()))).then_some(n)
}

/// A field row's excerpt: its section's title (`§38.4.2` names it), the last one at or before the cited page's end (so not
/// the contents' entry), then, before the next section's title and within the three pages after the cited one, the
/// heading that names the row's bits and field, through the line before the next heading or its page's footer. Where the
/// section names it more than once (RM0433 §25.6.3 draws ADC_CR for revision Y, then for V), the one on the cited page,
/// else on the nearest page, else the first (TVI-WO-1319's choice). Lines are 0-based.
fn find_field(h: &Held, page: u32, section: &str, field: &str, bits: Option<&str>) -> Option<(u32, (usize, usize))> {
    let last = h.pages.len() as u32;
    let (_, to) = h.page(page);
    let start = (0..=to).rev().find(|&i| title(&text(&h.lines, i)) == Some(section))?;
    let end = h.page((page + 3).min(last)).1;
    let stop = (start + 1..=end).find(|&i| title(&text(&h.lines, i)).is_some()).unwrap_or(end);
    let (q, at) = (start..stop)
        .filter(|&i| heading(&text(&h.lines, i)).is_some_and(|(b, n)| bits.is_none_or(|w| b.iter().any(|x| x == w)) && names(&n, field)))
        .filter_map(|i| Some(((1..=last).find(|&q| h.page(q).1 >= i)?, i)))
        .min_by_key(|&(q, i)| (q.abs_diff(page), i))?;
    let foot = h.page(q).1;
    let close = (at + 1..stop.min(foot)).find(|&i| heading(&text(&h.lines, i)).is_some()).map_or(stop.min(foot).max(at + 1) - 1, |i| i - 1);
    Some((q, (at, close)))
}

/// The lines of `[from, to]` (0-based) that hold PHRASE, its spaces and line breaks taken as one space.
fn find_phrase(lines: &[&[u8]], (from, to): (usize, usize), phrase: &str) -> Option<(usize, usize)> {
    let squash = |s: &str| s.split_whitespace().collect::<Vec<_>>().join(" ");
    let want = squash(phrase);
    let mut joined = String::new();
    let mut starts = Vec::new();
    for i in from..=to {
        starts.push((joined.len(), i));
        joined += &squash(&String::from_utf8_lossy(lines[i]));
        joined.push(' ');
    }
    let at = joined.find(&want)?;
    let line_of = |b: usize| starts.iter().rev().find(|(s, _)| *s <= b).map(|(_, i)| *i);
    Some((line_of(at)?, line_of(at + want.len() - 1)?))
}

/// A computed citation's excerpt: the one line on page P of H that FIND names.
fn on_page(h: &Held, p: u32, find: &Find) -> Option<(usize, usize)> {
    let (a, b) = h.page(p);
    let line = |i: &usize| match find {
        Find::Row(w, _) => {
            let t = text(&h.lines, *i);
            let spaced = w.chars().map(String::from).collect::<Vec<_>>().join(" ") + " ";
            // Letter-spaced, it is bounded on the right as `Pin` is: no digit next, spaces ignored (PC1 is not P C 1 0).
            t.split_whitespace().next() == Some(w.as_str()) || t.strip_prefix(&spaced).is_some_and(|r| !r.trim_start().starts_with(|c: char| c.is_ascii_digit()))
        }
        Find::Pin(w, _) => {
            let s: String = text(&h.lines, *i).split_whitespace().collect();
            let word = |c: char| c.is_ascii_alphanumeric() || c == '_';
            s.match_indices(w.as_str()).any(|(a, _)| {
                let rest = &s[a + w.len()..];
                !s[..a].ends_with(|c: char| c.is_ascii_alphabetic() || c == '_') && (rest.is_empty() || rest.starts_with("I/O") || !rest.starts_with(word))
            })
        }
        Find::Heading(bits, name) => heading(&text(&h.lines, *i)).is_some_and(|(x, n)| x.contains(bits) && names(&n, name)),
        Find::Phrase(_) => false,
    };
    let captioned = |t: &str| (a..=b).any(|i| text(&h.lines, i).starts_with(t));
    match find {
        Find::Phrase(ph) => find_phrase(&h.lines, (a, b), ph),
        Find::Row(_, t) | Find::Pin(_, t) if !captioned(t) => None,
        _ => (a..=b).find(line).map(|i| (i, i)),
    }
}

/// A held text: its sha256, lines and page bounds.
pub struct Held<'a> {
    pub doc: String,
    pub sha256: String,
    pub lines: Vec<&'a [u8]>,
    pub pages: Vec<(usize, usize)>,
}

impl<'a> Held<'a> {
    pub fn new(doc: &str, bytes: &'a [u8]) -> Result<Self, String> {
        let (_, total, sha, marked) = HELD.iter().find(|h| h.0 == doc).ok_or(format!("{doc} is not a held document"))?;
        if sha256::hex(bytes) != *sha {
            return Err(format!("the {doc} text given is not the held one (sha256 {sha})"));
        }
        Self::paged(doc, bytes, *total, *marked)
    }
    fn paged(doc: &str, bytes: &'a [u8], total: u32, marked: bool) -> Result<Self, String> {
        let lines = cites::lines(bytes);
        let pages = cites::pages(&lines, total, marked).map_err(|e| format!("{doc}: {e}"))?;
        Ok(Held { doc: doc.into(), sha256: sha256::hex(bytes), lines, pages })
    }
    fn page(&self, p: u32) -> (usize, usize) {
        self.pages[p as usize - 1]
    }
}

/// The index, as `tviburi-release pages` writes it from the held texts: every cited page, and every ledger row's excerpt.
/// Refused: a row no rule or `range` row places, and a `range` row a rule would have placed (Q9: in both directions).
pub fn index(cited: &[Resolved], rows: &[LedgerRow], hand: &Hand, held: &[Held]) -> Result<String, Vec<String>> {
    let mut errs = Vec::new();
    let doc = |d: &str| held.iter().find(|h| h.doc == d);
    let mut out = String::from("# TVI-WO-1316 (1): the page index, written by `tviburi-release pages` on Furnace from the held texts (tools/tviburi-release/src/pages.rs\n# says what each row is). Never edited by hand: tests/ci/pages-hand.tsv holds the hand inputs.\n");
    let (mut excerpts, mut placed) = (String::new(), BTreeSet::new());
    for r in rows {
        let name = format!("{} {} {} {}", r.key.0, r.key.1, r.key.2, r.key.3);
        let found = match (&r.find, &r.bits, &r.section) {
            (Some(f), _, _) => r.cited.first().and_then(|(d, p)| {
                let h = doc(d)?;
                on_page(h, *p, f).map(|x| (h, *p, x))
            }),
            (None, Some(bits), Some(sec)) => r.cited.first().and_then(|(d, p)| {
                let h = doc(d)?;
                find_field(h, *p, sec, &r.key.3, Some(bits)).map(|(q, x)| (h, q, x))
            }),
            (None, Some(_), None) => None,
            (None, None, _) => r
                .clauses
                .iter()
                .find_map(|(d, sec, p)| {
                    let h = doc(d)?;
                    r.fields.iter().find_map(|f| find_field(h, *p, sec, f, None)).map(|(q, x)| (h, q, x))
                })
                .or_else(|| {
                    r.cited.iter().find_map(|(d, p)| {
                        let h = doc(d)?;
                        r.quotes.iter().find_map(|ph| find_phrase(&h.lines, h.page(*p), ph)).map(|x| (h, *p, x))
                    })
                }),
        };
        let cited = r.cited.iter().map(|(_, p)| p.to_string()).collect::<Vec<_>>().join(",");
        let (h, page, (a, b), mark) = match (found, hand.ranges.get(&r.key)) {
            (Some((h, p, x)), None) if r.cited.iter().any(|(d, c)| *d == h.doc && *c == p) => (h, p, x, "-"),
            (Some((h, p, _)), None) => {
                errs.push(format!("{name}: its excerpt is on {} p{p}, a page its citation (p{cited}) does not name: refused, never moved", h.doc));
                continue;
            }
            (Some((_, p, (a, b))), Some(_)) => {
                errs.push(format!("{HAND}: the range row for {name} is not needed: the rule finds it, p{p} lines {}-{}", a + 1, b + 1));
                continue;
            }
            (None, Some((d, p, _, _))) if !r.cited.iter().any(|(cd, c)| cd == d && c == p) => {
                errs.push(format!("{HAND}: the range row for {name} gives {d} p{p}, a page its row does not cite"));
                continue;
            }
            (None, Some((d, p, from, to))) => match doc(d) {
                Some(h) if *to <= h.lines.len() => (h, *p, (from - 1, to - 1), "no-heading"),
                _ => {
                    errs.push(format!("{HAND}: the range row for {name} is past {d}'s lines"));
                    continue;
                }
            },
            (None, None) if r.find.is_some() => {
                errs.push(format!("{name}: its page, {} p{cited}, does not hold it", r.cited[0].0));
                continue;
            }
            (None, None) => {
                errs.push(format!("{name}: no rule finds its excerpt on p{cited}: give {HAND} a range row"));
                continue;
            }
        };
        placed.insert((h.doc.clone(), page));
        excerpts += &format!("excerpt\t{}\t{}\t{}\t{}\t{}\t{cited}\t{page}\t{}\t{}\t{}\t{mark}\n", r.key.0, r.key.1, r.key.2, r.key.3, h.doc, a + 1, b + 1, cites::hash(&h.lines, a, b));
    }
    for h in held {
        out += &format!("held\t{}\t{}\n", h.doc, h.sha256);
    }
    let pages: BTreeSet<(usize, u32)> = cited
        .iter()
        .flat_map(|r| (r.first..=r.last).map(move |p| (HELD.iter().position(|h| h.0 == r.doc).unwrap_or(0), p)))
        .chain(rows.iter().flat_map(|r| r.cited.iter().map(|(d, p)| (HELD.iter().position(|h| h.0 == d).unwrap_or(0), *p))))
        .chain(placed.iter().map(|(d, p)| (HELD.iter().position(|h| h.0 == d).unwrap_or(0), *p)))
        .collect();
    for (d, p) in &pages {
        let Some(h) = doc(HELD[*d].0) else { continue };
        let (a, b) = h.page(*p);
        out += &format!("page\t{}\t{p}\t{}\t{}\t{}\n", h.doc, a + 1, b + 1, cites::hash(&h.lines, a, b));
    }
    out += &excerpts;
    if errs.is_empty() {
        Ok(out)
    } else {
        Err(errs)
    }
}

/// What the excerpts are placed from, besides the held texts and the hand file: each ledger row's fields that place it,
/// and the rules (`RULES`, as REPO holds them). The log names its sha256 and CI requires it, so an index whose rows or rules
/// moved since Furnace's run is refused (stage 2's adversarial pass, Adv 4b).
pub const RULES: [&str; 2] = ["tools/tviburi-release/src/cites.rs", "tools/tviburi-release/src/pages.rs"];
pub fn placed_by(rows: &[LedgerRow], repo: &Path) -> Result<String, String> {
    let mut s = String::new();
    for r in rows {
        s += &format!("{:?}\t{:?}\t{:?}\t{:?}\t{:?}\t{:?}\t{:?}\t{:?}\n", r.key, r.cited, r.bits, r.section, r.quotes, r.clauses, r.fields, r.find);
    }
    for f in RULES {
        s += &fs::read_to_string(repo.join(f)).map_err(|e| format!("{f}: {e}"))?;
    }
    Ok(sha256::hex(s.as_bytes()))
}

/// The log of a Furnace run: what it read, and PASS when the committed index is the one the held texts give.
pub fn log(held: &[Held], hand: &str, placed: &str, committed: &str, made: &str) -> String {
    let mut out = format!("{LOG_HEAD}\n");
    for h in held {
        out += &format!("held {} sha256:{}\n", h.doc, h.sha256);
    }
    out += &format!("hand sha256:{}\ninputs sha256:{placed}\nindex sha256:{}\n", sha256::hex(hand.as_bytes()), sha256::hex(committed.as_bytes()));
    let count = |k: &str| made.lines().filter(|l| l.starts_with(k)).count();
    let ranged = made.lines().filter(|l| l.starts_with("excerpt\t") && l.ends_with("\tno-heading")).count();
    out += &format!("rows page {} excerpt {} (no-heading {ranged})\n", count("page\t"), count("excerpt\t"));
    match committed.lines().zip(made.lines()).position(|(a, b)| a != b) {
        _ if committed == made => out += "PASS\n",
        Some(i) => out += &format!("FAIL {INDEX} line {} differs from what the held texts give\n", i + 1),
        None => out += &format!("FAIL {INDEX} has {} lines; the held texts give {}\n", committed.lines().count(), made.lines().count()),
    }
    out
}

/// CI's check, with no held text: every citation has its page row, every ledger row its excerpt, inside its page and marked
/// as it must be, and the committed log is pinned, passed, and names this index and hand file.
pub fn check(cited: &[Resolved], ledger: &[LedgerRow], hand: &Hand, hand_text: &str, placed: &str, index: &str, log: &str, pin: &str) -> Vec<String> {
    let mut errs = Vec::new();
    let (mut pages, mut excerpts, mut helds) = (BTreeMap::new(), BTreeMap::new(), BTreeMap::new());
    for (n, f) in rows(index) {
        let at = format!("{INDEX}:{n}");
        let fresh = match f.as_slice() {
            ["held", d, sha] => helds.insert(d.to_string(), sha.to_string()).is_none(),
            ["page", d, p, from, to, _sha] => match (p.parse::<u32>(), from.parse::<usize>(), to.parse::<usize>()) {
                (Ok(p), Ok(a), Ok(b)) if a >= 1 && b >= a => pages.insert((d.to_string(), p), (a, b)).is_none(),
                _ => {
                    errs.push(format!("{at}: a page row's numbers do not read"));
                    continue;
                }
            },
            ["excerpt", k @ .., d, cited, p, from, to, _sha, mark] if k.len() == 4 => {
                let v = (d.to_string(), cited.to_string(), p.parse::<u32>().ok(), from.parse::<usize>().ok(), to.parse::<usize>().ok(), mark.to_string());
                excerpts.insert(key(k), (n, v)).is_none()
            }
            _ => {
                errs.push(format!("{at}: not a held, page or excerpt row, with every field"));
                continue;
            }
        };
        if !fresh {
            errs.push(format!("{at}: a second row for the same document, page or ledger row"));
        }
    }
    if HELD.iter().any(|h| !helds.contains_key(h.0)) {
        errs.push(format!("{INDEX}: it does not name each held text ({})", HELD.map(|h| h.0).join(", ")));
    }
    let mut need = BTreeSet::new();
    for r in cited {
        for p in r.first..=r.last {
            if !pages.contains_key(&(r.doc.clone(), p)) {
                errs.push(format!("{}:{}: {} p{p} has no page row in {INDEX}", r.path, r.line, r.doc));
            }
            need.insert((r.doc.clone(), p));
        }
    }
    for r in ledger {
        let name = format!("{} {} {} {}", r.key.0, r.key.1, r.key.2, r.key.3);
        need.extend(r.cited.iter().cloned());
        let Some((n, (d, cited, p, from, to, mark))) = excerpts.remove(&r.key) else {
            errs.push(format!("{name}: no excerpt row in {INDEX}"));
            continue;
        };
        let at = format!("{INDEX}:{n}");
        let want: String = r.cited.iter().map(|(_, p)| p.to_string()).collect::<Vec<_>>().join(",");
        if *cited != want {
            errs.push(format!("{at}: {name} cites p{want}, not p{cited}"));
        }
        let (Some(p), Some(a), Some(b)) = (p, from, to) else {
            errs.push(format!("{at}: its page and lines do not read"));
            continue;
        };
        match pages.get(&(d.clone(), p)) {
            Some(&(pa, pb)) if a >= pa && b <= pb && a <= b => {}
            Some(&(pa, pb)) => errs.push(format!("{at}: {name}'s lines {a}-{b} are outside {d} p{p}'s, {pa}-{pb}")),
            None => errs.push(format!("{at}: {name}'s excerpt is on {d} p{p}, which has no page row")),
        }
        need.insert((d.clone(), p));
        let off = !r.cited.iter().any(|(cd, c)| *cd == d && *c == p);
        if off {
            errs.push(format!("{at}: {name}'s excerpt is on {d} p{p}, a page its row does not cite"));
        }
        let ranged = hand.ranges.get(&r.key);
        let must = if ranged.is_some() { "no-heading" } else { "-" };
        if mark != must {
            errs.push(format!("{at}: {name} is marked {mark:?}, where {} makes it {must:?}", if ranged.is_some() { "its range row" } else { "having no range row" }));
        }
        if let Some((rd, rp, ra, rb)) = ranged {
            if (rd, *rp, *ra, *rb) != (&d, p, a, b) {
                errs.push(format!("{at}: {name}'s excerpt is not its range row's ({rd} p{rp} lines {ra}-{rb})"));
            }
        }
    }
    for (k, (n, _)) in &excerpts {
        errs.push(format!("{INDEX}:{n}: an excerpt row for {} {} {} {}, which is no ledger row", k.0, k.1, k.2, k.3));
    }
    for (d, p) in pages.keys().filter(|k| !need.contains(*k)) {
        errs.push(format!("{INDEX}: a page row for {d} p{p}, which nothing cites"));
    }
    let pinned = pin.trim();
    if pinned != sha256::hex(log.as_bytes()) {
        errs.push(format!("{LOG}: its sha256 is not {PIN}'s ({pinned})"));
    }
    let names = |want: String| log.lines().any(|l| l == want);
    if !log.starts_with(&format!("{LOG_HEAD}\n")) || log.lines().last() != Some("PASS") {
        errs.push(format!("{LOG}: not a passed run of tviburi-release pages"));
    }
    if !names(format!("index sha256:{}", sha256::hex(index.as_bytes()))) {
        errs.push(format!("{LOG}: it does not cover {INDEX} at its sha256: rerun tests/ci/held-pages.sh on Furnace"));
    }
    if !names(format!("hand sha256:{}", sha256::hex(hand_text.as_bytes()))) {
        errs.push(format!("{LOG}: it does not cover {HAND} at its sha256: rerun tests/ci/held-pages.sh on Furnace"));
    }
    if !names(format!("inputs sha256:{placed}")) {
        errs.push(format!("{LOG}: it does not cover the ledger rows and rules ({}) at their sha256: rerun tests/ci/held-pages.sh on Furnace", RULES.join(", ")));
    }
    for (d, sha) in &helds {
        if !names(format!("held {d} sha256:{sha}")) {
            errs.push(format!("{LOG}: it does not name {d}'s held text, sha256 {sha}, as {INDEX} does"));
        }
    }
    errs
}

/// The inputs of both runs: the sources a built release's MANIFEST names, read from REPO and held to their MANIFEST
/// sha256 (so the release is this tree's), its ledger rows, and the hand file.
fn inputs(release: &Path, repo: &Path) -> Result<(Vec<Source>, Vec<LedgerRow>, Hand, String), String> {
    let read = |p: &Path| fs::read(p).map_err(|e| format!("{}: {e}", p.display()));
    let manifest = String::from_utf8(read(&release.join("MANIFEST"))?).map_err(|_| "MANIFEST: not UTF-8".to_string())?;
    let mut sources = Vec::new();
    for l in manifest.lines() {
        let Some((sha, path)) = l.strip_prefix("source ").and_then(|r| r.split_once(' ')) else { continue };
        let bytes = read(&repo.join(path))?;
        if sha256::hex(&bytes) != sha {
            return Err(format!("{path}: its sha256 is not the MANIFEST's: the release is not this tree's"));
        }
        sources.push(Source { path: path.into(), text: String::from_utf8_lossy(&bytes).into_owned() });
    }
    if sources.is_empty() {
        return Err("MANIFEST: no source line".into());
    }
    let mut ledger = ledger_rows(&String::from_utf8_lossy(&read(&release.join("LEDGER.jsonl"))?))?;
    for (path, table, doc) in COMPUTED {
        let s = sources.iter().find(|s| s.path == path).ok_or(format!("{path}: not a source of this release, so its {table} is not read"))?;
        ledger.extend(computed(table, doc, &s.text).map_err(|e| format!("{path}: {e}"))?);
    }
    let hand_text = String::from_utf8(read(&repo.join(HAND))?).map_err(|_| format!("{HAND}: not UTF-8"))?;
    Ok((sources, ledger, parse_hand(&hand_text)?, hand_text))
}

/// `tviburi-release pages [--write] RELEASE REPO RM0433-TEXT DS12117-TEXT`, on Furnace: the index the held texts give, and
/// the log of comparing it with REPO's (with `--write`, REPO's index is first replaced by it). Ok(log) when it passed.
pub fn furnace(write: bool, release: &Path, repo: &Path, texts: [&Path; 2]) -> Result<String, String> {
    let (sources, ledger, hand, hand_text) = inputs(release, repo)?;
    let (cited, errs) = resolve(&sources, &hand);
    if !errs.is_empty() {
        return Err(errs.join("\n"));
    }
    let bytes = texts.iter().map(|t| fs::read(t).map_err(|e| format!("{}: {e}", t.display()))).collect::<Result<Vec<_>, _>>()?;
    let held = HELD.iter().zip(&bytes).map(|(h, b)| Held::new(h.0, b)).collect::<Result<Vec<_>, _>>()?;
    let made = index(&cited, &ledger, &hand, &held).map_err(|e| e.join("\n"))?;
    if write {
        fs::write(repo.join(INDEX), &made).map_err(|e| format!("{INDEX}: {e}"))?;
    }
    let committed = fs::read_to_string(repo.join(INDEX)).unwrap_or_default();
    let out = log(&held, &hand_text, &placed_by(&ledger, repo)?, &committed, &made);
    if out.ends_with("PASS\n") {
        Ok(out)
    } else {
        Err(out)
    }
}

/// `tviburi-release pages-check RELEASE REPO`, in CI: `check`'s refusals, each a line; none when it passed.
pub fn ci(release: &Path, repo: &Path) -> Vec<String> {
    let (sources, ledger, hand, hand_text) = match inputs(release, repo) {
        Ok(x) => x,
        Err(e) => return vec![e],
    };
    let (cited, mut errs) = resolve(&sources, &hand);
    let text = |f: &str| fs::read_to_string(repo.join(f)).map_err(|e| format!("{f}: {e}"));
    match (text(INDEX), text(LOG), text(PIN)) {
        (Ok(i), Ok(l), Ok(p)) => match placed_by(&ledger, repo) {
            Ok(x) => errs.extend(check(&cited, &ledger, &hand, &hand_text, &x, &i, &l, &p)),
            Err(e) => errs.push(e),
        },
        (i, l, p) => errs.extend([i.err(), l.err(), p.err()].into_iter().flatten()),
    }
    errs
}

#[cfg(test)]
mod tests {
    use super::*;

    // Sample citations are built at run time: written out, they would be citations in a release source.
    fn p(n: u32) -> String {
        format!("{}{n}", 'p')
    }
    fn src(path: &str, text: &str) -> Source {
        Source { path: path.into(), text: text.into() }
    }
    fn sha(s: &str) -> String {
        sha256::hex(s.as_bytes())
    }

    #[test]
    fn hand_rows_read_and_refuse() {
        let h = parse_hand("# c\ndefault\ta.cs\tRM0433\nattribute\ta.cs\tabc\t1\tDS12117\twhy\nrange\tfield\tP\tR\tF\tRM0433\t9\t3\t4\twhy\n").unwrap();
        assert_eq!(h.defaults["a.cs"], "RM0433");
        assert_eq!(h.attrs[&("a.cs".into(), "abc".into(), 1)], "DS12117");
        assert_eq!(h.ranges[&("field".into(), "P".into(), "R".into(), "F".into())], ("RM0433".into(), 9, 3, 4));
        for bad in ["default\ta\tES0392\n", "default\ta\tRM0433\ndefault\ta\tRM0433\n", "attribute\ta\tx\t1\tRM0433\t\n", "range\tfield\tP\tR\tF\tRM0433\t9\t4\t3\tw\n", "page\tx\n"] {
            assert!(parse_hand(bad).is_err(), "{bad:?}");
        }
    }

    #[test]
    fn a_citation_takes_its_attribute_its_name_or_its_default() {
        let line = format!("DS12117 {}; {} x", p(57), p(57));
        let text = format!("{line}\nRM0433 {}\n{}\n", p(1003), p(400));
        let attr = |doc: &str| parse_hand(&format!("default\ta.cs\tRM0433\nattribute\ta.cs\t{}\t1\t{doc}\tw\n", sha(&line))).unwrap();
        let (got, errs) = resolve(&[src("a.cs", &text)], &attr("DS12117"));
        assert!(errs.is_empty(), "{errs:?}");
        assert_eq!(got.iter().map(|r| (r.line, r.doc.as_str(), r.first)).collect::<Vec<_>>(), [(1, "DS12117", 57), (1, "DS12117", 57), (2, "RM0433", 1003), (3, "RM0433", 400)]);
        // Both directions: an attribute naming the rule's own document is refused, and so is one no citation has.
        let (_, errs) = resolve(&[src("a.cs", &text)], &attr("RM0433"));
        assert_eq!(errs, ["a.cs:1: citation 1's attribute row names RM0433, which its rule already gives: not needed"]);
        let (_, errs) = resolve(&[src("a.cs", &format!("x\n{}\n", p(3)))], &attr("DS12117"));
        assert!(errs.iter().any(|e| e.ends_with("matches no citation: stale")), "{errs:?}");
        // A citation the scanner refuses is refused by its file and line (TVI-WO-1325 (4)), in a source and in a ledger row.
        let (_, errs) = resolve(&[src("c.cs", &format!("RM0433 {}\nRM0433 {}-2", p(3), p(9)))], &Hand::default());
        assert_eq!(errs, ["c.cs:2: a range from page 9 back to page 2: refused"]);
        let row = format!("{{}}\n{{\"row\": \"field\", \"peripheral\": \"P\", \"register\": \"R\", \"field\": \"F\", \"citation\": \"RM0433 {}-2\"}}\n", p(9));
        assert_eq!(ledger_rows(&row).err().unwrap(), "LEDGER.jsonl:2: field P: a range from page 9 back to page 2: refused");
        // No document, no default; a default no citation needs; a page past the document's last.
        let (_, errs) = resolve(&[src("b.cs", &p(3))], &Hand::default());
        assert_eq!(errs, [format!("b.cs:1: citation 0 names no document, and {HAND} has no default row for its file")]);
        let (_, errs) = resolve(&[src("a.cs", &format!("RM0433 {}", p(3)))], &parse_hand("default\ta.cs\tRM0433\n").unwrap());
        assert_eq!(errs, [format!("{HAND}: the default row for a.cs is not needed: no citation of it names no document")]);
        let (_, errs) = resolve(&[src("a.cs", &format!("DS12117 {}", p(400)))], &Hand::default());
        assert_eq!(errs, [format!("a.cs:1: citation 0, {}-400, is past DS12117's 357 pages", p(400))]);
    }

    #[test]
    fn headings_and_names_read_as_the_manual_sets_them() {
        assert_eq!(heading("   Bits 24, 18, 8, 2 CDMEIF[3:0]: Stream x"), Some((vec!["24".into(), "18".into(), "8".into(), "2".into()], "CDMEIF".into())));
        assert_eq!(heading("  Bits 31:28, 15:12 Reserved, must"), Some((vec!["31:28".into(), "15:12".into()], "Reserved".into())));
        assert_eq!(heading("Bit 0 EN: enable"), Some((vec!["0".into()], "EN".into())));
        assert_eq!(heading("Bitmap 3 x"), None);
        assert_eq!(heading("Bits a:b X"), None);
        assert!(names("EN", "EN") && names("CDMEIF", "CDMEIF4") && names("Reserved", "Res7_6") && names("OCxM", "OC3M") && names("CCR1", "CCR1[15:0]"));
        assert!(!names("EN", "ENX") && !names("OCxM", "OCM") && !names("OCxM", "OC3MX") && !names("Reserved", "RES") && !names("TXCRC", "RXCRC"));
    }

    // Three pages: page 2 holds section 1.2's title, a reserved heading and EN's; page 3 a quoted line. (This file is
    // a release source, so its tests write no page citation: `p` builds them at run time.)
    const HELD_TEXT: &str = "intro\r\n1/3 X\r\n1.2 Some register (R_A)\r\nBits 31:1 Reserved, must\r\nBit 0 EN: enable\r\nmore\r\nX 2/3\r\n1.3 Next (R_B)\r\na quoted line here\r\n3/3 X\r\n";

    fn row(kind: &str, f: &str, cited: u32) -> LedgerRow {
        let field = kind == "field";
        LedgerRow {
            key: (kind.into(), "P".into(), if field { "R_A".into() } else { "-".into() }, f.into()),
            cited: vec![("RM0433".into(), cited)],
            bits: field.then(|| if f == "EN" { "0".into() } else { "31:1".into() }),
            section: field.then(|| "1.2".into()),
            quotes: if field { vec![] } else { vec!["a quoted line".into()] },
            clauses: vec![],
            fields: vec![],
            find: None,
        }
    }

    fn built(rows: &[LedgerRow], hand: &Hand) -> Result<String, Vec<String>> {
        let h = Held::paged("RM0433", HELD_TEXT.as_bytes(), 3, false).map_err(|e| vec![e])?;
        let cited = vec![Resolved { path: "a.cs".into(), line: 1, doc: "RM0433".into(), first: 2, last: 2 }];
        index(&cited, rows, hand, &[h])
    }

    fn excerpt(index: &str, f: &str) -> Vec<String> {
        index.lines().find(|l| l.starts_with("excerpt") && l.split('\t').nth(4) == Some(f)).unwrap().split('\t').map(str::to_string).collect()
    }

    #[test]
    fn excerpts_are_found_and_marked() {
        let rows = [row("field", "EN", 2), row("bench", "B1", 3)];
        let out = built(&rows, &Hand::default()).unwrap();
        // EN on its cited page: its heading through the line before the footer, 1-based.
        assert_eq!(excerpt(&out, "EN")[7..], ["2", "5", "6", &cites::hash(&cites::lines(HELD_TEXT.as_bytes()), 4, 5), "-"]);
        assert_eq!(excerpt(&out, "B1")[7..10], ["3", "9", "9"]);
        // Reserved bits cited on page 3 (#149's review, B1, as bench row R2's page moved): their section's title is the last one
        // before page 3's end, so the heading is found on page 2, and refused there, never moved to it or marked.
        assert_eq!(built(&[row("field", "Res31_1", 3)], &Hand::default()).unwrap_err(), [format!("field P R_A Res31_1: its excerpt is on RM0433 {}, a page its citation ({}) does not name: refused, never moved", p(2), p(3))]);
        assert!(out.contains("page\tRM0433\t2\t3\t7\t") && out.contains("page\tRM0433\t3\t8\t10\t") && !out.contains("page\tRM0433\t1\t"));
    }

    #[test]
    fn a_field_drawn_twice_in_its_section_is_taken_on_the_cited_page_else_the_nearest() {
        // Four pages: section 1.2's title on page 1, EN's heading on page 2 (one revision) and again on page 3 (another).
        let text = "intro\r\n1.2 Some register (R_A)\r\n1/4 X\r\nBit 0 EN: one\r\nmore\r\n2/4 X\r\nBit 0 EN: two\r\nmore\r\n3/4 X\r\ntail\r\n4/4 X\r\n";
        let h = Held::paged("RM0433", text.as_bytes(), 4, false).unwrap();
        let at = |page| find_field(&h, page, "1.2", "EN", Some("0"));
        assert_eq!(at(2), Some((2, (3, 4))));
        assert_eq!(at(3), Some((3, (6, 7))));
        assert_eq!(at(4), Some((3, (6, 7))));
        assert_eq!(at(1), Some((2, (3, 4))));
    }

    #[test]
    fn a_range_row_is_needed_exactly_where_no_rule_finds_one() {
        let lone = LedgerRow { section: Some("9.9".into()), ..row("field", "EN", 2) };
        let errs = built(std::slice::from_ref(&lone), &Hand::default()).unwrap_err();
        assert_eq!(errs, [format!("field P R_A EN: no rule finds its excerpt on {}: give {HAND} a range row", p(2))]);
        let hand = parse_hand("range\tfield\tP\tR_A\tEN\tRM0433\t2\t5\t5\tby hand\n").unwrap();
        let out = built(std::slice::from_ref(&lone), &hand).unwrap();
        assert_eq!(excerpt(&out, "EN")[7..10], ["2", "5", "5"]);
        assert_eq!(excerpt(&out, "EN")[11], "no-heading");
        let errs = built(&[row("field", "EN", 2)], &hand).unwrap_err();
        assert_eq!(errs, [format!("{HAND}: the range row for field P R_A EN is not needed: the rule finds it, {} lines 5-6", p(2))]);
        // CI holds a ranged excerpt to its range row, line for line.
        let moved = parse_hand("range\tfield\tP\tR_A\tEN\tRM0433\t2\t5\t6\tby hand\n").unwrap();
        let cited = vec![Resolved { path: "a.cs".into(), line: 1, doc: "RM0433".into(), first: 2, last: 2 }];
        let errs = check(&cited, std::slice::from_ref(&lone), &moved, "", "", &out, "", "");
        assert!(errs.iter().any(|e| e.contains(&format!("field P R_A EN's excerpt is not its range row's (RM0433 {} lines 5-6)", p(2)))), "{errs:?}");
        assert!(!check(&cited, std::slice::from_ref(&lone), &hand, "", "", &out, "", "").iter().any(|e| e.contains("range row")));
        // A range row past the held text's lines, or on a page its row does not cite: refused, by the run and by CI.
        let past = parse_hand("range\tfield\tP\tR_A\tEN\tRM0433\t2\t5\t99\tby hand\n").unwrap();
        assert_eq!(built(std::slice::from_ref(&lone), &past).unwrap_err(), [format!("{HAND}: the range row for field P R_A EN is past RM0433's lines")]);
        let uncited = LedgerRow { cited: vec![("RM0433".into(), 3)], ..lone.clone() };
        assert_eq!(built(std::slice::from_ref(&uncited), &hand).unwrap_err(), [format!("{HAND}: the range row for field P R_A EN gives RM0433 {}, a page its row does not cite", p(2))]);
        let errs = check(&cited, std::slice::from_ref(&uncited), &hand, "", "", &out, "", "");
        assert!(errs.iter().any(|e| e.contains(&format!("field P R_A EN's excerpt is on RM0433 {}, a page its row does not cite", p(2)))), "{errs:?}");
    }

    fn checked(index: &str, hand: &Hand, hand_text: &str, edit_log: impl Fn(String) -> String) -> Vec<String> {
        let h = Held::paged("RM0433", HELD_TEXT.as_bytes(), 3, false).unwrap();
        let ds = Held::paged("DS12117", b"1/1\n", 1, false).unwrap();
        let log = edit_log(log(&[h, ds], "", "", index, index));
        let cited = vec![Resolved { path: "a.cs".into(), line: 1, doc: "RM0433".into(), first: 2, last: 2 }];
        let index = index.to_string() + "held\tDS12117\tx\n";
        let log = log.replace(&format!("index sha256:{}", sha256::hex(index.trim_end_matches("held\tDS12117\tx\n").as_bytes())), &format!("index sha256:{}", sha256::hex(index.as_bytes())));
        let log = log.replace(&format!("held DS12117 sha256:{}", sha256::hex(b"1/1\n")), "held DS12117 sha256:x");
        check(&cited, &[row("field", "EN", 2), row("bench", "B1", 3)], hand, hand_text, "", &index, &log, &sha256::hex(log.as_bytes()))
    }

    #[test]
    fn ci_passes_the_index_the_held_texts_give_and_refuses_each_edit() {
        let hand = Hand::default();
        let good = built(&[row("field", "EN", 2), row("bench", "B1", 3)], &hand).unwrap();
        assert_eq!(checked(&good, &hand, "", |l| l), Vec::<String>::new());
        let edit = |from: &str, to: &str| good.replacen(from, to, 1);
        let en = excerpt(&good, "EN").join("\t");
        let cases = [
            (edit(&en, &en.replace("\t-", "\tno-heading")), "is marked \"no-heading\", where having no range row makes it \"-\"".to_string()),
            (edit(&en, &en.replace("\t2\t5\t6\t", "\t2\t5\t9\t")), format!("lines 5-9 are outside RM0433 {}'s, 3-7", p(2))),
            (edit(&en, &en.replace("\t2\t2\t5", "\t3\t2\t5")), format!("cites {}, not {}", p(2), p(3))),
            (good.lines().filter(|l| !l.starts_with("page\tRM0433\t3\t")).map(|l| l.to_string() + "\n").collect(), "has no page row".to_string()),
            (good.replace("excerpt\tbench", "#"), "bench P - B1: no excerpt row".to_string()),
            (good.clone() + "page\tRM0433\t1\t1\t2\tx\n", format!("RM0433 {}, which nothing cites", p(1))),
            (good.clone() + &en.replace("\tEN\t", "\tZZ\t") + "\n", "field P R_A ZZ, which is no ledger row".to_string()),
            (good.lines().filter(|l| !l.starts_with("held\tRM0433\t")).map(|l| l.to_string() + "\n").collect(), "does not name each held text".to_string()),
            (good.lines().filter(|l| !l.starts_with("page\tRM0433\t2\t")).map(|l| l.to_string() + "\n").collect(), format!("a.cs:1: RM0433 {} has no page row", p(2))),
            (good.clone() + good.lines().find(|l| l.starts_with("page\tRM0433\t2\t")).unwrap() + "\n", "a second row for the same document".to_string()),
            (good.clone() + "page\tRM0433\tx\t1\t2\ty\n", "a page row's numbers do not read".to_string()),
            (good.clone() + "page\tRM0433\t1\t1\t2\n", "not a held, page or excerpt row".to_string()),
        ];
        for (index, want) in cases {
            let errs = checked(&index, &hand, "", |l| l);
            assert!(errs.iter().any(|e| e.contains(want.as_str())), "{want}: {errs:?}");
        }
        // An excerpt on a page its row does not cite: CI refuses it too (B1), whatever its mark.
        let h2 = Hand::default();
        let res = good.clone() + &en.replace("\tR_A\tEN\t", "\tR_A\tRes31_1\t").replace("\t2\t2\t5", "\t3\t2\t5") + "\n";
        let cited = vec![Resolved { path: "a.cs".into(), line: 1, doc: "RM0433".into(), first: 2, last: 2 }];
        let off = format!("field P R_A Res31_1's excerpt is on RM0433 {}, a page its row does not cite", p(2));
        assert!(check(&cited, &[row("field", "Res31_1", 3)], &h2, "", "", &res, "", "").iter().any(|e| e.contains(&off)));
        // The page number cited, but in the other document: refused too, by the run and by CI.
        let two = LedgerRow { cited: vec![("RM0433".into(), 3), ("DS12117".into(), 2)], ..row("field", "EN", 2) };
        assert!(built(&[two], &Hand::default()).unwrap_err()[0].contains(&format!("its excerpt is on RM0433 {}, a page its citation", p(2))));
        let other = LedgerRow { cited: vec![("DS12117".into(), 2)], ..row("field", "EN", 2) };
        assert!(check(&cited, &[other], &h2, "", "", &good, "", "").iter().any(|e| e.contains(&format!("field P R_A EN's excerpt is on RM0433 {}, a page its row does not cite", p(2)))));
        // The log: its pin, its coverage of the index and the hand file, and its verdict.
        let has = |errs: Vec<String>, want: &str| assert!(errs.iter().any(|e| e.contains(want)), "{want}: {errs:?}");
        has(checked(&good, &hand, "x", |l| l), "does not cover tests/ci/pages-hand.tsv");
        has(checked(&good, &hand, "", |l| l.replace("PASS", "FAIL x")), "not a passed run");
        has(checked(&good, &hand, "", |l| l.replace("held RM0433 sha256:", "held RM0433 sha256:0")), "does not name RM0433's held text");
        let h = Held::paged("RM0433", HELD_TEXT.as_bytes(), 3, false).unwrap();
        let cited = vec![Resolved { path: "a.cs".into(), line: 1, doc: "RM0433".into(), first: 2, last: 2 }];
        let l = log(&[h], "", "", &good, &good);
        let rows = [row("field", "EN", 2), row("bench", "B1", 3)];
        has(check(&cited, &rows, &hand, "", "", &good, &l, "0"), "its sha256 is not");
        has(check(&cited, &rows, &hand, "", "", &(good.clone() + "#\n"), &l, &sha256::hex(l.as_bytes())), "does not cover tests/ci/pages.tsv");
        // A row's placing fields, or the rules, moved since the run: the log does not cover them.
        has(check(&cited, &rows, &hand, "", "moved", &good, &l, &sha256::hex(l.as_bytes())), "does not cover the ledger rows and rules");
    }

    #[test]
    fn a_held_text_and_a_release_are_held_to_their_sha256() {
        assert!(Held::new("RM0433", HELD_TEXT.as_bytes()).err().is_some_and(|e| e.contains("is not the held one")));
        let dir = std::env::temp_dir().join(format!("tviburi-pages-inputs-{}", std::process::id()));
        fs::create_dir_all(dir.join("tests/ci")).unwrap();
        fs::create_dir_all(dir.join("model")).unwrap();
        fs::write(dir.join(HAND), "").unwrap();
        fs::write(dir.join("LEDGER.jsonl"), "").unwrap();
        let release = |files: &[(&str, &str)]| {
            let mut m = String::new();
            for (f, t) in files {
                fs::write(dir.join(f), t).unwrap();
                m += &format!("source {} {f}\n", sha256::hex(t.as_bytes()));
            }
            fs::write(dir.join("MANIFEST"), m).unwrap();
        };
        release(&[TABLES[0], TABLES[1], ("a.cs", "x\n")]);
        assert!(inputs(&dir, &dir).is_ok_and(|(_, ledger, _, _)| ledger.len() == 5), "the tables' five computed rows");
        fs::write(dir.join("a.cs"), "y\n").unwrap();
        assert!(inputs(&dir, &dir).err().is_some_and(|e| e == "a.cs: its sha256 is not the MANIFEST's: the release is not this tree's"));
        // A table's source missing from the release: refused, never read as no rows (B2).
        release(&[TABLES[1], ("a.cs", "x\n")]);
        assert_eq!(inputs(&dir, &dir).err().unwrap(), format!("{}: not a source of this release, so its AfTable is not read", TABLES[0].0));
        // A citation that names no document, with no default row: refused before any held text is read.
        let see = format!("see {}\n", p(5));
        release(&[TABLES[0], TABLES[1], ("a.cs", see.as_str())]);
        let none = dir.join("none");
        assert!(furnace(false, &dir, &dir, [&none, &none]).err().is_some_and(|e| e.contains("citation 0 names no document")));
        fs::write(dir.join("MANIFEST"), "").unwrap();
        assert!(inputs(&dir, &dir).err().is_some_and(|e| e == "MANIFEST: no source line"));
        // What placed the excerpts: a rule file, or a row's placing field, moves its sha256.
        fs::create_dir_all(dir.join("tools/tviburi-release/src")).unwrap();
        RULES.iter().for_each(|f| fs::write(dir.join(f), "a\n").unwrap());
        let rows = [row("field", "EN", 2)];
        let was = placed_by(&rows, &dir).unwrap();
        fs::write(dir.join(RULES[1]), "b\n").unwrap();
        assert_ne!(placed_by(&rows, &dir).unwrap(), was);
        fs::write(dir.join(RULES[1]), "a\n").unwrap();
        assert_eq!(placed_by(&rows, &dir).unwrap(), was);
        assert_ne!(placed_by(&[LedgerRow { bits: Some("1".into()), ..row("field", "EN", 2) }], &dir).unwrap(), was);
        assert_ne!(placed_by(&[LedgerRow { find: Some(Find::Row("EN".into(), "Table 9.".into())), ..row("field", "EN", 2) }], &dir).unwrap(), was);
        // A ledger row whose citation holds no page.
        assert!(ledger_rows("{}\n{\"row\": \"field\", \"peripheral\": \"P\", \"register\": \"R\", \"field\": \"F\", \"citation\": \"x\"}\n").err().is_some_and(|e| e.contains("cites no page")));
        fs::remove_dir_all(&dir).unwrap();
    }

    // The two guard sources a release must hold, each with its tables (B2), the pages written without a `p`.
    const TABLES: [(&str, &str); 2] = [
        ("model/GuardedSTM32_GPIOPort.cs", "        private const string AfTable = \"PA0:2:-,TIM2_CH1\";\n        private const string Lqfp144 = \"PA1:34:2\";\n"),
        ("model/GuardedSTM32H7_RCC.cs", "        private static readonly (uint, int)[] Oscillators =\n        {\n            (CrHsion, 0, 0u, \"HSION\", \"HSI\", 2, 2),\n        };\n        X = new MuxDef(\"R\", 0x04C, \"F\", 28, 2, 2,\n"),
    ];

    #[test]
    fn a_guard_table_s_pages_are_citations_each_held_to_its_own_page() {
        // The three readers, and each refuses a source it reads no row from (B2).
        let (gpio, rcc) = (TABLES[0].1, TABLES[1].1);
        let read = |t: &str, x: &str| computed(t, "RM0433", x).unwrap().into_iter().map(|r| (r.key.1, r.key.2, r.cited[0].1, r.find.unwrap())).collect::<Vec<_>>();
        assert_eq!(read("AfTable", gpio), [("PA0".into(), "-".into(), 2, Find::Row("PA0".into(), "Table 9.".into()))]);
        assert_eq!(read("Lqfp144", gpio), [("PA1".into(), "-".into(), 2, Find::Pin("PA1".into(), "Table 8.".into()))]);
        let bit = ("HSION".into(), "bit".into(), 2, Find::Heading("0".into(), "HSION".into()));
        assert_eq!(read("Oscillators", rcc), [bit, ("HSION".into(), "prose".into(), 2, Find::Phrase("does not allow programming the HSION bit".into()))]);
        assert_eq!(read("MuxDef", rcc), [("F".into(), "-".into(), 2, Find::Heading("29:28".into(), "F".into()))]);
        for t in ["AfTable", "Lqfp144", "Oscillators", "MuxDef"] {
            assert_eq!(computed(t, "RM0433", "x\n").unwrap_err(), format!("{t}: no row read: its reader no longer matches the source"));
        }
        // Each excerpt on its cited page alone. A table row moved to another page is refused there, even one the index holds:
        // the plants of #149's review (Table 9's PA0, Table 8's pin, an oscillator's page, a MuxDef's), in small. Table 8's line
        // holds the name however its text is spaced; page 3's `PA1_C`, `PA10` and `SPA1` do not hold it.
        let text = "intro\r\n1/3 X\r\nTable 9. x\r\nTable 8. y\r\nBit 0 HSION: on\r\nthe hardware does not allow\r\nprogramming the HSION bit to 0\r\nP A 0 --- TIM2\r\nBits 29:28 F[1:0]: sel\r\n22 G2 34 J5 P A 1 I / O\r\n2/3 X\r\nTable 9. x\r\nTable 8. y\r\nPA0x\r\nPA00 x\r\n34 PA1_C ANA\r\nP A 1 0 I/O\r\nSPA1 -\r\n3/3 X\r\n";
        let h = Held::paged("RM0433", text.as_bytes(), 3, false).unwrap();
        let rows = |page: u32| {
            let mut r = [read_rows("AfTable", gpio), read_rows("Lqfp144", gpio), read_rows("Oscillators", rcc), read_rows("MuxDef", rcc)].concat();
            r.iter_mut().for_each(|x| x.cited[0].1 = page);
            r
        };
        let out = index(&[], &rows(2), &Hand::default(), std::slice::from_ref(&h)).unwrap();
        let got: Vec<String> = out.lines().filter(|l| l.starts_with("excerpt")).map(|l| l.split('\t').skip(1).take(3).chain(l.split('\t').skip(7).take(3)).collect::<Vec<_>>().join(" ")).collect();
        assert_eq!(got, ["AfTable PA0 - 2 8 8", "Lqfp144 PA1 - 2 10 10", "Oscillators HSION bit 2 5 5", "Oscillators HSION prose 2 6 7", "MuxDef F - 2 9 9"]);
        // A pin's page must also be its table's: PA0 and PA1 are on page 2, but under the other table's caption alone, not.
        let other = text.replacen("Table 9. x", "Table 7. x", 1).replacen("Table 8. y", "Table 7. y", 1);
        let h7 = Held::paged("RM0433", other.as_bytes(), 3, false).unwrap();
        assert_eq!(on_page(&h7, 2, &Find::Row("PA0".into(), "Table 9.".into())), None);
        assert_eq!(on_page(&h7, 2, &Find::Pin("PA1".into(), "Table 8.".into())), None);
        assert_eq!(on_page(&h, 2, &Find::Pin("PA1".into(), "Table 8.".into())), Some((9, 9)));
        let errs = index(&[], &rows(3), &Hand::default(), &[h]).unwrap_err();
        let page = |k: &str| format!("{k}: its page, RM0433 {}, does not hold it", p(3));
        assert_eq!(errs, [page("AfTable PA0 - -"), page("Lqfp144 PA1 - -"), page("Oscillators HSION bit -"), page("Oscillators HSION prose -"), page("MuxDef F - -")]);
    }

    #[test]
    fn a_guard_table_is_read_whole_or_refused() {
        // #149's delta review: Table 9's letter-spaced pin is bounded on the right, so PC1's row is not PC10's.
        let text = "Table 9. x\r\nP C 1 0 - TIM\r\nP C 1 2 --- x\r\n1/2 X\r\nTable 9. x\r\nP C 1 - TIM\r\nP C 1   --- x\r\n2/2 X\r\n";
        let h = Held::paged("RM0433", text.as_bytes(), 2, false).unwrap();
        let pc1 = Find::Row("PC1".into(), "Table 9.".into());
        assert_eq!((on_page(&h, 1, &pc1), on_page(&h, 2, &pc1)), (None, Some((5, 5))));
        assert_eq!(on_page(&h, 1, &Find::Row("PC10".into(), "Table 9.".into())), Some((1, 1)));
        // A table line split with `" +` is refused, not read as its first row.
        let err = |t: &str, x: &str| computed(t, "RM0433", x).unwrap_err();
        assert_eq!(err("AfTable", "const string AfTable = \"PA0:2:-\" +\n\"PA1:3:-\";\n"), "AfTable: its line is not one string ending in \";\", so it is not read whole");
        assert_eq!(err("Lqfp144", "const string Lqfp144 = \"PA1:34:2;\"\n"), "Lqfp144: its line is not one string ending in \";\", so it is not read whole");
        // A commented-out row is refused, never skipped, in each reader; a comment that holds no row is not.
        let gone = |t: &str| format!("{t}: a commented-out row is refused, never skipped: ");
        assert!(err("AfTable", "// const string AfTable = \"PA0:2:-\";\n").starts_with(&gone("AfTable")));
        assert!(err("Lqfp144", "x /* const string Lqfp144 = \"PA1:34:2\";\n").starts_with(&gone("Lqfp144")));
        let osc = |row: &str| format!("Oscillators =\n{{\n    (CrHsion, 0, 0u, \"HSION\", \"HSI\", 2, 2), {row}\n}};\n");
        assert!(err("Oscillators", &osc("// (CrCsion, 7, 1u, \"CSION\", \"CSI\", 3, 3),")).starts_with(&gone("Oscillators")));
        assert_eq!(computed("Oscillators", "RM0433", &osc("// two rows")).unwrap().len(), 2);
        let mux = "X = new MuxDef(\"R\", 0x04C, \"F\", 28, 2, 2,\n";
        assert!(err("MuxDef", &format!("{mux}/* old\n   * Y = new MuxDef(\"R\", 0x04C, \"G\", 2, 2, 2,\n */\n")).starts_with(&gone("MuxDef")));
        // A MuxDef short of its page, by name; one the reader does not match, by the count of constructions.
        assert_eq!(err("MuxDef", "X = new MuxDef(\"R\", 0x04C, \"F\", 28, 2\n"), "MuxDef: X = new MuxDef(\"R\", 0x04C, \"F\", 28, 2 has fewer than six arguments on its line");
        for other in ["Y = new MuxDef (\"R\", 0, \"G\", 2, 2, 2,\n", "Y = new MuxDef\n(\"R\", 0, \"G\", 2, 2, 2,\n", "Y = new  MuxDef(\"R\", 0, \"G\", 2, 2, 2,\n"] {
            assert_eq!(err("MuxDef", &format!("{mux}{other}")), "MuxDef: the source constructs 2 and the reader read 1: a construction it does not match is refused");
        }
        assert_eq!(computed("MuxDef", "RM0433", &format!("{mux}public MuxDef(string r)\nMuxDef Def {{ get; }}\n")).unwrap().len(), 1);
    }

    #[test]
    fn a_guard_table_is_read_from_live_code_alone() {
        // TVI-WO-1325 (3), #149's third review: one plant per case, each refused or accepted as stated.
        let err = |t: &str, x: &str| computed(t, "RM0433", x).unwrap_err();
        let rows = |t: &str, x: &str| computed(t, "RM0433", x).map(|r| r.len());
        let gone = |t: &str| format!("{t}: a commented-out row is refused, never skipped: ");
        let af = "const string AfTable = \"PA0:2:-\";";
        let mux = "X = new MuxDef(\"R\", 0x04C, \"F\", 28, 2, 2,\n";
        // A `/* */` comment is tracked across lines: a row inside one is commented out, and the code after it is live.
        assert!(err("AfTable", &format!("/*\n{af}\n*/\n")).starts_with(&gone("AfTable")));
        assert_eq!(rows("AfTable", &format!("/* a\n b */ {af}\n")), Ok(1));
        // A row under any `#if` is refused; one after its `#endif` is read.
        let under = |t: &str| format!("{t}: a row under #if is refused, never read: ");
        assert!(err("AfTable", &format!("#if false\n{af}\n#endif\n")).starts_with(&under("AfTable")));
        assert!(err("MuxDef", &format!("#if DEBUG\n#else\n{mux}#endif\n")).starts_with(&under("MuxDef")));
        let osc = |pre: &str, row: &str| format!("{pre}Oscillators =\n{{\n    (CrHsion, 0, 0u, \"HSION\", \"HSI\", 2, 2), {row}\n}};\n");
        assert!(err("Oscillators", &osc("#if X\n", "")).starts_with(&under("Oscillators")));
        assert_eq!(rows("AfTable", &format!("#if X\n#endif\n{af}\n")), Ok(1));
        // A trailing `//` comment after a well-formed row is accepted.
        assert_eq!(rows("AfTable", &format!("{af} // note\n")), Ok(1));
        assert_eq!(rows("Oscillators", &osc("", "// (the HSI, ruled)")), Ok(2));
        // `new MuxDef(` in a doc comment or a string is no construction, and no row.
        assert_eq!(rows("MuxDef", &format!("/// Y = new MuxDef(\"R\", 0, \"G\", 2, 2, 2,\n/** new MuxDef( */\n{mux}var s = \"new MuxDef(\";\n")), Ok(1));
        assert_eq!(rows("AfTable", &format!("var s = \"const string AfTable = \\\"PA9:9:-\\\";\";\n{af}\n")), Ok(1));
        // A target-typed `new(` a MuxDef takes is counted, so a table the reader does not match is refused.
        let short = "MuxDef: the source constructs 2 and the reader read 1: a construction it does not match is refused";
        assert_eq!(err("MuxDef", &format!("{mux}MuxDef Y = new(\"R\", 0, \"G\", 2, 2, 2,\n")), short);
        assert_eq!(err("MuxDef", &format!("{mux}MuxDef[] T = {{\n    new(\"R\", 0, \"G\", 2, 2, 2),\n}};\n")), short);
        assert_eq!(err("MuxDef", &format!("{mux}MuxDef[] T = new MuxDef[] {{ new(\"R\", 0, \"G\", 2, 2, 2) }};\n")), short);
        assert_eq!(rows("MuxDef", &format!("{mux}MuxDef[] U = Array.Empty<MuxDef>();\npublic MuxDef(string r) {{ }}\n")), Ok(1));
    }

    #[test]
    fn a_guard_table_s_reader_refuses_what_it_cannot_read() {
        // #149's fourth review (TVI-WO-1325's adversarial pass): each input it found read or skipped silently, now refused.
        let err = |t: &str, x: &str| computed(t, "RM0433", x).unwrap_err();
        let rows = |t: &str, x: &str| computed(t, "RM0433", x).map(|r| r.len());
        let gone = |t: &str| format!("{t}: a commented-out row is refused, never skipped: ");
        let mux = "X = new MuxDef(\"R\", 0x04C, \"F\", 28, 2, 2,\n";
        // A second string on the table's own line.
        assert_eq!(err("AfTable", "const string AfTable = \"PA0:2:-\" + \"PA1:3:-\";\n"), "AfTable: its line is not one string ending in \";\", so it is not read whole");
        // A field no 32-bit register has, by name, not by a panic.
        assert_eq!(err("MuxDef", "X = new MuxDef(\"R\", 0, \"F\", 0, 0, 2,\n"), "MuxDef: F is 0 bits from bit 0, not a field of a 32-bit register");
        assert_eq!(err("MuxDef", "X = new MuxDef(\"R\", 0, \"F\", 4294967295, 2, 2,\n"), "MuxDef: F is 2 bits from bit 4294967295, not a field of a 32-bit register");
        assert_eq!(err("MuxDef", "X = new MuxDef(\"R\", 0, \"F\", 31, 2, 2,\n"), "MuxDef: F is 2 bits from bit 31, not a field of a 32-bit register");
        assert_eq!(rows("MuxDef", "X = new MuxDef(\"R\", 0, \"F\", 30, 2, 2,\n"), Ok(1));
        // Every `new` of a MuxDef, however named, and every target-typed `new(`, is counted against the rows read.
        let short = "MuxDef: the source constructs 2 and the reader read 1: a construction it does not match is refused";
        for other in ["Y = new Ns.MuxDef(\"R\", 0, \"G\", 2, 2, 2,", "Y = new global::MuxDef(\"R\", 0, \"G\", 2, 2, 2,", "MuxDef? Y = new(\"R\", 0, \"G\", 2, 2, 2,",
            "List<MuxDef> L = new() { };", "Add(new(\"R\"));", "static MuxDef Mk() => new(\"R\");"] {
            assert_eq!(err("MuxDef", &format!("{mux}{other}\n")), short, "{other}");
        }
        // A string this reader does not lex (raw, interpolated, verbatim) is refused, so none hides or forges a row.
        for s in ["var t = \"\"\"\nY = new MuxDef(\"R\", 0, \"G\", 2, 2, 2,\n\"\"\";", "var t = $\"{\"new MuxDef(R, 0, G, 2, 2, 2,\"}\";", "var t = @\"a\nY = new MuxDef(\"\"R\"\", 0, \"\"G\"\", 2, 2, 2,\n\";"] {
            assert!(err("MuxDef", &format!("{mux}{s}\n")).starts_with("MuxDef: a raw, interpolated or verbatim string is refused in its source"), "{s}");
        }
        // A row commented out however it is spaced, or with four slashes (an ordinary comment; a doc comment is exactly three).
        assert!(err("AfTable", "//// const string AfTable = \"PA9:9:-\";\n").starts_with(&gone("AfTable")));
        assert!(err("AfTable", "// const string AfTable=\"PA9:9:-\";\n").starts_with(&gone("AfTable")));
        assert!(err("MuxDef", &format!("{mux}// Y = new  MuxDef(\"R\", 0, \"G\", 2, 2, 2,\n")).starts_with(&gone("MuxDef")));
        let osc = |row: &str| format!("if (Oscillators == null) {{ }}\nOscillators =\n{{\n    (CrHsion, 0, 0u, \"HSION\", \"HSI\", 2, 2),\n{row}\n}};\n");
        assert!(err("Oscillators", &osc("    // (CrCsion, 7, 1u, \"CSION\",\n    //  \"CSI\", 3, 3),")).starts_with(&gone("Oscillators")));
        // One table is read: a second declaration is refused; a test of it (`==`) is no declaration.
        assert_eq!(rows("Oscillators", &osc("")), Ok(2));
        assert_eq!(err("Oscillators", &format!("{}Oscillators =\n{{ (CrCsion, 7, 1u, \"CSION\", \"CSI\", 3, 3), }};\n", osc(""))), "Oscillators: declared 2 times: only one table is read, so it is refused");
        // No longer refused: `#region` inside a table, and a trailing comment after a row that names the pattern.
        assert_eq!(rows("Oscillators", &osc("    #region old\n    #endregion")), Ok(2));
        assert_eq!(rows("MuxDef", "X = new MuxDef(\"R\", 0x04C, \"F\", 28, 2, 2, // was new MuxDef( with 3\n"), Ok(1));
    }

    #[test]
    fn a_table_s_source_is_lexed_as_csharp_reads_it() {
        // #154's review: each input it found read wrongly or silently, now read as C# reads it, or refused by name.
        let err = |t: &str, x: &str| computed(t, "RM0433", x).unwrap_err();
        let rows = |t: &str, x: &str| computed(t, "RM0433", x).map(|r| r.len());
        let mux = "X = new MuxDef(\"R\", 0x04C, \"F\", 28, 2, 2,\n";
        // B1: a `/*` in a skipped `#if` section opens no comment, so it cannot swallow the `#endif` and hide a live row.
        assert_eq!(rows("MuxDef", &format!("{mux}#if false\n/**\n#endif\nY = new MuxDef(\"R\", 0, \"G\", 2, 2, 2,\n#if false\n*/\n#endif\n")), Ok(2));
        // ... while a directive inside a block comment opened outside `#if` is comment, not a directive.
        assert_eq!(rows("MuxDef", &format!("/*\n#if X\n*/\n{mux}")), Ok(1));
        // B2: a name spelt another way (`@`, a `\u` escape) is refused; either inside a string is no name.
        let unnamed = "MuxDef: an @-name or a \\u escape outside a string is refused in its source";
        assert!(err("MuxDef", &format!("{mux}Y = new @MuxDef(\"R\", 0, \"G\", 2, 2, 2,\n")).starts_with(unnamed));
        assert!(err("MuxDef", &format!("{mux}Y = new MuxD\\u0065f(\"R\", 0, \"G\", 2, 2, 2,\n")).starts_with(unnamed));
        assert_eq!(rows("MuxDef", &format!("{mux}var s = \"a@b \\u0041\";\n")), Ok(1));
        // A char literal holding a quote opens no string, so the row after it on its line is read.
        assert_eq!(rows("MuxDef", "var c = '\"'; X = new MuxDef(\"R\", 0x04C, \"F\", 28, 2, 2,\n"), Ok(1));
        // A `/***` banner is an ordinary comment (a doc comment is `/**` alone, as it is `///` alone): a row in it is refused.
        assert!(err("MuxDef", &format!("{mux}/***\n * Y = new MuxDef(\"R\", 0, \"G\", 2, 2, 2,\n ***/\n")).starts_with("MuxDef: a commented-out row is refused, never skipped: "));
        assert_eq!(rows("MuxDef", &format!("/** new MuxDef( */\n/**/\n{mux}")), Ok(1));
    }

    #[test]
    fn a_page_outside_its_document_is_refused_by_name() {
        // #154's review: page 0, or one past the document's last, was a panic at the first page lookup; a ledger range to
        // 4294967295 was about 4e9 page pairs before any bound. Each is refused by name before either.
        let row = |c: String| format!("{{}}\n{{\"row\": \"field\", \"peripheral\": \"P\", \"register\": \"R\", \"field\": \"F\", \"citation\": \"{c}\"}}\n");
        assert_eq!(ledger_rows(&row(format!("RM0433 {}-2", p(0)))).err().unwrap(), format!("LEDGER.jsonl:2: field P: its citation, {}-2, is past RM0433's 3329 pages", p(0)));
        assert_eq!(ledger_rows(&row(format!("RM0433 {}", p(3330)))).err().unwrap(), format!("LEDGER.jsonl:2: field P: its citation, {}-3330, is past RM0433's 3329 pages", p(3330)));
        assert_eq!(ledger_rows(&row(format!("RM0433 {}-4294967295", p(0)))).err().unwrap(), format!("LEDGER.jsonl:2: field P: its citation, {}-4294967295, is past RM0433's 3329 pages", p(0)));
        assert_eq!(ledger_rows(&row(format!("RM0433 {}-3329", p(1)))).map(|r| r[0].cited.len()), Ok(3329));
        let table = |page: u32| computed("AfTable", "DS12117", &format!("const string AfTable = \"PA0:{page}:-\";\n"));
        assert!(table(0).unwrap_err().ends_with(&format!(": its citation, {}-0, is past DS12117's 357 pages", p(0))));
        assert!(table(358).unwrap_err().ends_with(&format!(": its citation, {}-358, is past DS12117's 357 pages", p(358))));
        assert_eq!(table(357).map(|r| r.len()), Ok(1));
    }

    fn read_rows(t: &str, x: &str) -> Vec<LedgerRow> {
        computed(t, "RM0433", x).unwrap()
    }

    #[test]
    fn the_log_passes_only_an_unchanged_index() {
        let h = Held::paged("RM0433", HELD_TEXT.as_bytes(), 3, false).unwrap();
        assert!(log(std::slice::from_ref(&h), "", "", "a\nb\n", "a\nb\n").ends_with("\nPASS\n"));
        assert!(log(std::slice::from_ref(&h), "", "", "a\nc\n", "a\nb\n").ends_with(&format!("\nFAIL {INDEX} line 2 differs from what the held texts give\n")));
        assert!(log(&[h], "", "", "a\n", "a\nb\n").ends_with("FAIL tests/ci/pages.tsv has 1 lines; the held texts give 2\n"));
    }
}
