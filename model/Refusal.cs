// Tviburi records runtime (TVI-WO-0100a): the records contract of RUL-11 and RUL-12.
//
// Every guarded model owns one Records channel. It emits four kinds of record, each one JSON
// object on one line, through Renode's logger under the guarded peripheral's own name:
//   witness - once, when the peripheral is named on the bus: the guard is loaded, with its model
//             version and its mode (RUL-19). A run with no witness is not a pass.
//   refusal - a path the model does not model (northstar invariants 1 and 5), with its kind (RUL-18):
//             predicted-fault or unmodeled. Logged at Error,
//             which `logLevel` cannot suppress (measured: `logLevel 4` is rejected). Latches
//             (RUL-08): after it, nothing the run does is claimed.
//             In recorded mode (RUL-19) the same record is a `would-refuse` (the contract below).
//   acknowledged - (TVI-WO-1309 S5; F5-F7, ruled 2026-12-02T11:57Z Q3 and 2026-12-06T04:17Z) non-failing: a write that passes a
//             `stock-wrong` or acknowledged row of the guard's allow-list, so the run's trace shows a pass that rests on field
//             evidence, not on a rule. Recorded at the first write, with no rule fired for the access in either mode, that
//             gives the field a value other than its value at reset; once per (instance, field), never again for that field
//             (a reset does not re-arm it). A stream's or a channel's register is its own field (DMA_S3CR.MINC).
//             Also (TVI-WO-1311 stage 2, RUL-18 amended 2026-12-24): a read with the bus clock off, once per (instance, register),
//             from Records.ClockOffRead, the twin serving 0 (p373).
//             The value at reset is the twin's, not silicon's (B): the guard's copy where it keeps one, else the stock model
//             read once when the guard is named and again at each reset, and 0, unread, for a write-only register or one
//             whose stock read has side effects. A stock read refreshes the stock cache to its provider's value, and has no
//             other side effect on the registers read (ruled 2026-12-06T09:52Z: allowed as converging on the model's own state;
//             tests/1309/reach.py lists where a refreshed cache can move a later write, and the `baselines` case holds that list
//             to the four surveyed places). The record names it (`reset`, `reset_value`). Where the stock model's
//             reset differs from RM0433's, the first write recorded can move by one write. (A), a held, page-cited RM0433
//             reset table, replaces it when it exists. With the row's class and text, its citation and the access.
//             Logged at Info; it never refuses, pauses or changes a verdict. The end record counts them (`acknowledged=<n>`).
//             A row with a `path` (TVI-WO-1309 S6b, ruled 2026-12-20T18:46Z item 1, amending Q3 for those rows) takes no value
//             trigger: its guard records it where the stock model's wrong path is taken (AcknowledgePath), or refuses there by
//             the rule the path names, and a value that takes no wrong path passes as modelled, with no record.
//   Every refusal, would-refuse and acknowledged record carries its access: `space`, the instance whose register map `offset`
//   is in (the guard's own, except where a guard judges another's write: TVI-WO-1309 S8 F23), `offset`, `value`, `width`,
//   `pc` and `virtual_time`.
//   end     - from Dispose, when Renode tears the machine down cleanly. A crash (an unhandled
//             exception, SIGKILL) leaves none (measured). SIGTERM still disposes, so an end record
//             shows a clean teardown, not that the consumer's script completed.
//             The logger is flushed after it, so a clean quit never loses it (TVI-WO-1204 (2)).
//             It carries `live` (TVI-WO-1300d, F11; ruled 2026-12-01T05:16Z Q5): what this guard's rules found around it when the
//             machine first started, as space-separated `name=value` items (`pwr=guard`, `rcc=held`, `package=LQFP144`; none for a
//             guard that looks for nothing), so a run under fewer guards says which rules went quiet, then `acknowledged=<n>`, the
//             fields it recorded as acknowledged (TVI-WO-1309 S5); "not started" in place of the first if it never started. The witness cannot say it: it is emitted at registration, before a later neighbour exists. Additive: a
//             reader that ignores unknown fields reads the end as before; tools/tviburi-check --expect holds it to a set.
// Recorded mode's contract (RUL-19; TVI-WO-1204 (3), ruled 2026-11-26T12:21Z), written here once; each guard's header cites it:
//   - Enforcing: the first rule that fires refuses the access, and no later rule is evaluated for it.
//   - Recorded: every rule is evaluated for the access, in the guard's order, and each that fires records a `would-refuse`
//     (Records.Evaluates). Nothing pauses. TVI-LOAD is the exception: a guard that failed to load refuses in either mode.
//   - Recorded: the access goes on to the stock model and to the guard's copies as if no rule had fired, so a read returns
//     what the stock model serves and a write reaches the stock model whole.
//   - The malformed-access exception (TVI-WO-1204, architect review 15:18Z): an unloaded, misaligned or wrong-width access is
//     refused alone in most guards, with no later rule evaluated for it. GPIO's and the timer's Misaligned or Narrow write and
//     the RCC's misaligned write (its TVI-RCC-WIDTH) still go on to the stock model in recorded mode. The DMA's, the I2C's and
//     the USART's Narrow access, and the I2C's and the USART's access to an offset with no register, go on to nothing, in
//     either mode. The SPI evaluates its later rules past TVI-SPI-WIDTH, and so does the ADC past its Narrow.
//   - One exception (TVI-WO-1204 (3) P2, ruled 2026-11-26T12:51Z): in recorded mode with no crystal declared, the stock RCC runs on a placeholder 8 MHz so a run
//     can continue past TVI-RCC-HSE; no guard reads it (model/GuardedSTM32H7_RCC.cs).
//   - What follows a would-refuse is the stock model's behaviour, not a guard's promise; a recorded run is never a pass.
//     Two named examples (TVI-WO-1306a F10): a START the I2C guard passes while a NACK is pending still gets that NACK's
//     STOPF, inside the new transfer; and an uncleared NACK STOPF keeps the port in controller mode, so a later STOP passes
//     where enforcing mode would refuse it.
// Each record carries a per-peripheral `seq` from 0. Renode collapses identical consecutive messages
// into "msg (2)" (measured), so the sequence also keeps every record distinct.
//
// The model version is TviburiRelease.ManifestSha256: the release hash, compiled in from the release's
// one file (RUL-10 (b), (e)). No environment variable, path or name is read (RUL-10 (c)).
// The mode is a constructor argument from the platform description (RUL-19): "enforcing", the default,
// or "recorded". Any other value is a load failure.
//
// Why the witness waits for the name: a log call from a model's constructor carries no source name
// (measured), and the consumer accepts records only from the guarded peripheral's name (RUL-11).
// A load failure is held until then and emitted as a refusal (rule TVI-LOAD) in place of the
// witness; the guard then refuses every access, in either mode.
//
// The halt after a refusal is best-effort: the rest of the translation block may run (RUL-08).

