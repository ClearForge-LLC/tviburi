//! `tviburi-budget RUNS.tsv`: TVI-WO-1201's memory budget, judged (`RUL-14`: a gate's arithmetic is a program;
//! ruled 2026-11-24T01:05Z). `tests/1301/ci-memory.sh` boots ArduPilot on main's one file and on the branch's, in
//! one CI job, and writes one row per boot: the facts it sampled, never a verdict. This program decides whether
//! each boot counts, computes the two medians and their difference, and refuses by name:
//!   failed-boot    a boot that does not count, on either side; it is never dropped from a median unnoticed
//!   too-few-boots  fewer than 5 boots on a side, or no boot that counts
//!   ceiling        a branch boot over 1,572,864 KiB, the consumer's ceiling (Aethelgard `RUL-13` as amended
//!                  2026-11-23)
//!   budget         the branch's window median more than 32 MiB over main's (Scotty, 2026-11-23 evening); claimed only
//!                  when no side refuses `spread`, which leaves the medians advisory (TVI-WO-1310b, ruled 2026-12-24T19:19Z)
//!   spread         a side whose window is not a strict majority of its counted boots, so a 32 MiB step cannot be told
//!                  from noise (TVI-WO-1300d F14: with Renode's stdin on a held pipe the boot's spread fell from 81 to 7 MiB)
//! A side's window (TVI-WO-1310b, ruled 2026-12-24T19:19Z): the 32 MiB (the budget) that holds the most of its counted boots,
//! ties to the lower. Each side is judged by its window's median, and a boot outside it is named (`NOTE outside-window`),
//! never dropped unnoticed. The judged number sits on levels about 48 MiB apart (an RssAnon step under background GC off:
//! 7 of 70 boots on the EPYC 9V45, 49 of 70 on Furnace; spike/1310/STEP.md, the common level glibc's malloc arenas), and
//! one high boot of five refused `spread` that the window's median resolves (#109, CI job 159542779679). The window replaces
//! 1310's floor band (its side's lowest boot plus 32 MiB), which let one low boot become a side's whole median (CI jobs
//! 159627704233 and 159652231833). Its known limit: a main that draws only high boots against a real +33 MiB branch passes
//! under every rule, this one included; the step (48 MiB) is larger than the budget (32 MiB). The window's own: when the
//! two sides' majorities sit on different levels of the step, it claims a false `budget` where the floor refused `spread`
//! (CI job 159299291520, +48,696 KiB with no change).
//! The number judged for each boot (TVI-WO-1310, reversing the 2026-12-07T02:41Z ruling that VmHWM is a column, not
//! judged): the larger of `peak_kib`, the sampled peak (the matched processes' VmRSS summed, every 0.1 s), and
//! `vmhwm_kib`, the largest VmHWM (one process's own kernel high-water mark) the sampler read. On a 4-core CI runner the sampler missed the high-water
//! by up to 31 MiB, and `spread` refused that miss, not memory (#104, CI job 159421010373; spike/1310). The larger, not
//! VmHWM alone: with one process (each of spike/1310's 220 boots) VmHWM bounds every sample; with more, the sum may exceed it.
//! A counted boot with no VmHWM is judged at its sampled peak, and the report names it (`NOTE no-vmhwm`).
//! A boot counts only if a peak was sampled, Renode reached the boot's end exactly once, at least one witness
//! reports the release of the boot's own side and none another, and, on the branch, no GPIO would-refuse.
//! Usage: `tviburi-budget RUNS.tsv MODEL`, MODEL being the runner's CPU, /proc/cpuinfo's first `model name`. On a model
//! that not-judged.txt lists (TVI-WO-1310c, ruled 2026-12-25T02:15Z), the judge judges nothing: it prints only
//! `NOT JUDGED: runner class MODEL, where main's early spike masks about 200 MiB of later growth (1310c-F1)` and exits 3,
//! never a PASS. A gate that judged nothing counts for nothing.
//! Exit 0: PASS. Exit 1: refused. Exit 2: the table cannot be read, or no MODEL, which fails the step too. Exit 3: NOT JUDGED.
use std::process::ExitCode;

const MIN_BOOTS: usize = 5;
const CEILING_KIB: u64 = 1_572_864;
const BUDGET_KIB: i64 = 32 * 1024;
/// The runner classes not judged: not-judged.txt, one model a line, `#` a comment.
const NOT_JUDGED: &str = include_str!("../not-judged.txt");
/// The columns the judge reads, by header name; the table may carry others (the peak's breakdown), which it ignores.
const COLUMNS: [&str; 8] = ["side", "run", "peak_kib", "vmhwm_kib", "boot_end", "witnesses_own", "witnesses_other", "would_refuse"];

#[derive(Clone, Copy, Debug, PartialEq)]
enum Side {
    Main,
    Branch,
}

impl Side {
    fn name(self) -> &'static str {
        match self {
            Side::Main => "main",
            Side::Branch => "branch",
        }
    }
}

#[derive(Clone, Debug)]
struct Boot {
    side: Side,
    run: u32,
    /// None: no peak was sampled.
    peak_kib: Option<u64>,
    /// None: no VmHWM was read.
    vmhwm_kib: Option<u64>,
    boot_end: u32,
    witnesses_own: u32,
    witnesses_other: u32,
    would_refuse: u32,
}

