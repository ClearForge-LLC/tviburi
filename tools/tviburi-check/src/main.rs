//! tviburi-check <expected-model-version> <log-file> <peripheral>... — the consumer-side reference
//! check of Tviburi's records contract (RUL-10 (d), RUL-11, RUL-12, RUL-19, northstar invariant 8).
//!
//! It reads a Renode log in either framing of RUL-11 (`split_line`): a `logFile`, or a console
//! captured as Aethelgard runs Renode (TVI-WO-1150 (ii)'s fixture). A record is the message text after
//! `<source>: `, one JSON object:
//!   <stamp> <spaces> [LEVEL] <source>: {"tviburi":<kind>,"seq":<n>,...}
//! A record is accepted only from a named guarded peripheral. A record from any other source fails
//! the run: a guarded peripheral nobody named, or an imitation. Lines that are not records, a
//! firmware UART line included (`usart3: [host: …] …`), are ignored. A named peripheral's line that
//! starts with `{` but is not a well-formed record fails the run.
//! A witness passes only with the expected model version, given as `sha256:<64 hex>`, and with
//! `"mode":"enforcing"`: a recorded-mode or mode-less witness is never a pass (RUL-19). The version
//! is the release hash, the sha256 of the release's MANIFEST (RUL-10; TVI-WO-1200).
//!
//! Exit status:
//!   3  REFUSED - any named peripheral emitted a refusal record. Checked first.
//!   0  PASS    - every named peripheral emitted exactly one enforcing witness with the expected
//!                version, then an end record, with an unbroken sequence from 0; no refusal; and no
//!                record from any other source.
//!   1  FAIL    - anything else: no witness (the guard did not load), no end (the simulator crashed
//!                or was killed), a malformed or out-of-sequence record, or bad arguments.
//! With `--expect FILE` (TVI-WO-1300d, F11; ruled 2026-12-01T05:16Z Q5), each line `<peripheral> <item>...` names what that
//! peripheral's end record must carry in its `live` field (what its guard's rules found when the machine first started, e.g.
//! `pwr=guard`, `rcc=held`, `package=LQFP144`): a missing or different item fails the run, by name, so a run under fewer
//! guards than the consumer expects cannot pass as the full set. A line for a peripheral not named is a usage failure.
//! An item `guard=<Class>` (TVI-WO-1312 F25) is held to the witness's `guard` instead: the guard class the peripheral loaded.
//! The end record must carry the expected model_version, and the witness's guard (TVI-WO-1312 F25).
//!   tviburi-check [--expect FILE] <expected-model-version> <log-file> <peripheral>...
//! An `acknowledged` record (TVI-WO-1309 S5; F5-F7, ruled 2026-12-02T11:57Z Q3) is non-failing: a write that passed a `stock-wrong`
//! or acknowledged row of a guard's allow-list, once per (peripheral, field). It is accepted, in the peripheral's sequence, with
//! its `class` (`stock-wrong` or `acknowledged`), `field` and `reset`, printed as `ACKNOWLEDGED <record>` and counted per
//! peripheral (`ACKNOWLEDGED-COUNT <peripheral> <n>`), and it never changes the verdict. A malformed one fails the run.
//! `reset` names the baseline the field's value was compared with (ruled 2026-12-06T04:17Z, (B)): the twin's value at reset,
//! not silicon's, so where the stock model's reset differs from RM0433's the first write recorded can move by one write. Each
//! guard's end record counts its fields in `live` (`acknowledged=<n>`), so `--expect` can hold a run to the count. A checker
//! older than this one fails a log that carries the kind (an unknown record kind).
//! An end record shows that Renode tore the machine down cleanly. SIGTERM also tears it down
//! cleanly (measured), so a PASS does not show that the consumer's own script reached its end.

mod json;

use json::Value;
use std::collections::BTreeMap;
use std::process::ExitCode;

#[derive(Debug, PartialEq)]
pub enum Verdict {
    Pass,
    Refused,
    Fail,
}

pub struct Report {
    pub verdict: Verdict,
    pub refusals: Vec<String>,
    pub problems: Vec<String>,
    /// Each acknowledged record, in log order, with its peripheral (TVI-WO-1309 S5).
    pub acknowledged: Vec<(String, String)>,
}

#[derive(Default)]
struct Channel {
    next_seq: u64,
    witness: bool,
    end: bool,
    live: Option<String>,
    guard: Option<String>,
}

