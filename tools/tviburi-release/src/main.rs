//! tviburi-release — Tviburi's release program (RUL-09, RUL-10, RUL-03; TVI-WO-1200). No crate dependency.
//!
//!   tviburi-release build <repo> <renode-root> <out-dir>
//!       From one commit's tree, writes into the new directory <out-dir>:
//!         Tviburi.cs                 the overlay as one C# file (overlay.rs): the body, then the template filled
//!                                    with the release hash;
//!         TviburiRelease.cs.template the release constant's template;
//!         MANIFEST                   the build strings with each assembly's sha256 (checked against <renode-root>),
//!                                    the stock pins, the class map, the guards' properties, the sha256 of every
//!                                    source and released file, and the two excluded files with how each is checked.
//!                                    The release hash is the sha256 of its bytes;
//!         LEDGER.jsonl               the gap ledger, whose first line names the release hash;
//!         tviburi-release.tar        those four files, with fixed order and metadata.
//!       Prints `release sha256:<hex>` and `ledger sha256:<hex>`. Two builds of one tree are byte-identical.
//!   tviburi-release verify <dir> <pinned release hash> [<Renode root>]
//!       The consumer's binding check (RUL-10 (f)) as bytes, with no C# parsing: MANIFEST is the pinned hash; each
//!       listed file matches; Tviburi.cs is exactly the listed body followed by the template filled with the pinned
//!       hash; LEDGER.jsonl reads strictly for that hash; the tarball holds exactly those files, and the directory holds
//!       the tarball and its members and nothing else (TVI-WO-1312 F25). With a Renode root, Renode.dll, Infrastructure.dll
//!       and each `stock` file under it have the MANIFEST's sha256s. The one verifier: the consumer's check is this command.
//!       Exit 0 on VERIFY PASS, 1 on VERIFY FAIL, 2 on a usage error.
//!   tviburi-release cases <LEDGER.jsonl> <guard type> <base address> <region size> [<enable address> <enable value>]
//!       A Renode monitor script with one write per case, generated from the ledger's field rows of one guard
//!       (gate clause 6): the register's baseline, each allowed value other than it, and one value each field
//!       does not allow; and a write to every 4-aligned offset of the region that holds no register. Each case
//!       is a `# CASE <pass|refuse> <register>.<field> <offset> <value>` line, the write, and a machine reset.

#[path = "../../tviburi-check/src/json.rs"]
mod json;
mod fields;
mod cites;
mod pages;
mod ledger;
mod overlay;
mod props;
mod sha256;
mod stock;
mod tar;

use json::Value;
use ledger::{n, s, Row};
use overlay::Source;
use std::collections::{BTreeMap, BTreeSet};
use std::fs;
use std::path::Path;
use std::process::ExitCode;

const OVERLAY: &str = "Tviburi.cs";
const TEMPLATE: &str = "TviburiRelease.cs.template";
const MANIFEST: &str = "MANIFEST";
const LEDGER: &str = "LEDGER.jsonl";
const TARBALL: &str = "tviburi-release.tar";
const TOOL: &str = "tools/tviburi-release";
const BENCH: &str = "model/bench-checks.tsv";
/// The rulings a `refuted, ruled` bench row needs (TVI-WO-1314 (R-e)): a model file, so a release source like BENCH.
const RULINGS: &str = "model/bench-rulings.tsv";
/// The closed set of dispositions (TVI-WO-1314 item 4): the rule and its kind stand, and the result is recorded.
const DISPOSITIONS: [&str; 1] = ["kind-stays"];
/// 2 since TVI-WO-2100 (Q23, Q25): a `build` line carries its assembly's sha256 after the string, so a format-1 reader taking
/// the rest of the line as the string would misread it; and the `property` lines are new.
/// 3 since TVI-WO-1300d (ruled 2026-12-01T05:16Z Q4): the ten restate files ship as tarball members, each a `file` line in their
/// load order, so a format-2 reader would neither bind nor extract them.
const MANIFEST_FORMAT: &str = "tviburi-release-manifest 4";
/// The restatements a consumer loads, in this order (TVI-WO-1300d Q4): the three core files first, then any subset of the units.
/// No file names a variable another file declares except a core one, so a subset is fewer files, never an edited one.
const CORE: [&str; 3] = ["rcc", "gpio", "dmamux"];
const UNITS: [&str; 7] = ["timer", "dma", "flash", "usart", "i2c", "adc", "pwr"];
/// The committed replay (TVI-WO-1203 (1)): it loads every restatement and re-types the consumer's instances; a release
/// source, since the release reads it.
const REPLAY: &str = "tests/1301/replay-1301.sh";
/// The consumer's committed platform the replay boots in CI (ArduPilot's fixture): its one capture directory's
/// `tool/platform-booted.repl`; a release source, since the release reads it.
const FIXTURE: &str = "tests/1301/fixtures/aet-1c32c8ea-ardupilot/varlib";

struct Pins {
    /// (assembly, build string, sha256)
    builds: Vec<(String, String, String)>,
    stock: Vec<stock::Pin>,
    /// (stock type, guard type)
    classes: Vec<(String, String)>,
    /// A class row's fourth column: the stock instances its guard restates, by name (TVI-WO-1303 Q9 (c); required on every
    /// class row since TVI-WO-1203 (1), so no guard is ever restated onto an instance by default; `-` for none).
    instances: BTreeMap<String, Vec<String>>,
    /// A class row's fifth column: the consumer's own instances it retypes (TVI-WO-1203 (1); `-` for none).
    consumer: BTreeMap<String, Vec<String>>,
    /// The `property` rows, in pins.tsv's order (TVI-WO-2100 Q23 (B)).
    props: Vec<props::Prop>,
}

/// 64 lowercase hex digits.
fn hex64(h: &str) -> bool {
    h.len() == 64 && h.bytes().all(|b| b.is_ascii_hexdigit() && !b.is_ascii_uppercase())
}

/// Tab-separated rows of `min` to `max` non-empty fields; `#` lines are comments.
fn tsv<'a>(path: &str, text: &'a str, min: usize, max: usize) -> Result<Vec<Vec<&'a str>>, String> {
    let mut out = Vec::new();
    for (i, line) in text.lines().enumerate() {
        if line.starts_with('#') {
            continue;
        }
        let f: Vec<&str> = line.split('\t').collect();
        if f.len() < min || f.len() > max || f.iter().any(|x| x.is_empty() || x.trim() != *x) {
            let n = if min == max { min.to_string() } else { format!("{min} to {max}") };
            return Err(format!("{path}:{}: not {n} non-empty tab-separated fields", i + 1));
        }
        out.push(f);
    }
    Ok(out)
}

fn pins(repo: &Path) -> Result<Pins, String> {
    let path = format!("{TOOL}/pins.tsv");
    let src = Source { path: path.clone(), bytes: fs::read(repo.join(&path)).map_err(|e| format!("{path}: {e}"))? };
    read_pins(&path, overlay::text(&src)?)
}

fn read_pins(path: &str, text: &str) -> Result<Pins, String> {
    let mut p = Pins { builds: vec![], stock: vec![], classes: vec![], instances: BTreeMap::new(), consumer: BTreeMap::new(), props: vec![] };
    for f in tsv(path, text, 3, 5)? {
        let width = match f[0] {
            "build" => 4,
            "class" | "property" => 5,
            _ => 3,
        };
        if f.len() != width && f[0] != "class" {
            return Err(format!("{path}: a {} row of {} fields, not {width}: {}", f[0], f.len(), f.join(" ")));
        }
        match f[0] {
            "build" if hex64(f[3]) => p.builds.push((f[1].into(), f[2].into(), f[3].into())),
            "property" => {
                if !f[1].starts_with("Tviburi.") || !matches!(f[3], "required" | "optional") || !f[4].bytes().all(|b| (0x20..0x7f).contains(&b)) {
                    return Err(format!("{path}: a property row is `property <Tviburi. guard> <name> required|optional <ASCII meaning>`: {}", f.join(" ")));
                }
                p.props.push(props::Prop { guard: f[1].into(), name: f[2].into(), required: f[3] == "required", meaning: f[4].into() });
            }
            "stock" if hex64(f[1]) => {
                p.stock.push(stock::Pin { sha256: f[1].into(), path: f[2].into() })
            }
            "class" => {
                if f.len() != 5 {
                    return Err(format!("{path}: the class row for {} does not name its instances: every class row names the stock instances it restates and the consumer's it retypes, `-` for none (TVI-WO-1203)", f[2]));
                }
                if p.classes.iter().any(|c| c.0 == f[1] || c.1 == f[2]) {
                    return Err(format!("{path}: the class map names {} or {} twice", f[1], f[2]));
                }
                p.classes.push((f[1].into(), f[2].into()));
                let mut all: Vec<&str> = Vec::new();
                for (col, map) in [(3, &mut p.instances), (4, &mut p.consumer)] {
                    let list = f[col];
                    let names: Vec<String> = if list == "-" { vec![] } else { list.split(' ').map(String::from).collect() };
                    if names.iter().any(|n| n.is_empty() || n == "-") {
                        return Err(format!("{path}: {}'s instances are not names separated by one space: {list:?}", f[2]));
                    }
                    all.extend(f[col].split(' ').filter(|n| *n != "-"));
                    map.insert(f[2].into(), names);
                }
                if let Some(d) = all.iter().find(|n| all.iter().filter(|m| m == n).count() > 1) {
                    return Err(format!("{path}: {}'s class row names {d} twice", f[2]));
                }
            }
            _ => return Err(format!("{path}: a row this release cannot read: {}", f.join(" "))),
        }
    }
    let names: Vec<&str> = p.builds.iter().map(|b| b.0.as_str()).collect();
    if names != ["renode", "infrastructure"] || p.stock.is_empty() || p.classes.is_empty() {
        return Err(format!("{path}: needs `build renode`, then `build infrastructure`, a `stock` row and a `class` row"));
    }
    Ok(p)
}

/// RUL-16's state for a class string of a guard's table, and the class's own detail.
fn state(class: &str) -> Option<(&'static str, Option<String>)> {
    Some(match class {
        "modeled by the guard" => ("guard", None),
        "inherited, unaudited (acknowledged by name)" => ("inherited-unaudited", None),
        "acknowledged by name" => ("acknowledged", None),
        "tag" => ("tag", None),
        "reserved" => ("reserved", None),
        "read-only" => ("read-only", None),
        "undefined in the stock model" => ("stock-undefined", None),
        c => ("stock-wrong", Some(c.strip_prefix("stock, wrong (")?.strip_suffix(')')?.to_string())),
    })
}

/// The acknowledgement a `behaves as` text cites, each resolved to its own document: `(A<n>)` or `(A<n>; …)` is
/// TVI-WO-0100b.rm0433.md §4's; `(TVI-WO-1300 A<n>)` or `(TVI-WO-1300 A<n>; …)` is TVI-WO-1300.rm0433.md §8's
/// (granted by the architect, 2026-11-23T15:15Z); `(TVI-WO-1206 A<n>)` is TVI-WO-1206.rm0433.md §3's (granted 2026-11-26T23:36Z).
fn acknowledgement(behaves: &str) -> Option<String> {
    for (tag, doc) in [("(TVI-WO-1300 A", "TVI-WO-1300.rm0433.md §8"), ("(TVI-WO-1206 A", "TVI-WO-1206.rm0433.md §3"), ("(A", "TVI-WO-0100b.rm0433.md §4")] {
        if let Some(i) = behaves.find(tag) {
            let digits: String = behaves[i + tag.len()..].chars().take_while(char::is_ascii_digit).collect();
            let after = behaves[i + tag.len() + digits.len()..].chars().next();
            return (!digits.is_empty() && matches!(after, Some(')') | Some(';'))).then(|| format!("{doc} A{digits}"));
        }
    }
    None
}