impl Boot {
    /// What the judge weighs: the sampled peak or VmHWM, whichever is larger.
    fn peak(&self) -> Option<u64> {
        self.peak_kib.max(self.vmhwm_kib)
    }
    /// Why this boot does not count; empty if it counts.
    fn faults(&self) -> Vec<String> {
        let mut f = Vec::new();
        if self.peak_kib.unwrap_or(0) == 0 {
            f.push("no peak sampled".to_string());
        }
        if self.boot_end != 1 {
            f.push(format!("boot end {}", self.boot_end));
        }
        if self.witnesses_own == 0 {
            f.push("no witness of its release".to_string());
        }
        if self.witnesses_other != 0 {
            f.push(format!("{} witnesses of another release", self.witnesses_other));
        }
        if self.side == Side::Branch && self.would_refuse != 0 {
            f.push(format!("{} GPIO would-refuse", self.would_refuse));
        }
        f
    }
}

fn parse(text: &str) -> Result<Vec<Boot>, String> {
    let mut lines = text.lines().enumerate().filter(|(_, l)| !l.trim().is_empty());
    let (_, header) = lines.next().ok_or("an empty table: no header")?;
    let names: Vec<&str> = header.split('\t').collect();
    let mut at = [0usize; COLUMNS.len()];
    for (i, c) in COLUMNS.iter().enumerate() {
        at[i] = names.iter().position(|n| n == c).ok_or_else(|| format!("the header has no column `{c}`"))?;
    }
    let mut boots = Vec::new();
    for (n, line) in lines {
        let f: Vec<&str> = line.split('\t').collect();
        if f.len() != names.len() {
            return Err(format!("line {}: {} fields, the header has {}", n + 1, f.len(), names.len()));
        }
        let num = |i: usize| -> Result<u32, String> {
            f[at[i]].parse().map_err(|_| format!("line {}: `{}` is `{}`, not a count", n + 1, COLUMNS[i], f[at[i]]))
        };
        let side = match f[at[0]] {
            "main" => Side::Main,
            "branch" => Side::Branch,
            s => return Err(format!("line {}: side `{s}`, neither main nor branch", n + 1)),
        };
        let kib = |i: usize| -> Result<Option<u64>, String> {
            match f[at[i]] {
                "" => Ok(None),
                p => p.parse().map(Some).map_err(|_| format!("line {}: {} is `{p}`, not KiB", n + 1, COLUMNS[i])),
            }
        };
        boots.push(Boot {
            side,
            run: num(1)?,
            peak_kib: kib(2)?,
            vmhwm_kib: kib(3)?,
            boot_end: num(4)?,
            witnesses_own: num(5)?,
            witnesses_other: num(6)?,
            would_refuse: num(7)?,
        });
    }
    Ok(boots)
}

/// The median of a side's window; for an even count, the mean of the middle two, rounded down.
fn median(mut v: Vec<u64>) -> Option<u64> {
    v.sort_unstable();
    let n = v.len();
    match n {
        0 => None,
        _ if n % 2 == 1 => Some(v[n / 2]),
        _ => Some((v[n / 2 - 1] + v[n / 2]) / 2),
    }
}