const LEVELS: [&str; 5] = ["NOISY", "DEBUG", "INFO", "WARNING", "ERROR"];

/// The source and message of a record line, or None if the line is not in a framing the check reads
/// (RUL-11, amended): a stamp, one or more spaces, `[LEVEL] `, then `<source>: `. The stamp is the
/// `logFile` backend's host stamp `[HH:MM:SS.ffff]`, or the virtual stamp `[hh:mm:ss.nnnnnnnnn]`
/// that Aethelgard's configuration (`log-timestamps-type = Virtual`) gives on the console (one space)
/// and in a `logFile` (two spaces). A carriage return the console leaves before or after a line
/// (TVI-WO-1150 (ii)) is not part of it.
fn split_line(line: &str) -> Option<(&str, &str)> {
    let line = line.trim_matches('\r');
    let close = line.find(']')?;
    let b = line.as_bytes();
    let stamp_ok = b[0] == b'['
        && (close == 14 || close == 19)
        && b[1..close].iter().enumerate().all(|(i, c)| match i {
            2 | 5 => *c == b':',
            8 => *c == b'.',
            _ => c.is_ascii_digit(),
        });
    if !stamp_ok {
        return None;
    }
    let after = &line[close + 1..];
    let rest = after.trim_start_matches(' ');
    if rest.len() == after.len() {
        return None; // no space after the stamp
    }
    let rest = rest.strip_prefix('[')?;
    let (level, rest) = rest.split_once("] ")?;
    if !LEVELS.contains(&level) {
        return None;
    }
    rest.split_once(": ")
}

/// Is `v` a model version as the witness writes it: `sha256:` and 64 hex digits.
fn is_version(v: &str) -> bool {
    v.len() == 71 && v.starts_with("sha256:") && v[7..].bytes().all(|c| c.is_ascii_hexdigit())
}

pub fn check(log: &str, expected_version: &str, peripherals: &[String]) -> Report {
    check_expecting(log, expected_version, peripherals, &BTreeMap::new())
}