/// One ledger row per field of a guard's table, after checking that every bit 31:0 of every register is in
/// exactly one row.
fn field_rows(guard: &str, path: &str, rows: &[fields::Row]) -> Result<Vec<Row>, String> {
    // Keyed by offset, what the bus decodes: one register name per offset, one offset per name.
    let mut cover: BTreeMap<u32, (&str, u64)> = BTreeMap::new();
    for r in rows {
        let mask = ((1u64 << (r.msb + 1)) - 1) & !((1u64 << r.lsb) - 1);
        if cover.iter().any(|(o, (n, _))| *n == r.register && *o != r.offset) {
            return Err(format!("{path}: {} at two offsets", r.register));
        }
        let entry = cover.entry(r.offset).or_insert((&r.register, 0));
        if entry.0 != r.register {
            return Err(format!("{path}: {} and {} at one offset, {:#04x}", entry.0, r.register, r.offset));
        }
        if entry.1 & mask != 0 {
            return Err(format!("{path}: {}.{} covers a bit another row of {} covers", r.register, r.name, r.register));
        }
        entry.1 |= mask;
    }
    if let Some((_, (reg, m))) = cover.iter().find(|(_, (_, m))| *m != 0xFFFF_FFFF) {
        return Err(format!("{path}: bits of {reg} in no row (mask {m:#010x}): a field the ledger would not list"));
    }
    rows.iter()
        .map(|r| {
            let at = format!("{path}: {}.{}", r.register, r.name);
            let (st, detail) = state(&r.class).ok_or(format!("{at}: the class {:?} has no RUL-16 state: a stop (TVI-WO-1200 §7)", r.class))?;
            let reason = acknowledgement(&r.behaves_as);
            if st == "acknowledged" && reason.is_none() {
                return Err(format!("{at}: acknowledged with no (A<n>) reason"));
            }
            let mut m = Row::new();
            m.insert("row".into(), s("field"));
            m.insert("peripheral".into(), s(guard));
            m.insert("register".into(), s(&r.register));
            m.insert("field".into(), s(&r.name));
            m.insert("offset".into(), s(&format!("0x{:02X}", r.offset)));
            m.insert("bits".into(), s(&if r.msb == r.lsb { r.lsb.to_string() } else { format!("{}:{}", r.msb, r.lsb) }));
            m.insert("state".into(), s(st));
            m.insert("allowed".into(), r.allowed.as_ref().map_or(s("any"), |v| Value::Array(v.iter().map(|&x| n(x)).collect())));
            m.insert("behaves_as".into(), s(&r.behaves_as));
            m.insert("citation".into(), s(&format!("RM0433 Rev 9 {} p{}", r.section, r.page)));
            if let Some(d) = detail {
                m.insert("detail".into(), s(&d));
            }
            if let Some(a) = reason {
                m.insert("reason".into(), s(&a));
            }
            if let Some(c) = &r.computed {
                m.insert("computed".into(), Value::Array(c.split(", ").map(s).collect()));
            }
            if let Some(p) = &r.path {
                m.insert("path".into(), s(p));
            }
            Ok(m)
        })
        .collect()
}

/// TVI-WO-1309 S6b (ruled 2026-12-20T18:46Z): a row's path names a rule (or record) of its guard's file, named again outside the
/// row, where the guard takes the path; and the row is audited, a state Records.AckClass registers at run time (a path on any
/// other row would never record). A row with no path passes.
fn path_named(file: &str, r: &fields::Row) -> bool {
    r.path.as_ref().map_or(true, |p| {
        file.matches(&format!("\"{p}\"")).count() >= 2 && matches!(state(&r.class), Some(("stock-wrong" | "acknowledged", _)))
    })
}

/// The audited rows whose text says "read for every value" (TVI-WO-1206): exempt from `check_read_sets`, by name, so a row
/// cannot join or leave them silently.
const READ_FOR_EVERY: [&str; 3] = [
    "Tviburi.GuardedSTM32F7_I2C I2C_TXDR.TXDATA",
    "Tviburi.GuardedSTM32H7_SPI SPI_TXDR.TXDR",
    "Tviburi.GuardedSTM32_GPIOPort GPIOx_OSPEEDR.OSPEEDR[15:0]",
];
/// The audited rows whose text names no read set (pre-1206 A-rows, the flash guard's, the inherited-unaudited): not judged by
/// `check_read_sets`, since there is nothing to judge against, and held to this count, so deleting a row's "read for" fails.
/// 231 at S6a; 235 with TVI-WO-1309 S8's four reclassed to stock-wrong (ruled 2026-12-20T18:46Z item 4): F12.3's I2C_TIMINGR
/// SCLDEL and SDADEL, F12.5's DMA_SxCR.EN and DMA_SxNDTR.NDT, none of which TVI-WO-1206 read as an audited row.
const NO_READ_FOR: usize = 235;

/// What an audited row's text says TVI-WO-1206 read it for: `None` when it names no set, `Some(None)` for "every value".
fn read_for(text: &str) -> Option<Option<Vec<u32>>> {
    for (i, _) in text.match_indices("read for ") {
        let rest = &text[i + "read for ".len()..];
        if rest.starts_with("every value") {
            return Some(None);
        }
        let list: String = rest.chars().take_while(|c| c.is_ascii_hexdigit() || *c == 'x' || *c == ',').collect();
        let vals: Vec<Option<u32>> = list.split(',').filter(|v| !v.is_empty())
            .map(|v| v.strip_prefix("0x").and_then(|h| u32::from_str_radix(h, 16).ok())).collect();
        if !vals.is_empty() && vals.iter().all(Option::is_some) {
            return Some(Some(vals.into_iter().flatten().collect()));
        }
    }
    None
}

/// TVI-WO-1309 S6a (ruled 2026-12-02T11:57Z, Q4): no audited row (`stock-wrong`, `acknowledged`, `inherited-unaudited`)
/// allows a value its read set lacks, unless it names the rules that compute it (group A). A read value that does not fit
/// its field is refused too: the set is in the field's terms, not the register's. Every offending row is named.
fn check_read_sets(rows: &[Row]) -> Result<(), String> {
    let (mut wrong, every, none) = read_sets(rows);
    let pinned: Vec<String> = READ_FOR_EVERY.iter().map(|s| s.to_string()).collect();
    if every != pinned {
        wrong.push(format!("the rows read for every value are {every:?}, not {pinned:?}"));
    }
    if none != NO_READ_FOR {
        wrong.push(format!("{none} audited rows name no read set, not {NO_READ_FOR}"));
    }
    if wrong.is_empty() {
        return Ok(());
    }
    Err(format!("{} audited rows allow more than TVI-WO-1206 read them for (narrow each to its read set, or name the rules that compute it; TVI-WO-1309 S6a): {}", wrong.len(), wrong.join("; ")))
}

/// The audited rows that allow more than their read set (or were read for a value wider than the field), the rows read for
/// every value (sorted), and how many name no read set.
fn read_sets(rows: &[Row]) -> (Vec<String>, Vec<String>, usize) {
    let text = |r: &Row, k: &str| match r.get(k) {
        Some(Value::Str(t)) => t.clone(),
        _ => String::new(),
    };
    let (mut wrong, mut every, mut none) = (Vec::new(), Vec::new(), 0usize);
    for r in rows {
        if text(r, "row") != "field" || !["stock-wrong", "acknowledged", "inherited-unaudited"].contains(&text(r, "state").as_str()) {
            continue;
        }
        let name = format!("{} {}.{}", text(r, "peripheral"), text(r, "register"), text(r, "field"));
        let bits = text(r, "bits");
        let (msb, lsb) = bits.split_once(':').map_or((bits.clone(), bits.clone()), |(a, b)| (a.into(), b.into()));
        let width = msb.parse::<u32>().unwrap_or(0) - lsb.parse::<u32>().unwrap_or(0) + 1;
        let max = if width >= 32 { u32::MAX } else { (1u32 << width) - 1 };
        let allowed: Option<Vec<u32>> = match r.get("allowed") {
            Some(Value::Array(v)) => Some(v.iter().filter_map(|x| if let Value::Number(n) = x { n.parse().ok() } else { None }).collect()),
            _ => None,
        };
        match read_for(&(text(r, "behaves_as") + " " + &text(r, "detail"))) {
            None => none += 1,
            Some(None) => every.push(name),
            Some(Some(read)) => {
                let computed = r.contains_key("computed");
                if let Some(v) = read.iter().find(|&&v| v > max) {
                    wrong.push(format!("{name}: read for {v:#x}, which does not fit bits {bits}"));
                } else if let (false, Some(v)) = (computed, allowed.as_ref().and_then(|a| a.iter().find(|v| !read.contains(v)))) {
                    wrong.push(format!("{name}: allows {v:#x}, which it was not read for"));
                } else if !computed && allowed.is_none() && (width > 16 || (0..=max).any(|v| !read.contains(&v))) {
                    wrong.push(format!("{name}: allows any value, wider than it was read for"));
                }
            }
        }
    }
    every.sort();
    (wrong, every, none)
}

/// Is this canned stock instance one a class row restates onto its guard (a Python stub the chain declares only as canned,
/// such as `pwr`; TVI-WO-1308 Q19)? Its ledger row is then a guarded `model` row, never the stub's `canned` row (TVI-WO-2100
/// Q26, granted 2026-11-26T19:45Z): a ledger that says `pwr` is still the stub would misstate what the release runs.
fn restated_stub(chain: &stock::Chain, pins: &Pins, c: &(String, String, String, String)) -> bool {
    pins.classes.iter().any(|(ty, g)| *ty == c.2 && pins.instances.get(g).is_some_and(|n| n.contains(&c.0)))
        && !chain.declared.iter().any(|d| d.1 == c.0)
}

/// The acknowledgements (TVI-WO-1316 F17): one row per A-number, keyed by its home as a ledger row's `reason` names it
/// (`acknowledgement()`), moved from the three work-order homes, which stay as records and are not read. It is under
/// `model/`, so a source.
const ACKNOWLEDGED: &str = "model/acknowledged.tsv";

/// The A-numbers each home defines, from ACKNOWLEDGED: `#` lines and its column line skipped; a row of other than four
/// fields, a malformed A-number or a repeated one is refused.
fn acknowledged(text: &str) -> Result<BTreeMap<String, BTreeSet<String>>, String> {
    let mut homes: BTreeMap<String, BTreeSet<String>> = BTreeMap::new();
    for (i, l) in text.lines().enumerate().filter(|(_, l)| !l.starts_with('#') && !l.starts_with("home\t")) {
        let f: Vec<&str> = l.split('\t').collect();
        let good = f.len() == 4 && f.iter().all(|x| !x.is_empty())
            && f[1].strip_prefix('A').is_some_and(|d| !d.is_empty() && d.bytes().all(|b| b.is_ascii_digit()));
        if !good || !homes.entry(f[0].into()).or_default().insert(f[1].into()) {
            return Err(format!("{ACKNOWLEDGED}:{}: not a home, a new A-number and its origin and text", i + 1));
        }
    }
    Ok(homes)
}

/// The pinned tools image's digest, from tests/spike.sh's one `IMAGE=<name>@sha256:<hex>` line (TVI-WO-1316 R2, Q7
/// ruled 2026-12-25T14:30Z): the release reads that line only, so the rest of the file is not a source.
fn image(repo: &Path) -> Result<String, String> {
    let spike = "tests/spike.sh";
    let text = fs::read_to_string(repo.join(spike)).map_err(|e| format!("{spike}: {e}"))?;
    let pins: Vec<&str> = text.lines().filter_map(|l| l.strip_prefix("IMAGE=")).collect();
    let digest = |v: &str| v.rsplit_once("@sha256:").map(|(_, h)| h.to_string()).filter(|h| h.len() == 64 && h.bytes().all(|b| b.is_ascii_hexdigit()));
    match pins.as_slice() {
        [v] => digest(v).map(|h| format!("sha256:{h}")).ok_or(format!("{spike}: its IMAGE= line names no sha256 digest")),
        _ => Err(format!("{spike}: {} IMAGE= lines, not one", pins.len())),
    }
}

/// Every row's acknowledgement (`reason`, as `acknowledgement()` resolved it) names a row its home defines: a citation
/// with no row would build, and be false (TVI-WO-1206 (A)).
fn check_acknowledged(rows: &[Row], homes: &BTreeMap<String, BTreeSet<String>>) -> Result<(), String> {
    for r in rows {
        let str_of = |k: &str| match r.get(k) {
            Some(Value::Str(v)) => Some(v.as_str()),
            _ => None,
        };
        let Some(reason) = str_of("reason") else { continue };
        let (home, a) = reason.rsplit_once(' ').unwrap_or((reason, ""));
        let known = homes.get(home).is_some_and(|d| d.contains(a));
        if !known {
            return Err(format!("{} {}.{}: its acknowledgement {reason} names no row of {home}", str_of("peripheral").unwrap_or_default(),
                str_of("register").unwrap_or_default(), str_of("field").unwrap_or_default()));
        }
    }
    Ok(())
}