using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using Antmicro.Renode.Core;
using Antmicro.Renode.Logging;
using Antmicro.Renode.Peripherals;
using Antmicro.Renode.Peripherals.CPU;

namespace Antmicro.Renode.Peripherals.Tviburi
{
    public sealed class Records
    {
        // `witness`: extra fields the guard's witness carries after its mode, each a JSON string (TVI-WO-1301, granted
        // 2026-11-23T19:08Z: `package`, so a consumer sees which package's rule ran, or "none").
        // `predictedFaults`: the guard's PredictedFaults table (TVI-WO-1309 S7; Q5, ruled 2026-12-02T11:57Z), the rules it may
        // refuse as predicted-fault, listed by name since the kind is often a variable. tools/tviburi-release refuses a listed rule
        // with no row in model/bench-checks.tsv; Refuse records a predicted-fault not listed as unmodeled.
        public Records(IMachine machine, IPeripheral owner, string guard, string mode, string[] predictedFaults,
            IEnumerable<KeyValuePair<string, string>> witness = null)
        {
            this.machine = machine;
            this.predictedFaults = predictedFaults;
            this.owner = owner;
            this.guard = guard;
            this.mode = mode;
            this.witness = witness == null ? "" : string.Concat(witness.Select(f => "," + Json(f.Key) + ":" + Json(f.Value)));
            if(mode != Enforcing && mode != RecordedMode)
            {
                loadFailure = "mode must be \"" + Enforcing + "\" or \"" + RecordedMode + "\", not " + (mode == null ? "null" : Json(mode));
            }
            machine.PeripheralsChanged += OnPeripheralsChanged;
            if(machine is Machine m)
            {
                m.StateChanged += SnapshotAtStart;
            }
        }