/// `check`, then each expected item (F11) held to the peripheral's end record's `live` items.
pub fn check_expecting(log: &str, expected_version: &str, peripherals: &[String], expect: &BTreeMap<String, Vec<String>>) -> Report {
    let mut channels: BTreeMap<&str, Channel> =
        peripherals.iter().map(|p| (p.as_str(), Channel::default())).collect();
    let mut refusals = Vec::new();
    let mut problems = Vec::new();
    let mut acknowledged = Vec::new();
    for (n, line) in log.lines().enumerate() {
        let Some((source, message)) = split_line(line) else {
            // Fail closed: a record the check cannot frame might be a refusal it would otherwise miss.
            if line.contains("{\"tviburi\"") {
                problems.push(format!("line {}: a record the check cannot frame", n + 1));
            }
            continue;
        };
        let Some(ch) = channels.get_mut(source) else {
            if message.starts_with('{') && message.contains("\"tviburi\"") {
                problems.push(format!("line {}: {source}: a record from a source not named on the command line", n + 1));
            }
            continue;
        };
        if !message.starts_with('{') {
            continue; // the stock model's own log lines
        }
        let fail = |why: &str| format!("line {}: {source}: {why}", n + 1);
        let record = match json::parse(message) {
            Ok(Value::Object(m)) => m,
            Ok(_) => {
                problems.push(fail("record is not a JSON object"));
                continue;
            }
            Err(e) => {
                problems.push(fail(&format!("malformed record ({e})")));
                continue;
            }
        };
        let kind = match record.get("tviburi") {
            Some(Value::Str(k)) => k.as_str(),
            _ => {
                problems.push(fail("record has no \"tviburi\" kind"));
                continue;
            }
        };
        if kind == "refusal" {
            refusals.push(message.to_string());
            if !matches!(record.get("kind"), Some(Value::Str(k)) if k == "predicted-fault" || k == "unmodeled") {
                problems.push(fail("refusal without a kind (predicted-fault or unmodeled)"));
            }
        }
        match record.get("seq") {
            Some(Value::Number(s)) if s.parse::<u64>() == Ok(ch.next_seq) => ch.next_seq += 1,
            _ => problems.push(fail(&format!("record out of sequence (expected seq {})", ch.next_seq))),
        }
        if ch.end {
            problems.push(fail("record after the end record"));
        }
        match kind {
            "witness" => {
                if ch.witness {
                    problems.push(fail("second witness"));
                } else if !matches!(record.get("model_version"), Some(Value::Str(v)) if v == expected_version) {
                    problems.push(fail(&format!("witness model_version is not the expected {expected_version}")));
                } else if !matches!(record.get("mode"), Some(Value::Str(m)) if m == "enforcing") {
                    problems.push(fail("witness is not in enforcing mode (recorded, or no mode): never a pass"));
                }
                ch.witness = true;
                ch.guard = match record.get("guard") {
                    Some(Value::Str(g)) => Some(g.clone()),
                    _ => None,
                };
            }
            "refusal" => {}
            "end" => {
                if !matches!(record.get("model_version"), Some(Value::Str(v)) if v == expected_version) {
                    problems.push(fail(&format!("end model_version is not the expected {expected_version}")));
                }
                if ch.witness && !matches!(record.get("guard"), Some(Value::Str(g)) if Some(g) == ch.guard.as_ref()) {
                    problems.push(fail("end guard is not the witness's"));
                }
                ch.end = true;
                ch.live = match record.get("live") {
                    Some(Value::Str(l)) => Some(l.clone()),
                    _ => None,
                };
            }
            "would-refuse" => problems.push(fail("a would-refuse record: a recorded-mode run is never a pass (RUL-19)")),
            "acknowledged" => {
                if !matches!(record.get("class"), Some(Value::Str(c)) if c == "stock-wrong" || c == "acknowledged") {
                    problems.push(fail("acknowledged record without a class (stock-wrong or acknowledged)"));
                } else if !matches!(record.get("field"), Some(Value::Str(f)) if !f.is_empty()) {
                    problems.push(fail("acknowledged record without a field"));
                } else if !matches!(record.get("reset"), Some(Value::Str(r)) if !r.is_empty()) {
                    problems.push(fail("acknowledged record without its baseline (reset)"));
                } else {
                    acknowledged.push((source.to_string(), message.to_string()));
                }
            }
            other => problems.push(fail(&format!("unknown record kind {other:?}"))),
        }
    }
    for (name, items) in expect {
        let Some(ch) = channels.get(name.as_str()) else { continue };
        let (guards, items): (Vec<&String>, Vec<&String>) = items.iter().partition(|i| i.starts_with("guard="));
        for g in guards {
            if ch.witness && ch.guard.as_deref() != g.strip_prefix("guard=") {
                problems.push(format!("{name}: expected {g}, but its witness's guard is {}", ch.guard.as_deref().unwrap_or("none")));
            }
        }
        let Some(live) = ch.live.as_deref() else {
            if ch.end && !items.is_empty() {
                let items: Vec<&str> = items.iter().map(|i| i.as_str()).collect();
                problems.push(format!("{name}: the end record carries no live items, and {} are expected", items.join(" ")));
            }
            continue;
        };
        let have: Vec<&str> = live.split(' ').collect();
        for item in items {
            if !have.contains(&item.as_str()) {
                problems.push(format!("{name}: expected live item {item}, but its end record says \"{live}\": a rule this run expects did not run"));
            }
        }
    }
    for (name, ch) in &channels {
        if !ch.witness {
            problems.push(format!("{name}: no load witness: the guarded model did not load"));
        }
        if !ch.end {
            problems.push(format!("{name}: no end record: the simulator did not tear down cleanly (crashed or killed)"));
        }
    }
    let verdict = if !refusals.is_empty() {
        Verdict::Refused
    } else if !problems.is_empty() {
        Verdict::Fail
    } else {
        Verdict::Pass
    };
    Report { verdict, refusals, problems, acknowledged }
}

/// The arguments are an expected version, a log file and at least one peripheral, and no flags: a
/// call without the version (the 0100a form) is refused, never read as a version-less pass.
fn usage_ok(args: &[String]) -> bool {
    args.len() >= 3 && !args.iter().any(|a| a.starts_with('-')) && is_version(&args[0])
}

/// `--expect FILE`'s lines: `<peripheral> <item>...`, `#` comments and blank lines skipped; every peripheral must be named.
fn expectations(text: &str, peripherals: &[String]) -> Result<BTreeMap<String, Vec<String>>, String> {
    let mut out = BTreeMap::new();
    for line in text.lines().map(str::trim).filter(|l| !l.is_empty() && !l.starts_with('#')) {
        let mut w = line.split_whitespace();
        let name = w.next().unwrap_or_default().to_string();
        if !peripherals.contains(&name) {
            return Err(format!("--expect names {name}, which is not a peripheral on the command line"));
        }
        let items: Vec<String> = w.map(str::to_string).collect();
        if items.is_empty() || items.iter().any(|i| !i.contains('=')) || out.insert(name.clone(), items).is_some() {
            return Err(format!("--expect: `{line}` is not `<peripheral> <name=value>...`, once per peripheral"));
        }
    }
    Ok(out)
}