struct Verdict {
    /// (refusal name, its line), in the order found.
    refusals: Vec<(&'static str, String)>,
    medians: Option<(u64, u64)>,
    /// The boots judged at their sampled peak, having no VmHWM.
    no_vmhwm: Vec<String>,
    /// The counted boots outside their side's window.
    outside: Vec<String>,
}

fn judge(boots: &[Boot]) -> Verdict {
    let mut refusals = Vec::new();
    for b in boots {
        let f = b.faults();
        if !f.is_empty() {
            refusals.push(("failed-boot", format!("{} boot {} does not count ({})", b.side.name(), b.run, f.join("; "))));
        }
    }
    let (mut med, mut outside) = ([None, None], Vec::new());
    for (k, side) in [Side::Main, Side::Branch].into_iter().enumerate() {
        let n = boots.iter().filter(|b| b.side == side).count();
        if n < MIN_BOOTS {
            refusals.push(("too-few-boots", format!("{} has {n} boots, at least {MIN_BOOTS} are needed", side.name())));
        }
        let counted: Vec<(u32, u64)> = boots.iter().filter(|b| b.side == side && b.faults().is_empty()).filter_map(|b| Some((b.run, b.peak()?))).collect();
        let mut starts: Vec<u64> = counted.iter().map(|c| c.1).collect();
        starts.sort_unstable();
        let (min, max) = (starts.first().copied().unwrap_or(0), starts.last().copied().unwrap_or(0));
        // The window starts at a counted boot (any fullest window slides up to its lowest boot); ascending, a tie keeps the lower.
        let inside = |lo: u64, p: u64| p >= lo && p - lo <= BUDGET_KIB as u64;
        let size = |lo: u64| counted.iter().filter(|c| inside(lo, c.1)).count();
        let lo = starts.iter().fold((0, min), |best, &s| if size(s) > best.0 { (size(s), s) } else { best }).1;
        let (window, out): (Vec<&(u32, u64)>, Vec<_>) = counted.iter().partition(|c| inside(lo, c.1));
        let hi = lo + BUDGET_KIB as u64;
        if 2 * window.len() <= counted.len() && !counted.is_empty() {
            refusals.push(("spread", format!("{}'s fullest 32 MiB window ({lo}-{hi} KiB) holds {} of its {} counted peaks, not a strict majority; they span {min}-{max} KiB", side.name(), window.len(), counted.len())));
        }
        outside.extend(out.iter().map(|c| format!("{} boot {} at {} KiB, outside its side's window ({lo}-{hi} KiB), left out of its median", side.name(), c.0, c.1)));
        med[k] = median(window.iter().map(|c| c.1).collect());
        if med[k].is_none() {
            refusals.push(("too-few-boots", format!("no boot on {} counts, so it has no median", side.name())));
        }
    }
    for b in boots.iter().filter(|b| b.side == Side::Branch) {
        if let Some(p) = b.peak().filter(|&p| p > CEILING_KIB) {
            refusals.push(("ceiling", format!("branch boot {} peaked at {p} KiB, over {CEILING_KIB} KiB", b.run)));
        }
    }
    let medians = med[0].zip(med[1]);
    if let Some((m, b)) = medians.filter(|_| !refusals.iter().any(|r| r.0 == "spread")) {
        let d = b as i64 - m as i64;
        if d > BUDGET_KIB {
            refusals.push(("budget", format!("the branch's median is {d} KiB over main's, more than {BUDGET_KIB} KiB (32 MiB)")));
        }
    }
    let no_vmhwm = boots.iter().filter(|b| b.vmhwm_kib.unwrap_or(0) == 0 && b.faults().is_empty()).map(|b| format!("{} boot {}", b.side.name(), b.run)).collect();
    Verdict { refusals, medians, no_vmhwm, outside }
}

fn report(v: &Verdict) -> Vec<String> {
    let mut out: Vec<String> = v.no_vmhwm.iter().map(|b| format!("NOTE no-vmhwm: {b} has no VmHWM, judged at its sampled peak")).collect();
    out.extend(v.outside.iter().map(|b| format!("NOTE outside-window: {b}")));
    out.extend(v.refusals.iter().map(|(name, line)| format!("REFUSE {name}: {line}")));
    if let Some((m, b)) = v.medians {
        let d = b as i64 - m as i64;
        let advisory = if v.refusals.iter().any(|r| r.0 == "spread") { " (advisory: `spread` refused, so no budget is claimed)" } else { "" };
        out.push(format!("MEDIANS main {m} KiB, branch {b} KiB, difference {d} KiB ({:+.1} MiB){advisory}", d as f64 / 1024.0));
    }
    if v.refusals.is_empty() {
        out.push(format!(
            "PASS: every boot counts, every branch boot at or under {CEILING_KIB} KiB, the window median within 32 MiB of main's"
        ));
    }
    out
}

/// The models a list in not-judged.txt's form holds: each line trimmed at both ends, and then neither empty nor a `#` comment
/// (tests/1201/runner-class.sh reads it by the same rule).
fn listed(list: &str) -> impl Iterator<Item = &str> {
    list.lines().map(str::trim).filter(|l| !l.is_empty() && !l.starts_with('#'))
}

/// The NOT JUDGED line for a model that LIST holds; None for any other, an empty one included. The list is an argument, so the
/// tests hold this rule with a list of their own once not-judged.txt is empty (TVI-WO-1310d; the review of #116).
fn not_judged(list: &str, model: &str) -> Option<String> {
    listed(list).any(|l| l == model).then(|| {
        format!("NOT JUDGED: runner class {model}, where main's early spike masks about 200 MiB of later growth (1310c-F1)")
    })
}

/// What main prints, and its exit code: NOT JUDGED (3) on a runner class LIST holds, otherwise the verdict (0 or 1).
fn verdict(boots: &[Boot], list: &str, model: &str) -> (Vec<String>, u8) {
    if let Some(line) = not_judged(list, model) {
        return (vec![line], 3);
    }
    let v = judge(boots);
    (report(&v), if v.refusals.is_empty() { 0 } else { 1 })
}

/// The runner's model from the command line (`tviburi-budget RUNS.tsv MODEL`): exactly two arguments, MODEL trimmed at both
/// ends and not empty. None is a usage error, exit 2.
fn model_arg(args: &[String]) -> Option<&str> {
    let [_, _, model] = args else { return None };
    Some(model.trim()).filter(|m| !m.is_empty())
}

/// The verdict on the list this judge ships, not-judged.txt: what main prints.
fn verdict_shipped(boots: &[Boot], model: &str) -> (Vec<String>, u8) {
    verdict(boots, NOT_JUDGED, model)
}

fn main() -> ExitCode {
    let args: Vec<String> = std::env::args().collect();
    let Some(model) = model_arg(&args) else {
        eprintln!("usage: tviburi-budget RUNS.tsv MODEL (the runner's CPU model, from /proc/cpuinfo)");
        return ExitCode::from(2);
    };
    let boots = match std::fs::read_to_string(&args[1]).map_err(|e| format!("{}: {e}", args[1])).and_then(|t| parse(&t)) {
        Ok(b) => b,
        Err(e) => {
            eprintln!("tviburi-budget: {e}");
            return ExitCode::from(2);
        }
    };
    let (lines, code) = verdict_shipped(&boots, model);
    for line in lines {
        println!("{line}");
    }
    ExitCode::from(code)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn boot(side: Side, run: u32, peak: u64) -> Boot {
        Boot { side, run, peak_kib: Some(peak), vmhwm_kib: Some(peak), boot_end: 1, witnesses_own: 14, witnesses_other: 0, would_refuse: 0 }
    }
    /// `k` boots on a side at `peak` KiB each, numbered from `from`.
    fn rows(side: Side, peak: u64, k: u32, from: u32) -> Vec<Boot> {
        (from..from + k).map(|r| boot(side, r, peak)).collect()
    }
    fn names(boots: &[Boot]) -> Vec<&'static str> {
        let mut n: Vec<_> = judge(boots).refusals.iter().map(|r| r.0).collect();
        n.sort_unstable();
        n.dedup();
        n
    }
    /// Boots 1..5 a side from (sampled peak, VmHWM) pairs, as a CI log gives them.
    fn pairs(main: &[(u64, u64)], branch: &[(u64, u64)]) -> Vec<Boot> {
        let at = |side, v: &[(u64, u64)]| -> Vec<Boot> {
            v.iter().enumerate().map(|(i, &(p, h))| Boot { vmhwm_kib: Some(h), ..boot(side, i as u32 + 1, p) }).collect()
        };
        [at(Side::Main, main), at(Side::Branch, branch)].concat()
    }
    fn both(main: u64, branch: u64) -> Vec<Boot> {
        [rows(Side::Main, main, 5, 1), rows(Side::Branch, branch, 5, 1)].concat()
    }