        // The guard's live items (F11): read once, when the machine first starts, from the platform as loaded.
        public Func<IEnumerable<string>> Live { get; set; }

        // The peripheral at `name` if it is a T, else null; never a throw. Renode's TryGetByName<T> throws InvalidCastException, not
        // false, when the name holds another type (measured, TVI-WO-1300d: a stock dma1), and a live snapshot runs in a StateChanged
        // handler with no catch, where a platform with fewer guards (a stock rcc) is the run it must report, not crash.
        public static T Named<T>(IMachine machine, string name) where T : class
        {
            return machine.TryGetByName<IPeripheral>(name, out var p) ? p as T : null;
        }

        public const string LoadCitation = "Tviburi records contract (RUL-12); northstar invariant 5";

        // TVI-WO-1311 (RUL-18, amended 2026-12-24): an access to a gated guard (IRccGated) with its bus interface clock off, ruled once
        // for every guard. Silicon ignores the write and returns invalid data for the read (RM0433 Rev 9 §8.5.10 p373). The guard's
        // Read and Write ask BusClockOn first, after their load and width checks: it allocates nothing, so a clocked access costs one
        // lookup. Only when it answers false does the guard build what BusClock needs and take its answer:
        //   On       (a read) the twin cannot say: the access goes on.
        //   Dropped  a read (ClockOffRead: recorded, not refused, in either mode), or a write that changes nothing by effect
        //            (`unchanged`; ruled 2026-12-24T14:48Z (a)): the read serves 0 and the write reaches nothing, with no record.
        //   Refused  (recorded mode) any other write: `rule`, predicted-fault, naming the enable bit; unmodeled when no RCC guard at
        //            sysbus.rcc holds this guard under an alias with an enable rule (`known` false). The caller goes on. In enforcing
        //            mode the same record, and the answer is Dropped: the write reaches nothing.
        public enum Clock { On, Dropped, Refused }

        public bool BusClockOn(out bool known, out string enableName, out string enablePage)
        {
            var rcc = Named<GuardedSTM32H7_RCC>(machine, "sysbus.rcc");
            var on = false;
            enableName = enablePage = null;
            known = rcc != null && rcc.TryGetBusClock(owner, out on, out enableName, out enablePage);
            return on;
        }