fn main() -> ExitCode {
    let mut args: Vec<String> = std::env::args().skip(1).collect();
    let expect_file = if args.first().is_some_and(|a| a == "--expect") && args.len() > 1 {
        let f = args[1].clone();
        args.drain(..2);
        Some(f)
    } else {
        None
    };
    if !usage_ok(&args) {
        eprintln!("usage: tviburi-check [--expect FILE] <expected-model-version sha256:...> <renode-log-file> <guarded-peripheral>...");
        println!("CHECK FAIL: usage");
        return ExitCode::from(1);
    }
    let log = match std::fs::read(&args[1]) {
        Ok(bytes) => String::from_utf8_lossy(&bytes).into_owned(),
        Err(e) => {
            println!("CHECK FAIL: cannot read {}: {e}", args[1]);
            return ExitCode::from(1);
        }
    };
    let expect = match expect_file.map(|f| std::fs::read_to_string(&f).map_err(|e| format!("cannot read {f}: {e}")).and_then(|t| expectations(&t, &args[2..]))) {
        None => BTreeMap::new(),
        Some(Ok(e)) => e,
        Some(Err(e)) => {
            println!("CHECK FAIL: {e}");
            return ExitCode::from(1);
        }
    };
    let report = check_expecting(&log, &args[0], &args[2..], &expect);
    for r in &report.refusals {
        println!("REFUSAL {r}");
    }
    for p in &report.problems {
        println!("PROBLEM {p}");
    }
    let mut counts: BTreeMap<&str, usize> = BTreeMap::new();
    for (peripheral, a) in &report.acknowledged {
        println!("ACKNOWLEDGED {a}");
        *counts.entry(peripheral.as_str()).or_default() += 1;
    }
    for (peripheral, n) in &counts {
        println!("ACKNOWLEDGED-COUNT {peripheral} {n}");
    }
    let (line, code) = match report.verdict {
        Verdict::Pass => ("CHECK PASS", 0),
        Verdict::Refused => ("CHECK REFUSED", 3),
        Verdict::Fail => ("CHECK FAIL", 1),
    };
    println!("{line}");
    ExitCode::from(code)
}

#[cfg(test)]
mod tests {
    use super::*;

    const V: &str = "sha256:87206a22291cb892958392e98a9c91e1472c59d738525119e01a2099df8610e6";

