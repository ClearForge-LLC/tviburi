# TVI-WO-1319: the guards' citation pages corrected, each read against RM0433 Rev 9

**Repo:** `ClearForge-LLC/tviburi` · **Base:** live `main`, named in the kickoff. Merge `TVI-WO-1314` (#130) when it lands.
**Branch:** `wo/tvi-1319-citations`.
**Author:** Claude (architect) · **Builder:** strong tier, with an adversarial pass and a reduction pass.
**Phase:** 2. From the roadmap's Phase 2 row "A guard work order that corrects the guards' wrong citation pages" (`TVI-WO-1316` stage 2's citation index, `tvi1312`'s Q9). `TVI-WO-1315` has merged. Where a row overlaps `TVI-WO-1314` (#130), 1314's text wins: don't edit those rows until #130 merges, then rebase onto it.
**Cadence:** a short step 0 that stops only if the count is far off, then one build stage and one PR.

**Why.** A citation that points to the wrong page makes a truth table unverifiable. A reader who checks the cited page finds no such bit, and the confidence the citation lends is false. About 110 field rows cite a register's first page where the field's text is on the next (the same class as `TVI-WO-1206`'s row).

**Grounds.** `TVI-WO-1316.FEEDBACK.md` (stage 2, the citation index); `spike/1316/measure/citations.sh`; `TVI-WO-1206`'s citation row; RM0433 Rev 9 as held on the build host; invariant 3 (the release hash moves with the rows' text).

> **What this is.**
> 1. **Step 0:** run `citations.sh` on `main`, and list every row whose cited page doesn't hold its field's heading, with the page that does. Stop only if the count is outside 80–140, or if a row's field is found on no page.
> 2. **The build:** correct each row's page, reading the new page against RM0433 Rev 9, and record in a table each old page, new page and the heading line found. Touch no rule's logic, value or kind.
> 3. **A check that holds it:** `citations.sh`, or a test built on it, fails on a row whose cited page lacks its field's heading. Plant one wrong page and show it fails. Add the mutant.
> 4. **Release notes:** the release hash moves with the rows' text. Add a "For the next release's notes" line.
>
> It is NOT: a change to any guard's behaviour, refusal, allow-list or value; a re-cite to a different manual revision.

## Acceptance

Every flagged row is corrected or named as unresolvable with why. The check passes on the branch and fails on the plant. The full CI is green. FEEDBACK has the table, every prediction scored, and the cost.

## Flag-and-stop

- A row whose field appears on no page of RM0433 Rev 9.
- A correction that would change what a rule says, not only where it cites.
- About 1,500 changed lines, generated tables apart.

## Amendment 1 (2026-12-26, the architect, on tvi1311's 18:53Z stop)

- **The band is re-set; the stop was right.** The 80–140 band was taken from `TVI-WO-1316`'s ±1-page window rule. That rule credited 12 rows to a neighbouring register's heading and could not reach 6 rows three pages out. The section-bounded rule (a row's own section, from its body heading to the next section heading) is the measure this work order uses. Its count is **152**: 148 on another page, plus 4 of the 43 headed under another form.
- **Q1, yes:**
  - Build to the section rule's 152, each new page read against RM0433 Rev 9.
  - Table each row by old page, new page, and the heading's line number and sha256. The table holds no text.
  - The check is the same rule. A CI test compares each guard row's page with the committed, text-free table, and a Furnace script regenerates the table from the held text.
- **Q2, yes:**
  - The 12 `TIMx` `Res31_16` rows keep their page. The manual draws those registers 16 bits wide, so their upper half has no heading.
  - The table lists them as "no heading: bits beyond the register's drawn width (16 bits)". The check accepts exactly those 12, by key.
  - FEEDBACK names them as unresolvable by heading, with why.
- **Score P2 and P3 as missed,** with the cause above.