        public Clock BusClock(string rule, bool write, string register, long offset, uint value, int width, bool unchanged, string state,
            bool known, string enableName, string enablePage)
        {
            if(!write && !known)
            {
                return Clock.On;
            }
            if(!write)
            {
                ClockOffRead(rule, register, offset, width, enableName, enablePage);
                return Clock.Dropped;
            }
            if(known && unchanged)
            {
                return Clock.Dropped;
            }
            if(known)
            {
                Refuse(rule, "predicted-fault", register, enableName + " = 0",
                    width + "-bit write of " + register + " that changes it while " + OwnerName + "'s bus clock is not enabled: silicon ignores the write (\"When the bus interface clock is not active, read or write accesses to the peripheral registers are not supported\"), so the firmware does not get what it wrote",
                    "RM0433 Rev 9 §8.5.10 p373 (an access with the bus interface clock off); " + enablePage + " (" + enableName + ")", state, offset, value, width);
            }
            else
            {
                Refuse(rule, "unmodeled", register, "none",
                    width + "-bit write of " + register + " while no RCC guard at sysbus.rcc holds " + OwnerName + " under an alias with a bus-clock enable rule: the twin cannot say whether silicon takes the write",
                    "TVI-WO-1311 (RUL-18, amended 2026-12-24: a guard with no enable rule for its instance refuses unmodeled)", state, offset, value, width);
            }
            return Recorded ? Clock.Refused : Clock.Dropped;
        }

        // TVI-WO-1311 stage 2 (RUL-18's read clause, amended by the owner 2026-12-24; its form ruled 2026-12-24T21:30Z (i)): a read with
        // the bus clock known off is not refused. The twin serves 0, where silicon returns invalid data (p373), and the read changes
        // nothing, so it is an acknowledged record: non-failing, once per (instance, register), counted in the end record's
        // `acknowledged=<n>`. Its `field` holds a space, so it never equals a row's Register.Field. A hole is named by its offset.
        // Its `rule` and `bit` are its bench row's (model/bench-checks.tsv, one read row per class), which asks what silicon returns.
        public void ClockOffRead(string rule, string register, long offset, int width, string enableName, string enablePage)
        {
            var reg = register == "none" ? "offset 0x" + (offset & ~3L).ToString("X") : register;
            var field = reg + " (read, bus clock off)";
            lock(sync)
            {
                if(!acknowledged.Add(field))
                {
                    return;
                }
            }
            Emit(LogLevel.Info, "acknowledged", ",\"class\":\"acknowledged\""
                + ",\"peripheral\":" + Json(OwnerName)
                + ",\"register\":" + Json(reg)
                + ",\"field\":" + Json(field)
                + ",\"value\":\"0x0\""
                + ",\"reset\":" + Json(ReadNoBaseline)
                + ",\"rule\":" + Json(rule)
                + ",\"bit\":" + Json(enableName + " = 0, read")
                + ",\"row\":" + Json(width + "-bit read of " + reg + " while " + OwnerName + "'s bus clock is not enabled: silicon returns invalid data (\"When the bus interface clock is not active, read or write accesses to the peripheral registers are not supported\"); the read changes nothing, so it is recorded, not refused")
                + ",\"behaves_as\":" + Json("the twin serves 0; what silicon returns is the question of the bench row with this rule and bit")
                + ",\"citation\":" + Json("RM0433 Rev 9 §8.5.10 p373 (an access with the bus interface clock off); " + enablePage + " (" + enableName + "); RUL-18, amended 2026-12-24")
                + ",\"model_version\":" + Json(version)
                + Access(OwnerName, offset, 0, width));
        }

        // A clock-off read's `reset`: it has no baseline, since a read changes no field.
        public const string ReadNoBaseline = "none: a read changes no field";

        // The bits of a register a write can change, from its ledger rows (msb, lsb, class): every row but a reserved or read-only
        // one. Zero for an offset with no row (a hole holds nothing a write could change). For a guard's `unchanged`, given to BusClock.
        public static uint Writable(IEnumerable<Tuple<int, int, string>> rows)
        {
            var mask = 0u;
            foreach(var r in rows)
            {
                if(!r.Item3.StartsWith("reserved", StringComparison.Ordinal) && !r.Item3.StartsWith("read-only", StringComparison.Ordinal))
                {
                    mask |= (r.Item1 == 31 && r.Item2 == 0 ? 0xFFFFFFFFu : ((1u << (r.Item1 - r.Item2 + 1)) - 1) << r.Item2);
                }
            }
            return mask;
        }

        public const string Enforcing = "enforcing";
        public const string RecordedMode = "recorded";

