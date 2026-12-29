//! TVI-WO-1316 (1), invariant 2: the page citations in a release's sources, and the pages of a held text.
//!
//! A citation is `p` or `pp`, then an optional `.` followed by a space, an optional space, and a page number, then an
//! optional range: `-` or an en dash, an optional `p`, and the last page (#149's review: a range that repeats its `p` read as its first page alone). It stands alone: no letter, digit or `_` touches it on either side.
//! After a `pp` citation, each `, ` and a page or range is a citation too, of the same document (`pp. A-B, C-D`).
//! So `p.0` (a Rust closure's field) and `p2a` are not citations. This is step 0's counter (`spike/1316/measure/citations.sh`)
//! with the `.` made to need its space, which removes exactly its two `p.N` matches, both in `props.rs`.
//!
//! A held text's pages are bounded in one of two ways. With page markers (the DS12117 text: a line `=== page <n> ===` heads
//! each page, and its `<n>/357` line sits just below it), page p runs from its marker to the line before the next one.
//! Without them (the RM0433 text), by its footers, the lines that hold `<page>/<total>` as a word: page p runs from the line
//! after page p-1's footer to its own footer. A page with no footer shares its range with the pages beside it that also have
//! none, up to the next footer (step 0's Q3). Hashes are over the lines' raw bytes, each with its line ending
//! (the held RM0433 text is CRLF; DS12117's is LF).

/// One page citation: its 1-based line, its place among the line's citations (from 0), its first and last page (equal
/// for a single page), and the document its clause names, if any (`named`).
#[derive(Debug, PartialEq, Eq, Clone)]
pub struct Cite {
    pub line: usize,
    pub ord: usize,
    pub first: u32,
    pub last: u32,
    pub named: Option<String>,
}

/// The document a citation at char `at` of LINE names by the clause rule (step 2's measurement, ruled 2026-12-25T14:30Z Q8):
/// the last document name before it on its line (RM0433, DS12117, ES0392, AN<n>, PM<n> or UM<n>, as a word), unless a
/// bracket, `;`, `: ` or `. ` falls between that name and the citation.
pub fn named(line: &[char], at: usize) -> Option<String> {
    let mut found: Option<(String, usize)> = None;
    let mut i = 0;
    while i < at {
        if i > 0 && word_char(line[i - 1]) {
            i += 1;
            continue;
        }
        let rest: String = line[i..at].iter().take(8).collect();
        let fixed = ["RM0433", "DS12117", "ES0392"].into_iter().find(|d| rest.starts_with(d)).map(str::to_string);
        let prefixed = || {
            ["AN", "PM", "UM"].into_iter().find_map(|d| {
                let n = line.get(i + 2..at).unwrap_or(&[]).iter().take_while(|c| c.is_ascii_digit()).count();
                (rest.starts_with(d) && n > 0).then(|| line[i..i + 2 + n].iter().collect::<String>())
            })
        };
        match fixed.or_else(prefixed) {
            Some(d) if !line.get(i + d.chars().count()).copied().is_some_and(word_char) => {
                let end = i + d.chars().count();
                found = Some((d, end));
                i = end;
            }
            _ => i += 1,
        }
    }
    let (d, end) = found?;
    let gap: String = line[end..at].iter().collect();
    (!(gap.contains(['(', ')', ';']) || gap.contains(": ") || gap.contains(". "))).then_some(d)
}

fn word_char(c: char) -> bool {
    c.is_ascii_alphanumeric() || c == '_'
}