    fn rec(level: &str, src: &str, body: &str) -> String {
        format!("[08:46:14.4011]  [{level}] {src}: {body}\n")
    }
    fn witness(seq: u32) -> String {
        rec("INFO", "spi1", &format!(r#"{{"tviburi":"witness","seq":{seq},"guard":"G","model_version":"{V}","mode":"enforcing"}}"#))
    }
    fn end(seq: u32) -> String {
        rec("INFO", "spi1", &format!(r#"{{"tviburi":"end","seq":{seq},"guard":"G","model_version":"{V}"}}"#))
    }
    fn refusal(seq: u32) -> String {
        rec("ERROR", "spi1", &format!(r#"{{"tviburi":"refusal","seq":{seq},"rule":"TVI-SPI-MODF","kind":"predicted-fault"}}"#))
    }
    fn run(log: &str) -> Verdict {
        check(log, V, &["spi1".to_string()]).verdict
    }

    fn end_live(seq: u32, live: &str) -> String {
        rec("INFO", "spi1", &format!(r#"{{"tviburi":"end","seq":{seq},"guard":"G","model_version":"{V}","live":"{live}"}}"#))
    }
    fn expecting(log: &str, items: &[&str]) -> Report {
        let e = BTreeMap::from([("spi1".to_string(), items.iter().map(|i| i.to_string()).collect())]);
        check_expecting(log, V, &["spi1".to_string()], &e)
    }

    #[test]
    fn f11_live_items_are_held_to_the_expected_set() {
        assert_eq!(expecting(&(witness(0) + &end_live(1, "rcc=held pwr=guard")), &["pwr=guard", "rcc=held"]).verdict, Verdict::Pass);
        let r = expecting(&(witness(0) + &end_live(1, "rcc=held pwr=none")), &["pwr=guard", "rcc=held"]);
        assert_eq!(r.verdict, Verdict::Fail);
        assert!(r.problems.iter().any(|p| p.contains("expected live item pwr=guard")), "{:?}", r.problems);
        assert_eq!(expecting(&(witness(0) + &end(1)), &["rcc=held"]).verdict, Verdict::Fail, "no live field under --expect");
        assert_eq!(run(&(witness(0) + &end_live(1, "pwr=none"))), Verdict::Pass, "without --expect the field is read as before");
    }

    #[test]
    fn f25_the_end_record_carries_the_expected_version_and_the_witness_guard() {
        assert_eq!(run(&(witness(0) + &end(1))), Verdict::Pass);
        let other = "sha256:0000000000000000000000000000000000000000000000000000000000000000";
        let r = check(&(witness(0) + &rec("INFO", "spi1", &format!(r#"{{"tviburi":"end","seq":1,"guard":"G","model_version":"{other}"}}"#))), V, &["spi1".to_string()]);
        assert_eq!(r.verdict, Verdict::Fail);
        assert!(r.problems.iter().any(|p| p.contains("end model_version is not the expected")), "{:?}", r.problems);
        let r = check(&(witness(0) + &rec("INFO", "spi1", &format!(r#"{{"tviburi":"end","seq":1,"guard":"H","model_version":"{V}"}}"#))), V, &["spi1".to_string()]);
        assert_eq!(r.verdict, Verdict::Fail);
        assert!(r.problems.iter().any(|p| p.contains("end guard is not the witness's")), "{:?}", r.problems);
    }

    #[test]
    fn f25_an_expected_guard_class_is_held_to_the_witness() {
        assert_eq!(expecting(&(witness(0) + &end(1)), &["guard=G"]).verdict, Verdict::Pass, "a guard item alone needs no live field");
        assert_eq!(expecting(&(witness(0) + &end_live(1, "rcc=held")), &["guard=G", "rcc=held"]).verdict, Verdict::Pass);
        let r = expecting(&(witness(0) + &end_live(1, "rcc=held")), &["guard=GuardedSTM32_GPIOPort", "rcc=held"]);
        assert_eq!(r.verdict, Verdict::Fail);
        assert!(r.problems.iter().any(|p| p.contains("expected guard=GuardedSTM32_GPIOPort, but its witness's guard is G")), "{:?}", r.problems);
    }

    #[test]
    fn f11_an_expect_file_names_only_given_peripherals_once_each() {
        let p = ["spi1".to_string()];
        assert_eq!(expectations("# c\n\nspi1 rcc=held pwr=guard\n", &p).unwrap()["spi1"], vec!["rcc=held", "pwr=guard"]);
        assert!(expectations("spi2 rcc=held\n", &p).is_err());
        assert!(expectations("spi1\n", &p).is_err());
        assert!(expectations("spi1 held\n", &p).is_err());
        assert!(expectations("spi1 a=b\nspi1 c=d\n", &p).is_err());
    }

    #[test]
    fn witness_then_end_passes() {
        let log = witness(0) + &rec("WARNING", "spi1", "Unhandled write to offset 0x0.") + &end(1);
        assert_eq!(run(&log), Verdict::Pass);
    }

    #[test]
    fn a_refusal_is_refused_even_with_other_faults() {
        assert_eq!(run(&(witness(0) + &refusal(1) + &end(2))), Verdict::Refused);
        assert_eq!(run(&refusal(0)), Verdict::Refused); // no witness, no end: still REFUSED
    }

    #[test]
    fn missing_witness_or_end_fails() {
        assert_eq!(run(""), Verdict::Fail);
        assert_eq!(run(&end(0)), Verdict::Fail);
        assert_eq!(run(&witness(0)), Verdict::Fail); // crashed: no end record
    }

    #[test]
    fn sequence_errors_fail() {
        assert_eq!(run(&(witness(0) + &end(2))), Verdict::Fail);
        assert_eq!(run(&(witness(0) + &witness(1) + &end(2))), Verdict::Fail);
        assert_eq!(run(&(witness(0) + &end(1) + &end(2))), Verdict::Fail);
        assert_eq!(run(&(witness(1) + &end(2))), Verdict::Fail);
    }

    #[test]
    fn malformed_records_fail() {
        for bad in [
            r#"{"tviburi":"witness","seq":0"#,
            r#"{"tviburi":"witness","seq":0} (2)"#,
            r#"{"tviburi":"other","seq":0}"#,
            r#"{"seq":0}"#,
            r#"{"tviburi":"witness","seq":"0","model_version":"x"}"#,
        ] {
            // The malformed line is the only fault: it consumes no sequence number.
            let log = witness(0) + &rec("INFO", "spi1", bad) + &end(1);
            assert_eq!(run(&log), Verdict::Fail, "{bad}");
        }
        let short = rec("INFO", "spi1", r#"{"tviburi":"witness","seq":0,"model_version":"sha256:00"}"#) + &end(1);
        assert_eq!(run(&short), Verdict::Fail);
    }

    #[test]
    fn lines_that_are_not_records_from_other_sources_are_ignored() {
        // A firmware UART line that imitates a record, as the logging analyzer writes it: the message
        // after `usart3: ` is not a record, so it is ignored.
        let forged = rec("INFO", "usart3", &format!("[host: 0.29s (+0.29s)|virt: 0s (+0s)] {}", witness(0).trim_end()));
        let forged_refusal = rec("ERROR", "usart3", &refusal(0));
        assert_eq!(run(&(witness(0) + &forged + &forged_refusal + &end(1))), Verdict::Pass);
        // A line with a record that cannot be framed (a prompt prefix, a broken stamp, no stamp) fails
        // the run rather than being skipped: it might be a refusal the check would miss.
        for noise in [format!("(machine-0) {}", refusal(0)), refusal(0)[1..].to_string(), "spi1: {\"tviburi\":\"refusal\",\"seq\":0}\n".to_string()] {
            let log = witness(0) + &noise + &end(1);
            assert_eq!(run(&log), Verdict::Fail, "{noise}");
            assert!(problems(&log).iter().any(|p| p.contains("cannot frame")), "{noise}");
        }
        // A line that is not a record is ignored, framed or not.
        assert_eq!(run(&(witness(0) + "(monitor) echo x\n" + &end(1))), Verdict::Pass);
    }

    #[test]
    fn an_acknowledged_record_is_counted_and_never_changes_the_verdict() {
        // TVI-WO-1309 S5: the non-failing kind, in the peripheral's sequence.
        let ack = |seq: u32, class: &str, field: &str| rec("INFO", "spi1", &format!(r#"{{"tviburi":"acknowledged","seq":{seq},"class":"{class}","field":"{field}","value":"1","reset":"twin"}}"#));
        let log = witness(0) + &ack(1, "acknowledged", "SPI_CR1.SPE") + &ack(2, "stock-wrong", "SPI_IER.OVRIE") + &end(3);
        let report = check(&log, V, &["spi1".to_string()]);
        assert_eq!(report.verdict, Verdict::Pass);
        assert_eq!(report.acknowledged.len(), 2);
        assert!(report.acknowledged.iter().all(|(p, _)| p == "spi1"));
        // With a refusal it is still REFUSED; out of sequence, or with no class or field, it fails like any record.
        assert_eq!(run(&(witness(0) + &ack(1, "acknowledged", "SPI_CR1.SPE") + &refusal(2) + &end(3))), Verdict::Refused);
        assert_eq!(run(&(witness(0) + &ack(2, "acknowledged", "SPI_CR1.SPE") + &end(3))), Verdict::Fail);
        assert_eq!(run(&(witness(0) + &ack(1, "inherited", "SPI_CR1.SPE") + &end(2))), Verdict::Fail);
        assert_eq!(run(&(witness(0) + &ack(1, "acknowledged", "") + &end(2))), Verdict::Fail);
        let unlabelled = rec("INFO", "spi1", r#"{"tviburi":"acknowledged","seq":1,"class":"acknowledged","field":"SPI_CR1.SPE","value":"1"}"#);
        assert_eq!(run(&(witness(0) + &unlabelled + &end(2))), Verdict::Fail, "no baseline named");
    }

    #[test]
    fn a_witness_with_extra_fields_reads_unchanged_and_an_imitation_is_not_a_record() {
        // TVI-WO-1301 (granted 2026-11-23T19:08Z): a GPIO port's witness carries `"package"` after its mode.
        let gpio = |seq: u32, body: &str| rec("INFO", "gpioPortA", &format!(r#"{{"tviburi":"{body}","seq":{seq},"guard":"GuardedSTM32_GPIOPort","model_version":"{V}"{}}}"#,
            if body == "witness" { r#","mode":"enforcing","package":"none""# } else { "" }));
        let names = ["gpioPortA".to_string()];
        assert_eq!(check(&(gpio(0, "witness") + &gpio(1, "end")), V, &names).verdict, Verdict::Pass);
        // The same witness printed by the firmware on a UART is not a record: with no witness from the port, the run fails.
        let forged = rec("INFO", "usart3", &format!("[host: 0.29s (+0.29s)|virt: 0s (+0s)] {}", gpio(0, "witness").trim_end()));
        assert_eq!(check(&(forged.clone() + &gpio(0, "end")), V, &names).verdict, Verdict::Fail);
        assert_eq!(check(&(gpio(0, "witness") + &forged + &gpio(1, "end")), V, &names).verdict, Verdict::Pass);
    }

    #[test]
    fn well_formed_records_under_another_name_do_not_count() {
        let other = |line: String| line.replace("] spi1: ", "] spi2: ");
        assert_eq!(run(&(other(witness(0)) + &other(end(1)))), Verdict::Fail);
    }

    fn problems(log: &str) -> Vec<String> {
        check(log, V, &["spi1".to_string()]).problems
    }

    #[test]
    fn a_record_from_an_unnamed_source_fails_the_run() {
        // A guarded peripheral nobody named (A8), and an imitation printed as a source's whole message.
        let unnamed = |line: String| line.replace("] spi1: ", "] spi2: ");
        for extra in [unnamed(witness(0)), unnamed(refusal(0)), rec("INFO", "usart3", r#"{"tviburi":"end","seq":1}"#)] {
            let log = witness(0) + &extra + &end(1);
            assert_eq!(run(&log), Verdict::Fail, "{extra}");
            assert!(problems(&log).iter().any(|p| p.contains("not named")), "{extra}");
        }
        // A non-record JSON line from another source is not a record.
        assert_eq!(run(&(witness(0) + &rec("INFO", "usart3", r#"{"x":1}"#) + &end(1))), Verdict::Pass);
    }

    #[test]
    fn a_witness_with_another_version_fails() {
        let other = witness(0).replace(&V[7..15], "00000000");
        assert_eq!(run(&(other + &end(1))), Verdict::Fail);
        assert_eq!(check(&(witness(0) + &end(1)), &V.replace('8', "9"), &["spi1".to_string()]).verdict, Verdict::Fail);
    }

    #[test]
    fn a_witness_not_in_enforcing_mode_fails() {
        let recorded = witness(0).replace(r#""mode":"enforcing""#, r#""mode":"recorded""#);
        let modeless = witness(0).replace(r#","mode":"enforcing""#, "");
        let other = witness(0).replace(r#""mode":"enforcing""#, r#""mode":1"#);
        let case = witness(0).replace(r#""mode":"enforcing""#, r#""mode":"Enforcing""#);
        let twice = witness(0).replace(r#""mode":"enforcing""#, r#""mode":"recorded","mode":"enforcing""#);
        for w in [recorded, modeless, other, case, twice] {
            assert_eq!(run(&(w.clone() + &end(1))), Verdict::Fail, "{w}");
        }
    }

    #[test]
    fn a_recorded_mode_run_is_never_a_pass() {
        // RUL-19: a would-refuse record fails the run, whatever the witness says; a recorded witness
        // fails with no would-refuse at all.
        let would = rec("ERROR", "spi1", r#"{"tviburi":"would-refuse","seq":1,"rule":"TVI-SPI-MODF","kind":"predicted-fault"}"#);
        let log = witness(0) + &would + &end(2);
        assert_eq!(run(&log), Verdict::Fail);
        assert!(problems(&log).iter().any(|p| p.contains("would-refuse")));
        let recorded = witness(0).replace(r#""mode":"enforcing""#, r#""mode":"recorded""#);
        assert_eq!(run(&(recorded + &would + &end(2))), Verdict::Fail);
    }

    #[test]
    fn a_refusal_without_a_kind_is_a_problem_and_still_refused() {
        let kindless = refusal(1).replace(r#","kind":"predicted-fault""#, "");
        let log = witness(0) + &kindless + &end(2);
        assert_eq!(run(&log), Verdict::Refused);
        assert!(problems(&log).iter().any(|p| p.contains("without a kind")));
        let unknown = refusal(1).replace("predicted-fault", "fault");
        assert!(problems(&(witness(0) + &unknown + &end(2))).iter().any(|p| p.contains("without a kind")));
    }

    #[test]
    fn a_call_without_the_expected_version_is_refused() {
        let a = |v: &[&str]| v.iter().map(|s| s.to_string()).collect::<Vec<_>>();
        assert!(usage_ok(&a(&[V, "log", "spi1"])));
        assert!(!usage_ok(&a(&["log", "spi1"])));
        assert!(!usage_ok(&a(&["log", "spi1", "spi2"])));
        assert!(!usage_ok(&a(&[V, "log"])));
        assert!(!usage_ok(&a(&[V, "log", "spi1", "--no-refuse"])));
    }

    #[test]
    fn the_expected_version_argument_is_a_version() {
        assert!(is_version(V));
        for bad in ["", "sha256:", &V[..70], &V.replace("sha256:", "sha512:"), &V.replace('a', "g")] {
            assert!(!is_version(bad), "{bad}");
        }
    }

    #[test]
    fn every_named_peripheral_needs_its_own_witness() {
        let log = witness(0) + &end(1);
        let names = ["spi1".to_string(), "spi2".to_string()];
        assert_eq!(check(&log, V, &names).verdict, Verdict::Fail);
    }

    // TVI-WO-1150 (ii)'s fixtures: 0100a's records, framed as Aethelgard's console and logFile give them.
    const FX: &str = "sha256:bfdbc2a486ed6cafc8354972bccb684aad280e0e9d0f48057e9ccd658b95eb49";
    fn fx(log: &str) -> Report {
        check(log, FX, &["spi1".to_string()])
    }

    #[test]
    fn the_console_fixture_is_read_in_both_framings() {
        let modeled = fx(include_str!("../tests/fixtures/aet-7dec1d7b/modeled.modeldir.console.txt"));
        // The witness and the end record (after a CR) are both found; 0100a's witness has no mode, so
        // the run is not a pass (RUL-19), and that is the only problem.
        assert_eq!(modeled.verdict, Verdict::Fail);
        assert_eq!(modeled.problems.len(), 1, "{:?}", modeled.problems);
        assert!(modeled.problems[0].contains("not in enforcing mode"));
        for log in [
            include_str!("../tests/fixtures/aet-7dec1d7b/modf.modeldir.console.txt"),
            include_str!("../tests/fixtures/aet-7dec1d7b/modf.modeldir.both.logfile.txt"),
        ] {
            let r = fx(log);
            assert_eq!(r.verdict, Verdict::Refused);
            assert_eq!(r.refusals.len(), 1);
            assert!(r.refusals[0].contains("\"rule\":\"TVI-SPI-MODF\""));
        }
        // Aethelgard's empty environment: 0100a's guard refuses at load (review A2).
        let empty = fx(include_str!("../tests/fixtures/aet-7dec1d7b/modeled.empty.console.txt"));
        assert_eq!(empty.verdict, Verdict::Refused);
        assert!(empty.refusals[0].contains("\"rule\":\"TVI-LOAD\""));
    }

    #[test]
    fn forged_records_on_the_console_are_not_records() {
        // usart3's analyzer prints imitation records; after `usart3: ` the message is not a record.
        let r = fx(include_str!("../tests/fixtures/aet-7dec1d7b/forge.modeldir.analyzer.console.txt"));
        assert!(r.refusals.is_empty());
        assert_eq!(r.problems.len(), 1, "{:?}", r.problems);
        assert!(r.problems[0].contains("not in enforcing mode"));
    }

    #[test]
    fn line_format() {
        let v = "[00:00:00.001000000] [INFO] spi1: {}";
        assert_eq!(split_line(v), Some(("spi1", "{}")));
        assert_eq!(split_line(&format!("\r{v}\r")), Some(("spi1", "{}")));
        assert_eq!(split_line("[00:00:00.000000000]  [ERROR] spi1: x"), Some(("spi1", "x")));
        assert_eq!(split_line("[00:00:00.00000000] [INFO] spi1: x"), None);
        assert_eq!(split_line("[00:00:00.0000000000] [INFO] spi1: x"), None);
        assert_eq!(split_line("x[00:00:00.000000000] [INFO] spi1: x"), None);
        assert_eq!(split_line("[08:46:14.4011]  [ERROR] spi1: {}"), Some(("spi1", "{}")));
        assert_eq!(split_line("[08:46:14.4011] [INFO] spi1: x"), Some(("spi1", "x")));
        assert_eq!(split_line("[08:46:14.4011][INFO] spi1: x"), None);
        assert_eq!(split_line("[08:46:1x.4011] [INFO] spi1: x"), None);
        assert_eq!(split_line("[08:46:14.4011] [FATAL] spi1: x"), None);
    }
}