        // True when the guard failed to load: it must refuse every access, in either mode.
        public bool LoadFailed => loadFailure != null;

        // True in recorded mode (RUL-19; the contract in this file's header). Never true while LoadFailed: a load failure is
        // a mode other than these two.
        public bool Recorded => mode == RecordedMode;

        // Whether the access's next rule is evaluated, given whether one has fired: in recorded mode always, in enforcing
        // mode only while none has (the contract in this file's header).
        public bool Evaluates(bool fired) => !fired || Recorded;

        // `space` (TVI-WO-1309 S8 F23, ruled 2026-12-20T18:46Z item 4): the instance whose register map `offset` is in, when it is
        // not this guard's own (the flash guard judging an RCC or PWR write; DMAMUX1's TVI-DMAMUX-PAIR at a DMA controller's write).
        // A predicted-fault the guard does not declare is refused unmodeled (TVI-WO-1309 S7): without a bench row, RUL-18's kind
        // is unearned, and the condition says why.
        public void Refuse(string rule, string kind, string register, string bit, string condition, string citation,
            string state, long offset, ulong value, int width, string space = null)
        {
            var undeclared = kind == "predicted-fault" && Array.IndexOf(predictedFaults, rule) < 0;
            Emit(LogLevel.Error, Recorded ? "would-refuse" : "refusal", ",\"rule\":" + Json(rule)
                + ",\"kind\":" + Json(undeclared ? "unmodeled" : kind)
                + ",\"peripheral\":" + Json(OwnerName)
                + ",\"register\":" + Json(register)
                + ",\"bit\":" + Json(bit)
                + ",\"condition\":" + Json(undeclared ? condition + " (predicted-fault, but " + guard + " does not declare it: no bench row, so unmodeled)" : condition)
                + ",\"model_version\":" + Json(version)
                + ",\"citation\":" + Json(citation)
                + ",\"state\":" + Json(state)
                + Access(space ?? OwnerName, offset, value, width));
            if(Recorded)
            {
                return;
            }
            machine.SystemBus.TryGetCurrentCPU(out var cpu);
            (cpu as TranslationCPU)?.RequestReturn();
            machine.PauseAndRequestEmulationPause(true);
        }

        // TVI-WO-1309 S5: the non-failing record (the header's `acknowledged`). A guard names each register that holds a
        // `stock-wrong` or acknowledged row once, at construction, with how its value at reset is taken: `twin` reads it
        // without a rule (the guard's copy where it keeps one, else the stock model, whose read refreshes the stock cache to its
        // provider's value and has no other side effect), and null
        // takes it as 0, unread (a write-only or data register: TXDR, TDR, ICR, IFCR, EGR, RQR; or one whose stock read has side
        // effects: GPIO LCKR). Ruled 2026-12-06T04:17Z, (B).
        public void Acknowledges(long offset, string register, IEnumerable<AckRow> rows, Func<uint> twin)
        {
            var r = rows.ToArray();
            if(r.Length > 0)
            {
                ackRegisters[offset] = new AckRegister(register, r, twin);
            }
        }

        // The baseline (B): each named register's value at reset, as the twin holds it. Taken when the guard is named (after
        // load) and again from the guard's Reset (a machine reset, or an RCC xxRST). A reset re-takes the baseline; it never
        // re-arms a field already recorded.
        public void TakeBaseline()
        {
            foreach(var a in ackRegisters.Values)
            {
                a.Reset = a.Twin == null ? 0 : a.Twin();
            }
        }