    // TVI-WO-1300d F14, as TVI-WO-1310b rules it (19:19Z): a side whose fullest window holds no strict majority refuses;
    // one whose window does, not. (Re-planted from 1310's 3 high of 5, which is now a majority window.)
    const STEP: u64 = 32 * 1024 + 1;   // just outside a window
    #[test]
    fn a_spread_wider_than_the_budget_refuses() {
        let l = 588_000;
        let mut b = both(l, 590_000);
        for (x, up) in b[..5].iter_mut().zip([0, 0, 1, 1, 2]) {
            x.peak_kib = Some(l + up * STEP);   // three levels: the fullest window holds 2 of 5
        }
        assert_eq!(names(&b), ["spread"]);
        b[4].peak_kib = Some(l + STEP + 32 * 1024);   // the top boot joins the middle window, which now holds 3 of 5
        assert!(names(&b).is_empty());
        let mut b = both(l, 590_000);
        for x in &mut b[..3] {
            x.peak_kib = Some(l + STEP);
        }
        b.push(boot(Side::Main, 6, l));   // 3 of 6 in each of two windows: half is not a majority
        assert_eq!(names(&b), ["spread"]);
    }

    // The four the ruling names.
    #[test]
    fn planted_64_mib_is_refused_by_budget_alone() {
        // CI 45294287114's medians: main 784,572 KiB, the planted branch 850,368 KiB.
        let b = both(784_572, 850_368);
        assert_eq!(names(&b), ["budget"]);
        assert_eq!(judge(&b).medians, Some((784_572, 850_368)));
    }
    #[test]
    fn main_against_main_passes_near_zero() {
        // CI 45294287114's gate: every boot, main 784,420 and branch 785,552 at the median.
        let m = [777_620, 781_080, 784_784, 784_676, 784_420];
        let b = [804_196, 785_552, 784_300, 780_768, 803_760];
        let mut boots: Vec<Boot> = m.iter().enumerate().map(|(i, &p)| boot(Side::Main, i as u32 + 1, p)).collect();
        boots.extend(b.iter().enumerate().map(|(i, &p)| boot(Side::Branch, i as u32 + 1, p)));
        let v = judge(&boots);
        assert!(v.refusals.is_empty());
        assert_eq!(v.medians, Some((784_420, 785_552)));
        assert!(report(&v).last().unwrap().starts_with("PASS"));
    }
    #[test]
    fn a_boot_with_no_sample_fails_and_is_not_a_low_peak() {
        let mut b = both(1_000_000, 1_000_000);
        b[9].peak_kib = None;
        assert_eq!(names(&b), ["failed-boot"]);
        let mut b = both(1_000_000, 1_000_000);
        b[9].peak_kib = Some(0);
        assert_eq!(names(&b), ["failed-boot"]);
    }
    #[test]
    fn fewer_than_5_boots_is_refused() {
        let b = [rows(Side::Main, 1_000_000, 4, 1), rows(Side::Branch, 1_000_000, 4, 1)].concat();
        assert_eq!(names(&b), ["too-few-boots"]);
        assert_eq!(names(&rows(Side::Main, 1_000_000, 5, 1)), ["too-few-boots"]);
    }