fn stock_rows(chain: &stock::Chain, pins: &Pins) -> Vec<Row> {
    // A stock file is named with its pinned sha256 (RUL-16: the rows are keyed by the pinned files' hashes).
    let pinned = |f: &str| format!("{f} sha256:{}", pins.stock.iter().find(|p| p.path == f).map_or("", |p| p.sha256.as_str()));
    let mut models: BTreeMap<&str, (Vec<&str>, Vec<&str>)> = BTreeMap::new();
    let stubs = chain.canned.iter().filter(|c| restated_stub(chain, pins, c)).map(|c| (&c.2, &c.0, &c.1));
    for (ty, inst, file) in chain.declared.iter().map(|d| (&d.0, &d.1, &d.2)).chain(stubs) {
        let e = models.entry(ty).or_default();
        e.0.push(inst);
        e.1.push(file.as_str());
    }
    let list = |mut v: Vec<String>| {
        v.sort();
        v.dedup();
        Value::Array(v.iter().map(|x| s(x)).collect())
    };
    let mut rows = Vec::new();
    for (ty, (insts, files)) in models {
        // A type whose class row names some of its instances is split (ruled 2026-11-24T19:57Z, TVI-WO-1305): one row,
        // `field` "guarded", for the instances the guard restates, with `guarded_by`; one, `field` "unguarded", for the
        // rest, without it. Each row is true read alone. Any other type keeps one row, `field` "".
        let guard = pins.classes.iter().find(|c| c.0 == ty).map(|c| c.1.as_str());
        let named = guard.and_then(|g| pins.instances.get(g));
        let (guarded, rest): (Vec<&str>, Vec<&str>) =
            insts.iter().copied().partition(|i| named.is_some_and(|n| n.iter().any(|x| x == i)));
        let groups = if guarded.is_empty() || rest.is_empty() {
            vec![("", insts.clone(), if rest.is_empty() { guard } else { None })]
        } else {
            vec![("guarded", guarded, guard), ("unguarded", rest, None)]
        };
        for (field, group, by) in groups {
            let mut m = Row::new();
            m.insert("row".into(), s("model"));
            m.insert("peripheral".into(), s(ty));
            m.insert("register".into(), s(""));
            m.insert("field".into(), s(field));
            m.insert("state".into(), s("inherited-unaudited"));
            m.insert("instances".into(), list(group.into_iter().map(String::from).collect()));
            m.insert("files".into(), list(files.iter().map(|f| pinned(f)).collect()));
            if let Some(g) = by {
                m.insert("guarded_by".into(), s(g));
            }
            rows.push(m);
        }
    }
    for (name, range, file) in &chain.tags {
        let mut m = Row::new();
        m.insert("row".into(), s("tag"));
        m.insert("peripheral".into(), s("Tag"));
        m.insert("register".into(), s(name));
        m.insert("field".into(), s(""));
        m.insert("state".into(), s("tag"));
        m.insert("range".into(), s(range));
        m.insert("file".into(), s(&pinned(file)));
        m.insert("behaves_as".into(), s("reads 0; a write is discarded (a stock Renode tag; TVI-WO-0100, architecture §2.0a)"));
        rows.push(m);
    }
    for (inst, file, ty, what) in chain.canned.iter().filter(|c| !restated_stub(chain, pins, c)) {
        let mut m = Row::new();
        m.insert("row".into(), s("canned"));
        m.insert("peripheral".into(), s(ty));
        m.insert("register".into(), s(inst));
        m.insert("field".into(), s(""));
        m.insert("state".into(), s("canned"));
        m.insert("file".into(), s(&pinned(file)));
        m.insert("behaves_as".into(), s(what));
        rows.push(m);
    }
    rows
}

/// What a class row's guard takes over (TVI-WO-1203 (1)):
/// - `restate`, from its fourth column: each a stock instance the pinned chain declares with the row's stock type (a name it
///   does not declare so refuses, as a typo would), in the chain's order, with its file. The consumer cancels the stock entry
///   and restates it onto the guard (RUL-09 (b)).
/// - `retype`, from its fifth column: each the consumer's own instance, which the chain must not declare at all, in the row's
///   order. The consumer declares it and changes its type (RUL-09 (b)'s other case); `tests/spike.sh manifest` checks each
///   against the consumer's committed platform and the replay that re-types it.
fn restated<'a>(declared: &'a [(String, String, String)], stock_ty: &str, names: &[String], consumer: &'a [String]) -> Result<(Vec<(&'a str, &'a str)>, Vec<&'a str>), String> {
    for n in names {
        if !declared.iter().any(|d| &d.1 == n && d.0 == stock_ty) {
            return Err(format!("the class row for {stock_ty} names {n}, which the pinned stock chain does not declare as {stock_ty}"));
        }
    }
    for n in consumer {
        if let Some(d) = declared.iter().find(|d| &d.1 == n) {
            return Err(format!("the class row for {stock_ty} names {n} as the consumer's, which the pinned stock chain declares as {}", d.0));
        }
    }
    let restates = declared.iter().filter(|d| d.0 == stock_ty && names.contains(&d.1)).map(|d| (d.1.as_str(), d.2.as_str())).collect();
    Ok((restates, consumer.iter().map(String::as_str).collect()))
}

/// The chain's declarations as one class row sees them (TVI-WO-1308 Q19, granted 2026-11-26T11:06Z): a stock instance the chain
/// declares only as canned (a `Python.PythonPeripheral` stub, such as `pwr`) counts as declared with its type for a row of that
/// type that names it in its stock column, and for that row only. Every other row, and the ledger's canned rows, see the chain as
/// it is: `fmc`, named by no row, stays canned.
fn declared_for(chain: &stock::Chain, stock_ty: &str, names: &[String]) -> Vec<(String, String, String)> {
    let mut out = chain.declared.clone();
    out.extend(chain.canned.iter().filter(|c| c.2 == stock_ty && names.contains(&c.0) && !chain.declared.iter().any(|d| d.1 == c.0))
        .map(|c| (c.2.clone(), c.0.clone(), c.1.clone())));
    out
}

/// Every (guard type, instance) that a committed restatement runs guarded (TVI-WO-1203 (1)): the files
/// `model/stm32h7-*-restate.repl`, which every replay loads (tests/1301/replay-1301.sh; `tests/spike.sh manifest` checks
/// that it loads each). An entry is a top-level line `<var>: Tviburi.<Type> @ …`, named by its `as "<name>"`, on that line or on
/// the `}` line that closes it, else by `<var>`, which must be a bare identifier. Each line is read with its `//` comment
/// removed, so neither a commented-out entry nor a commented `as "…"` counts; a file holding a block comment (`/*`) refuses,
/// because it cannot be read line by line; and a later top-level `<var>: @none` cancels that entry (adversarial pass, 2a).
/// The restate files are also regenerated from their generators and compared, byte for byte, by `tests/spike.sh manifest`.
fn declared_guarded(files: &[Source]) -> Result<BTreeSet<(String, String)>, String> {
    let mut out = BTreeSet::new();
    for f in files.iter().filter(|f| f.path.starts_with("model/stm32h7-") && f.path.ends_with("-restate.repl")) {
        let text = overlay::text(f)?;
        if text.contains("/*") {
            return Err(format!("{}: a block comment: a restatement is read line by line, and this one cannot be", f.path));
        }
        let lines: Vec<&str> = text.lines().map(|l| l.split("//").next().unwrap_or("").trim_end()).collect();
        let mut entries: Vec<(String, String, String)> = Vec::new();
        for (i, l) in lines.iter().enumerate() {
            if l.starts_with(char::is_whitespace) {
                continue;
            }
            if let Some(var) = l.strip_suffix(": @none") {
                entries.retain(|e| e.0 != var);
                continue;
            }
            let Some((var, rest)) = l.split_once(": ") else { continue };
            let Some(ty) = rest.strip_suffix(" @ {").or_else(|| rest.split_once(" @ ").map(|x| x.0)) else { continue };
            if !ty.starts_with("Tviburi.") || var.is_empty() || !var.bytes().all(|b| b.is_ascii_alphanumeric() || b == b'_') {
                continue;
            }
            let quoted = |t: &str| t.split_once(" as \"").and_then(|x| x.1.split_once('"')).map(|x| x.0.to_string());
            let mut name = quoted(l);
            for m in &lines[i + 1..] {
                if name.is_some() || !(m.starts_with(char::is_whitespace) || m.starts_with('}')) {
                    break;
                }
                if m.trim_start().starts_with('}') {
                    name = quoted(m);
                }
            }
            entries.push((var.to_string(), ty.to_string(), name.unwrap_or_else(|| var.to_string())));
        }
        out.extend(entries.into_iter().map(|(_, ty, name)| (ty, name)));
    }
    Ok(out)
}

/// The replay's lines that run: every line but a `#` comment.
fn replay_code(replay: &str) -> Vec<&str> {
    replay.lines().filter(|l| !l.trim_start().starts_with('#')).collect()
}

/// Does the committed replay load this restatement (TVI-WO-1203 (1))? An uncommented `cat /repo/model/<file>` either
/// unconditionally, or under the nearest `if [ -f /repo/model/… ]` of the eight lines before it, naming that same file.
fn loaded_by_replay(replay: &str, file: &str) -> bool {
    let code = replay_code(replay);
    let cat = format!("cat /repo/model/{file}");
    let test = format!("if [ -f /repo/model/{file} ]");
    code.iter().enumerate().any(|(i, l)| {
        let whole = l.match_indices(&cat).any(|(j, _)| !l[j + cat.len()..].starts_with(|c: char| c.is_ascii_alphanumeric() || "._-".contains(c)));
        whole && code[i.saturating_sub(8)..i].iter().rev().find(|t| t.contains("if [ -f /repo/model/")).map_or(true, |t| t.contains(&test))
    })
}

/// The replay's re-typing rules: `sed -i 's/^\(<name pattern>\): <stock type, `.` escaped> @ {/\1: <guard> @ {/'`, as
/// (name pattern, stock type, guard type). Any other substitution is not a re-typing rule.
fn retype_rules(replay: &str) -> Vec<(String, String, String)> {
    let mut out = Vec::new();
    for l in replay_code(replay) {
        let Some(at) = l.find("sed -i 's/^\\(") else { continue };
        let rest = &l[at + "sed -i 's/^\\(".len()..];
        let Some((pat, rest)) = rest.split_once("\\): ") else { continue };
        let Some((stock, rest)) = rest.split_once(" @ {/\\1: ") else { continue };
        let Some((guard, _)) = rest.split_once(" @ {/'") else { continue };
        out.push((pat.to_string(), stock.replace("\\.", "."), guard.to_string()));
    }
    out
}

/// Does a re-typing rule's name pattern match this name, whole and case-sensitively? The patterns the replay uses are
/// literal characters and `[0-9]*`; any other construct matches nothing, so an unread pattern never qualifies a name.
fn name_matches(pat: &str, name: &str) -> bool {
    let (p, n) = (pat.as_bytes(), name.as_bytes());
    let (mut i, mut j) = (0, 0);
    while i < p.len() {
        if p[i..].starts_with(b"[0-9]*") {
            while j < n.len() && n[j].is_ascii_digit() {
                j += 1;
            }
            i += 6;
        } else if p[i].is_ascii_alphanumeric() || p[i] == b'_' {
            if j >= n.len() || n[j] != p[i] {
                return false;
            }
            i += 1;
            j += 1;
        } else {
            return false;
        }
    }
    j == n.len()
}

/// Does a committed replay run this consumer instance under the guard (TVI-WO-1203 (1), R1)? The consumer's committed
/// platform declares it, `<name>: <stock type> @ {` at the top level, and one of the replay's re-typing rules turns that
/// line into `<name>: <guard> @ {`. Names compare case-sensitively.
fn consumer_run_guarded(platform: &str, replay: &str, stock_ty: &str, guard: &str, name: &str) -> bool {
    let decl = format!("{name}: {stock_ty} @ {{");
    platform.lines().any(|l| l.trim_end() == decl)
        && retype_rules(replay).iter().any(|(pat, st, g)| st == stock_ty && g == guard && name_matches(pat, name))
}

/// Every instance a model row with `guarded_by` lists is one the manifest restates for that stock type (ruled
/// 2026-11-24T19:57Z): a row that would name an unguarded instance as guarded refuses the release, by name.
fn check_guarded(rows: &[Row], restates: &[(String, String)]) -> Result<(), String> {
    for r in rows {
        let str_of = |k: &str| match r.get(k) {
            Some(Value::Str(v)) => Some(v.as_str()),
            _ => None,
        };
        if str_of("row") != Some("model") || r.get("guarded_by").is_none() {
            continue;
        }
        let ty = str_of("peripheral").unwrap_or_default();
        let Some(Value::Array(insts)) = r.get("instances") else { return Err(format!("the model row for {ty} has no instances")) };
        for i in insts {
            let Value::Str(i) = i else { return Err(format!("the model row for {ty} lists a non-string instance")) };
            if !restates.iter().any(|(t, x)| t == ty && x == i) {
                return Err(format!("the model row for {ty} lists {i} as guarded, which the manifest does not restate"));
            }
        }
    }
    Ok(())
}

fn is_date(d: &str) -> bool {
    d.len() == 10 && d.bytes().enumerate().all(|(i, c)| if i == 4 || i == 7 { c == b'-' } else { c.is_ascii_digit() })
}

/// The rulings (TVI-WO-1314 (R-e); the format is the file's header): row, date, wo, ruling, disposition, the disposition one
/// of DISPOSITIONS.
fn rulings<'a>(src: &'a Source) -> Result<Vec<Vec<&'a str>>, String> {
    let rows = tsv(&src.path, overlay::text(src)?, 5, 5)?;
    for f in &rows {
        if !is_date(f[1]) {
            return Err(format!("{}: {}: its date {} is not YYYY-MM-DD", src.path, f[0], f[1]));
        }
        if !DISPOSITIONS.contains(&f[4]) {
            return Err(format!("{}: {}: disposition {} is not one of {}", src.path, f[0], f[4], DISPOSITIONS.join(", ")));
        }
    }
    Ok(rows)
}