        // TVI-WO-1309 S6a (ruled 2026-12-02T11:57Z, Q4, group B): an audited row (`stock-wrong` or acknowledged, the rows a read
        // set narrows) judges a field only when the write changes it. True when bits msb:lsb of `word` (the register as the write
        // leaves it) equal the register's value now, as its baseline reads it (Acknowledges: the twin's read, or 0 for a register
        // taken as 0), so the allow-list reads no register the baselines don't. A row of any other class, or a register that
        // holds no audited row, is judged per value, as before (RUL-17). Six guards ask it; the GPIO guard does not: its only audited
        // rows that allow less than any value are LCKR's, taken as 0 (unread), so no value they disallow is ever unchanged.
        public bool Unchanged(long b, string cls, int msb, int lsb, uint word)
        {
            if(AckClass(cls) == null || !ackRegisters.TryGetValue(b, out var a))
            {
                return false;
            }
            var mask = msb - lsb == 31 ? uint.MaxValue : ((1u << (msb - lsb + 1)) - 1) << lsb;
            return (((a.Twin == null ? 0 : a.Twin()) ^ word) & mask) == 0;
        }

        // The trigger, from the end of a guard's write path: if no rule fired for the access (`fired`), in either mode, each row
        // of the register at `b` to which `word` (the register as the write leaves it) gives a value other than the baseline's
        // is recorded, once per (instance, field). `offset`, `value` and `width` are the access as made.
        public void Acknowledge(bool fired, long b, uint word, long offset, ulong value, int width)
        {
            if(fired || !ackRegisters.TryGetValue(b, out var a) || a.Left == 0)
            {
                return;
            }
            foreach(var row in a.Rows)
            {
                var v = row.Of(word);
                var r = row.Of(a.Reset);
                if(row.Path == null && v != r)
                {
                    Record(a, row, v, r, offset, value, width);
                }
            }
        }

        // TVI-WO-1309 S6b (ruled 2026-12-20T18:46Z item 1): the record of a row with a `path`, from where its guard sees the stock
        // model's wrong path taken (the guard's own predicate, never a value), unless a rule fired for the access; once per
        // (instance, field), as any acknowledged record. `word` is the register as the access leaves it.
        public void AcknowledgePath(bool fired, long b, string path, uint word, long offset, ulong value, int width)
        {
            if(fired || !ackRegisters.TryGetValue(b, out var a))
            {
                return;
            }
            var row = a.Rows.FirstOrDefault(x => x.Path == path);
            if(row != null)
            {
                Record(a, row, row.Of(word), row.Of(a.Reset), offset, value, width);
            }
        }

        private void Record(AckRegister a, AckRow row, uint v, uint r, long offset, ulong value, int width)
        {
            var field = a.Register + "." + row.Name;
            lock(sync)
            {
                if(!acknowledged.Add(field))
                {
                    return;
                }
                if(row.Path == null)
                {
                    a.Left--;
                }
            }
            Emit(LogLevel.Info, "acknowledged", ",\"class\":" + Json(row.Class)
                + ",\"peripheral\":" + Json(OwnerName)
                + ",\"register\":" + Json(a.Register)
                + ",\"field\":" + Json(field)
                + ",\"value\":" + Json(row.Format(v))
                + ",\"reset\":" + Json(a.Twin == null ? TakenAsZero : Twin)
                + ",\"reset_value\":" + Json(row.Format(r))
                + ",\"row\":" + Json(row.Text)
                + (row.Path == null ? "" : ",\"path\":" + Json(row.Path))
                + ",\"behaves_as\":" + Json(row.BehavesAs)
                + ",\"citation\":" + Json(row.Citation)
                + ",\"model_version\":" + Json(version)
                + Access(OwnerName, offset, value, width));
        }

        // Every record's `access`: the space, the offset in it, the value and width, the CPU's PC (none outside a CPU access) and
        // the virtual time.
        private string Access(string space, long offset, ulong value, int width)
        {
            var pc = machine.SystemBus.TryGetCurrentCPU(out var cpu) ? "0x" + cpu.PC.RawValue.ToString("X8") : "none";
            return ",\"access\":{\"space\":" + Json(space) + ",\"offset\":" + Json("0x" + offset.ToString("X"))
                + ",\"value\":" + Json("0x" + value.ToString("X"))
                + ",\"width\":" + width
                + ",\"pc\":" + Json(pc)
                + ",\"virtual_time\":" + Json(machine.ElapsedVirtualTime.TimeElapsed.ToString()) + "}";
        }