/// Every page citation in TEXT, in order, and the ones refused, each with its 1-based line (TVI-WO-1325 (4)): a page
/// number past the largest a page can be (`u32`), which would otherwise be dropped, and a range whose last page is before
/// its first, which would otherwise read as its first page alone.
pub fn scan(text: &str) -> (Vec<Cite>, Vec<(usize, String)>) {
    let (mut out, mut bad) = (Vec::new(), Vec::new());
    for (n, line) in text.lines().enumerate() {
        let chars: Vec<char> = line.chars().collect();
        let mut i = 0;
        while i < chars.len() {
            if chars[i] != 'p' || (i > 0 && word_char(chars[i - 1])) {
                i += 1;
                continue;
            }
            let plural = chars.get(i + 1) == Some(&'p');
            let mut j = i + 1;
            if chars.get(j) == Some(&'p') {
                j += 1;
            }
            if chars.get(j) == Some(&'.') {
                if chars.get(j + 1) != Some(&' ') {
                    i += 1;
                    continue;
                }
                j += 1;
            }
            if chars.get(j) == Some(&' ') {
                j += 1;
            }
            let past = |d: String| format!("a page number, {d}, past the largest a page can be ({}): refused, never dropped", u32::MAX);
            let number = |at: &mut usize| {
                let s = *at;
                while chars.get(*at).is_some_and(char::is_ascii_digit) {
                    *at += 1;
                }
                (*at > s).then(|| {
                    let d: String = chars[s..*at].iter().collect();
                    d.parse::<u32>().map_err(|_| past(d))
                })
            };
            let range = |at: &mut usize| -> Option<Result<(u32, u32), String>> {
                let first = match number(at)? {
                    Ok(f) => f,
                    Err(e) => return Some(Err(e)),
                };
                let mut last = first;
                if matches!(chars.get(*at), Some('-') | Some('\u{2013}')) {
                    let mut k = *at + 1;
                    if chars.get(k) == Some(&'p') {
                        k += 1;
                    }
                    match number(&mut k) {
                        Some(Ok(l)) if l < first => {
                            *at = k;
                            return Some(Err(format!("a range from page {first} back to page {l}: refused")));
                        }
                        Some(Ok(l)) => {
                            last = l;
                            *at = k;
                        }
                        Some(Err(e)) => {
                            *at = k;
                            return Some(Err(e));
                        }
                        None => {}
                    }
                }
                Some(Ok((first, last)))
            };
            let Some(r) = range(&mut j) else {
                i += 1;
                continue;
            };
            let alone = |j: usize| !chars.get(j).copied().is_some_and(word_char);
            if let (Err(e), true) = (&r, alone(j)) {
                bad.push((n + 1, e.clone()));
            }
            if let (Ok((first, last)), true) = (r, alone(j)) {
                let doc = named(&chars, i);
                let mut push = |first, last| {
                    let ord = out.iter().filter(|c: &&Cite| c.line == n + 1).count();
                    out.push(Cite { line: n + 1, ord, first, last, named: doc.clone() });
                };
                push(first, last);
                while plural && chars.get(j) == Some(&',') && chars.get(j + 1) == Some(&' ') {
                    let mut k = j + 2;
                    match range(&mut k) {
                        Some(Ok((f, l))) if alone(k) => push(f, l),
                        Some(Err(e)) if alone(k) => bad.push((n + 1, e)),
                        _ => break,
                    }
                    j = k;
                }
            }
            i = j.max(i + 1);
        }
    }
    (out, bad)
}

/// The held text's lines, each with its line ending.
pub fn lines(held: &[u8]) -> Vec<&[u8]> {
    held.split_inclusive(|&b| b == b'\n').collect()
}