    // The boundaries.
    #[test]
    fn budget_at_32_mib_passes_and_1_kib_over_refuses() {
        assert!(names(&both(1_000_000, 1_032_768)).is_empty());
        assert_eq!(names(&both(1_000_000, 1_032_769)), ["budget"]);
    }
    #[test]
    fn ceiling_exact_passes_and_1_kib_over_refuses() {
        assert!(names(&both(1_572_864, 1_572_864)).is_empty());
        let mut b = both(1_550_000, 1_550_000);
        b[9].peak_kib = Some(1_572_865);
        assert_eq!(names(&b), ["ceiling"]);
    }
    #[test]
    fn a_main_boot_over_the_ceiling_is_not_the_branchs() {
        let mut b = both(1_560_000, 1_550_000);
        b[0].peak_kib = Some(1_580_000);   // over the ceiling, within the spread (F14)
        assert!(names(&b).is_empty());
    }

    // The median, not the mean or an extreme.
    #[test]
    fn the_median_decides() {
        let mut b = rows(Side::Main, 1_000_000, 5, 1);
        b.extend(rows(Side::Branch, 1_000_000, 3, 1));
        b.extend(rows(Side::Branch, 1_030_000, 2, 4));   // within the spread (F14), so the median alone decides
        assert!(names(&b).is_empty(), "two high boots of five do not move the median");
        let mut b = rows(Side::Main, 1_000_000, 5, 1);
        b.extend(rows(Side::Branch, 1_010_000, 2, 1));
        b.extend(rows(Side::Branch, 1_040_000, 3, 3));
        assert_eq!(names(&b), ["budget"], "three high boots of five do");
    }
    #[test]
    fn median_of_an_even_count_is_the_mean_of_the_middle_two() {
        assert_eq!(median(vec![4, 1, 3, 2]), Some(2));
        assert_eq!(median(vec![10, 20, 30, 41]), Some(25));
        assert_eq!(median(vec![7]), Some(7));
        assert_eq!(median(vec![]), None);
    }

    // A boot that does not count: never a low peak in a median.
    #[test]
    fn a_failed_boot_with_a_low_peak_is_refused_and_left_out_of_the_median() {
        let mut b = both(1_000_000, 1_100_000);
        for x in b.iter_mut().filter(|x| x.side == Side::Branch).take(3) {
            x.peak_kib = Some(600_000);
            x.boot_end = 0;
        }
        let v = judge(&b);
        assert_eq!(v.medians, Some((1_000_000, 1_100_000)));
        assert_eq!(names(&b), ["budget", "failed-boot"]);
    }
    #[test]
    fn each_fault_alone_fails_the_boot() {
        let faults: [fn(&mut Boot); 5] = [
            |x| x.boot_end = 0,
            |x| x.boot_end = 2,
            |x| x.witnesses_own = 0,
            |x| x.witnesses_other = 14,
            |x| x.would_refuse = 1,
        ];
        for (i, fault) in faults.iter().enumerate() {
            let mut b = both(1_000_000, 1_000_000);
            fault(&mut b[9]);
            assert_eq!(names(&b), ["failed-boot"], "fault {i}");
        }
    }
    #[test]
    fn a_would_refuse_on_main_does_not_fail_the_boot() {
        let mut b = both(1_000_000, 1_000_000);
        b[0].would_refuse = 3;
        assert!(names(&b).is_empty());
    }
    #[test]
    fn a_failed_boot_on_main_is_refused() {
        let mut b = both(1_000_000, 1_000_000);
        b[2].peak_kib = None;
        assert_eq!(names(&b), ["failed-boot"]);
    }
    #[test]
    fn every_branch_boot_failed() {
        let mut b = both(1_000_000, 1_000_000);
        for x in b.iter_mut().filter(|x| x.side == Side::Branch) {
            x.boot_end = 0;
        }
        assert_eq!(names(&b), ["failed-boot", "too-few-boots"]);
        assert_eq!(judge(&b).medians, None);
    }