/// The bench rows (RUL-18; Q5, ruled 2026-12-02T11:57Z; the format is the file's header). A `refutes` stops the release:
/// the rule's kind or acknowledgement needs a ruling first (TVI-WO-1309 S7). `refuted, ruled` passes with exactly one
/// RULINGS row whose id is the bench row's id, as a whole field (TVI-WO-1314 (R-e)); a ruling for any other row stops it.
fn bench_rows(src: &Source, ruled: &[Vec<&str>], pins: &Pins) -> Result<Vec<Row>, String> {
    let mut rows = Vec::new();
    let bench = tsv(&src.path, overlay::text(src)?, 13, 13)?;
    for r in ruled {
        if !bench.iter().any(|f| f[1] == r[0] && f[12] == "refuted, ruled") {
            return Err(format!("{RULINGS}: {}: a ruling for a row that is not `refuted, ruled` in {}", r[0], src.path));
        }
    }
    for f in bench {
        if !pins.classes.iter().any(|c| c.1 == f[0]) {
            return Err(format!("{}: {} is not a guard of the class map", src.path, f[0]));
        }
        let (board, date, sha, read_back) = (f[8], f[9], f[10], f[11]);
        let run = is_date;
        let n = ruled.iter().filter(|r| r[0] == f[1]).count();
        let ok = match f[12] {
            "unrun" => [board, date, sha, read_back] == ["-"; 4],
            "refuted, ruled" if n != 1 => return Err(format!("{}: {}: refuted, ruled with {n} rulings in {RULINGS}, not one", src.path, f[1])),
            "refuted, ruled" | "confirms" => board != "-" && read_back != "-" && run(date) && sha.len() == 64 && sha.bytes().all(|c| matches!(c, b'0'..=b'9' | b'a'..=b'f')),
            "refutes" => return Err(format!("{}: {}: refuted on silicon: its rule needs a ruling before a release (RUL-18)", src.path, f[1])),
            _ => false,
        };
        if !ok {
            return Err(format!("{}: {}: not a result (board, date YYYY-MM-DD, firmware sha256, read-back, confirms or refuted, ruled; or - - - - unrun)", src.path, f[1]));
        }
        let mut m = Row::new();
        m.insert("row".into(), s("bench"));
        m.insert("peripheral".into(), s(f[0]));
        m.insert("register".into(), s("bench"));
        let keys = ["field", "rule", "bit", "procedure", "confirms", "refutes", "citation", "board", "date", "firmware_sha256", "read_back", "verdict"];
        for (k, v) in keys.iter().zip(&f[1..]) {
            m.insert((*k).into(), s(v));
        }
        rows.push(m);
    }
    Ok(rows)
}

/// A guard's `PredictedFaults` table (TVI-WO-1309 S7; Q5): every rule it refuses as `predicted-fault` (see `Records`).
fn predicted_faults(path: &str, t: &str) -> Result<Vec<String>, String> {
    const DECL: &str = "private static readonly string[] PredictedFaults = {";
    let at: Vec<usize> = t.match_indices(DECL).map(|(i, _)| i).collect();
    let [at] = at.as_slice() else { return Err(format!("{path}: declares `{DECL} ... }};` {} times, not once", at.len())) };
    // A misspelt entry needs no check of its own: it has no bench row, so the release refuses it as unbenched.
    let body = t[at + DECL.len()..].split("};").next().unwrap_or_default();
    let mut out: Vec<String> = Vec::new();
    for x in body.split(',').map(str::trim).filter(|x| !x.is_empty()) {
        let rule = x.strip_prefix('"').and_then(|r| r.strip_suffix('"')).filter(|r| r.starts_with("TVI-") && !r.contains('"'));
        let Some(rule) = rule else { return Err(format!("{path}: PredictedFaults holds {x}, not a rule name in quotes")) };
        out.push(rule.into());
    }
    Ok(out)
}

/// Every peripheral Tviburi class, with its public constructor's properties (TVI-WO-2100 Q23 (B); widened by its adversarial
/// pass): each guard of the class map, and every other class a model file declares whose base list names a type with
/// `Peripheral` in its name, a stock peripheral type (the class map's or the pinned chain's), or such a class of the overlay;
/// read from the files with their comments and literals masked. As (guard type, in the class map, parameters).
fn peripherals(models: &[&Source], pins: &Pins, chain: &stock::Chain) -> Result<Vec<(String, bool, Vec<props::Param>)>, String> {
    let (mut texts, mut declared, mut home) = (Vec::new(), Vec::new(), Vec::new());
    for (k, m) in models.iter().enumerate() {
        let t = props::mask(&m.path, overlay::text(m)?)?;
        for d in props::classes(&t) {
            declared.push(d);
            home.push(k);
        }
        texts.push(t);
    }
    let mapped: Vec<String> = pins.classes.iter().map(|c| c.1.strip_prefix("Tviburi.").unwrap_or(&c.1).to_string()).collect();
    let stock: Vec<String> = pins.classes.iter().map(|c| props::bare(&c.0)).chain(chain.declared.iter().map(|d| props::bare(&d.0))).collect();
    let names = props::peripheral_names(&declared, &mapped, &stock);
    let mut out = Vec::new();
    for name in &names {
        let at: Vec<usize> = declared.iter().zip(&home).filter(|(d, _)| &d.0 == name).map(|(_, k)| *k).collect();
        let [k] = at.as_slice() else {
            return Err(format!("Tviburi.{name}: declared {} times in model/, not once", at.len()));
        };
        out.push((format!("Tviburi.{name}"), mapped.contains(name), props::constructor(&models[*k].path, &texts[*k], name)?));
    }
    if let Some(g) = mapped.iter().find(|g| !names.contains(g)) {
        return Err(format!("Tviburi.{g}: the class map's guard has no declaration this release reads its constructor from"));
    }
    Ok(out)
}

fn build(repo: &Path, renode: &Path, out: &Path) -> Result<(String, String), String> {
    let pins = pins(repo)?;
    // TVI-WO-2100 Q25: a release is built only against the assemblies its `build` rows name, by sha256.
    for (asm, _, pin) in &pins.builds {
        let file = if asm == "renode" { "Renode.dll" } else { "Infrastructure.dll" };
        let got = sha256::hex(&fs::read(renode.join(file)).map_err(|e| format!("{file}: {e}"))?);
        if got != *pin {
            return Err(format!("{file} is sha256 {got}, not the pinned {pin} (pins.tsv `build {asm}`): a release is built only against the assemblies it names"));
        }
    }
    let model_files = overlay::regular_files(repo, "model")?;
    let models = overlay::models(&model_files)?;
    let template_path = format!("{TOOL}/{TEMPLATE}");
    let template = Source { path: template_path.clone(), bytes: fs::read(repo.join(&template_path)).map_err(|e| format!("{template_path}: {e}"))? };
    overlay::check_template(&template)?;
    let body = overlay::body(&models)?;
    let chain = stock::read(renode, &pins.stock)?;
    props::check(&peripherals(&models, &pins, &chain)?, &pins.props)?;

    // What the committed restatements run guarded, read before the model files become sources (TVI-WO-1203 (1)), and the
    // committed replay that loads them and the consumer's platform it re-types (R1); both are sources.
    let guarded = declared_guarded(&model_files)?;
    let replay = Source { path: REPLAY.into(), bytes: fs::read(repo.join(REPLAY)).map_err(|e| format!("{REPLAY}: {e}"))? };
    let mut caps: Vec<String> = Vec::new();
    for e in fs::read_dir(repo.join(FIXTURE)).map_err(|e| format!("{FIXTURE}: {e}"))? {
        caps.push(e.map_err(|e| format!("{FIXTURE}: {e}"))?.file_name().into_string().map_err(|n| format!("{FIXTURE}/{n:?}: not UTF-8"))?);
    }
    let [cap] = caps.as_slice() else { return Err(format!("{FIXTURE}: holds {} captures, not one", caps.len())) };
    let fixture_path = format!("{FIXTURE}/{cap}/tool/platform-booted.repl");
    let fixture = Source { bytes: fs::read(repo.join(&fixture_path)).map_err(|e| format!("{fixture_path}: {e}"))?, path: fixture_path };
    for f in model_files.iter().filter(|f| f.path.starts_with("model/stm32h7-") && f.path.ends_with("-restate.repl")) {
        let name = f.path.trim_start_matches("model/");
        if !loaded_by_replay(overlay::text(&replay)?, name) {
            return Err(format!("{}: no committed replay loads it ({REPLAY} has no `cat /repo/model/{name}` under a test of that file)", f.path));
        }
    }
    // The class map: each guard declared in exactly one model file, with a table the ledger can read.
    let (mut rows, mut faults) = (Vec::new(), Vec::new());
    for (_, guard) in &pins.classes {
        let class = guard.strip_prefix("Tviburi.").ok_or(format!("{guard}: a guard type outside the Tviburi namespace"))?;
        let decl = |t: &str| t.contains(&format!("class {class} ")) || t.contains(&format!("class {class}:"));
        let homes: Vec<&&Source> = models.iter().filter(|m| overlay::text(m).is_ok_and(decl)).collect();
        let [home] = homes.as_slice() else { return Err(format!("{guard}: declared in {} model files, not one", homes.len())) };
        let t = overlay::text(home)?;
        if !t.contains("namespace Antmicro.Renode.Peripherals.Tviburi\n") || !fields::has_table(t) {
            return Err(format!("{}: {guard} is not in namespace Antmicro.Renode.Peripherals.Tviburi with a Fields table this release reads", home.path));
        }
        let table = fields::read(&home.path, t)?;
        faults.push((guard.clone(), predicted_faults(&home.path, t)?));
        for r in &table {
            for rule in r.computed.iter().flat_map(|c| c.split(", ")) {
                let named = if rule.starts_with("TVI-") {
                    t.contains(&format!("\"{rule}\""))
                } else {
                    pins.classes.iter().any(|(_, g)| g.strip_prefix("Tviburi.") == Some(rule))
                };
                if !named {
                    return Err(format!("{}: {}.{} is computed by {rule:?}, neither a rule of this file nor a guard of the class map", home.path, r.register, r.name));
                }
            }
            if let Some(p) = r.path.as_ref().filter(|_| !path_named(t, r)) {
                return Err(format!("{}: {}.{}'s path {p:?} is not a rule of this file on an audited row", home.path, r.register, r.name));
            }
        }
        rows.extend(field_rows(guard, &home.path, &table)?);
    }
    rows.extend(stock_rows(&chain, &pins));
    let bench = model_files.iter().find(|f| f.path == BENCH).ok_or(format!("{BENCH}: missing"))?;
    let ruled = model_files.iter().find(|f| f.path == RULINGS).ok_or(format!("{RULINGS}: missing"))?;
    rows.extend(bench_rows(bench, &rulings(ruled)?, &pins)?);
    // RUL-18 (Q5): each declared predicted-fault rule has a bench row for its guard; a row needs no result, and a row's rule
    // need not be declared (a row may test an unmodeled or acknowledged rule).
    let benched = |g: &String, r: &String| rows.iter().any(|x| x.get("row") == Some(&s("bench")) && x.get("peripheral") == Some(&s(g)) && x.get("rule") == Some(&s(r)));
    let unbenched: Vec<String> = faults.iter().flat_map(|(g, rs)| rs.iter().filter(|r| !benched(g, r)).map(move |r| format!("{g} {r}"))).collect();
    if !unbenched.is_empty() {
        return Err(format!("predicted-fault rules with no row in {BENCH} (RUL-18): {}", unbenched.join(", ")));
    }

    // Every source the release read, so that one release hash names one overlay and one ledger.
    let mut sources: Vec<Source> = model_files;
    for name in ["Cargo.lock", "Cargo.toml", TEMPLATE, "pins.tsv"] {
        let path = format!("{TOOL}/{name}");
        sources.push(Source { bytes: fs::read(repo.join(&path)).map_err(|e| format!("{path}: {e}"))?, path });
    }
    sources.extend(overlay::regular_files(repo, &format!("{TOOL}/src"))?);
    for read in [&replay, &fixture] {
        sources.push(Source { path: read.path.clone(), bytes: read.bytes.clone() });
    }
    let json_rs = "tools/tviburi-check/src/json.rs";
    sources.push(Source { path: json_rs.into(), bytes: fs::read(repo.join(json_rs)).map_err(|e| format!("{json_rs}: {e}"))? });
    let ack = sources.iter().find(|f| f.path == ACKNOWLEDGED).ok_or(format!("no {ACKNOWLEDGED}"))?;
    check_acknowledged(&rows, &acknowledged(&String::from_utf8_lossy(&ack.bytes))?)?;
    let image = image(repo)?;

    let mut m = format!("{MANIFEST_FORMAT}\n");
    m += "sources every file the release reads is a source line, its generator included, so that one release hash names one overlay and one ledger (northstar invariant 3); the one exception is tests/spike.sh, of which the release reads only the IMAGE= line, named by the image line instead\n";
    m += &format!("image {image} tests/spike.sh IMAGE\n");
    m += "properties each property line is one public constructor parameter of a guard, in pins.tsv's order, which the consumer's platform declares by that name on the guard's entry: required, without it the guard refuses or the platform does not load; optional, its meaning says what absence does (Renode supplies the first parameter, machine, itself); a stock entry's property that no line names for the guard is not the guard's, and the restated entry drops it (the canned pwr's size, initable and script)\n";
    m += "builds the consumer's Renode must be this build: `renode` is Renode.dll and `infrastructure` Infrastructure.dll, under the Renode root; check each file's sha256, because the strings alone cannot name a rebuilt assembly\n";
    m += &format!("restatements the `file` lines after the template are the platform restatements (RUL-09 (b)), shipped in the tarball, in the order a platform loads them: the core, {}, always and first; then any subset of the units, {}, each after the core. No file names a variable another file declares, except a core file's, so a subset is fewer files, never an edited one: a unit left out leaves its stock instances on the core's registrations and routes, and its guards' rules off, except TIM1's and TIM8's outputs into the ports, which only the timer unit routes (a platform without it routes its own). A platform's own cancel of a stock instance goes after the core\n", CORE.join(", "), UNITS.join(", "));
    for (asm, b, sha) in &pins.builds {
        m += &format!("build {asm} {b} {sha}\n");
    }
    for p in &pins.stock {
        m += &format!("stock {} {}\n", p.sha256, p.path);
    }
    for (stock_ty, guard) in &pins.classes {
        m += &format!("class {stock_ty} {guard}\n");
        let names = pins.instances.get(guard).ok_or(format!("the class row for {guard} names no instances"))?;
        let consumer = pins.consumer.get(guard).ok_or(format!("the class row for {guard} names no instances"))?;
        let declared = declared_for(&chain, stock_ty, names);
        let (restates, retypes) = restated(&declared, stock_ty, names, consumer)?;
        for (inst, file) in restates {
            // TVI-WO-1203 (1): restated onto a guard only where a committed restatement runs it under that guard.
            if !guarded.contains(&(guard.clone(), inst.to_string())) {
                return Err(format!("the class row for {guard} restates {inst}, which no committed restatement (model/stm32h7-*-restate.repl) runs under {guard}"));
            }
            m += &format!("restate {stock_ty} {inst} {file}\n");
        }
        for inst in retypes {
            // R1: retyped onto a guard only where a committed replay runs it so: the consumer's committed platform declares it,
            // and the replay re-types it.
            if !consumer_run_guarded(overlay::text(&fixture)?, overlay::text(&replay)?, stock_ty, guard, inst) {
                return Err(format!("the class row for {guard} retypes {inst}, which no committed replay runs under {guard} ({} does not declare `{inst}: {stock_ty} @ {{`, or {REPLAY} does not re-type it)", fixture.path));
            }
            m += &format!("retype {stock_ty} {inst}\n");
        }
    }
    for p in &pins.props {
        m += &format!("property {} {} {} {}\n", p.guard, p.name, if p.required { "required" } else { "optional" }, p.meaning);
    }
    for src in &sources {
        m += &format!("source {} {}\n", sha256::hex(&src.bytes), src.path);
    }
    m += &format!("file {} {TEMPLATE}\n", sha256::hex(&template.bytes));
    // The restatements, shipped, in their load order (TVI-WO-1300d Q4); the committed set must be exactly CORE and UNITS.
    let names: Vec<String> = CORE.iter().chain(UNITS.iter()).map(|n| format!("stm32h7-{n}-restate.repl")).collect();
    let committed: Vec<&str> = sources.iter().filter_map(|f| f.path.strip_prefix("model/"))
        .filter(|n| n.starts_with("stm32h7-") && n.ends_with("-restate.repl")).collect();
    if committed.len() != names.len() || !names.iter().all(|n| committed.contains(&n.as_str())) {
        return Err(format!("the committed restatements are {committed:?}, not exactly the release's core and units {names:?}"));
    }
    let mut restate_files: Vec<(String, Vec<u8>)> = Vec::new();
    for n in &names {
        let f = sources.iter().find(|f| f.path == format!("model/{n}")).ok_or(format!("model/{n}: missing"))?;
        m += &format!("file {} {n}\n", sha256::hex(&f.bytes));
        restate_files.push((n.clone(), f.bytes.clone()));
    }
    m += &format!("overlay {} {} {OVERLAY}\n", sha256::hex(body.as_bytes()), body.len());
    m += &format!("excluded {OVERLAY} the overlay's {} bytes above, then {TEMPLATE} with its placeholder replaced by this manifest's sha256\n", body.len());
    let restates: Vec<(String, String)> = m.lines().filter_map(|l| l.strip_prefix("restate ")).filter_map(|l| {
        let f: Vec<&str> = l.split(' ').collect();
        (f.len() == 3).then(|| (f[0].to_string(), f[1].to_string()))
    }).collect();
    check_guarded(&rows, &restates)?;
    check_read_sets(&rows)?;
    // The ledger's rows never name the release, so the manifest can bind them without naming itself.
    let rows_text = ledger::rows(rows)?;
    m += &format!("ledger-rows {} {LEDGER}\n", sha256::hex(rows_text.as_bytes()));
    m += &format!("excluded {LEDGER} its first line names this manifest's sha256; the lines after it are the ledger-rows above, and its own sha256 is reported beside the manifest's\n");
    let hash = sha256::hex(m.as_bytes());
    let shipped = body + &overlay::fill(overlay::text(&template)?, &hash);
    let ledger = ledger::schema_line(&hash)? + &rows_text;

    fs::create_dir(out).map_err(|e| format!("{}: {e} (the output directory must not exist)", out.display()))?;
    let mut files: Vec<(&str, &[u8])> =
        vec![(MANIFEST, m.as_bytes()), (OVERLAY, shipped.as_bytes()), (TEMPLATE, &template.bytes), (LEDGER, ledger.as_bytes())];
    files.extend(restate_files.iter().map(|(n, b)| (n.as_str(), b.as_slice())));
    for &(name, bytes) in &files {
        fs::write(out.join(name), bytes).map_err(|e| format!("{name}: {e}"))?;
    }
    fs::write(out.join(TARBALL), tar::archive(&files)).map_err(|e| format!("{TARBALL}: {e}"))?;
    Ok((hash, sha256::hex(ledger.as_bytes())))
}