/// The 0-based line range `[from, to]` of each page 1..=TOTAL, by the page markers if MARKED, else by the footers.
/// Refused: a marker or footer out of order, a page past TOTAL, a marked text without every page's marker, or a footed
/// text whose last page has no footer (nothing would bound it).
pub fn pages(lines: &[&[u8]], total: u32, marked: bool) -> Result<Vec<(usize, usize)>, String> {
    if marked {
        let mut at = Vec::new();
        for (i, l) in lines.iter().enumerate() {
            let t = String::from_utf8_lossy(l);
            let Some(n) = t.trim_end().strip_prefix("=== page ").and_then(|r| r.strip_suffix(" ===")) else { continue };
            if n.parse::<u32>().ok() != Some(at.len() as u32 + 1) {
                return Err(format!("line {}: the marker for page {n} after page {}'s", i + 1, at.len()));
            }
            at.push(i);
        }
        if at.len() != total as usize {
            return Err(format!("{} page markers, not {total}", at.len()));
        }
        return Ok((0..at.len()).map(|k| (at[k], at.get(k + 1).map_or(lines.len() - 1, |n| n - 1))).collect());
    }
    let suffix = format!("/{total}");
    let mut footer: Vec<Option<usize>> = vec![None; total as usize + 1];
    let mut last = 0u32;
    for (i, l) in lines.iter().enumerate() {
        let text = String::from_utf8_lossy(l);
        let Some(page) = text.split_whitespace().find_map(|w| w.strip_suffix(suffix.as_str()).and_then(|p| p.parse::<u32>().ok())) else {
            continue;
        };
        if page == 0 || page > total || page <= last {
            return Err(format!("line {}: a footer for page {page} after page {last}'s, or past {total}", i + 1));
        }
        footer[page as usize] = Some(i);
        last = page;
    }
    let end = footer[total as usize].ok_or(format!("page {total}, the last, has no footer"))?;
    let mut out = vec![(0, 0); total as usize];
    let mut from = 0;
    let mut p = 1usize;
    while p <= total as usize {
        let mut q = p;
        while footer[q].is_none() {
            q += 1;
        }
        let to = footer[q].unwrap_or(end);
        for r in p..=q {
            out[r - 1] = (from, to);
        }
        from = to + 1;
        p = q + 1;
    }
    Ok(out)
}

/// The sha256 of lines `[from, to]`, their raw bytes with their line endings.
pub fn hash(lines: &[&[u8]], from: usize, to: usize) -> String {
    crate::sha256::hex(&lines[from..=to].concat())
}

#[cfg(test)]
mod tests {
    use super::*;

    // Sample citations are built at run time: written out here, they would be citations in a release source.
    fn p(n: &str) -> String {
        ["p", n].concat()
    }

    #[test]
    fn scan_takes_each_form_and_refuses_lookalikes() {
        let pp = |n: &str| ["pp", n].concat();
        let text = format!(
            "a {} b ({}) {} {} {}\n{} {} x{} {}a {}\n|p| p.0 p.1x",
            p("373"), p("661"), pp(". 662-664"), p("371-372"), p("12\u{2013}14"), pp("9"), p(" 5"), p("7"), p("8"), p("4-")
        );
        let got: Vec<(usize, usize, u32, u32)> = scan(&text).0.iter().map(|c| (c.line, c.ord, c.first, c.last)).collect();
        assert_eq!(got, [(1, 0, 373, 373), (1, 1, 661, 661), (1, 2, 662, 664), (1, 3, 371, 372), (1, 4, 12, 14), (2, 0, 9, 9), (2, 1, 5, 5), (2, 2, 4, 4)]);
        // A range's last page may repeat its `p` (#149's review: it read as the first page alone); a `-p` and no number does not range.
        let got: Vec<(u32, u32)> = scan(&format!("{}{} {}{} {}", p("662-"), p("664"), p("20\u{2013}"), p("22"), p("30-px"))).0.iter().map(|c| (c.first, c.last)).collect();
        assert_eq!(got, [(662, 664), (20, 22), (30, 30)]);
        // a pp list: each item its own citation of the first's document; a single p, a word after, or no space ends it
        let text = format!("RM0433 {}, 226-229, 300 x\n{}, 7 {}, 8a {},9", pp(". 202-206"), p("5"), pp("6"), pp("10"));
        let got: Vec<(usize, usize, u32, u32, Option<String>)> =
            scan(&text).0.into_iter().map(|c| (c.line, c.ord, c.first, c.last, c.named)).collect();
        let r = Some("RM0433".to_string());
        assert_eq!(got, [(1, 0, 202, 206, r.clone()), (1, 1, 226, 229, r.clone()), (1, 2, 300, 300, r), (2, 0, 5, 5, None), (2, 1, 6, 6, None), (2, 2, 10, 10, None)]);
    }