    // The number judged is the larger of the sample and VmHWM (TVI-WO-1310).
    #[test]
    fn a_sampler_that_missed_the_high_water_is_not_a_spread() {
        // CI job 159421010373 (#104, an EPYC 9V45): its sampled peaks refused `spread` on main (686,188-721,600 KiB);
        // their VmHWMs span 3,960 KiB on main and 4,032 on the branch.
        let m = [(721_600, 721_600), (701_924, 718_488), (709_104, 718_948), (686_188, 717_640), (718_832, 718_832)];
        let b = [(693_452, 718_988), (715_344, 718_964), (713_336, 718_292), (722_324, 722_324), (719_112, 719_112)];
        let boots = pairs(&m, &b);
        assert!(names(&boots).is_empty());
        assert_eq!(judge(&boots).medians, Some((718_832, 718_988)));
    }
    #[test]
    fn a_vmhwm_over_the_sample_counts_against_the_budget_and_the_ceiling() {
        let mut b = both(1_000_000, 1_000_000);
        for x in b.iter_mut().filter(|x| x.side == Side::Branch) {
            x.vmhwm_kib = Some(1_032_769);   // the samples stay at 1,000,000
        }
        assert_eq!(names(&b), ["budget"]);
        let mut b = both(1_550_000, 1_550_000);
        b[9].vmhwm_kib = Some(1_572_865);
        assert_eq!(names(&b), ["ceiling"]);
    }
    #[test]
    fn a_boot_with_no_vmhwm_is_judged_at_its_peak_and_named() {
        for h in [None, Some(0)] {
            let mut b = both(1_000_000, 1_000_000);
            for x in b.iter_mut().filter(|x| x.side == Side::Branch) {
                x.peak_kib = Some(1_032_769);
                x.vmhwm_kib = h;
            }
            let v = judge(&b);
            assert_eq!(names(&b), ["budget"]);
            assert_eq!(v.medians, Some((1_000_000, 1_032_769)));
            assert_eq!(v.no_vmhwm, ["branch boot 1", "branch boot 2", "branch boot 3", "branch boot 4", "branch boot 5"]);
            assert_eq!(report(&v)[0], "NOTE no-vmhwm: branch boot 1 has no VmHWM, judged at its sampled peak");
        }
        let mut b = both(1_000_000, 1_000_000);
        b[0].vmhwm_kib = None;   // main boot 1, counted: named
        b[1].vmhwm_kib = None;   // main boot 2, not counted: not judged, so not named
        b[1].boot_end = 0;
        assert_eq!(judge(&b).no_vmhwm, ["main boot 1"]);
        assert!(judge(&both(1_000_000, 1_000_000)).no_vmhwm.is_empty());
    }
    #[test]
    fn a_sampled_sum_over_vmhwm_is_judged_at_the_sum() {
        let mut b = both(1_000_000, 1_000_000);
        for x in b.iter_mut().filter(|x| x.side == Side::Branch) {
            x.peak_kib = Some(1_032_769);
            x.vmhwm_kib = Some(900_000);
        }
        assert_eq!(names(&b), ["budget"]);
    }
    #[test]
    fn a_spread_that_vmhwm_confirms_is_still_refused() {
        let mut b = both(1_000_000, 1_000_000);
        for (x, up) in b[2..5].iter_mut().zip([1, 1, 2]) {
            x.vmhwm_kib = Some(1_000_000 + up * STEP);   // samples stay at 1,000,000: the sampler missed real highs, on three levels
        }
        assert_eq!(names(&b), ["spread"]);
    }