/// A file the verifier reads, only if it is a regular file, never through a symlink: a FIFO named like one would block the read
/// (TVI-WO-1312 #113 review, 4).
fn read_regular(p: &Path) -> std::io::Result<Vec<u8>> {
    if fs::symlink_metadata(p)?.is_file() {
        fs::read(p)
    } else {
        Err(std::io::Error::new(std::io::ErrorKind::InvalidInput, "not a regular file"))
    }
}

/// The consumer's check, line by line: (ok, line) pairs.
/// TVI-WO-1312 F25 (ruled 2026-12-24T14:48Z Q5 (i)), the one verifier: DIR holds the tarball and its members and nothing else, each
/// member the MANIFEST's, and with a Renode root, the assemblies and stock files the MANIFEST's `build` and `stock` lines name.
fn verify(dir: &Path, pin: &str, renode: Option<&Path>) -> Vec<(bool, String)> {
    let mut out = Vec::new();
    let mut say = |ok: bool, line: String| out.push((ok, line));
    let read = |name: &str| read_regular(&dir.join(name));   // the directory's listing below names every member that is not regular
    let manifest = match read(MANIFEST) {
        Ok(m) => m,
        Err(e) => {
            say(false, format!("no {MANIFEST}: {e}"));
            return out;
        }
    };
    let got = sha256::hex(&manifest);
    if got != pin {
        say(false, format!("{MANIFEST} sha256 {got} is not the pinned {pin} (a stale or another release)"));
        return out;
    }
    say(true, format!("{MANIFEST} is the pinned release sha256:{pin}"));
    let Ok(manifest) = String::from_utf8(manifest) else {
        say(false, format!("{MANIFEST} is not UTF-8"));
        return out;
    };
    let (mut template, mut body, mut rows, mut listed, mut pinned) = (None, None, None, Vec::new(), Vec::new());
    for line in manifest.lines() {
        let f: Vec<&str> = line.split(' ').collect();
        match f.as_slice() {
            ["build", "renode", _, h] => pinned.push(("Renode.dll".to_string(), h.to_string())),
            ["build", "infrastructure", _, h] => pinned.push(("Infrastructure.dll".to_string(), h.to_string())),
            ["stock", h, path] => pinned.push((path.to_string(), h.to_string())),
            ["file", h, name] => match { listed.push(name.to_string()); read(name) } {
                Ok(b) if sha256::hex(&b) == *h => {
                    say(true, format!("{name} matches the manifest"));
                    if *name == TEMPLATE {
                        template = Some(b);
                    }
                }
                Ok(_) => say(false, format!("{name} does not match the manifest")),
                Err(e) => say(false, format!("{name}: {e}")),
            },
            ["overlay", h, len, name] if *name == OVERLAY => body = len.parse::<usize>().ok().map(|l| (h.to_string(), l)),
            ["ledger-rows", h, name] if *name == LEDGER => rows = Some(h.to_string()),
            _ => {}
        }
    }
    match (read(OVERLAY), template.and_then(|t| String::from_utf8(t).ok()), body) {
        (Err(e), _, _) => say(false, format!("{OVERLAY}: {e}")),
        (_, None, _) | (_, _, None) => say(false, format!("the manifest lists no readable {TEMPLATE} or no {OVERLAY} body")),
        (Ok(shipped), Some(t), Some((h, len))) => {
            let filled = overlay::fill(&t, pin);
            if shipped.len() == len + filled.len() && sha256::hex(&shipped[..len]) == h && shipped[len..] == *filled.as_bytes() {
                say(true, format!("{OVERLAY} is the manifest's body, then {TEMPLATE} filled with the pinned hash"));
            } else {
                say(false, format!("{OVERLAY} is not the manifest's body followed by {TEMPLATE} filled with the pinned hash"));
            }
        }
    }
    match read(LEDGER).map(String::from_utf8) {
        Ok(Ok(t)) => match (ledger::check(&t, pin), rows) {
            (Err(e), _) => say(false, format!("{LEDGER}: {e}")),
            (Ok(_), None) => say(false, format!("the manifest names no ledger-rows for {LEDGER}")),
            (Ok(n), Some(h)) if t.split_once('\n').is_some_and(|(_, r)| sha256::hex(r.as_bytes()) == h) => {
                say(true, format!("{LEDGER} reads strictly for this release and its {n} rows are the manifest's; sha256 {}", sha256::hex(t.as_bytes())))
            }
            (Ok(_), Some(_)) => say(false, format!("{LEDGER}'s rows are not the manifest's ledger-rows")),
        },
        _ => say(false, format!("{LEDGER}: missing or not UTF-8")),
    }
    // MANIFEST, Tviburi.cs, the template, LEDGER.jsonl, then every other `file` line's member, in the manifest's order (build's).
    let members: Vec<String> = [MANIFEST, OVERLAY, TEMPLATE, LEDGER].iter().map(|n| n.to_string())
        .chain(listed.iter().filter(|n| *n != TEMPLATE).cloned()).collect();
    match read(TARBALL) {
        Ok(tarball) => {
            let bytes: Vec<Vec<u8>> = members.iter().map(|n| read(n).unwrap_or_default()).collect();
            let files: Vec<(&str, &[u8])> = members.iter().zip(&bytes).map(|(n, b)| (n.as_str(), b.as_slice())).collect();
            if tar::archive(&files) == tarball {
                say(true, format!("{TARBALL} holds exactly these files"));
            } else {
                say(false, format!("{TARBALL} does not hold exactly these files"));
            }
        }
        Err(e) => say(false, format!("{TARBALL}: {e}: a release directory holds its tarball")),
    }
    match fs::read_dir(dir).and_then(|d| d.map(|e| e.map(|e| e.file_name().to_string_lossy().into_owned())).collect::<Result<Vec<_>, _>>()) {
        Ok(names) => {
            let mut extra: Vec<String> = names.iter().filter(|n| *n != TARBALL && !members.contains(n)).cloned().collect();
            extra.sort();
            if extra.is_empty() {
                say(true, format!("the directory holds {TARBALL} and its members, nothing else"));
            } else {
                say(false, format!("the directory holds what the release does not: {}", extra.join(" ")));
            }
            // A member read through a symlink, or a directory, is not the release's bytes on disk (Stage 2 adversarial pass).
            let mut odd: Vec<&String> = names.iter().filter(|n| !fs::symlink_metadata(dir.join(n)).is_ok_and(|m| m.is_file())).collect();
            odd.sort();
            if !odd.is_empty() {
                say(false, format!("not regular files: {}", odd.iter().map(|n| n.as_str()).collect::<Vec<_>>().join(" ")));
            }
        }
        Err(e) => say(false, format!("{}: {e}", dir.display())),
    }
    if let Some(root) = renode {
        for (path, h) in &pinned {
            match read_regular(&root.join(path)) {   // every pinned file in the image is regular (measured 2026-12-25)
                Ok(b) if sha256::hex(&b) == *h => say(true, format!("{path} under the Renode root is the MANIFEST's")),
                Ok(b) => say(false, format!("{path} under the Renode root is sha256 {}, not the MANIFEST's {h}", sha256::hex(&b))),
                Err(e) => say(false, format!("{path} under the Renode root: {e}")),
            }
        }
        for asm in ["Renode.dll", "Infrastructure.dll"] {
            if !pinned.iter().any(|(p, _)| p == asm) {
                say(false, format!("the {MANIFEST} names no sha256 for {asm}, so the Renode root cannot be checked"));
            }
        }
    }
    out
}