        // The guard's instance name: every record's `peripheral`, and its default `access.space` (TVI-WO-1309 S8 F23).
        public string OwnerName => machine.GetAnyNameOrTypeName(owner);

        // The registers named to Acknowledges, in offset order, each with how its value at reset is taken: `twin` (read) or `0`
        // (unread). tests/1309/baselines.tsv holds every guard's list to the stock source line that shows its read has no
        // side effect but refreshing the stock cache to its provider's value (ruled 2026-12-06T04:17Z and 09:52Z, asserted in a test
        // that covers the list, with tests/1309/reach.py's reach).
        public string Baselines => string.Join(" ", ackRegisters.OrderBy(k => k.Key).Select(k => k.Value.Register + "=" + (k.Value.Twin == null ? "0" : Twin)));

        // The record's `reset`: the baseline is the twin's value at reset, not silicon's (B). Where the stock model's reset
        // differs from RM0433's, the first write that records can move by one write. (A), a held, page-cited RM0433 reset table,
        // replaces it when it exists (TVI-WO-1309 FEEDBACK).
        public const string Twin = "twin";
        public const string TakenAsZero = "0, not read: a write-only register, or a stock read with side effects";

        // A row's class as the acknowledged record names it: "stock-wrong" or "acknowledged", or null for a class that takes no
        // record (modeled by the guard, a tag, reserved, or inherited-unaudited, whose text also says "acknowledged by name").
        public static string AckClass(string cls)
        {
            if(cls == null || cls.StartsWith("inherited", StringComparison.Ordinal))
            {
                return null;
            }
            return cls.StartsWith("stock, wrong", StringComparison.Ordinal) ? "stock-wrong" : cls.Contains("acknowledged") ? "acknowledged" : null;
        }

        // How many fields this guard has acknowledged so far (Acknowledge).
        public int AcknowledgedCount
        {
            get
            {
                lock(sync)
                {
                    return acknowledged.Count;
                }
            }
        }

        public void End()
        {
            if(named)
            {
                // `acknowledged=<n>` (TVI-WO-1309 S5, ruled 2026-12-06T04:17Z item 4): the fields this guard recorded as acknowledged, counted
                // at the end, so --expect can hold a run to its count; after "not started" too, since a write before the start records.
                var before = live ?? NotStarted;
                var items = (before.Length > 0 ? before + " " : "") + "acknowledged=" + AcknowledgedCount;
                Emit(LogLevel.Info, "end", ",\"guard\":" + Json(guard) + ",\"model_version\":" + Json(version) + ",\"live\":" + Json(items));
                // The teardown race (TVI-WO-1204 (1), (2)): under asynchronous logging, Renode's default, Emit only enqueues, and
                // a clean quit disposes the machines, then this emulation's logger, whose writer thread is cancelled with its
                // queue undrained, so a queued end record is never written. Flushing here writes every queued entry before this
                // Dispose returns, so before the logger can be torn down: deterministic, not a delay. Measured: 16 of 50 loaded
                // quits lost an end record without it, 0 of 50 with it. Under synchronous logging it only flushes the backends.
                Logger.Flush();
            }
        }

        private void SnapshotAtStart(IMachine m, MachineStateChangedEventArgs args)
        {
            if(args.CurrentState != MachineStateChangedEventArgs.State.Started)
            {
                return;
            }
            ((Machine)m).StateChanged -= SnapshotAtStart;
            live = string.Join(" ", Live?.Invoke() ?? Enumerable.Empty<string>());
        }