    #[test]
    fn a_page_past_u32_and_a_reversed_range_are_refused_by_name() {
        // TVI-WO-1325 (4): each was a citation lost (the page dropped; the range read as its first page), now refused.
        let pp = |n: &str| ["pp", n].concat();
        let big = "4294967296";
        let text = format!("{} ok {}\n{} {}\n{} {}\n{}x", p(big), p("7"), p("664-662"), [p("20\u{2013}"), p("3")].concat(), pp(". 5, 9-2"), p(&format!("1-{big}")), p("9-2"));
        let (got, bad) = scan(&text);
        assert_eq!(got.iter().map(|c| (c.line, c.first, c.last)).collect::<Vec<_>>(), [(1, 7, 7), (3, 5, 5)]);
        let past = format!("a page number, {big}, past the largest a page can be ({}): refused, never dropped", u32::MAX);
        let back = |a: u32, b: u32| format!("a range from page {a} back to page {b}: refused");
        assert_eq!(bad, [(1, past.clone()), (2, back(664, 662)), (2, back(20, 3)), (3, back(9, 2)), (3, past)]);
        // The largest page is a page, and a range to the same page is one.
        assert_eq!(scan(&p(&u32::MAX.to_string())).0.len(), 1);
        assert_eq!(scan(&p("5-5")).0.iter().map(|c| (c.first, c.last)).collect::<Vec<_>>(), [(5, 5)]);
    }

    #[test]
    fn a_name_binds_its_own_clause_only() {
        let docs = |t: String| scan(&t).0.into_iter().map(|c| c.named).collect::<Vec<_>>();
        let (rm, ds) = (Some("RM0433".to_string()), Some("DS12117".to_string()));
        assert_eq!(docs(format!("DS12117 {}, {}): x ({})", p("167"), p("273"), p("1003"))), [ds.clone(), ds.clone(), None]);
        assert_eq!(docs(format!("RM0433 Rev 9 \u{a7}8.5.10 {}; {} DS12117 Rev 10 Table 8 {}", p("373"), p("2"), p("64-88"))), [rm, None, ds.clone()]);
        assert_eq!(docs(format!("CAN2 {}, xDS12117 {}, AN4899 {}. {}", p("1"), p("2"), p("3"), p("4"))), [None, None, Some("AN4899".into()), None]);
        assert_eq!(docs(format!("DS12117: {}", p("9"))), [None]);
        assert_eq!(docs(format!("DS121170 {}", p("5"))), [None], "a name is a whole word");
    }

    #[test]
    fn pages_run_between_footers_and_footerless_pages_share() {
        let held = b"a\r\n1/4 X\r\nb\r\nc\r\nX 2/4\r\nd\r\n4/4 X\r\n";
        let l = lines(held);
        assert_eq!(pages(&l, 4, false), Ok(vec![(0, 1), (2, 4), (5, 6), (5, 6)]));
        assert_eq!(hash(&l, 2, 4), crate::sha256::hex(b"b\r\nc\r\nX 2/4\r\n"));
        assert!(pages(&lines(b"2/3\n1/3\n3/3\n"), 3, false).is_err());
        assert!(pages(&lines(b"1/3\n2/3\n"), 3, false).is_err());
        // Marked: each page from its marker, the page line below it, to the line before the next marker.
        let m = b"\n=== page 1 ===\n1/2 X\na\n=== page 2 ===\nX 2/2\nb\n";
        assert_eq!(pages(&lines(m), 2, true), Ok(vec![(1, 3), (4, 6)]));
        assert!(pages(&lines(b"=== page 1 ===\n=== page 3 ===\n"), 2, true).is_err());
        assert!(pages(&lines(b"=== page 1 ===\n"), 2, true).is_err());
    }
}