/// Gate clause 6's cases for one guard, generated from its field rows in the ledger.
/// With an enable (TVI-WO-1300a (1): the RCC's *ENR start at 0, as silicon), the enable is written first and after each reset.
fn cases(ledger_text: &str, guard: &str, base: u32, size: u32, enable: Option<(u32, u32)>) -> Result<String, String> {
    let mut regs: BTreeMap<u32, Vec<(String, u32, u32, Option<Vec<u32>>, bool)>> = BTreeMap::new();
    for line in ledger_text.lines().skip(1) {
        let Value::Object(r) = json::parse(line)? else { continue };
        let get = |k: &str| match r.get(k) {
            Some(Value::Str(v)) => Some(v.clone()),
            _ => None,
        };
        if get("row").as_deref() != Some("field") || get("peripheral").as_deref() != Some(guard) {
            continue;
        }
        let name = format!("{}.{}", get("register").unwrap_or_default(), get("field").unwrap_or_default());
        let offset = get("offset").and_then(|o| u32::from_str_radix(o.trim_start_matches("0x"), 16).ok()).ok_or(format!("{name}: no offset"))?;
        let bits = get("bits").ok_or(format!("{name}: no bits"))?;
        let (msb, lsb) = match bits.split_once(':') {
            Some((a, b)) => (a.parse().map_err(|_| format!("{name}: bits"))?, b.parse().map_err(|_| format!("{name}: bits"))?),
            None => {
                let b: u32 = bits.parse().map_err(|_| format!("{name}: bits"))?;
                (b, b)
            }
        };
        let allowed = match r.get("allowed") {
            Some(Value::Str(a)) if a == "any" => None,
            Some(Value::Array(v)) => Some(v.iter().map(|x| match x {
                Value::Number(d) => d.parse().map_err(|_| format!("{name}: allowed")),
                _ => Err(format!("{name}: allowed")),
            }).collect::<Result<Vec<u32>, String>>()?),
            _ => return Err(format!("{name}: no allowed")),
        };
        // TVI-WO-1309 S6a: an audited row (stock-wrong, acknowledged) judges a field only when a write changes it (model/Refusal.cs
        // `Unchanged`), so from reset its 0 is never judged in a register read as 0 (a write-only one: EGR, ICR, IFCR)
        let audited = matches!(get("state").as_deref(), Some("stock-wrong") | Some("acknowledged"));
        regs.entry(offset).or_default().push((name, msb, lsb, allowed, audited));
    }
    if regs.is_empty() {
        return Err(format!("no field rows for {guard}"));
    }
    let enable_line = enable.map(|(a, v)| format!("sysbus WriteDoubleWord 0x{a:08X} 0x{v:08X}\n")).unwrap_or_default();
    let mut out = enable_line.clone();
    let mut case = |kind: &str, name: &str, offset: u32, value: u32| {
        out += &format!("# CASE {kind} {name} 0x{offset:X} 0x{value:08X}\nsysbus WriteDoubleWord 0x{:08X} 0x{value:08X}\nmachine Reset\n{enable_line}", base + offset);
    };
    for (offset, fields) in &regs {
        let put = |v: u32, msb: u32, lsb: u32, x: u32| {
            let mask = (((1u64 << (msb + 1)) - 1) & !((1u64 << lsb) - 1)) as u32;
            (v & !mask) | ((x << lsb) & mask)
        };
        let baseline = fields.iter().fold(0u32, |v, (_, msb, lsb, a, _)| put(v, *msb, *lsb, a.as_ref().map_or(0, |a| a[0])));
        let register = fields[0].0.split('.').next().unwrap_or_default();
        case("pass", &format!("{register}.baseline"), *offset, baseline);
        for (name, msb, lsb, allowed, audited) in fields {
            let ones = ((1u64 << (msb - lsb + 1)) - 1) as u32;
            let tried: Vec<u32> = allowed.clone().unwrap_or(vec![ones]);
            for &x in &tried {
                let v = put(baseline, *msb, *lsb, x);
                if v != baseline {
                    case("pass", name, *offset, v);
                }
            }
            if let Some(a) = allowed {
                match std::iter::once(ones).chain(0..=ones).find(|&x| !a.contains(&x) && !(*audited && x == 0)) {
                    Some(bad) => case("refuse", name, *offset, put(baseline, *msb, *lsb, bad)),
                    None if *audited && !a.contains(&0) => case("pass", &format!("{name}.unchanged"), *offset, put(baseline, *msb, *lsb, 0)),
                    None => return Err(format!("{name}: no value is disallowed")),
                }
            }
        }
    }
    for offset in (0..size).step_by(4).filter(|o| !regs.contains_key(o)) {
        case("refuse", "none", offset, 0);
    }
    Ok(out)
}

fn hex_pin(a: &str) -> Option<String> {
    let h = a.strip_prefix("sha256:").unwrap_or(a);
    hex64(h).then(|| h.to_string())
}

fn main() -> ExitCode {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let usage = || {
        eprintln!("usage: tviburi-release build <repo> <renode-root> <out-dir> | verify <dir> <sha256:hex> [<renode-root>] | cases <ledger> <guard> <base> <size> [<enable-address> <enable-value>]");
        ExitCode::from(2)
    };
    match args.iter().map(String::as_str).collect::<Vec<_>>().as_slice() {
        ["build", repo, renode, out] => match build(Path::new(repo), Path::new(renode), Path::new(out)) {
            Ok((release, ledger)) => {
                println!("release sha256:{release}\nledger sha256:{ledger}");
                ExitCode::SUCCESS
            }
            Err(e) => {
                eprintln!("tviburi-release: REFUSED: {e}");
                ExitCode::FAILURE
            }
        },
        ["verify", dir, pin, root @ ..] if root.len() <= 1 => {
            let Some(pin) = hex_pin(pin) else { return usage() };
            let lines = verify(Path::new(dir), &pin, root.first().map(Path::new));
            for (ok, line) in &lines {
                println!("{} {line}", if *ok { "ok  " } else { "FAIL" });
            }
            if lines.iter().all(|l| l.0) {
                println!("VERIFY PASS");
                ExitCode::SUCCESS
            } else {
                println!("VERIFY FAIL");
                ExitCode::FAILURE
            }
        }
        ["pages", rest @ ..] if matches!(rest.len(), 4 | 5) && (rest.len() == 4 || rest[0] == "--write") => {
            let r = &rest[rest.len() - 4..];
            match pages::furnace(rest.len() == 5, Path::new(r[0]), Path::new(r[1]), [Path::new(r[2]), Path::new(r[3])]) {
                Ok(log) => {
                    print!("{log}");
                    ExitCode::SUCCESS
                }
                Err(e) => {
                    println!("{e}");
                    ExitCode::FAILURE
                }
            }
        }
        ["pages-check", release, repo] => {
            let errs = pages::ci(Path::new(release), Path::new(repo));
            for e in &errs {
                println!("FAIL {e}");
            }
            if errs.is_empty() {
                println!("PAGES PASS");
                ExitCode::SUCCESS
            } else {
                println!("PAGES FAIL ({} refusals)", errs.len());
                ExitCode::FAILURE
            }
        }
        ["cases", ledger_path, guard, base, size, rest @ ..] if rest.is_empty() || rest.len() == 2 => {
            let hex = |x: &str| x.strip_prefix("0x").and_then(|b| u32::from_str_radix(b, 16).ok());
            let enable = match rest {
                [a, v] => match (hex(a), hex(v)) {
                    (Some(a), Some(v)) => Some(Some((a, v))),
                    _ => None,
                },
                _ => Some(None),
            };
            match (fs::read_to_string(ledger_path).map_err(|e| e.to_string()), hex(base), hex(size), enable) {
                (Ok(t), Some(b), Some(z), Some(e)) => match cases(&t, guard, b, z, e) {
                    Ok(c) => {
                        print!("{c}");
                        ExitCode::SUCCESS
                    }
                    Err(e) => {
                        eprintln!("tviburi-release: {e}");
                        ExitCode::FAILURE
                    }
                },
                _ => usage(),
            }
        }
        _ => usage(),
    }
}

#[cfg(test)]
mod tests {

    #[test]
    fn read_sets_name_each_row_wider_than_read_and_spare_a_computed_one() {
        let led = |field: &str, bits: &str, allowed: Option<Vec<u32>>, text: &str, computed: bool| {
            let mut m = Row::new();
            for (k, v) in [("row", "field"), ("state", "acknowledged"), ("peripheral", "G"), ("register", "R"), ("field", field), ("bits", bits), ("behaves_as", text)] {
                m.insert(k.into(), s(v));
            }
            m.insert("allowed".into(), allowed.map_or(s("any"), |v| Value::Array(v.into_iter().map(n).collect())));
            if computed {
                m.insert("computed".into(), Value::Array(vec![s("TVI-X")]));
            }
            m
        };
        assert_eq!(read_for("x; read for 0x0,0x1: y"), Some(Some(vec![0, 1])));
        assert_eq!(read_for("read for every value (A1)"), Some(None));
        assert_eq!(read_for("read for the ruling; no set"), None);
        let rows = vec![
            led("ONE", "0", None, "read for 0x0,0x1: both", false),          // a 1-bit field read for both values: not wider
            led("ANY", "3:2", None, "read for 0x0,0x1:", false),            // any of four values, read for two
            led("SET", "1:0", Some(vec![0, 2]), "read for 0x0:", false),    // allows 2, read for 0 only
            led("FIT", "2:1", Some(vec![0]), "read for 0x0,0x4:", false),   // 4 does not fit two bits
            led("CMP", "8:0", None, "read for 0xf:", true),                 // computed: never narrowed
            led("EVR", "31:0", None, "read for every value", false),
            led("NON", "7:0", None, "no reading", false),
        ];
        let (wrong, every, none) = read_sets(&rows);
        assert_eq!(wrong, vec![
            "G R.ANY: allows any value, wider than it was read for".to_string(),
            "G R.SET: allows 0x2, which it was not read for".to_string(),
            "G R.FIT: read for 0x4, which does not fit bits 2:1".to_string(),
        ]);
        assert_eq!((every, none), (vec!["G R.EVR".to_string()], 1));
    }
    use super::*;

    fn row(reg: &str, off: u32, name: &str, msb: u32, lsb: u32, allowed: Option<Vec<u32>>, class: &str) -> fields::Row {
        fields::Row { register: reg.into(), offset: off, section: "§1".into(), name: name.into(), msb, lsb, allowed, class: class.into(), behaves_as: "x (A3)".into(), page: 1, computed: None, path: None }
    }