    // The window (TVI-WO-1310b, ruled 2026-12-24T19:19Z; spike/1310/STEP.md, rules.py).
    #[test]
    fn one_high_boot_of_five_is_judged_by_its_window_and_named() {
        // CI job 159542779679 (#109, an EPYC 9V45): main boot 5 and branch boot 5 one 48 MiB step up; it refused `spread`.
        let m = [(719_256, 719_256), (723_552, 723_552), (718_748, 718_748), (718_940, 718_940), (765_884, 765_884)];
        let b = [(692_248, 718_324), (719_836, 719_836), (719_260, 719_260), (721_960, 721_960), (764_808, 766_264)];
        let v = judge(&pairs(&m, &b));
        assert!(v.refusals.is_empty());
        assert_eq!(v.medians, Some(((718_940 + 719_256) / 2, (719_260 + 719_836) / 2)));
        assert_eq!(v.outside, ["main boot 5 at 765884 KiB, outside its side's window (718748-751516 KiB), left out of its median",
                               "branch boot 5 at 766264 KiB, outside its side's window (718324-751092 KiB), left out of its median"]);
        assert_eq!(report(&v)[0], format!("NOTE outside-window: {}", v.outside[0]));
    }
    #[test]
    fn one_low_boot_of_five_is_not_a_sides_median() {
        // The floor band's defect (19:19Z): CI job 159627704233 (tvi1311's plant, an EPYC 9V74), the branch one boot at
        // 839 MiB and four at 955; the floor read the plant at +95,700 KiB.
        let m = [(743_636, 743_716), (743_716, 743_716), (744_348, 744_396), (734_396, 734_396), (739_732, 739_732)];
        let b = [(955_048, 955_048), (957_276, 957_276), (956_664, 956_664), (839_408, 839_416), (954_328, 954_328)];
        let v = judge(&pairs(&m, &b));
        assert_eq!(names(&pairs(&m, &b)), ["budget"]);
        assert_eq!(v.medians, Some((743_716, (955_048 + 956_664) / 2)));   // +212,140 KiB: over budget-tests' 131,072
        assert_eq!(v.outside, ["branch boot 4 at 839416 KiB, outside its side's window (954328-987096 KiB), left out of its median"]);
        // CI job 159652231833 (tvi1312's #112 plant, a Xeon 6975P-C), main one boot at 799 MiB and four at about 865.
        let m = [(799_452, 799_452), (862_044, 862_044), (861_944, 861_944), (866_968, 866_968), (862_292, 864_748)];
        let b = [(926_076, 926_076), (920_092, 920_092), (923_440, 923_440), (921_700, 921_700), (922_608, 922_608)];
        assert_eq!(names(&pairs(&m, &b)), ["budget"]);
        assert_eq!(judge(&pairs(&m, &b)).medians, Some(((862_044 + 864_748) / 2, 922_608)));   // +59,212 KiB: under 131,072
    }
    #[test]
    fn a_split_two_levels_is_judged_by_each_sides_majority() {
        // CI job 159299291520 (1310-F3): main 3 low and 2 high, the branch 2 low and 3 high. Each side has a majority
        // window, so the step between them is claimed as `budget` (the floor band refused it as `spread`).
        let m = [(718_292, 718_292), (703_396, 718_904), (694_196, 718_388), (765_724, 770_304), (766_192, 766_672)];
        let b = [(767_512, 767_512), (719_384, 719_384), (766_876, 766_876), (766_288, 767_084), (719_244, 719_244)];
        let boots = pairs(&m, &b);
        assert_eq!(names(&boots), ["budget"]);
        assert_eq!(judge(&boots).medians, Some((718_388, 767_084)));
    }
    #[test]
    fn three_low_and_two_high_is_judged_by_the_low_three() {
        let (l, h) = (718_000, 718_000 + 48 * 1024);
        let side = |s| [rows(s, l, 3, 1), rows(s, h, 2, 4)].concat();
        let v = judge(&[side(Side::Main), side(Side::Branch)].concat());
        assert!(v.refusals.is_empty());
        assert_eq!(v.medians, Some((l, l)));
        assert_eq!(v.outside.len(), 4);
    }
    #[test]
    fn ties_go_to_the_lower_window() {
        // Three windows each hold 3 of 5 (0-32, 10-42, 20-52 MiB); the lower's median is 10 MiB up, the highest's 40.
        let mut b = rows(Side::Main, 1_000_000, 5, 1);
        b.extend([0, 10, 20, 40, 50].iter().zip(1..).map(|(&mib, r)| boot(Side::Branch, r, 1_000_000 + mib * 1024)));
        assert!(names(&b).is_empty());
        assert_eq!(judge(&b).medians, Some((1_000_000, 1_000_000 + 10 * 1024)));
    }
    #[test]
    fn the_even_count_tie_refuses_spread_and_claims_no_budget() {
        // 3 of 6 in each of two windows: `spread`, the lower window's boots judged, the upper's named; the branch's +100 MiB
        // is not claimed as `budget` while `spread` refuses, and the medians are printed as advisory.
        let (l, h) = (718_000, 718_000 + 48 * 1024);
        let mut b = [rows(Side::Main, l, 3, 1), rows(Side::Main, h, 3, 4), rows(Side::Branch, l + 100 * 1024, 5, 1)].concat();
        b.swap(0, 5);   // the order of the rows does not choose the window
        let v = judge(&b);
        assert_eq!(names(&b), ["spread"]);
        assert_eq!(v.refusals[0].1, format!("main's fullest 32 MiB window ({l}-{} KiB) holds 3 of its 6 counted peaks, not a strict majority; they span {l}-{h} KiB", l + 32 * 1024));
        assert_eq!(v.medians, Some((l, l + 100 * 1024)));
        assert_eq!(v.outside.iter().map(|o| &o[..11]).collect::<Vec<_>>(), ["main boot 6", "main boot 4", "main boot 5"]);
        assert_eq!(report(&v).last().unwrap(), "MEDIANS main 718000 KiB, branch 820400 KiB, difference 102400 KiB (+100.0 MiB) (advisory: `spread` refused, so no budget is claimed)");
    }
    #[test]
    fn a_step_every_branch_boot_takes_is_refused_by_budget() {
        // the known limit's other side: a change that moves all of the branch's boots up a step is caught
        assert_eq!(names(&both(718_000, 718_000 + 48 * 1024)), ["budget"]);
    }

    // The handoff: read by header name; anything unreadable is an error, never a pass.
    const HEADER: &str = "side\trun\tpeak_kib\tvmhwm_kib\twall_s\tboot_end\twitnesses_own\twitnesses_other\twould_refuse\trss_anon";
    #[test]
    fn parses_by_header_name_and_an_empty_peak_is_none() {
        let t = format!("{HEADER}\nmain\t1\t809404\t812000\t13.2\t1\t14\t0\t0\t700000\nbranch\t1\t\t\tnone\t0\t0\t0\t0\t\n");
        let b = parse(&t).unwrap();
        assert_eq!(b.len(), 2);
        assert_eq!(b[0].peak_kib, Some(809_404));
        assert_eq!(b[0].peak(), Some(812_000));
        assert_eq!(b[0].witnesses_own, 14);
        assert_eq!(b[1].peak_kib, None);
        assert_eq!(b[1].vmhwm_kib, None);
        assert_eq!(b[1].faults(), ["no peak sampled", "boot end 0", "no witness of its release"]);
    }
    #[test]
    fn unreadable_tables_are_errors() {
        for bad in [
            String::new(),
            "side\trun\tpeak_kib\n".to_string(),
            format!("{HEADER}\nmain\t1\t809404\n"),
            format!("{HEADER}\nmain\t1\t809404\t809404\t1\t1\t14\t0\t0\t0\textra\n"),
            format!("{HEADER}\nmaster\t1\t809404\t809404\t1\t1\t14\t0\t0\t0\n"),
            format!("{HEADER}\nmain\t1\t809 MiB\t809404\t1\t1\t14\t0\t0\t0\n"),
            format!("{HEADER}\nmain\t1\t809404\t809 MiB\t1\t1\t14\t0\t0\t0\n"),
            format!("{HEADER}\nmain\t1\t809404\t809404\t1\t-1\t14\t0\t0\t0\n"),
        ] {
            assert!(parse(&bad).is_err(), "accepted: {bad:?}");
        }
    }
    #[test]
    fn the_report_names_each_refusal_and_states_the_medians() {
        let r = report(&judge(&both(1_000_000, 1_065_536)));
        assert_eq!(r[0], "REFUSE budget: the branch's median is 65536 KiB over main's, more than 32768 KiB (32 MiB)");
        assert_eq!(r[1], "MEDIANS main 1000000 KiB, branch 1065536 KiB, difference 65536 KiB (+64.0 MiB)");
        assert_eq!(r.len(), 2);
    }

