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
//   acknowledged - (TVI-WO-1309 S5; F5-F7, ruled 2026-12-02T11:57Z Q3) non-failing: a write that passes a `stock-wrong` or
//             acknowledged row of the guard's allow-list, so the run's trace shows a pass that rests on field evidence, not
//             on a rule. Once per (instance, field), never again for that field (a reset does not re-arm it), with the
//             row's class and text and the access. Logged at Info; it never refuses, pauses or changes a verdict.
//   end     - from Dispose, when Renode tears the machine down cleanly. A crash (an unhandled
//             exception, SIGKILL) leaves none (measured). SIGTERM still disposes, so an end record
//             shows a clean teardown, not that the consumer's script completed.
//             The logger is flushed after it, so a clean quit never loses it (TVI-WO-1204 (2)).
//             It carries `live` (TVI-WO-1300d, F11; ruled 2026-12-01T05:16Z Q5): what this guard's rules found around it when the
//             machine first started, as space-separated `name=value` items (`pwr=guard`, `rcc=held`, `package=LQFP144`; empty for a
//             guard that looks for nothing), so a run under fewer guards says which rules went quiet; "not started" if it never
//             started. The witness cannot say it: it is emitted at registration, before a later neighbour exists. Additive: a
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
        public Records(IMachine machine, IPeripheral owner, string guard, string mode, IEnumerable<KeyValuePair<string, string>> witness = null)
        {
            this.machine = machine;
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

        public void Refuse(string rule, string kind, string register, string bit, string condition, string citation,
            string state, long offset, ulong value, int width)
        {
            var pc = "none";
            if(machine.SystemBus.TryGetCurrentCPU(out var cpu))
            {
                pc = "0x" + cpu.PC.RawValue.ToString("X8");
            }
            Emit(LogLevel.Error, Recorded ? "would-refuse" : "refusal", ",\"rule\":" + Json(rule)
                + ",\"kind\":" + Json(kind)
                + ",\"peripheral\":" + Json(machine.GetAnyNameOrTypeName(owner))
                + ",\"register\":" + Json(register)
                + ",\"bit\":" + Json(bit)
                + ",\"condition\":" + Json(condition)
                + ",\"model_version\":" + Json(version)
                + ",\"citation\":" + Json(citation)
                + ",\"state\":" + Json(state)
                + ",\"access\":{\"offset\":" + Json("0x" + offset.ToString("X"))
                + ",\"value\":" + Json("0x" + value.ToString("X"))
                + ",\"width\":" + width
                + ",\"pc\":" + Json(pc)
                + ",\"virtual_time\":" + Json(machine.ElapsedVirtualTime.TimeElapsed.ToString()) + "}");
            if(Recorded)
            {
                return;
            }
            (cpu as TranslationCPU)?.RequestReturn();
            machine.PauseAndRequestEmulationPause(true);
        }

        // TVI-WO-1309 S5: the non-failing record (the header's `acknowledged`), once per (instance, field). `field` is
        // "<register>.<field>"; `cls` the row's class ("stock-wrong" or "acknowledged"); `row` its text, as the ledger holds it.
        public void Acknowledge(string cls, string register, string field, string value, string row, long offset, ulong written, int width)
        {
            lock(sync)
            {
                if(!acknowledged.Add(field))
                {
                    return;
                }
            }
            var pc = "none";
            if(machine.SystemBus.TryGetCurrentCPU(out var cpu))
            {
                pc = "0x" + cpu.PC.RawValue.ToString("X8");
            }
            Emit(LogLevel.Info, "acknowledged", ",\"class\":" + Json(cls)
                + ",\"peripheral\":" + Json(machine.GetAnyNameOrTypeName(owner))
                + ",\"register\":" + Json(register)
                + ",\"field\":" + Json(field)
                + ",\"value\":" + Json(value)
                + ",\"row\":" + Json(row)
                + ",\"model_version\":" + Json(version)
                + ",\"access\":{\"offset\":" + Json("0x" + offset.ToString("X"))
                + ",\"value\":" + Json("0x" + written.ToString("X"))
                + ",\"width\":" + width
                + ",\"pc\":" + Json(pc)
                + ",\"virtual_time\":" + Json(machine.ElapsedVirtualTime.TimeElapsed.ToString()) + "}");
        }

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
                Emit(LogLevel.Info, "end", ",\"guard\":" + Json(guard) + ",\"model_version\":" + Json(version) + ",\"live\":" + Json(live ?? NotStarted));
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
        private readonly string witness;
        private readonly string loadFailure;
        private readonly object sync = new object();
        private bool named;
        private int seq;
        private readonly HashSet<string> acknowledged = new HashSet<string>();   // the fields Acknowledge has recorded
        private string live;
        private const string NotStarted = "not started";
    }
}