        private void OnPeripheralsChanged(IMachine m, PeripheralsChangedEventArgs args)
        {
            if(named || args.Peripheral != owner || args.Operation != PeripheralsChangedEventArgs.PeripheralChangeType.NameChanged)
            {
                return;
            }
            named = true;
            TakeBaseline();
            if(loadFailure == null)
            {
                Emit(LogLevel.Info, "witness", ",\"guard\":" + Json(guard) + ",\"model_version\":" + Json(version) + ",\"mode\":" + Json(mode) + witness);
            }
            else
            {
                Refuse("TVI-LOAD", "unmodeled", "none", "none", "the guard could not load: " + loadFailure
                    + "; the guard refuses every access to this peripheral", LoadCitation,
                    "no witness emitted", 0, 0, 0);
            }
        }

        private void Emit(LogLevel level, string kind, string fields)
        {
            lock(sync)
            {
                owner.Log(level, "{\"tviburi\":" + Json(kind) + ",\"seq\":" + seq + fields + "}");
                seq++;
            }
        }

        private static string Json(string s)
        {
            var b = new StringBuilder("\"");
            foreach(var c in s)
            {
                if(c == '"' || c == '\\') { b.Append('\\').Append(c); }
                else if(c < 0x20) { b.Append("\\u").Append(((int)c).ToString("x4")); }
                else { b.Append(c); }
            }
            return b.Append('"').ToString();
        }

        private readonly IMachine machine;
        private readonly IPeripheral owner;
        private readonly string guard;
        private readonly string version = TviburiRelease.ManifestSha256;
        private readonly string mode;
        private readonly string[] predictedFaults;
        private readonly string witness;
        private readonly string loadFailure;
        private readonly object sync = new object();
        private bool named;
        private int seq;
        private readonly HashSet<string> acknowledged = new HashSet<string>();   // the fields Acknowledge has recorded
        private readonly Dictionary<long, AckRegister> ackRegisters = new Dictionary<long, AckRegister>();

        private sealed class AckRegister
        {
            public AckRegister(string register, AckRow[] rows, Func<uint> twin)
            {
                Register = register;
                Rows = rows;
                Twin = twin;
                Left = rows.Count(r => r.Path == null);
            }

            public string Register { get; }
            public AckRow[] Rows { get; }
            public Func<uint> Twin { get; }
            public uint Reset { get; set; }
            public int Left { get; set; }   // rows not yet recorded: none left, and the trigger costs one lookup
        }
        private string live;
        private const string NotStarted = "not started";
    }
    // One `stock-wrong` or acknowledged row as the acknowledged record names it (TVI-WO-1309 S5), built from a guard's
    // allow-list row: its field and bits, its class (Records.AckClass), the row's class and behaves-as text, and its citation.
    public sealed class AckRow
    {
        public AckRow(string register, string section, string name, int msb, int lsb, string cls, string behavesAs, int page, string path = null)
        {
            Path = path;
            Name = name;
            Lsb = lsb;
            Width = msb - lsb + 1;
            Mask = Width == 32 ? uint.MaxValue : ((1u << Width) - 1) << lsb;
            Class = Records.AckClass(cls);
            Text = cls;
            BehavesAs = behavesAs;
            Citation = "RM0433 Rev 9 " + section + " p" + page + "; allow-list row " + register + "." + name;
        }

        public uint Of(uint value) => (value & Mask) >> Lsb;
        public string Format(uint v) => Width == 1 ? v.ToString() : Width <= 5 ? Convert.ToString(v, 2).PadLeft(Width, '0') : "0x" + v.ToString("X");

        public string Name { get; }
        public int Lsb { get; }
        public int Width { get; }
        public uint Mask { get; }
        public string Class { get; }
        public string Text { get; }
        public string BehavesAs { get; }
        public string Citation { get; }
        // TVI-WO-1309 S6b: the rule (or the record) that judges the row where its wrong path is taken; null for a row judged by value.
        public string Path { get; }
    }
}