    #[test]
    fn a_path_names_a_rule_of_the_file_on_an_audited_row() {
        let with = |class: &str, p: &str| fields::Row { path: Some(p.into()), ..row("R", 0, "F", 0, 0, None, class) };
        let file = r#"R("R", 0, "§1", "F", 0, 0, Any, "stock, wrong (x)", "y", 1, null, "TVI-X-P"), Refuse("TVI-X-P", "#;
        assert!(path_named(file, &row("R", 0, "F", 0, 0, None, "tag")));
        assert!(path_named(file, &with("stock, wrong (x)", "TVI-X-P")));
        assert!(path_named(file, &with("acknowledged by name", "TVI-X-P")));
        assert!(!path_named(file, &with("stock, wrong (x)", "TVI-X-Q")), "a name the file never uses");
        assert!(!path_named(&file.replace(r#"Refuse("TVI-X-P", "#, ""), &with("stock, wrong (x)", "TVI-X-P")), "named only in its row");
        assert!(!path_named(file, &with("modeled by the guard", "TVI-X-P")), "a row Records.AckClass never registers");
        assert!(!path_named(file, &with("inherited, unaudited (acknowledged by name)", "TVI-X-P")), "inherited");
    }

    #[test]
    fn every_bit_of_every_register_is_in_exactly_one_row() {
        let ok = [row("R", 0, "HI", 31, 1, Some(vec![0]), "reserved"), row("R", 0, "LO", 0, 0, None, "modeled by the guard")];
        assert_eq!(field_rows("G", "f", &ok).unwrap().len(), 2);
        let gap = [row("R", 0, "HI", 31, 2, Some(vec![0]), "reserved"), ok[1].clone()];
        assert!(field_rows("G", "f", &gap).unwrap_err().contains("in no row"));
        let overlap = [row("R", 0, "HI", 31, 0, Some(vec![0]), "reserved"), ok[1].clone()];
        assert!(field_rows("G", "f", &overlap).unwrap_err().contains("another row"));
        let moved = [ok[0].clone(), row("R", 4, "LO", 0, 0, None, "tag")];
        assert!(field_rows("G", "f", &moved).unwrap_err().contains("two offsets"));
        let twin = [ok[0].clone(), ok[1].clone(), row("S", 0, "ALL", 31, 0, Some(vec![0]), "reserved")];
        assert!(field_rows("G", "f", &twin).unwrap_err().contains("at one offset"));
    }

    #[test]
    fn every_class_maps_to_a_rul_16_state_or_stops() {
        for (class, want) in [
            ("modeled by the guard", "guard"),
            ("inherited, unaudited (acknowledged by name)", "inherited-unaudited"),
            ("acknowledged by name", "acknowledged"),
            ("tag", "tag"),
            ("reserved", "reserved"),
            ("read-only", "read-only"),
            ("stock, wrong (byte order, L352)", "stock-wrong"),
            ("undefined in the stock model", "stock-undefined"),
        ] {
            assert_eq!(state(class).unwrap().0, want);
        }
        assert_eq!(state("stock, wrong (byte order, L352)").unwrap().1.as_deref(), Some("byte order, L352"));
        let r = [row("R", 0, "ALL", 31, 0, None, "modelled")];
        assert!(field_rows("G", "f", &r).unwrap_err().contains("a stop"));
        assert_eq!(acknowledgement("no pins (A3)").as_deref(), Some("TVI-WO-0100b.rm0433.md §4 A3"));
        assert_eq!(acknowledgement("x (A2; DS12117)").as_deref(), Some("TVI-WO-0100b.rm0433.md §4 A2"));
        assert_eq!(acknowledgement("x (Ax)"), None);
        // TVI-WO-1300's acknowledgements cite TVI-WO-1300's document, never 0100b's.
        assert_eq!(acknowledgement("no oscillator (TVI-WO-1300 A3)").as_deref(), Some("TVI-WO-1300.rm0433.md §8 A3"));
        assert_eq!(acknowledgement("x (TVI-WO-1300 A12; p427)").as_deref(), Some("TVI-WO-1300.rm0433.md §8 A12"));
        assert_eq!(acknowledgement("x (TVI-WO-1300 Ax)"), None);
        // TVI-WO-1206's acknowledgements cite TVI-WO-1206's document, never 0100b's or 1300's.
        assert_eq!(acknowledgement("read (TVI-WO-1206 A7; p2097)").as_deref(), Some("TVI-WO-1206.rm0433.md §3 A7"));
        assert_eq!(acknowledgement("x (TVI-WO-1206 A)"), None);
        // TVI-WO-1206 (A): an acknowledgement must name a row its home defines; one plant per home.
        // TVI-WO-1316 F17: the A-numbers are read from ACKNOWLEDGED, its comments and column line skipped.
        let got = acknowledged("# c\nhome\tacknowledgement\torigin\ttext\nH §3\tA1\to\tt\nH §3\tA12\to\tt\nK §4\tA2\to\tt\n").unwrap();
        assert_eq!(got.get("H §3"), Some(&["A1", "A12"].iter().map(|x| x.to_string()).collect()));
        assert_eq!(got.len(), 2);
        for bad in ["H\tA1\to\n", "H\tA1\to\tt\tx\n", "H\tA1\t\tt\n", "H\tB1\to\tt\n", "H\tA\to\tt\n", "H\tA1x\to\tt\n", "H\tA1\to\tt\nH\tA1\to\tu\n"] {
            assert!(acknowledged(bad).is_err(), "{bad:?}");
        }
        let homes: BTreeMap<String, BTreeSet<String>> = [
            ("TVI-WO-0100b.rm0433.md §4", vec!["A1", "A10"]),
            ("TVI-WO-1300.rm0433.md §8", vec!["A4"]),
            ("TVI-WO-1206.rm0433.md §3", vec!["A12"]),
        ].into_iter().map(|(h, v)| (h.to_string(), v.into_iter().map(String::from).collect())).collect();
        for (text, ok) in [("x (A10)", true), ("x (A11)", false), ("x (TVI-WO-1300 A4)", true), ("x (TVI-WO-1300 A7)", false),
                           ("x (TVI-WO-1206 A12; p1)", true), ("x (TVI-WO-1206 A13; p1)", false)] {
            let ack = fields::Row { behaves_as: text.into(), ..row("R", 0, "ALL", 31, 0, None, "acknowledged by name") };
            let got = check_acknowledged(&field_rows("G", "f", &[ack]).unwrap(), &homes);
            assert_eq!(got.is_ok(), ok, "{text}: {got:?}");
            if !ok {
                assert!(got.unwrap_err().contains("names no row of"), "{text}");
            }
        }
        let bare = fields::Row { behaves_as: "no reason".into(), ..row("R", 0, "ALL", 31, 0, None, "acknowledged by name") };
        assert!(field_rows("G", "f", &[bare]).unwrap_err().contains("no (A<n>) reason"));
    }

    #[test]
    fn the_image_is_spike_shs_one_pinned_digest() {
        let dir = std::env::temp_dir().join(format!("tviburi-release-image-{}", std::process::id()));
        fs::create_dir_all(dir.join("tests")).unwrap();
        let h = "ab".repeat(32);
        for (text, want) in [
            (format!("x\nIMAGE=reg/img@sha256:{h}\ny\n"), Ok(format!("sha256:{h}"))),
            (format!("IMAGE=reg/img@sha256:{}\n", &h[1..]), Err("names no sha256 digest".to_string())),
            ("IMAGE=reg/img:latest\n".to_string(), Err("names no sha256 digest".to_string())),
            (format!("IMAGE=a@sha256:{h}\nIMAGE=b@sha256:{h}\n"), Err("2 IMAGE= lines, not one".to_string())),
            ("no pin\n".to_string(), Err("0 IMAGE= lines, not one".to_string())),
        ] {
            fs::write(dir.join("tests/spike.sh"), &text).unwrap();
            match (image(&dir), want) {
                (Ok(g), Ok(w)) => assert_eq!(g, w),
                (Err(e), Err(w)) => assert!(e.ends_with(&w), "{e}"),
                (g, w) => panic!("{text:?}: {g:?}, wanted {w:?}"),
            }
        }
        fs::remove_dir_all(&dir).unwrap();
    }

    #[test]
    fn an_audited_rows_zero_is_unchanged_from_reset() {
        // TVI-WO-1309 S6a: an audited row whose only disallowed value is 0 passes it (unchanged from reset); one with another
        // disallowed value refuses that one, never 0
        let rows = field_rows("G", "f", &[
            row("W", 0, "RES", 31, 2, Some(vec![0x103]), "acknowledged by name"),
            row("W", 0, "CLR", 1, 1, Some(vec![1]), "acknowledged by name"),
            row("W", 0, "TAG", 0, 0, Some(vec![1]), "tag"),
        ]).unwrap();
        let led = ledger::schema_line(&"0".repeat(64)).unwrap() + &ledger::rows(rows).unwrap();
        let c = cases(&led, "G", 0x4000_0000, 0x4, None).unwrap();
        let heads: Vec<&str> = c.lines().filter(|l| l.starts_with("# CASE")).collect();
        assert_eq!(heads, [
            "# CASE pass W.baseline 0x0 0x0000040F",
            "# CASE pass W.CLR.unchanged 0x0 0x0000040D",
            "# CASE refuse W.RES 0x0 0xFFFFFFFF",
            "# CASE refuse W.TAG 0x0 0x0000040E",
        ]);
    }

    #[test]
    fn cases_come_from_the_ledger_rows() {
        let rows = field_rows("G", "f", &[
            row("R", 4, "HI", 31, 8, Some(vec![0]), "reserved"),
            row("R", 4, "SZ", 7, 4, Some(vec![7, 0]), "acknowledged by name"),
            row("R", 4, "EN", 3, 0, None, "modeled by the guard"),
        ]).unwrap();
        let led = ledger::schema_line(&"0".repeat(64)).unwrap() + &ledger::rows(rows).unwrap();
        let c = cases(&led, "G", 0x4000_0000, 0xC, None).unwrap();
        let heads: Vec<&str> = c.lines().filter(|l| l.starts_with("# CASE")).collect();
        assert_eq!(heads, [
            "# CASE pass R.baseline 0x4 0x00000070",
            "# CASE pass R.EN 0x4 0x0000007F",
            "# CASE refuse R.HI 0x4 0xFFFFFF70",
            "# CASE pass R.SZ 0x4 0x00000000",
            "# CASE refuse R.SZ 0x4 0x000000F0",
            "# CASE refuse none 0x0 0x00000000",
            "# CASE refuse none 0x8 0x00000000",
        ]);
        assert!(c.contains("sysbus WriteDoubleWord 0x40000004 0x0000007F\nmachine Reset\n"));
        // TVI-WO-1300a (1): with an enable, it is written first and after every reset, and nothing else changes
        let e = cases(&led, "G", 0x4000_0000, 0xC, Some((0x5802_44F0, 0x1000))).unwrap();
        let en = "sysbus WriteDoubleWord 0x580244F0 0x00001000\n";
        assert!(e.starts_with(en));
        assert_eq!(e.matches(en).count(), heads.len() + 1);
        assert_eq!(e.matches("machine Reset\n").count(), heads.len());
        assert!(e.contains("machine Reset\nsysbus WriteDoubleWord 0x580244F0 0x00001000\n# CASE"));
        assert_eq!(e.replace(en, ""), c);
    }

    #[test]
    fn a_class_row_naming_its_instances_restates_only_those() {
        let d = |t: &str, i: &str| (t.to_string(), i.to_string(), "platforms/cpus/stm32h7.repl".to_string());
        let declared = vec![d("DMA.STM32DMA", "dma2"), d("DMA.STM32DMA", "dma1"), d("Timers.STM32_Timer", "timer1")];
        let names = |v: &[&str]| v.iter().map(|x| x.to_string()).collect::<Vec<_>>();
        let (r, t) = restated(&declared, "DMA.STM32DMA", &names(&["dma1", "dma2"]), &[]).unwrap();
        assert_eq!((r.iter().map(|x| x.0).collect::<Vec<_>>(), t), (vec!["dma2", "dma1"], vec![]));
        assert_eq!(restated(&declared, "DMA.STM32DMA", &names(&["dma1"]), &[]).unwrap().0.iter().map(|x| x.0).collect::<Vec<_>>(), ["dma1"]);
        // The consumer's own instance is retyped, never restated; a stock name in that column, or a typo in the stock
        // column, refuses (adversarial pass, 2d).
        let consumer = names(&["spi1"]);
        let (r, t) = restated(&declared, "DMA.STM32DMA", &names(&["dma1"]), &consumer).unwrap();
        assert_eq!((r.len(), t), (1, vec!["spi1"]));
        assert!(restated(&declared, "DMA.STM32DMA", &names(&["dma01"]), &[]).unwrap_err().contains("does not declare as DMA.STM32DMA"));
        assert!(restated(&declared, "DMA.STM32DMA", &names(&["timer1"]), &[]).unwrap_err().contains("does not declare as DMA.STM32DMA"));
        assert!(restated(&declared, "DMA.STM32DMA", &[], &names(&["dma1"])).unwrap_err().contains("as the consumer's"));
    }

    #[test]
    fn a_canned_stub_is_restated_only_by_a_row_of_its_type_that_names_it() {
        // TVI-WO-1308 Q19: `pwr` and `fmc` are Python stubs (canned); a PythonPeripheral row naming pwr restates pwr alone, and a row
        // of another type naming it still refuses, as the chain alone does.
        let f = "platforms/cpus/stm32h7.repl".to_string();
        let stub = |i: &str| (i.to_string(), f.clone(), "Python.PythonPeripheral".to_string(), "a stock Python script's fixed answers".to_string());
        let chain = stock::Chain { declared: vec![("DMA.STM32DMA".into(), "dma1".into(), f.clone())], canned: vec![stub("pwr"), stub("fmc")], tags: vec![] };
        let names = |v: &[&str]| v.iter().map(|x| x.to_string()).collect::<Vec<_>>();
        let py = "Python.PythonPeripheral";
        let d = declared_for(&chain, py, &names(&["pwr"]));
        assert_eq!(restated(&d, py, &names(&["pwr"]), &[]).unwrap().0, vec![("pwr", "platforms/cpus/stm32h7.repl")]);
        assert!(!d.iter().any(|x| x.1 == "fmc"));
        assert!(restated(&chain.declared, py, &names(&["pwr"]), &[]).unwrap_err().contains("does not declare as Python.PythonPeripheral"));
        let other = declared_for(&chain, "DMA.STM32DMA", &names(&["dma1", "pwr"]));
        assert!(restated(&other, "DMA.STM32DMA", &names(&["dma1", "pwr"]), &[]).unwrap_err().contains("names pwr, which the pinned stock chain does not declare as DMA.STM32DMA"));
    }

    #[test]
    fn a_restated_stub_is_its_guards_model_row_and_an_unguarded_stub_stays_canned() {
        // TVI-WO-2100 Q26: pwr, a Python stub the PWR guard's class row restates, is a guarded model row; fmc stays canned.
        let f = "platforms/cpus/stm32h7.repl".to_string();
        let stub = |i: &str| (i.to_string(), f.clone(), "Python.PythonPeripheral".to_string(), "a stock Python script's fixed answers".to_string());
        let chain = stock::Chain { declared: vec![], canned: vec![stub("pwr"), stub("fmc")], tags: vec![] };
        let g = "Tviburi.GuardedSTM32H7_PWR".to_string();
        let pins = Pins {
            builds: vec![],
            stock: vec![stock::Pin { sha256: "a".repeat(64), path: f.clone() }],
            classes: vec![("Python.PythonPeripheral".into(), g.clone())],
            instances: BTreeMap::from([(g.clone(), vec!["pwr".to_string()])]),
            consumer: BTreeMap::from([(g.clone(), vec![])]),
            props: vec![],
        };
        let text = ledger::rows(stock_rows(&chain, &pins)).unwrap();
        let lines: Vec<&str> = text.lines().collect();
        assert_eq!(lines.len(), 2, "{text}");
        let model = lines.iter().find(|l| l.contains("\"row\":\"model\"")).expect("a model row for pwr");
        for want in ["\"guarded_by\":\"Tviburi.GuardedSTM32H7_PWR\"", "\"instances\":[\"pwr\"]", "\"peripheral\":\"Python.PythonPeripheral\"", &format!("\"files\":[\"{f} sha256:{}\"]", "a".repeat(64))] {
            assert!(model.contains(want), "{model}: {want}");
        }
        let canned = lines.iter().find(|l| l.contains("\"row\":\"canned\"")).expect("fmc's canned row");
        assert!(canned.contains("\"register\":\"fmc\"") && !text.contains("\"register\":\"pwr\""), "{text}");
    }

    #[test]
    fn a_pins_row_of_the_wrong_width_or_a_property_row_of_the_wrong_form_refuses() {
        // Adversarial pass X4, X1: each line of pins.tsv must be read whole, or refuse.
        let ok = "build\trenode\ts\t" .to_string() + &"a".repeat(64) + "\nbuild\tinfrastructure\ts\t" + &"b".repeat(64)
            + "\nstock\t" + &"c".repeat(64) + "\tp.repl\nclass\tT.X\tTviburi.X\t-\t-\nproperty\tTviburi.X\tmode\toptional\tm\n";
        assert_eq!(read_pins("pins.tsv", &ok).unwrap().props.len(), 1);
        for (from, to, why) in [
            ("\tp.repl\n", "\tp.repl\textra\n", "a stock row of 4 fields, not 3"),
            ("\toptional\tm\n", "\trequird\tm\n", "a property row is `property"),
            ("property\tTviburi.X", "property\tX", "a property row is `property"),
            ("\toptional\tm\n", "\toptional\tm\u{e9}\n", "a property row is `property"),
        ] {
            assert_eq!(ok.matches(from).count(), 1, "{from}");
            let e = read_pins("pins.tsv", &ok.replace(from, to)).err().unwrap_or_default();
            assert!(e.contains(why), "{to}: {e}");
        }
    }

    #[test]
    fn the_class_maps_guard_must_be_read_and_a_peripheral_declared_once() {
        // Adversarial pass X2, X6.
        let src = |path: &str, t: &str| Source { path: path.into(), bytes: t.as_bytes().to_vec() };
        let a = src("model/A.cs", "namespace N\n{\n    public unsafe class GuardedA : IBytePeripheral\n    {\n        public GuardedA(IMachine machine, string mode = \"x\") { }\n    }\n}\n");
        let pins = |guards: &[&str]| Pins {
            builds: vec![], stock: vec![], props: vec![],
            classes: guards.iter().map(|g| ("Stock.T".to_string(), g.to_string())).collect(),
            instances: BTreeMap::new(), consumer: BTreeMap::new(),
        };
        let chain = stock::Chain { declared: vec![], canned: vec![], tags: vec![] };
        let got = peripherals(&[&a], &pins(&["Tviburi.GuardedA"]), &chain).unwrap();
        assert_eq!((got[0].0.as_str(), got[0].1, got[0].2.len()), ("Tviburi.GuardedA", true, 1));
        let e = peripherals(&[&a], &pins(&["Tviburi.GuardedA", "Tviburi.GuardedZ"]), &chain).unwrap_err();
        assert_eq!(e, "Tviburi.GuardedZ: the class map's guard has no declaration this release reads its constructor from");
        let commented = src("model/Z.cs", "// public class GuardedZ : IBytePeripheral { public GuardedZ(IMachine machine) { } }\n");
        assert!(peripherals(&[&a, &commented], &pins(&["Tviburi.GuardedZ"]), &chain).unwrap_err().starts_with("Tviburi.GuardedZ: the class map's guard"));
        let b = src("model/B.cs", "    public class GuardedA : IWordPeripheral { public GuardedA(IMachine machine) { } }\n");
        assert_eq!(peripherals(&[&a, &b], &pins(&[]), &chain).unwrap_err(), "Tviburi.GuardedA: declared 2 times in model/, not once");
    }

    #[test]
    fn a_committed_restatement_is_read_by_its_as_name_and_a_comment_a_cancel_or_another_file_never_qualifies() {
        let f = |path: &str, text: &str| Source { path: path.into(), bytes: text.as_bytes().to_vec() };
        let files = vec![
            f("model/stm32h7-timer-restate.repl", "timer1: @none\ntviburiTimer1: Tviburi.GuardedSTM32_Timer @ {\n        sysbus 0x40010000;\n    } as \"timer1\"\n\n// tviburiTimer5: Tviburi.GuardedSTM32_Timer @ sysbus 0x40000C00 as \"timer5\"\ntviburiTimer2: Tviburi.GuardedSTM32_Timer @ sysbus 0x40000000 // as \"timer2\"\ntviburiTimer3: Tviburi.GuardedSTM32_Timer @ sysbus 0x40000400 as \"timer3\"\ntviburiTimer3: @none\n"),
            f("model/stm32h7-rcc-restate.repl", "tviburiRcc: Tviburi.GuardedSTM32H7_RCC @ sysbus 0x58024400 as \"rcc\"\nadc3: @ {\n    tviburiRcc RegistrationPeripheralAlias.ADC3\n}\n"),
            f("model/tviburi-nucleo-h753zi.repl", "spi4: Tviburi.GuardedSTM32H7_SPI @ {\n    sysbus 0x40013400\n}\n"),
            f("model/stm32h7-x-restate.repl", "tviburiSpi2: Tviburi.GuardedSTM32H7_SPI @ {\n    sysbus 0x40003800\n}\n"),
        ];
        let g = declared_guarded(&files).unwrap();
        let has = |t: &str, i: &str| g.contains(&(t.to_string(), i.to_string()));
        assert!(has("Tviburi.GuardedSTM32_Timer", "timer1") && has("Tviburi.GuardedSTM32H7_RCC", "rcc"));
        assert!(has("Tviburi.GuardedSTM32H7_SPI", "tviburiSpi2"), "no `as`: named by its variable");
        assert!(!has("Tviburi.GuardedSTM32_Timer", "timer5"), "a commented-out restatement");
        assert!(!has("Tviburi.GuardedSTM32_Timer", "timer2") && has("Tviburi.GuardedSTM32_Timer", "tviburiTimer2"), "a commented `as`");
        assert!(!has("Tviburi.GuardedSTM32_Timer", "timer3"), "an entry cancelled after");
        assert!(!has("Tviburi.GuardedSTM32H7_SPI", "spi4"), "a platform that is not a restatement");
        assert_eq!(g.len(), 4);
        let block = vec![f("model/stm32h7-timer-restate.repl", "/*\ntviburiTimer5: Tviburi.GuardedSTM32_Timer @ sysbus 0x40000C00 as \"timer5\"\n*/\n")];
        assert!(declared_guarded(&block).unwrap_err().contains("a block comment"));
    }

    #[test]
    fn a_consumer_instance_qualifies_only_by_the_committed_platform_and_the_replays_rule_and_each_restatement_must_be_loaded() {
        let replay = "#!/bin/bash\n# sed -i 's/^\\(spi[0-9]*\\): SPI\\.STM32H7_SPI @ {/\\1: Tviburi.Spoof @ {/' \"$plat\"\n  sed -i 's/^\\(spi[0-9]*\\): SPI\\.STM32H7_SPI @ {/\\1: Tviburi.GuardedSTM32H7_SPI @ {/' \"$plat\"\n  cat /repo/model/stm32h7-rcc-restate.repl\n  if [ -f /repo/model/stm32h7-dma-restate.repl ]; then\n    { echo; cat /repo/model/stm32h7-dma-restate.repl; echo; }\n  fi\n  if [ -f /repo/model/stm32h7-adc-restate.repl ]; then\n    { echo; cat /repo/model/stm32h7-usart-restate.repl; }\n  fi\n# cat /repo/model/stm32h7-flash-restate.repl\n";
        let rules = retype_rules(replay);
        assert_eq!(rules, vec![("spi[0-9]*".to_string(), "SPI.STM32H7_SPI".to_string(), "Tviburi.GuardedSTM32H7_SPI".to_string())], "a commented rule is not one");
        assert!(name_matches("spi[0-9]*", "spi1") && name_matches("spi[0-9]*", "spi") && !name_matches("spi[0-9]*", "Spi1") && !name_matches("spi[0-9]*", "spi1x"));
        assert!(!name_matches("spi[1-3]", "spi1"), "a construct the matcher does not read matches nothing");
        let platform = "spi1: SPI.STM32H7_SPI @ {\n    sysbus 0x40013000\n}\nspi2: SPI.STM32H7_SPI @ {\n}\n";
        let run = |n: &str, g: &str| consumer_run_guarded(platform, replay, "SPI.STM32H7_SPI", g, n);
        assert!(run("spi1", "Tviburi.GuardedSTM32H7_SPI") && run("spi2", "Tviburi.GuardedSTM32H7_SPI"));
        assert!(!run("spi3", "Tviburi.GuardedSTM32H7_SPI"), "the platform does not declare spi3");
        assert!(!run("Spi1", "Tviburi.GuardedSTM32H7_SPI"), "case-sensitive");
        assert!(!run("spi1", "Tviburi.Spoof"), "only a rule that runs re-types");
        assert!(loaded_by_replay(replay, "stm32h7-rcc-restate.repl") && loaded_by_replay(replay, "stm32h7-dma-restate.repl"));
        assert!(!loaded_by_replay(replay, "stm32h7-usart-restate.repl"), "under a test of another file");
        assert!(!loaded_by_replay(replay, "stm32h7-flash-restate.repl"), "commented out");
        assert!(!loaded_by_replay(replay, "stm32h7-rcc-restate.re"), "a prefix of a loaded name");
    }

    #[test]
    fn the_tarball_is_fixed_whatever_the_files_came_from() {
        let a = tar::archive(&[("A", b"x"), ("B", b"")]);
        assert_eq!(a, tar::archive(&[("A", b"x"), ("B", b"")]));
        assert_eq!(a.len(), 512 * 2 + 512 + 1024);
        assert_eq!(&a[257..263], b"ustar\0");
    }

    #[test]
    fn a_partly_guarded_type_splits_its_model_row_and_a_planted_overclaim_refuses() {
        let row = |field: &str, insts: &[&str], by: Option<&str>| {
            let mut m = Row::new();
            m.insert("row".into(), s("model"));
            m.insert("peripheral".into(), s("UART.T"));
            m.insert("field".into(), s(field));
            m.insert("instances".into(), Value::Array(insts.iter().map(|x| s(x)).collect()));
            if let Some(g) = by {
                m.insert("guarded_by".into(), s(g));
            }
            m
        };
        let restates = vec![("UART.T".to_string(), "u1".to_string()), ("UART.T".to_string(), "u2".to_string())];
        let good = vec![row("guarded", &["u1", "u2"], Some("Tviburi.G")), row("unguarded", &["lp1"], None)];
        assert!(check_guarded(&good, &restates).is_ok());
        let planted = vec![row("guarded", &["u1", "lp1"], Some("Tviburi.G"))];
        assert_eq!(check_guarded(&planted, &restates).unwrap_err(), "the model row for UART.T lists lp1 as guarded, which the manifest does not restate");
    }
}