    // TVI-WO-1310c (ruled 2026-12-25T02:15Z): on a listed runner class the budget judges nothing and never says PASS.
    const LISTED: &str = "Intel(R) Xeon(R) 6975P-C";
    const NOT_JUDGED_LINE: &str =
        "NOT JUDGED: runner class Intel(R) Xeon(R) 6975P-C, where main's early spike masks about 200 MiB of later growth (1310c-F1)";
    #[test]
    fn the_list_is_the_measured_one() {
        assert_eq!(listed(NOT_JUDGED).collect::<Vec<_>>(), [LISTED]);
    }
    /// A list of the tests' own, in not-judged.txt's form: these hold the rule whatever not-judged.txt lists (TVI-WO-1310d).
    const LIST: &str = "# a comment\n\n   Intel(R) Xeon(R) 6975P-C \t\n  # an indented comment\n";
    #[test]
    fn a_list_is_read_trimmed_then_filtered() {
        assert_eq!(listed(LIST).collect::<Vec<_>>(), [LISTED]);
        assert_eq!(not_judged(LIST, LISTED).as_deref(), Some(NOT_JUDGED_LINE));
        for model in ["", "# a comment", "# an indented comment", "Xeon(R) 6975P-C", " Intel(R) Xeon(R) 6975P-C"] {
            assert_eq!(not_judged(LIST, model), None, "{model:?}");
        }
    }
    #[test]
    fn the_model_is_the_one_argument_after_the_table_trimmed() {
        let args = |a: &[&str]| a.iter().map(|s| s.to_string()).collect::<Vec<_>>();
        assert_eq!(model_arg(&args(&["b", "runs.tsv", " \tIntel(R) Xeon(R) 6975P-C \t"])), Some(LISTED));
        assert_eq!(model_arg(&args(&["b", "runs.tsv", "AMD EPYC 7763 64-Core Processor"])), Some("AMD EPYC 7763 64-Core Processor"));
        for a in [&["b", "runs.tsv"][..], &["b", "runs.tsv", " \t "], &["b", "runs.tsv", LISTED, "x"], &["b"]] {
            assert_eq!(model_arg(&args(a)), None, "{a:?}");
        }
    }
    #[test]
    fn main_judges_on_the_shipped_list() {
        // Every model not-judged.txt lists is NOT JUDGED by what main runs, and an unlisted one is judged (#116's review).
        let plant = both(700_000, 962_144);
        for model in listed(NOT_JUDGED) {
            let line = format!("NOT JUDGED: runner class {model}, where main's early spike masks about 200 MiB of later growth (1310c-F1)");
            assert_eq!(verdict_shipped(&plant, model), (vec![line], 3), "{model}");
        }
        assert_eq!(verdict_shipped(&plant, "AMD EPYC 7763 64-Core Processor"), (report(&judge(&plant)), 1));
    }
    #[test]
    fn a_listed_runner_is_not_judged() {
        // A table that would pass, one that `budget` would refuse (the plant's), and one with a failed boot: NOT JUDGED, exit 3.
        let mut failed = both(700_000, 700_000);
        failed[7].boot_end = 0;
        for b in [both(700_000, 700_000), both(700_000, 962_144), failed] {
            assert_eq!(verdict(&b, LIST, LISTED), (vec![NOT_JUDGED_LINE.to_string()], 3));
        }
    }
    #[test]
    fn an_unlisted_runner_is_judged_as_today() {
        let first_comment = LIST.lines().next().unwrap().trim();
        for model in [
            "AMD EPYC 9V74 80-Core Processor",
            "AMD EPYC 9V45 96-Core Processor",
            "AMD EPYC 7763 64-Core Processor",
            "Intel(R) Xeon(R) 6973P-C",
            "Intel(R) Core(TM) Ultra 7 265K",
            "Intel(R) Xeon(R) 6975P-C v2",   // the whole name, not a prefix
            "Xeon(R) 6975P-C",
            "",
            first_comment,
        ] {
            let pass = both(700_000, 700_000);
            assert_eq!(verdict(&pass, LIST, model), (report(&judge(&pass)), 0), "{model}");
            let plant = both(700_000, 962_144);
            assert_eq!(verdict(&plant, LIST, model), (report(&judge(&plant)), 1), "{model}");
            assert_eq!(names(&plant), ["budget"]);
        }
    }
}
