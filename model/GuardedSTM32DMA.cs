// Tviburi's guard over Renode's STM32DMA for the STM32H753's DMA1 and DMA2 (TVI-WO-1303): a stream moves data only where
// and when silicon would. The measurement, every page, and the rulings (2026-11-24T14:10Z, Q1-Q9):
// docs/work-orders/TVI-WO-1303.measure.md (RM0433 Rev 9 §15.5, §17, §2.1.6, Table 7).
//
// Insertion point (RUL-07 as amended): STM32DMA is sealed (measured, measure.md §2.3), so this guard is a wrapper that
// owns an unregistered stock instance and forwards every access it passes, every DMAMUX1 request line (IGPIOReceiver),
// its stream interrupt lines (INumberedGPIOOutput) and every reset. The stock platform declares both controllers, so the
// board description cancels each and declares this guard at its address `as "dma1"` / `as "dma2"` on tviburiRcc, with the
// stock entry's interrupt lines and an untyped `dmamux1:` update routing DMAMUX1's channels to it
// (model/stm32h7-dma-restate.repl). DMAMUX1 is not guarded (ruled Q1): the routing rules run at each stream's enable,
// reading the stream's channel from the stock `dmamux1`, which the platform hands this guard as `dmamux`. Which
// controller it is comes from its own bus registration (DMA1 0x40020000: DMAMUX1 channels 0-7; DMA2 0x40020400: 8-15,
// p696), never from a name.
//
// The clock (TVI-WO-1311, RUL-18 amended 2026-12-24; in place of WO (2) Q7's bus lock): with DMA1EN/DMA2EN = 0 a write that
// changes a register refuses TVI-DMA-ENABLE, predicted-fault (p373); one that changes nothing by effect is dropped with no record;
// a read returns 0 and is recorded once per register, acknowledged, not refused (TVI-WO-1311 stage 2, Records.ClockOffRead). The
// RCC guard keeps this controller unlocked on the bus (Records.BusClock).
//
// A stream's state, for the rules on writes while it is enabled (ruled Q2, Q3 (c)):
//   off        EN = 0 (as the stock model holds it: as software wrote it, or cleared by the guard at the end of a
//              non-circular peripheral-to-memory transfer, below; the stock model never clears EN itself, stock-wrong, p665).
//   running    EN = 1 and the twin's transfer has items left (NDT > 0).
//   completed  EN = 1 and the twin's transfer has none left. The stock model completes a memory-to-peripheral or
//              memory-to-memory transfer inside the EN write itself (measure.md D2, D9), where silicon takes as long as its
//              requests do and then clears EN, so the twin cannot say whether silicon is still moving data.
//
// Rules, in the order they are evaluated. A refused access is not passed to the stock model.
//   TVI-LOAD          (Records) the guard did not load: every access refuses.
//   TVI-DMA-CONFIG    the platform gives this guard what it cannot model: a bus address that is not DMA1's or DMA2's,
//                     more than one registration, or no `dmamux`. unmodeled.
//   TVI-DMA-WIDTH     a byte or half-word access: "The DMA registers have to be accessed by words" (p659). unmodeled.
//   TVI-DMA-READ      a read of an offset with no register (0xD0-0x3FC, Table 117 p668-671). unmodeled.
//   TVI-DMA-EN        a write, while the stream is running, that changes a field RM0433 says can be written only with
//                     EN = 0 (CR: MBURST, PBURST, CT, DBM, PL, PINCOS, MSIZE, PSIZE, MINC, PINC, DIR, PFCTRL, pp. 662-664;
//                     NDTR p665; PAR p666; M0AR, M1AR p666; FCR.DMDIS and FTH p667): silicon ignores it, so the stream does not do
//                     what the firmware wrote. predicted-fault. The same value passes (RUL-18, amended). A write that also
//                     clears EN is judged against the state before it. The other CR fields (TCIE, HTIE, TEIE, DMEIE, CIRC,
//                     TRBUFF) and FCR's FEIE carry no such line and take the write (ruled Q2: p665's "forbidden to
//                     write these registers when the EN bit is read as 1" would refuse every disable, which RM0433 tells
//                     software to make). In recorded mode the protected fields keep their old values, as on silicon.
//   TVI-DMA-DONE      the same write once the twin has completed the transfer and EN is still set; and any CR write with
//                     EN = 1 then, changed or not: silicon cleared EN at the end of the transfer (p665), so on silicon that
//                     write starts a new transfer, reloading NDT, which the twin does not make. unmodeled (Q3 (c)).
//   TVI-DMA-FIELD     the allow-list (`Fields`): a field given a value the model does not implement, or a write to an
//                     offset with no register. unmodeled.
//   At the write that sets EN (0 -> 1), on the stream's configuration as the copies and the stock model then hold it, with
//   NDT items of PSIZE bytes on each side that increments (one item on a side that does not: "the number of bytes to be
//   transferred is equal to 2 x NDT" for half-words, p648; direct mode forces MSIZE to PSIZE, p663); NDT = 0 addresses
//   nothing (p665), and after a completed transfer silicon reloads the NDT last programmed (p665), so that is the span:
//   TVI-DMA-SIZE      PSIZE and MSIZE differ: silicon forces MSIZE to PSIZE in direct mode (p663), and memory-to-memory
//                     runs in FIFO mode only (§15.3.8 p645), while the stock model counts the transfer in MSIZE items and
//                     corrupts its count or throws (STM32DMA.cs L251-255, measured in review). unmodeled.
//   TVI-DMA-RELOAD    NDT = 0 after a non-zero NDT was programmed: silicon reloads the programmed value when the stream is
//                     enabled again (p665), and the stock model never reloads, so the twin would move nothing. unmodeled;
//                     the address rules below run first, on the reloaded span.
//   TVI-DMA-TCM       a span with a byte in ITCM (0x0000_0000-0x0000_FFFF) or DTCM (0x2000_0000-0x2001_FFFF): DMA1/DMA2's
//                     memory and peripheral buses reach every internal memory "except ITCM and DTCM" (§2.1.6 p108; Table 7
//                     p131). predicted-fault. The stock platform maps both TCMs as plain memory, so the twin would move it.
//   TVI-DMA-ADDRESS   a span that wraps past 0xFFFF_FFFF (judged before TVI-DMA-TCM), or with a byte in no region Table 7
//                     maps (p130-131): reserved or unmapped. unmodeled (Q4).
//   For a stream that uses a request (peripheral-to-memory, memory-to-peripheral), from its DMAMUX1 channel's CxCR:
//   TVI-DMA-ROUTE     DMAREQ_ID 0, "no DMA request line selected" (p703), or a reserved id (54, 116-127; Table 124
//                     p697-698, printed again identically as Table 125): silicon moves nothing, where the stock model moves
//                     a memory-to-peripheral transfer at once (measure.md D9). predicted-fault.
//   TVI-DMA-MUX       a request generator id (1-8): DMAMUX1's request generators are stock tags. unmodeled. (Its
//                     synchronisation and event fields, SE, EGE, SOIE, SPOL, NBREQ and SYNC_ID, are tags too, and the stock
//                     model drops them before this guard can read them: a row, TVI-WO-1303.FEEDBACK.md.)
//   TVI-DMA-SHARED    the same id on another channel whose stream is running ("cannot be programmed to different x and y
//                     DMAMUX request multiplexer channels ... except when ... not simultaneously active", p704):
//                     predicted-fault; on one whose stream the twin has completed with EN still set: unmodeled.
//   TVI-DMA-REQUEST   a request outside RaisedToMemory / RaisedFromMemory / PacedFromMemory (below: those a model raises, and
//                     those acknowledged by name for ArduPilot's recorded boot, ruled Q5 (c)); a paced request (TVI-WO-1315)
//                     whose PAR is at no guarded timer, whose timer's request is not wired to DMAMUX1, whose timer's burst is
//                     part-served at EN, or whose NDT is not a whole number of the timer's bursts. unmodeled.
//   Circular mode (TVI-WO-1303a, ruled 2026-11-25T18:49Z Q1-Q5; TVI-WO-1303a.measure.md §5), judged at the same EN write,
//   after TVI-DMA-SIZE:
//   TVI-DMA-CIRC      CIRC = 1 on a memory-to-peripheral stream (the twin moves it at the EN write, unpaced by any request,
//                     measure.md D9, so a reload would wrap with no request) or a memory-to-memory one ("the circular and
//                     direct modes are not allowed", §15.3.8 p645). unmodeled.
//   TVI-DMA-HALF      a circular stream with an odd NDT: HTIF is set "once half the data have been transferred" (p657),
//                     and RM0433 states no count for an odd NDT; or HTIE = 1 on a non-circular stream, where the twin
//                     models no HTIF (ruled Q3). unmodeled.
//   And on any write while the stream is enabled (running or completed), before TVI-DMA-EN:
//   TVI-DMA-CIRC      CIRC changed: p664 states no rule for a CIRC write under EN, and p665's "It is forbidden to write
//                     these registers when the EN bit is read as 1" says nothing of what silicon does (ruled Q2).
//                     unmodeled; in recorded mode CIRC keeps its old value.
//   TVI-DMA-HALF      HTIE set on a non-circular stream: no HTIF is modeled there (ruled Q3). unmodeled.
// Enforcing and recorded mode (RUL-19) are model/Refusal.cs's contract; a recorded write goes on with protected fields kept as silicon keeps them.
//
// Modeled (TVI-WO-1305, ruled 2026-11-24T18:55Z Q6): software clearing EN while the stream runs (NDT > 0) suspends it as
// silicon does: TCIF is set "to indicate the end of transfer due to the stream interruption", and the stream's next transfer
// starts at the addresses software programs (§15.3.16 p654; PAR, M0AR p666), where the stock model sets no flag and resumes
// from the offset its earlier transfer reached (STM32DMA.cs L160, L256, L262). The guard reaches the stock model's private
// `transferCompleteIrqStatus` and per-stream `dataOffset` by reflection; a build without them is TVI-DMA-CONFIG. ArduPilot's
// USART receive path ends a frame so (UARTDriver.cpp rx_irq_cb, rxbuff_full_irq; TVI-WO-1305.measure.md §2.6).
//   TVI-DMA-OFFSET (narrowed by TVI-WO-1305, which models the offset) a stream enabled again after such a suspension with no
//                     NDTR write since: the manual has software rewrite NDTR (p654), and says NDT reloads after a completed
//                     transfer (p665), so whether the remaining or the programmed count runs is not stated. unmodeled.
//
// Modeled (TVI-WO-1303a, ruled 2026-11-25T18:49Z), at each request a peripheral-to-memory stream serves (OnGPIO):
//   circular  with CIRC = 1, at the request that leaves NDT = 0 the guard writes the programmed NDT back into the stock
//             stream, whose TCIF and offset reset are the stock model's own (STM32DMA.cs L259-264): "the number of data
//             items to be transferred is automatically reloaded ... and the DMA requests continue to be served" (§15.3.10
//             p647; NDT p665). EN stays 1 and TCIF is set at each wrap: both inferred from p654 against p665 (§15.3.15
//             p654 clears EN at the end of a transfer only "in non-circular mode"); RM0433 states neither. At the request
//             that has moved half the programmed NDT (even only, TVI-DMA-HALF), the guard sets HTIF (p657); that it does so
//             in every cycle is inferred from p647 ("the DMA requests continue to be served") with p657.
//   EN clear  with CIRC = 0, at the request that takes NDT to 0, the guard clears EN in the stock stream: "the DMA is
//             stopped (EN bit ... is cleared by Hardware)" (§15.3.15 p654; EN p665; ruled Q4).
//   HTIF      the guard's own flag, served in LISR/HISR, cleared by CHTIFx in LIFCR/HIFCR (p659-661).
//   lines     the guard drives each stream's interrupt line itself: TCIE (the copy) && TCIF (the stock model's), or
//             HTIE && HTIF (Table 116 p658). The stock model recomputes its own line only when TCIF changes
//             (STM32DMA.cs L119-137, L259-264), so a TCIE write did not move it. The guard recomputes a stream's line
//             after every access to it and every request it serves, which is everywhere the stock model changes TCIF.
//   The request's source is not judged here: on the armed Sentinel-03 run it is the unguarded stock ADC1, which converts
//   at its externalEventFrequency (1 kHz) with 0 mV samples, where silicon converts at its sample time and kernel clock
//   (the ADC guard's row, TVI-WO-1303a.measure.md §5 Q1).
//
// Reads: CR from the guard's copy (every field but EN, which is the stock model's), so a read-modify-write keeps the
// fields the stock model drops (PL, TEIE, DMEIE, TRBUFF; measure.md §2.1); FCR from its copy, reset 0x21 (p667; the stock
// model resets it to 0x00); LISR/HISR from the stock model with the guard's HTIF bits. The rest from the stock model.

using System;
using System.Collections.Generic;
using System.Linq;
using System.Reflection;
using Antmicro.Renode.Core;
using Antmicro.Renode.Core.Structure.Registers;
using Antmicro.Renode.Peripherals.Bus;
using Antmicro.Renode.Peripherals.DMA;
using Antmicro.Renode.Peripherals.Memory;
using Antmicro.Renode.Peripherals.Miscellaneous;

namespace Antmicro.Renode.Peripherals.Tviburi
{
    public class GuardedSTM32DMA : IDoubleWordPeripheral, IWordPeripheral, IBytePeripheral, IKnownSize, IGPIOReceiver,
        INumberedGPIOOutput, IDisposable, IRccGated
    {
        // `dmamux`: the stock DMAMUX1, whose channels route this controller's requests (stm32h7.repl's `dmamux1`).
        // `mode` (RUL-19) is this guard's.
        public GuardedSTM32DMA(IMachine machine, STM32_DMAMUX dmamux = null, string mode = Records.Enforcing)
        {
            this.machine = machine;
            this.dmamux = dmamux;
            inner = new STM32DMA(machine);
            connections = Enumerable.Range(0, Streams).ToDictionary(i => i, i => (IGPIO)lines[i]);
            records = new Records(machine, this, nameof(GuardedSTM32DMA), mode, PredictedFaults);
            // TVI-WO-1300d F11 (ruled Q5): what this guard's rules found around it at the machine's first start, on its end record.
            records.Live = () => new[] { "dmamux=" + (dmamux is GuardedSTM32H7_DMAMUX ? "guard" : dmamux != null ? "stock" : "none"),
                "other=" + (machine.GetPeripheralsOfType<GuardedSTM32DMA>().Any(g => g != this) ? "guard" : "none") };
            ResetCopies();
            // TVI-WO-1309 S5: the registers holding a stock-wrong or acknowledged row, each stream's its own (DMA_S3CR), each with its
            // value at reset: the twin's read (Served: the guard's copy, else the stock model), or 0 for LIFCR and HIFCR (write-only).
            foreach(var g in Fields.Where(f => Records.AckClass(f.Class) != null).GroupBy(f => f.Offset))
            {
                var r = g.Key;
                foreach(var n in r < CrOffset ? new[] { -1 } : Enumerable.Range(0, Streams).ToArray())
                {
                    var o = n < 0 ? r : StreamBase(n) + r;
                    var name = n < 0 ? g.First().Register : g.First().Register.Replace("_Sx", "_S" + n);
                    records.Acknowledges(o, name, g.Select(f => new AckRow(name, f.Section, f.Name, f.Msb, f.Lsb, f.Class, f.BehavesAs, f.Page, f.Path)),
                        r == LifcrOffset || r == HifcrOffset ? (Func<uint>)null : () => Served(o));
                }
            }
        }

        public long Size => 0x400;

        // TVI-WO-1309 S5: the registers this guard records acknowledged fields on, each with how its value at reset is taken
        // (Records.Baselines), for the monitor: tests/1309/baselines.tsv holds the list to the stock source.
        public string AcknowledgedBaselines => records.Baselines;

        // The streams' interrupt lines, the platform's `[0-7] -> nvic@[...]` (UpdateLine).
        public IReadOnlyDictionary<int, IGPIO> Connections => connections;

        // DMAMUX1's request lines for this controller's streams (`dmamux1: [0-7] -> tviburiDma1@[0-7]`).
        // A request that moved an item: circular mode and the end of a transfer. The stock model moves one only on a rising
        // request to an enabled peripheral-to-memory stream (STM32DMA.cs L164-183); AfterRequest sees NDT unchanged otherwise.
        public void OnGPIO(int number, bool value)
        {
            var before = number >= 0 && number < Streams ? Items(number) : 0;
            if(number >= 0 && number < Streams && Paced(number, cr[number]))
            {
                Serve(number);   // TVI-WO-1315: an edge of a paced request; its level is the source's (Serve)
                return;
            }
            inner.OnGPIO(number, value);
            if(before != 0)
            {
                AfterRequest(number, before);
                UpdateLine(number);
            }
        }

        public void Reset()
        {
            inner.Reset();
            ResetCopies();
            for(var i = 0; i < Streams; i++)
            {
                UpdateLine(i);
            }
            records.TakeBaseline();
        }

        public void Dispose()
        {
            records.End();
        }

        // ---- bus access ----------------------------------------------------------------------------------------

        public uint ReadDoubleWord(long offset)
        {
            return Read(offset, 32);
        }

        public void WriteDoubleWord(long offset, uint value)
        {
            Write(offset, value, 32);
        }

        public ushort ReadWord(long offset)
        {
            return (ushort)Read(offset, 16);
        }

        public void WriteWord(long offset, ushort value)
        {
            Write(offset, value, 16);
        }

        public byte ReadByte(long offset)
        {
            return (byte)Read(offset, 8);
        }

        public void WriteByte(long offset, byte value)
        {
            Write(offset, value, 8);
        }

        // A sub-word access never reaches the stock model, which drops it (measure.md D14), in either mode.
        private uint Read(long offset, int width)
        {
            if(Unloaded(offset, 0, width) || Narrow(offset, 0, width, "read"))
            {
                return 0;
            }
            if(BusClock(false, offset, 0, width) == Records.Clock.Dropped)
            {
                return 0;
            }
            if(RegisterOffset(offset) < 0)
            {
                records.Refuse("TVI-DMA-READ", Unmodeled, "DMA+0x" + offset.ToString("X"), "no register at offset 0x" + offset.ToString("X"),
                    "read of a DMA offset where RM0433 defines no register: the twin cannot say what silicon returns",
                    "RM0433 Rev 9 §15.5.11 Table 117 p668-671", State(Stream(offset)), offset, 0, width);
                return records.Recorded ? inner.ReadDoubleWord(offset) : 0;
            }
            return Served(offset);
        }

        private void Write(long offset, uint value, int width)
        {
            if(Unloaded(offset, value, width) || Narrow(offset, value, width, "write"))
            {
                return;
            }
            var r = RegisterOffset(offset);
            var s = Stream(offset);
            var word = value;
            var refused = false;
            if(r < 0)
            {
                records.Refuse("TVI-DMA-FIELD", Unmodeled, "DMA+0x" + offset.ToString("X"), "no register at offset 0x" + offset.ToString("X"),
                    "write to a DMA offset where RM0433 defines no register: the twin cannot say what silicon does",
                    "RM0433 Rev 9 §15.5.11 Table 117 p668-671", State(s), offset, word, width);
                if(records.Recorded)
                {
                    inner.WriteDoubleWord(offset, word);
                }
                return;
            }
            var clock = BusClock(true, offset, word, width);
            if(clock == Records.Clock.Dropped)
            {
                return;
            }
            refused = clock == Records.Clock.Refused;
            if(s >= 0)
            {
                refused |= RefusedEnabled(offset, s, r, ref word);
            }
            if(!refused || records.Recorded)
            {
                refused |= RefusedField(offset, r, word, width, s);
            }
            if(s >= 0 && r == CrOffset && (word & EnBit) != 0 && !Enabled(s) && (!refused || records.Recorded))
            {
                refused |= RefusedAtEnable(offset, s, word);
            }
            if(refused && !records.Recorded)
            {
                return;
            }
            // MINC's path is judged before the stream runs: the stock model moves a memory-to-peripheral transfer at this write.
            var minc = s >= 0 && r == CrOffset && (word & EnBit) != 0 && !Enabled(s) && MincPath(s, word) && !Paced(s, word);
            Pass(offset, s, r, word);
            records.Acknowledge(refused, offset, word, offset, value, width);
            if(minc)
            {
                records.AcknowledgePath(refused, offset, MincPathName, word, offset, value, width);
            }
        }

        // TVI-WO-1309 S6b (ruled 2026-12-20T18:46Z item 1): MINC's wrong path, the row's predicate. With MINC = 0 and more than one
        // item to move from memory, the stock engine reads the memory item once into a buffer otherwise 0 (DmaEngine.cs L66-74), so a
        // peripheral receives the item and then zeros (L159-185), and memory at a fixed address ends holding the last, zero, unit
        // (L148-156), where silicon sends the item at each request (RM0433 Rev 9 §15.5.5 p663, MINC; §15.3.7 p646). Memory written
        // with PINC = 1 gets the item in every unit (L133-143), as silicon writes it. Taken, it records (non-failing: the row's text
        // says why); untaken, MINC = 0 passes as modelled, and MINC = 1 is the engine's increment, modelled, with no record either
        // way. "Memory" is the engine's own test (L50-51, L113-114): nothing mapped, or MappedMemory; its step clause holds in
        // direct mode, where PSIZE = MSIZE (TVI-DMA-SIZE refuses otherwise).
        private bool MincPath(int s, uint word)
        {
            // TVI-WO-1315 (1309-F10): memory-to-memory reads its source at PAR, stepped by PINC (STM32DMA.cs L307-316). With
            // PINC = 0 the engine reads that one item into a buffer otherwise 0; MINC = 1 then writes it to every unit (L124-140),
            // as silicon does, and MINC = 0 leaves the fixed destination holding the buffer's last unit, 0, where silicon writes the
            // item NDT times (probe.sh m2mone: 0 for 0x11111111; §15.5.5 p663, PINC and MINC).
            if(((word >> 6) & 3) == MemoryToMemory)
            {
                var n = Items(s) == 0 && programmed[s] != 0 ? programmed[s] : Items(s);
                return (word & (PincBit | MincBit)) == 0 && n > 1 && Memory(inner.ReadDoubleWord(StreamBase(s) + ParOffset));
            }
            if(((word >> 6) & 3) != MemoryToPeripheral || (word & MincBit) != 0)
            {
                return false;
            }
            var items = Items(s) == 0 && programmed[s] != 0 ? programmed[s] : Items(s);
            var b = StreamBase(s);
            return items > 1 && Memory(inner.ReadDoubleWord(b + M0arOffset))
                && !((word & PincBit) != 0 && Memory(inner.ReadDoubleWord(b + ParOffset)));
        }

        private bool Memory(uint address)
        {
            var at = machine.SystemBus.WhatIsAt(address);
            return at == null || at.Peripheral is MappedMemory;
        }

        private bool Unloaded(long offset, ulong value, int width)
        {
            if(records.LoadFailed)
            {
                records.Refuse("TVI-LOAD", Unmodeled, Name(RegisterOffset(offset)), "none", "the guard did not load: every access refuses",
                    Records.LoadCitation, "none", offset, value, width);
                return true;
            }
            var c = Config();
            if(c != null)
            {
                records.Refuse("TVI-DMA-CONFIG", Unmodeled, Name(RegisterOffset(offset)), "none",
                    "the platform gives this DMA guard what it cannot model: " + c + "; every access refuses",
                    "RM0433 Rev 9 Table 8 p134 (DMA1 at 0x40020000, DMA2 at 0x40020400); §17.3.2 p696 (DMAMUX1 channels 0-7 to DMA1, 8-15 to DMA2)",
                    "none", offset, value, width);
                return true;
            }
            return false;
        }

        private bool Narrow(long offset, ulong value, int width, string what)
        {
            if(width == 32 && (offset & 3) == 0)
            {
                return false;
            }
            records.Refuse("TVI-DMA-WIDTH", Unmodeled, Name(RegisterOffset(offset & ~3L)), width + "-bit " + what,
                "a " + width + "-bit DMA " + what + " at offset 0x" + offset.ToString("X")
                    + ": the DMA registers are accessed by words, and the twin cannot say what silicon does with this one",
                "RM0433 Rev 9 §15.5 p659", State(Stream(offset & ~3L)), offset, value, width);
            return true;
        }

        // What a read returns: CR (all but EN) and FCR from the copies, the rest from the stock model.
        private uint Served(long offset)
        {
            var r = RegisterOffset(offset);
            var s = Stream(offset);
            if(r == CrOffset)
            {
                return (cr[s] & ~EnBit) | (inner.ReadDoubleWord(offset) & EnBit);
            }
            if(r == FcrOffset)
            {
                return fcr[s];
            }
            if(r == LisrOffset || r == HisrOffset)
            {
                var v = inner.ReadDoubleWord(offset);
                var b = r == LisrOffset ? 0 : 4;
                for(var i = 0; i < 4; i++)
                {
                    v |= htif[b + i] ? 1u << (FlagShift[i] + HtifBit) : 0;
                }
                return v;
            }
            return inner.ReadDoubleWord(offset);
        }

        private void Pass(long offset, int s, long r, uint word)
        {
            // TVI-WO-1315: a stream paced by a timer's update request (PacedFromMemory) is enabled with the stock stream's EN set
            // by reflection, so the stock model never moves it whole; the guard moves it at each request (Serve).
            var paced = s >= 0 && r == CrOffset && (word & EnBit) != 0 && !Enabled(s) && Paced(s, word);
            if(s >= 0 && r == CrOffset && (word & EnBit) == 0)
            {
                pacedStart[s] = 0;
            }
            // Software clears EN while the stream runs: silicon's suspension (p654), after the stock model takes the write.
            var suspend = r == CrOffset && (word & EnBit) == 0 && Enabled(s) && Items(s) != 0;
            if(r == CrOffset)
            {
                cr[s] = word & CrBits;
            }
            else if(r == FcrOffset)
            {
                fcr[s] = (word & FcrWritable) | FcrEmpty;   // FS is read-only: 100, FIFO empty (p667)
            }
            else if(r == NdtrOffset && !Enabled(s))
            {
                programmed[s] = word & 0xFFFF;   // written only while disabled (p665); a refused write keeps nothing
                suspended[s] = false;
            }
            else if(r == LifcrOffset || r == HifcrOffset)
            {
                var b = r == LifcrOffset ? 0 : 4;
                for(var i = 0; i < 4; i++)
                {
                    htif[b + i] &= (word >> (FlagShift[i] + HtifBit) & 1) == 0;   // CHTIFx (p660-661)
                }
            }
            // The stock model moves the rest at every write of EN = 1 (its EN writeCallback, STM32DMA.cs L194, L237-244), so a
            // paced stream's EN, rising or running, never reaches it.
            var held = paced || (s >= 0 && r == CrOffset && (word & EnBit) != 0 && pacedStart[s] != 0);
            inner.WriteDoubleWord(offset, held ? word & ~EnBit : word);
            if(held)
            {
                IsEnabled(s).Value = true;
            }
            if(paced)
            {
                pacedStart[s] = Items(s);
                // The request's level is read at its source, the timer at PAR (the pair check, DMAMUX1's Pairs, refuses any other):
                // the stock DMAMUX forwards edges only (STM32_DMAMUX.cs L44-52), so a level raised before the channel selected it
                // never arrives, where silicon's channel selects the line itself (§17.4.4 p703). A request already held is served at
                // EN (p641).
                source[s] = Timer(s);
                Serve(s);
            }
            else if(s >= 0 && r == CrOffset && (word & EnBit) != 0 && ((word >> 6) & 3) == MemoryToMemory && Enabled(s) && Items(s) == 0)
            {
                inner.WriteDoubleWord(offset, word & ~EnBit);   // TVI-WO-1315 (D2): the copy is done, and silicon clears EN (p654, p665)
            }
            if(suspend)
            {
                Suspend(s);
            }
            if(s >= 0)
            {
                UpdateLine(s);   // HTIE written
            }
            else if(r == LifcrOffset || r == HifcrOffset)
            {
                for(var i = 0; i < 4; i++)
                {
                    UpdateLine((r == LifcrOffset ? 0 : 4) + i);
                }
            }
        }

        // Stream s served a request that moved an item, from `before` items left (OnGPIO).
        private void AfterRequest(int s, uint before)
        {
            var left = Items(s);
            if(left == before)
            {
                return;
            }
            var b = StreamBase(s);
            var n = programmed[s];
            if((cr[s] & CircBit) == 0)
            {
                if(left == 0)
                {
                    inner.WriteDoubleWord(b + CrOffset, inner.ReadDoubleWord(b + CrOffset) & ~EnBit);   // p654, p665
                }
                return;
            }
            if(left == 0 && n != 0)
            {
                inner.WriteDoubleWord(b + NdtrOffset, n);   // the wrap (p647, p665); TCIF is the stock model's
            }
            else if(n % 2 == 0 && n - left == n / 2)
            {
                htif[s] = true;   // half the data transferred (p657)
            }
        }

        private void UpdateLine(int s)
        {
            var isr = inner.ReadDoubleWord(s < 4 ? LisrOffset : HisrOffset);
            var tcif = (isr >> (FlagShift[s % 4] + TcifBit) & 1) != 0;
            lines[s].Set(((cr[s] & TcieBit) != 0 && tcif) || (htif[s] && (cr[s] & HtieBit) != 0));
        }

        // Software cleared EN while stream s ran (NDT > 0): silicon sets TCIF "to indicate the end of transfer due to the
        // stream interruption", and the next transfer starts at the addresses software programs (§15.3.16 p654; p666). The
        // stock model's own flag and offset, by reflection (checked at load, Check()).
        // ---- pacing (TVI-WO-1315) ---------------------------------------------------------------------------------

        // Stream s, with CR value crWord, runs memory-to-peripheral on a request its DMAMUX1 channel routes from PacedFromMemory
        // (the stock read: no record).
        private bool Paced(int s, uint crWord)
        {
            return ((crWord >> 6) & 3) == MemoryToPeripheral && dmamux != null && PacedFromMemory.Contains(dmamux.ReadDoubleWord(4 * (ChannelBase + s)) & 0x7F);
        }

        private GuardedSTM32_Timer Timer(int s)
        {
            return machine.SystemBus.WhatIsAt(inner.ReadDoubleWord(StreamBase(s) + ParOffset))?.Peripheral as GuardedSTM32_Timer;
        }

        private IFlagRegisterField IsEnabled(int s)
        {
            return (IFlagRegisterField)IsEnabledField.GetValue(((Array)StreamsField.GetValue(inner)).GetValue(s));
        }

        // While the request is held and items are left, move one: the item at M0AR (+ k x size with MINC) to PAR (+ k x size
        // with PINC), one access per request served (§15.3.8 p644, §15.3.13 p649). The timer guard drops the request after its
        // burst's last access, which ends the loop. At NDT = 0, TCIF and the EN clear as the stock model and this guard make them
        // for a peripheral-to-memory stream (p654, p665).
        private void Serve(int s)
        {
            if(serving[s] || pacedStart[s] == 0 || !Enabled(s))
            {
                return;
            }
            serving[s] = true;
            try
            {
                var b = StreamBase(s);
                var size = 1u << (int)((cr[s] >> 11) & 3);
                while(source[s]?.UpdateDmaRequest.IsSet == true && pacedStart[s] != 0 && Items(s) != 0)
                {
                    var k = pacedStart[s] - Items(s);
                    var from = inner.ReadDoubleWord(b + M0arOffset) + ((cr[s] & MincBit) != 0 ? k * size : 0);
                    var to = inner.ReadDoubleWord(b + ParOffset) + ((cr[s] & PincBit) != 0 ? k * size : 0);
                    inner.WriteDoubleWord(b + NdtrOffset, Items(s) - 1);
                    source[s].DmaAccess = true;   // the timer serves only the DMA's own access as a burst transfer
                    try
                    {
                        Move(from, to, size);
                    }
                    finally
                    {
                        source[s].DmaAccess = false;
                    }
                }
                if(pacedStart[s] != 0 && Items(s) == 0)
                {
                    pacedStart[s] = 0;
                    ((IFlagRegisterField[])IrqStatusField.GetValue(inner))[s].Value = true;   // TCIF (p659)
                    inner.WriteDoubleWord(b + CrOffset, inner.ReadDoubleWord(b + CrOffset) & ~EnBit);
                    UpdateInterruptsMethod.Invoke(inner, null);
                }
            }
            finally
            {
                serving[s] = false;
            }
            UpdateLine(s);
        }

        private void Move(ulong from, ulong to, uint size)
        {
            var bus = machine.SystemBus;
            switch(size)
            {
            case 1: bus.WriteByte(to, bus.ReadByte(from)); break;
            case 2: bus.WriteWord(to, bus.ReadWord(from)); break;
            default: bus.WriteDoubleWord(to, bus.ReadDoubleWord(from)); break;
            }
        }

        // At EN (unmodeled): a paced request whose PAR is not a guarded timer, which nothing here paces; an NDT that is not a
        // whole number of the timer's bursts (DBL + 1), which leaves a burst part-served at the transfer's end (RM0433 gives no
        // answer), or one enabled with the timer's burst part-served (BurstIndex not 0), which would end mid-burst however NDT
        // divides; and FIFO mode (DMDIS = 1) where the twin's transfer would differ from silicon's. FIFO mode is allowed on a
        // memory-to-memory stream, where silicon sets DMDIS itself (p667), and on a paced stream with single bursts and PSIZE =
        // MSIZE (the burst rows allow single only; TVI-DMA-SIZE makes the sizes equal), where each request moves one PSIZE item to
        // the peripheral (§15.3.13 p649-650) and FTH governs only memory bursts (Table 114 p652). The FIFO's reads from memory ahead of the requests are not modeled: the twin reads each item at its
        // request, so the two differ only if memory under the transfer changes while it runs.
        private bool RefusedPaced(long offset, int s, uint word, uint dir, ulong items)
        {
            var b = StreamBase(s);
            var id = dmamux == null ? 0 : dmamux.ReadDoubleWord(4 * (ChannelBase + s)) & 0x7F;
            var paced = dir == MemoryToPeripheral && PacedFromMemory.Contains(id);
            var timer = paced ? Timer(s) : null;
            var burst = timer?.BurstTransfers ?? 0;
            var refused = false;
            // The request's edges reach this guard through DMAMUX1 only where the platform wires the timer's line to its input.
            if(paced && (timer == null || !timer.UpdateDmaRequest.Endpoints.Any(e => ReferenceEquals(e.Receiver, dmamux) && e.Number == id)))
            {
                refused = Refuse(offset, s, word, "TVI-DMA-REQUEST", Unmodeled, "DMA_S" + s + "PAR = 0x" + inner.ReadDoubleWord(b + ParOffset).ToString("X") + " on request " + id + " (" + RequestName(id) + ")",
                    "stream " + s + " enabled on request " + id + " (" + RequestName(id) + ") with PAR at " + (timer == null ? "no guarded timer" : "a timer guard whose UpdateDmaRequest is not wired to DMAMUX1 input " + id)
                        + ": the request is paced only by a Tviburi timer guard's update DMA request on that input, so the twin cannot say when it arrives",
                    "RM0433 Rev 9 §17.3.2 Table 124 p697; §38.4.22 p1616 (TIMx_DMAR); TVI-WO-1315");
                if(!records.Recorded)
                {
                    return true;
                }
            }
            if(paced && timer != null && timer.BurstIndex != 0)
            {
                refused = Refuse(offset, s, word, "TVI-DMA-REQUEST", Unmodeled, "DMA_S" + s + "CR.EN = 1 on request " + id + " (" + RequestName(id) + ") with transfer " + timer.BurstIndex + " of " + burst + " next",
                    "stream " + s + " enabled on request " + id + " (" + RequestName(id) + ") with the timer's burst part-served (transfer " + timer.BurstIndex + " of DBL + 1 = " + burst
                        + " next): the transfer would end with a burst part-served, and RM0433 does not say what the timer's request does then",
                    "RM0433 Rev 9 §38.3.28 p1585-1586; §38.4.22 p1616 (the DMA index)");
                if(!records.Recorded)
                {
                    return true;
                }
            }
            if(paced && burst != 0 && items % (ulong)burst != 0)
            {
                refused = Refuse(offset, s, word, "TVI-DMA-REQUEST", Unmodeled, "DMA_S" + s + "NDTR.NDT = " + items + " on request " + id + " (" + RequestName(id) + "), bursts of " + burst,
                    "stream " + s + " enabled on request " + id + " (" + RequestName(id) + ") with NDT " + items + ", not a whole number of the timer's bursts (DBL + 1 = " + burst
                        + "): the transfer would end with a burst part-served, and RM0433 does not say what the timer's request does then",
                    "RM0433 Rev 9 §38.3.28 p1585-1586; §38.4.21 p1615 (DBL); §15.5.6 p665 (NDT)");
                if(!records.Recorded)
                {
                    return true;
                }
            }
            var f = fcr[s];
            if((f & DmdisBit) != 0)
            {
                if(dir != MemoryToMemory && !paced)
                {
                    refused |= Refuse(offset, s, word, "TVI-DMA-FIELD", Unmodeled, "DMA_SxFCR.DMDIS (bit 2) = 1 at EN, request " + id + " (" + RequestName(id) + ")",
                        "stream " + s + " enabled in FIFO mode (DMDIS = 1) on a stream no timer's update request paces: the FIFO would hold data the twin moves at once, "
                            + "so the twin cannot say when it arrives; FIFO mode is modeled on memory-to-memory and on a paced timer stream",
                        "RM0433 Rev 9 §15.3.14 p650-653; §15.5.10 p667 (FCR); TVI-WO-1315");
                }
            }
            return refused;
        }

        private void Suspend(int s)
        {
            ((IFlagRegisterField[])IrqStatusField.GetValue(inner))[s].Value = true;
            OffsetField.SetValue(((Array)StreamsField.GetValue(inner)).GetValue(s), 0ul);
            UpdateInterruptsMethod.Invoke(inner, null);
            suspended[s] = true;
        }

        private void ResetCopies()
        {
            for(var i = 0; i < Streams; i++)
            {
                cr[i] = 0;
                htif[i] = false;
                fcr[i] = FcrReset;
                programmed[i] = 0;
                suspended[i] = false;
                pacedStart[i] = 0;
            }
        }

        // ---- stream state --------------------------------------------------------------------------------------

        private bool Enabled(int s)
        {
            return (inner.ReadDoubleWord(StreamBase(s) + CrOffset) & EnBit) != 0;
        }

        // TVI-WO-1318 (1315-F21): for the timer guard's DCR rule, each paced stream this timer paces that is running, with its
        // items left, where they are not a whole number of bursts of `burst` transfers.
        public IEnumerable<string> PacedLeft(GuardedSTM32_Timer timer, int burst)
        {
            var dma = machine.TryGetLocalName(this, out var name) ? name : "dma";
            return Enumerable.Range(0, Streams).Where(s => pacedStart[s] != 0 && ReferenceEquals(source[s], timer) && Items(s) % burst != 0)
                .Select(s => dma + " stream " + s + " (NDT " + Items(s) + ")").ToArray();
        }

        private uint Items(int s)
        {
            return inner.ReadDoubleWord(StreamBase(s) + NdtrOffset) & 0xFFFF;
        }

        // 0 off, 1 running, 2 completed in the twin with EN still set.
        public int StreamState(int s)
        {
            return !Enabled(s) ? Off : Items(s) != 0 ? Running : Completed;
        }

        // The DMAMUX1 channel of stream s: DMA1's streams are channels 0-7, DMA2's 8-15 (p696).
        public int ChannelBase { get; private set; } = -1;

        // ---- rules ---------------------------------------------------------------------------------------------

        // TVI-DMA-EN / TVI-DMA-DONE: a protected field changed while the stream is enabled. In recorded mode the word is
        // passed on with the protected fields as silicon keeps them.
        private bool RefusedEnabled(long offset, int s, long r, ref uint word)
        {
            var state = StreamState(s);
            if(state == Off)
            {
                return false;
            }
            var mask = Protected(r);
            var old = Served(offset);
            var reg = Name(r);
            var running = state == Running;
            var at = running ? "running" : "completed in the twin";
            var circ = r == CrOffset && ((word ^ old) & CircBit) != 0;
            if(circ)
            {
                records.Refuse("TVI-DMA-CIRC", Unmodeled, reg, "DMA_SxCR.CIRC of stream " + s + " changed to " + ((word >> 8) & 1) + " (EN = 1, " + at + ")",
                    "DMA_SxCR.CIRC changed while the stream is enabled: RM0433 states no rule for this write, and forbids writing the register while EN reads 1 without saying what silicon does, so the twin cannot say whether the stream wraps",
                    "RM0433 Rev 9 §15.5.5 p664 (CIRC: no rule for a write under EN); p665 (EN: \"It is forbidden to write these registers when the EN bit is read as 1\")",
                    State(s), offset, word, 32);
                word = (word & ~CircBit) | (old & CircBit);
                if(!records.Recorded)
                {
                    return true;
                }
            }
            var half = r == CrOffset && (word & HtieBit) != 0 && (old & HtieBit) == 0 && (old & CircBit) == 0;
            if(half)
            {
                records.Refuse("TVI-DMA-HALF", Unmodeled, reg, "DMA_SxCR.HTIE of stream " + s + " set (EN = 1, " + at + ", CIRC = 0)",
                    "DMA_SxCR.HTIE set while a non-circular stream is enabled: the twin models HTIF on circular streams only, so this stream's half-transfer interrupt would never fire",
                    "RM0433 Rev 9 §15.3.19 p657 (HTIF); Table 116 p658; TVI-WO-1303a ruled 2026-11-25T18:49Z Q3", State(s), offset, word, 32);
                if(!records.Recorded)
                {
                    return true;
                }
            }
            var changed = (word ^ old) & mask;
            var restart = state == Completed && r == CrOffset && (word & EnBit) != 0 && programmed[s] != 0;
            if(changed == 0 && !restart)
            {
                return circ || half;
            }
            records.Refuse(running ? "TVI-DMA-EN" : "TVI-DMA-DONE", running ? PredictedFault : Unmodeled, reg,
                reg + " bits 0x" + changed.ToString("X8") + " of stream " + s + " (EN = 1, " + at + ")",
                running
                    ? reg + " written with a change to bits that can be written only while the stream is disabled: silicon ignores the write, so the stream does not do what the firmware wrote"
                    : changed == 0
                        ? reg + " written with EN = 1 after the twin completed the transfer: silicon cleared EN at the end of the transfer, so on silicon this write starts a new transfer with NDT reloaded, which the twin does not make (or, as a read-modify-write of the twin's EN, means something else): the twin cannot say"
                        : reg + " written with a change to bits that can be written only while the stream is disabled, after the twin completed the transfer and with EN still set: silicon may still be transferring (the twin completes a memory-to-peripheral transfer at once) or done and disabled, and the twin cannot say which",
                "RM0433 Rev 9 " + Citation(r) + "; §15.5.5 p665 (EN)", State(s), offset, word, 32);
            word = (word & ~mask) | (old & mask);
            return true;
        }

        private static uint Protected(long r)
        {
            switch(r)
            {
            case CrOffset: return CrProtected;
            case NdtrOffset: case ParOffset: case M0arOffset: case M1arOffset: return 0xFFFFFFFF;
            case FcrOffset: return DmdisBit | FthBits;
            }
            return 0;
        }

        private static string Citation(long r)
        {
            switch(r)
            {
            case CrOffset: return "§15.5.5 p662-664";
            case NdtrOffset: return "§15.5.6 p665";
            case ParOffset: return "§15.5.7 p666";
            case M0arOffset: return "§15.5.8 p666";
            case M1arOffset: return "§15.5.9 p666";
            }
            return "§15.5.10 p667";
        }

        private bool RefusedField(long offset, long r, uint word, int width, int s)
        {
            foreach(var f in Fields.Where(x => x.Offset == r))
            {
                var v = f.Of(word);
                if(f.Allowed != null && !f.Allowed.Contains(v) && !records.Unchanged(offset, f.Class, f.Msb, f.Lsb, word))
                {
                    var reg = Name(r);
                    records.Refuse("TVI-DMA-FIELD", Unmodeled, reg, reg + "." + f.Name + " (" + f.Bits + ") = " + f.Format(v),
                        reg + "." + f.Name + " written with a value the model does not implement: the model behaves as " + f.BehavesAs
                            + " (allowed: " + string.Join(", ", f.Allowed.Select(f.Format)) + ")",
                        "RM0433 Rev 9 " + f.Section + " p" + f.Page + "; allow-list row " + f.Register + "." + f.Name + " (TVI-WO-1303.measure.md §5 Q6)",
                        State(s), offset, word, width);
                    return true;
                }
            }
            return false;
        }

        // The checks at the write that sets EN, on the configuration the stream starts with.
        private bool RefusedAtEnable(long offset, int s, uint word)
        {
            var b = StreamBase(s);
            var dir = (word >> 6) & 3;
            var reload = Items(s) == 0 && programmed[s] != 0;
            var items = (ulong)(reload ? programmed[s] : Items(s));
            var size = 1ul << (int)((word >> 11) & 3);
            var refused = false;
            if(((word >> 11) & 3) != ((word >> 13) & 3))
            {
                refused = Refuse(offset, s, word, "TVI-DMA-SIZE", Unmodeled, "DMA_SxCR.PSIZE = " + ((word >> 11) & 3) + ", MSIZE = " + ((word >> 13) & 3),
                    "stream " + s + " enabled with PSIZE and MSIZE different: silicon forces MSIZE to PSIZE in direct mode and runs memory-to-memory in FIFO mode only, while the stock model counts the transfer in MSIZE items, so the twin cannot say what moves",
                    "RM0433 Rev 9 §15.5.5 p663 (MSIZE); §15.3.8 p645 (memory-to-memory: direct mode not allowed); p648 (NDT in PSIZE items)");
                if(!records.Recorded)
                {
                    return true;
                }
            }
            if((word & CircBit) != 0 && dir != PeripheralToMemory)
            {
                var m2m = dir == MemoryToMemory;
                refused |= Refuse(offset, s, word, "TVI-DMA-CIRC", Unmodeled, "DMA_SxCR.CIRC = 1, DIR = " + dir,
                    "stream " + s + " enabled in circular mode " + (m2m
                        ? "memory-to-memory, which RM0433 does not allow (\"the circular and direct modes are not allowed\"), and does not say what silicon does with it"
                        : "memory-to-peripheral: the twin moves a memory-to-peripheral transfer at the EN write, unpaced by any request, so a circular one would wrap with no request")
                        + ": the twin cannot say what silicon moves when",
                    m2m ? "RM0433 Rev 9 §15.3.8 p645; §15.5.5 p664 (CIRC)" : "RM0433 Rev 9 §15.3.10 p647; §15.5.5 p664 (CIRC); TVI-WO-1303.measure.md D9");
                if(!records.Recorded)
                {
                    return true;
                }
            }
            if((word & CircBit) != 0 ? items % 2 == 1 : (word & HtieBit) != 0)
            {
                var circular = (word & CircBit) != 0;
                refused |= Refuse(offset, s, word, "TVI-DMA-HALF", Unmodeled, circular ? "DMA_S" + s + "NDTR.NDT = " + items + " (odd, circular)" : "DMA_SxCR.HTIE = 1, CIRC = 0",
                    circular
                        ? "stream " + s + " enabled in circular mode with an odd NDT (" + items + "): HTIF is set once half the data have been transferred, and RM0433 states no count for an odd NDT, so the twin cannot say when HTIF sets"
                        : "stream " + s + " enabled with HTIE = 1 and CIRC = 0: the twin models HTIF on circular streams only, so this stream's half-transfer interrupt would never fire",
                    circular ? "RM0433 Rev 9 §15.3.19 p657 (HTIF); §15.5.6 p665 (NDT)" : "RM0433 Rev 9 §15.3.19 p657 (HTIF); TVI-WO-1303a ruled 2026-11-25T18:49Z Q3");
                if(!records.Recorded)
                {
                    return true;
                }
            }
            if(suspended[s])
            {
                suspended[s] = false;
                refused |= Refuse(offset, s, word, "TVI-DMA-OFFSET", Unmodeled, "stream " + s + " re-enabled after a suspension, NDTR not rewritten",
                    "stream " + s + " enabled again after software suspended it (EN cleared mid-transfer) with no NDTR write since: RM0433 has software rewrite NDTR before the restart (p654), and NDT reloads the programmed value at a re-enable after a completed transfer (p665), which TCIF declared this one, so the twin cannot say whether silicon moves the remaining items or the programmed count",
                    "RM0433 Rev 9 §15.3.16 p654; §15.5.6 p665 (NDT); TVI-WO-1305 (adversarial pass G2)");
                if(!records.Recorded)
                {
                    return true;
                }
            }
            if(items != 0)
            {
                var par = inner.ReadDoubleWord(b + ParOffset);
                var m0 = inner.ReadDoubleWord(b + M0arOffset);
                refused |= RefusedSpan(offset, s, word, "PAR", par, (word & PincBit) != 0 ? items * size : size);
                if(!refused || records.Recorded)
                {
                    refused |= RefusedSpan(offset, s, word, "M0AR", m0, (word & MincBit) != 0 ? items * size : size);
                }
            }
            if(reload && (!refused || records.Recorded))
            {
                refused |= Refuse(offset, s, word, "TVI-DMA-RELOAD", Unmodeled, "DMA_S" + s + "NDTR.NDT = 0 (programmed " + programmed[s] + ")",
                    "stream " + s + " enabled again with NDT = 0 after " + programmed[s] + " items were programmed: silicon reloads the programmed value when the stream is enabled again and transfers it, and the stock model never reloads, so the twin would move nothing",
                    "RM0433 Rev 9 §15.5.6 p665 (NDT)");
            }
            if(dir != MemoryToMemory && (!refused || records.Recorded))
            {
                refused |= RefusedRoute(offset, s, word, dir);
            }
            if(!refused || records.Recorded)
            {
                refused |= RefusedPaced(offset, s, word, dir, items);
            }
            return refused;
        }

        private bool RefusedSpan(long offset, int s, uint word, string which, uint start, ulong length)
        {
            var end = start + length - 1;
            string rule = null, kind = null, condition = null, citation = null, region = null;
            if(end > 0xFFFFFFFFul)
            {
                rule = "TVI-DMA-ADDRESS"; kind = Unmodeled; region = "past 0xFFFFFFFF";
                condition = "stream " + s + " enabled with " + which + " = 0x" + start.ToString("X8") + " over " + length
                    + " bytes, which wraps past 0xFFFFFFFF: the twin cannot say what silicon addresses";
                citation = "RM0433 Rev 9 §2.3.2 Table 7 p130-131";
            }
            else if((region = Tcm(start, end)) != null)
            {
                rule = "TVI-DMA-TCM"; kind = PredictedFault;
                condition = "stream " + s + " enabled with " + which + " = 0x" + start.ToString("X8") + " over " + length + " bytes, in " + region
                    + ", which DMA1 and DMA2 cannot reach: their memory and peripheral buses access all internal memories except ITCM and DTCM, so silicon does not move this data";
                citation = "RM0433 Rev 9 §2.1.6 p108 (DMA1 and DMA2 controllers); §2.3.2 Table 7 p131 (ITCM, DTCM)";
            }
            else if((region = Unmapped(start, end)) != null)
            {
                rule = "TVI-DMA-ADDRESS"; kind = Unmodeled;
                condition = "stream " + s + " enabled with " + which + " = 0x" + start.ToString("X8") + " over " + length + " bytes, with a byte at "
                    + region + ", in no region the memory map maps: the twin cannot say what silicon does";
                citation = "RM0433 Rev 9 §2.3.2 Table 7 p130-131";
            }
            if(rule == null)
            {
                return false;
            }
            return Refuse(offset, s, word, rule, kind, "DMA_S" + s + which + " = 0x" + start.ToString("X8") + " (" + region + ")", condition, citation);
        }

        private static string Tcm(ulong start, ulong end)
        {
            if(start <= ItcmEnd)
            {
                return "ITCM (0x00000000-0x0000FFFF)";
            }
            if(start <= DtcmEnd && end >= DtcmStart)
            {
                return "DTCM (0x20000000-0x2001FFFF)";
            }
            return null;
        }

        // The first byte of [start, end] in no region Table 7 maps (p130-131), as hex; null when every byte is mapped.
        private static string Unmapped(ulong start, ulong end)
        {
            var a = start;
            while(a <= end)
            {
                var m = Mapped.FirstOrDefault(x => x.Item1 <= a && a <= x.Item2);
                if(m == null)
                {
                    return "0x" + a.ToString("X8");
                }
                a = m.Item2 + 1;
            }
            return null;
        }

        private bool RefusedRoute(long offset, int s, uint word, uint dir)
        {
            var ch = ChannelBase + s;
            var cxcr = dmamux.ReadDoubleWord(4 * ch);
            var id = cxcr & 0x7F;
            var where = "DMAMUX1_C" + ch + "CR.DMAREQ_ID = " + id;
            var p2m = dir == PeripheralToMemory;
            if(id == 0 || id == 54 || id >= 116)
            {
                return Refuse(offset, s, word, "TVI-DMA-ROUTE", PredictedFault, where + (id == 0 ? " (no request)" : " (reserved)"),
                    "stream " + s + " enabled " + (p2m ? "peripheral-to-memory" : "memory-to-peripheral") + " on DMAMUX1 channel " + ch + ", which "
                        + (id == 0 ? "selects no DMA request line" : "selects a reserved request") + ": no request reaches the stream on silicon, so it moves nothing"
                        + (p2m ? "" : ", where the twin moves the whole transfer at once"),
                    id == 0 ? "RM0433 Rev 9 §17.4.2 p703 (the null value selects no request line)" : "RM0433 Rev 9 §17.3.2 Table 124 p697-698 (Reserved)");
            }
            var refused = false;
            if(id <= 8)
            {
                refused = Refuse(offset, s, word, "TVI-DMA-MUX", Unmodeled, where + " (" + RequestName(id) + ")",
                    "stream " + s + " enabled on DMAMUX1 channel " + ch + " with request generator " + (id - 1)
                        + ": DMAMUX1's request generators are stock tags, so the twin cannot say when requests arrive",
                    "RM0433 Rev 9 §17.3.2 Table 124 p697; §17.6.7 p712 (DMAMUX1_RGxCR)");
                if(!records.Recorded)
                {
                    return true;
                }
            }
            for(var other = 0; other < 16; other++)
            {
                if(other == ch || (dmamux.ReadDoubleWord(4 * other) & 0x7F) != id)
                {
                    continue;
                }
                var state = OtherState(other);
                if(state == Off)
                {
                    continue;
                }
                var running = state == Running;
                refused |= Refuse(offset, s, word, "TVI-DMA-SHARED", running ? PredictedFault : Unmodeled, where + " on channels " + ch + " and " + other,
                    "stream " + s + " enabled on DMAMUX1 channel " + ch + " with the request channel " + other + " also selects, while that channel's stream "
                        + (running ? "is running: both streams answer one request line, which RM0433 forbids unless they are never active together"
                                   : "has been completed by the twin with EN still set: whether it is still active on silicon, the twin cannot say"),
                    "RM0433 Rev 9 §17.4.2 p704 (Caution)");
                if(refused && !records.Recorded)
                {
                    return true;
                }
            }
            var raised = p2m ? RaisedToMemory : RaisedFromMemory.Concat(PacedFromMemory).ToArray();
            if(!raised.Contains(id))
            {
                refused |= Refuse(offset, s, word, "TVI-DMA-REQUEST", Unmodeled, where + " (" + RequestName(id) + ")",
                    "stream " + s + " enabled " + (p2m ? "peripheral-to-memory" : "memory-to-peripheral") + " on request " + id + " (" + RequestName(id) + "), which no model "
                        + (p2m ? "raises, so the twin would move no data" : "is acknowledged for: the twin would move the whole transfer at once, unpaced by any request")
                        + "; the twin cannot say what silicon moves when",
                    "RM0433 Rev 9 §17.3.2 Table 124 p697-698; TVI-WO-1303.measure.md §2.2, §5 Q5 (c)");
            }
            refused |= raised.Contains(id) && dmamux is GuardedSTM32H7_DMAMUX g && g.RefusedPair(ch, inner.ReadDoubleWord(StreamBase(s) + ParOffset), p2m, offset, word, inner.ReadDoubleWord(StreamBase(s) + NdtrOffset), records.OwnerName);   // TVI-WO-1308 Q3: PAR against the route
            return refused;
        }

        private bool Refuse(long offset, int s, uint word, string rule, string kind, string bit, string condition, string citation)
        {
            records.Refuse(rule, kind, "DMA_SxCR", bit, condition, citation, State(s), offset, word, 32);
            return true;
        }

        // The state of the stream DMAMUX1 channel c serves, from the guard of the controller it belongs to; off when that
        // controller has no guard on this machine.
        private int OtherState(int c)
        {
            if(c / Streams == ChannelBase / Streams)
            {
                return StreamState(c % Streams);
            }
            var other = (machine as Machine)?.GetPeripheralsOfType<GuardedSTM32DMA>().FirstOrDefault(g => g != this && g.ChannelBase == c - c % Streams);
            return other == null ? Off : other.StreamState(c % Streams);
        }

        private static string RequestName(uint id)
        {
            return id < RequestNames.Length ? RequestNames[id] : "reserved";
        }

        private string Config()
        {
            if(config == null)
            {
                config = Check();
            }
            return config.Length == 0 ? null : config;
        }

        private string Check()
        {
            if(dmamux == null)
            {
                return "no `dmamux` (the stock DMAMUX1), so no request route can be read";
            }
            if(StreamsField == null || IrqStatusField == null || UpdateInterruptsMethod == null || OffsetField == null)
            {
                return "this Renode build's STM32DMA lacks the private members a suspension is modeled through (streams, "
                    + "transferCompleteIrqStatus, UpdateInterrupts, Stream.dataOffset), so a software disable cannot be modeled";
            }
            if(IsEnabledField == null)
            {
                return "this Renode build's STM32DMA lacks Stream.isEnabled, which a paced stream's enable is modeled through (TVI-WO-1315)";
            }
            ulong start;
            try
            {
                var points = machine.SystemBus.GetRegistrationPoints(this).ToArray();
                if(points.Length != 1)
                {
                    return points.Length + " bus registrations, not one";
                }
                start = points[0].Range.StartAddress;
            }
            catch(Exception e)
            {
                return "no bus registration (" + e.GetType().Name + ")";
            }
            if(start != Dma1Base && start != Dma2Base)
            {
                return "bus address 0x" + start.ToString("X") + ", which is neither DMA1's nor DMA2's";
            }
            ChannelBase = start == Dma1Base ? 0 : Streams;
            return "";
        }

        private string State(int s)
        {
            if(s < 0)
            {
                return "streams " + string.Concat(Enumerable.Range(0, Streams).Select(i => "SOR"[StreamState(i)]));
            }
            var b = StreamBase(s);
            return "S" + s + "CR=0x" + Served(b + CrOffset).ToString("X") + " NDTR=0x" + Items(s).ToString("X")
                + " PAR=0x" + inner.ReadDoubleWord(b + ParOffset).ToString("X") + " M0AR=0x" + inner.ReadDoubleWord(b + M0arOffset).ToString("X")
                + " state=" + new[] { "off", "running", "completed" }[StreamState(s)]
                + (ChannelBase < 0 || dmamux == null ? "" : " DMAMUX1_C" + (ChannelBase + s) + "CR=0x" + dmamux.ReadDoubleWord(4 * (ChannelBase + s)).ToString("X"));
        }

        // TVI-DMA-ENABLE (TVI-WO-1311; RUL-18, amended 2026-12-24): an access with DMA1EN/DMA2EN = 0 (Records.BusClock). A write that
        // changes nothing by effect (ruled 2026-12-24T14:48Z (a)) is dropped, as silicon ignores it (p373); a read serves 0 and is
        // recorded (Records.ClockOffRead). A write to an offset with no register is TVI-DMA-FIELD's, unmodeled whether clocked or not.
        private Records.Clock BusClock(bool write, long offset, uint word, int width)
        {
            if(records.BusClockOn(out var known, out var enableName, out var page))
            {
                return Records.Clock.On;
            }
            var r = RegisterOffset(offset);
            return records.BusClock("TVI-DMA-ENABLE", write, Name(r), offset, word, width, write && Unchanged(offset, r, word), State(Stream(offset)),
                known, enableName, page);
        }

        // By effect: LIFCR and HIFCR (write-only) clear the LISR or HISR flag at each bit written 1 (p660-661), so a write changes
        // nothing when every flag it would clear is already 0 (as served, with the guard's own HTIF); LISR and HISR are read-only;
        // any other register on the bits its rows can change (Records.Writable), as served (EN as the stock model holds it).
        private bool Unchanged(long offset, long r, uint word)
        {
            var mask = Records.Writable(Fields.Where(f => f.Offset == r).Select(f => Tuple.Create(f.Msb, f.Lsb, f.Class)));
            if(r == LifcrOffset || r == HifcrOffset)
            {
                return (word & mask & Served(r - (LifcrOffset - LisrOffset))) == 0;
            }
            return mask == 0 || ((word ^ Served(offset)) & mask) == 0;
        }

        // The register an offset decodes to, as stream 0's offset (0x00-0x24), or -1 when there is none.
        private static long RegisterOffset(long offset)
        {
            if(offset < 0 || offset >= StreamEnd)
            {
                return -1;
            }
            return offset < CrOffset ? offset & ~3L : CrOffset + (offset - CrOffset) % StreamStep;
        }

        private static int Stream(long offset)
        {
            return offset < CrOffset || offset >= StreamEnd ? -1 : (int)((offset - CrOffset) / StreamStep);
        }

        private static long StreamBase(int s)
        {
            return s * StreamStep;
        }

        private static string Name(long r)
        {
            var f = Fields.FirstOrDefault(x => x.Offset == r);
            return f != null ? f.Register : "none";
        }

        private readonly IMachine machine;
        private readonly STM32_DMAMUX dmamux;
        private readonly STM32DMA inner;
        private readonly Records records;
        private readonly uint[] cr = new uint[Streams];
        private readonly uint[] fcr = new uint[Streams];
        // The guard's half-transfer flags (p659-661) and the streams' interrupt lines (UpdateLine).
        private readonly bool[] htif = new bool[Streams];
        private readonly GPIO[] lines = Enumerable.Range(0, Streams).Select(_ => new GPIO()).ToArray();
        private readonly IReadOnlyDictionary<int, IGPIO> connections;
        // The NDT software last wrote to each stream, which silicon reloads at a re-enable (p665).
        private readonly uint[] programmed = new uint[Streams];
        // Suspended by software (Suspend) with no NDTR write since: TVI-DMA-OFFSET at the next enable.
        private readonly bool[] suspended = new bool[Streams];
        private readonly GuardedSTM32_Timer[] source = new GuardedSTM32_Timer[Streams];   // TVI-WO-1315: a paced stream's timer, at EN
        private readonly uint[] pacedStart = new uint[Streams];  // a paced stream's NDT at EN (0: not running paced)
        private readonly bool[] serving = new bool[Streams];
        private string config;

        private const int Streams = 8;
        private const int Off = 0;
        private const int Running = 1;
        private const int Completed = 2;
        private const long StreamStep = 0x18;
        private const long StreamEnd = 0x10 + 8 * 0x18;
        private const long CrOffset = 0x10;
        private const long NdtrOffset = 0x14;
        private const long ParOffset = 0x18;
        private const long M0arOffset = 0x1C;
        private const long M1arOffset = 0x20;
        private const long FcrOffset = 0x24;
        private const uint EnBit = 1;
        private const uint HtieBit = 1u << 3;
        private const uint TcieBit = 1u << 4;
        private const uint CircBit = 1u << 8;
        private const long LisrOffset = 0x00;
        private const long HisrOffset = 0x04;
        private const long LifcrOffset = 0x08;
        private const long HifcrOffset = 0x0C;
        // Each stream's group of flags in LISR/HISR and LIFCR/HIFCR starts at bit 0, 6, 16 or 22; HTIF is bit 4 of it (p659-661).
        private static readonly int[] FlagShift = { 0, 6, 16, 22 };
        private const int HtifBit = 4;
        private const int TcifBit = 5;
        private const uint PincBit = 1u << 9;
        private const uint MincBit = 1u << 10;
        private const uint DmdisBit = 1u << 2;
        private const uint FthBits = 3;
        private const uint CrBits = 0x01FFFFFF;
        // MBURST, PBURST, CT, DBM, PL, PINCOS, MSIZE, PSIZE, MINC, PINC, DIR, PFCTRL (pp. 662-664).
        private const uint CrProtected = 0x01EFFEE0;
        private const uint FcrWritable = 0x87;
        private const uint FcrEmpty = 0x20;
        private const uint FcrReset = 0x21;
        private const uint PeripheralToMemory = 0;
        private const uint MemoryToPeripheral = 1;
        private const string MincPathName = "TVI-DMA-MINC";   // the record MINC's row names as its path
        private const uint MemoryToMemory = 2;
        private const ulong Dma1Base = 0x40020000;
        private const ulong Dma2Base = 0x40020400;
        private const ulong ItcmEnd = 0x0000FFFF;
        private const ulong DtcmStart = 0x20000000;
        private const ulong DtcmEnd = 0x2001FFFF;

        private const string Unmodeled = "unmodeled";
        private const string PredictedFault = "predicted-fault";
        // Every rule this guard refuses as predicted-fault, by name (TVI-WO-1309 S7; Records' predictedFaults says what reads it).
        private static readonly string[] PredictedFaults = { "TVI-DMA-EN", "TVI-DMA-TCM", "TVI-DMA-ROUTE", "TVI-DMA-SHARED", "TVI-DMA-ENABLE" };

        // The regions Table 7 maps (RM0433 Rev 9 p130-131) besides the TCMs, which TVI-DMA-TCM judges first. System memory
        // bank 2 (0x1FF40000-0x1FF5FFFF) is left out: p131 prints it inside a Reserved row (0x1FF20000-0x1FFFFFFF), so the
        // twin cannot say which holds, and a span there is unmodeled (a FEEDBACK row). 0x40000000-
        // 0x5FFFFFFF is the peripheral area as a whole (Table 8 p134 lists its holes, which this rule does not).
        private static readonly Tuple<ulong, ulong>[] Mapped =
        {
            Tuple.Create(0x08000000ul, 0x081FFFFFul), Tuple.Create(0x1FF00000ul, 0x1FF1FFFFul), Tuple.Create(0x24000000ul, 0x2407FFFFul),
            Tuple.Create(0x30000000ul, 0x30047FFFul), Tuple.Create(0x38000000ul, 0x3800FFFFul), Tuple.Create(0x38800000ul, 0x38800FFFul),
            Tuple.Create(0x40000000ul, 0x5FFFFFFFul), Tuple.Create(0x60000000ul, 0x9FFFFFFFul), Tuple.Create(0xC0000000ul, 0xDFFFFFFFul),
        };

        // Requests a model raises (measure.md §2.2): 37, 39 SPI1/SPI2 RX (wired by the consumer's platforms), 77 cryp, 83 spi4,
        // 9, 115 the ADCs; and those acknowledged by name for ArduPilot's recorded boot (ruled Q5 (c)): 41 usart1_rx_dma
        // (no model raised it then), and memory-to-peripheral 38, 40, 42 (moves at EN, unpaced).
        // TVI-WO-1305 (ruled 2026-11-24T18:55Z Q6): 41, 43 and 45 (usart1/2/3_rx_dma) are raised by the USART guard where the
        // platform wires its ReceiveDmaRequest, and move nothing where it does not; 46 (usart3_tx_dma) is the armed run's.
        // TVI-WO-1300d (ruled 2026-12-01T05:16Z Q2): 71 (usart6_rx_dma) as 41, 43 and 45; 72 (usart6_tx_dma) acknowledged unpaced as 42 and 46
        // (p605), Sentinel-03's WIFI MAVLink port.
        private static readonly uint[] RaisedToMemory = { 9, 37, 39, 41, 43, 45, 71, 77, 83, 115 };
        private static readonly uint[] RaisedFromMemory = { 38, 40, 42, 46, 72 };
        // TVI-WO-1315: TIM1_UP and TIM8_UP, memory-to-peripheral, paced: the guard moves one item per access while the
        // timer guard holds its update DMA request (GuardedSTM32_Timer.UpdateDmaRequest), as silicon serves a request (§15.3.8 p644).
        private static readonly uint[] PacedFromMemory = { 15, 51 };

        // The stock STM32DMA's private members a suspension is modeled through (STM32DMA.cs L118-136, L160, L256, L262).
        private const BindingFlags Private = BindingFlags.NonPublic | BindingFlags.Instance;
        private static readonly FieldInfo StreamsField = typeof(STM32DMA).GetField("streams", Private);
        private static readonly FieldInfo IrqStatusField = typeof(STM32DMA).GetField("transferCompleteIrqStatus", Private);
        private static readonly MethodInfo UpdateInterruptsMethod = typeof(STM32DMA).GetMethod("UpdateInterrupts", Private);
        private static readonly FieldInfo OffsetField = StreamsField?.FieldType.GetElementType()?.GetField("dataOffset", Private);
        private static readonly FieldInfo IsEnabledField = StreamsField?.FieldType.GetElementType()?.GetField("isEnabled", Private);   // TVI-WO-1315 (STM32DMA.cs L194)

        // RM0433 Rev 9 Table 124 (p697-698), by DMAREQ_ID.
        private static readonly string[] RequestNames =
        {
            "none", "dmamux1_req_gen0", "dmamux1_req_gen1", "dmamux1_req_gen2", "dmamux1_req_gen3", "dmamux1_req_gen4", "dmamux1_req_gen5",
            "dmamux1_req_gen6", "dmamux1_req_gen7", "adc1_dma", "adc2_dma", "TIM1_CH1", "TIM1_CH2", "TIM1_CH3", "TIM1_CH4", "TIM1_UP",
            "TIM1_TRIG", "TIM1_COM", "TIM2_CH1", "TIM2_CH2", "TIM2_CH3", "TIM2_CH4", "TIM2_UP", "TIM3_CH1", "TIM3_CH2", "TIM3_CH3",
            "TIM3_CH4", "TIM3_UP", "TIM3_TRIG", "TIM4_CH1", "TIM4_CH2", "TIM4_CH3", "TIM4_UP", "i2c1_rx_dma", "i2c1_tx_dma",
            "i2c2_rx_dma", "i2c2_tx_dma", "spi1_rx_dma", "spi1_tx_dma", "spi2_rx_dma", "spi2_tx_dma", "usart1_rx_dma", "usart1_tx_dma",
            "usart2_rx_dma", "usart2_tx_dma", "usart3_rx_dma", "usart3_tx_dma", "TIM8_CH1", "TIM8_CH2", "TIM8_CH3", "TIM8_CH4",
            "TIM8_UP", "TIM8_TRIG", "TIM8_COM", "reserved", "TIM5_CH1", "TIM5_CH2", "TIM5_CH3", "TIM5_CH4", "TIM5_UP", "TIM5_TRIG",
            "spi3_rx_dma", "spi3_tx_dma", "uart4_rx_dma", "uart4_tx_dma", "uart5_rx_dma", "uart5_tx_dma", "dac_ch1_dma", "dac_ch2_dma",
            "TIM6_UP", "TIM7_UP", "usart6_rx_dma", "usart6_tx_dma", "i2c3_rx_dma", "i2c3_tx_dma", "dcmi_dma", "cryp_in_dma",
            "cryp_out_dma", "hash_in_dma", "uart7_rx_dma", "uart7_tx_dma", "uart8_rx_dma", "uart8_tx_dma", "spi4_rx_dma", "spi4_tx_dma",
            "spi5_rx_dma", "spi5_tx_dma", "sai1a_dma", "sai1b_dma", "sai2a_dma", "sai2b_dma", "swpmi_rx_dma", "swpmi_tx_dma",
            "spdifrx_dat_dma", "spdifrx_ctrl_dma", "HR_REQ(1)", "HR_REQ(2)", "HR_REQ(3)", "HR_REQ(4)", "HR_REQ(5)", "HR_REQ(6)",
            "dfsdm1_dma0", "dfsdm1_dma1", "dfsdm1_dma2", "dfsdm1_dma3", "TIM15_CH1", "TIM15_UP", "TIM15_TRIG", "TIM15_COM",
            "TIM16_CH1", "TIM16_UP", "TIM17_CH1", "TIM17_UP", "sai3_a_dma", "sai3_b_dma", "adc3_dma",
        };

        // ---- the allow-list (RUL-16, RUL-17): one row per field, every bit 31:0 of every register ---------------

        // TVI-WO-1309 S7 (1309-F20, ruled 2026-12-21: labelled): this Row, its path (TVI-WO-1309 S6b) and its projection to AckRow
        // are the same in seven guards (the GPIO port's has no path), each kept in its own file as its work order wrote it. Not forced:
        // the release joins model/ into one Tviburi.cs and reads each file's R(...) rows as text, so one Row beside AckRow in
        // Refusal.cs would compile; merging them is a reduction for its own work order.
        private sealed class Row
        {
            public Row(string register, long offset, string section, string name, int msb, int lsb, uint[] allowed,
                string cls, string behavesAs, int page, string path)
            {
                Path = path;
                Register = register;
                Offset = offset;
                Section = section;
                Name = name;
                Msb = msb;
                Lsb = lsb;
                Allowed = allowed;
                Class = cls;   // TVI-WO-1309 S5: kept at run time for the acknowledged record
                BehavesAs = behavesAs;
                Page = page;
            }

            public uint Of(uint value)
            {
                var width = Msb - Lsb + 1;
                return width == 32 ? value : (value >> Lsb) & ((1u << width) - 1);
            }

            public string Format(uint v)
            {
                var width = Msb - Lsb + 1;
                return width > 1 && width <= 5 ? Convert.ToString(v, 2).PadLeft(width, '0') : width == 1 ? v.ToString() : "0x" + v.ToString("X");
            }

            public string Bits => Msb == Lsb ? "bit " + Lsb : Msb + ":" + Lsb;
            public string Register { get; }
            public long Offset { get; }
            public string Section { get; }
            public string Name { get; }
            public int Msb { get; }
            public int Lsb { get; }
            public uint[] Allowed { get; }
            public string Class { get; }
            public string BehavesAs { get; }
            public int Page { get; }
            public string Path { get; }   // TVI-WO-1309 S6b: the path's rule or record, or null
        }

        private static readonly uint[] Any = null;
        private static readonly uint[] Zero = { 0 };
        private static readonly uint[] Sizes = { 0, 1, 2 };
        private static readonly uint[] Directions = { 0, 1, 2 };

        // The access log's register names (TVI-WO-1203 (5)): Renode's RegisterMapper names an access by any nested enum of the
        // registered peripheral's type whose name contains "register", and this wrapper is the registered type, so without it
        // every access logged `unknown`. This is the stock STM32DMA's own `Registers` enum (stream 0), copied by reflection from the pinned build, and streams 1-7 named in its pattern.
        private enum Registers
        {
            LowInterruptStatus = 0x0,
            HighInterruptStatus = 0x4,
            LowInterruptClear = 0x8,
            HighInterruptClear = 0xC,
            StreamConfiguration = 0x10,
            StreamNumberOfData = 0x14,
            StreamPeripheralAddress = 0x18,
            StreamMemory0Address = 0x1C,
            StreamMemory1Address = 0x20,
            StreamFIFOControl = 0x24,
            Stream1Configuration = 0x28,
            Stream1NumberOfData = 0x2C,
            Stream1PeripheralAddress = 0x30,
            Stream1Memory0Address = 0x34,
            Stream1Memory1Address = 0x38,
            Stream1FIFOControl = 0x3C,
            Stream2Configuration = 0x40,
            Stream2NumberOfData = 0x44,
            Stream2PeripheralAddress = 0x48,
            Stream2Memory0Address = 0x4C,
            Stream2Memory1Address = 0x50,
            Stream2FIFOControl = 0x54,
            Stream3Configuration = 0x58,
            Stream3NumberOfData = 0x5C,
            Stream3PeripheralAddress = 0x60,
            Stream3Memory0Address = 0x64,
            Stream3Memory1Address = 0x68,
            Stream3FIFOControl = 0x6C,
            Stream4Configuration = 0x70,
            Stream4NumberOfData = 0x74,
            Stream4PeripheralAddress = 0x78,
            Stream4Memory0Address = 0x7C,
            Stream4Memory1Address = 0x80,
            Stream4FIFOControl = 0x84,
            Stream5Configuration = 0x88,
            Stream5NumberOfData = 0x8C,
            Stream5PeripheralAddress = 0x90,
            Stream5Memory0Address = 0x94,
            Stream5Memory1Address = 0x98,
            Stream5FIFOControl = 0x9C,
            Stream6Configuration = 0xA0,
            Stream6NumberOfData = 0xA4,
            Stream6PeripheralAddress = 0xA8,
            Stream6Memory0Address = 0xAC,
            Stream6Memory1Address = 0xB0,
            Stream6FIFOControl = 0xB4,
            Stream7Configuration = 0xB8,
            Stream7NumberOfData = 0xBC,
            Stream7PeripheralAddress = 0xC0,
            Stream7Memory0Address = 0xC4,
            Stream7Memory1Address = 0xC8,
            Stream7FIFOControl = 0xCC,
        }

        private static Row R(string reg, long off, string sec, string name, int msb, int lsb, uint[] allowed, string cls, string behaves, int page)
        {
            return new Row(reg, off, sec, name, msb, lsb, allowed, cls, behaves, page, null);
        }

        // TVI-WO-1309 S6b (ruled 2026-12-20T18:46Z): a row judged where its wrong path is taken names that path's rule or record
        // (`path`), and takes no value trigger (Records.AcknowledgePath). The release checks the name is this file's.
        private static Row R(string reg, long off, string sec, string name, int msb, int lsb, uint[] allowed, string cls, string behaves, int page, string computedBy, string path)
        {
            return new Row(reg, off, sec, name, msb, lsb, allowed, cls, behaves, page, path);
        }

        // Generated by tests/1303/fields.py from RM0433 Rev 9 §15.5 (pp. 659-667), with the classes ruled 2026-11-24T14:10Z and
        // TVI-WO-1303a's circular mode (ruled 2026-11-25T18:49Z).
        // Stream registers at stream 0's offset; the guard applies each row to all eight streams.
        private static readonly Row[] Fields =
        {
            R("DMA_LISR", 0x00, "§15.5.1", "Res31_28", 31, 28, Zero, "reserved", "reserved: must be kept at reset value", 659),
            R("DMA_LISR", 0x00, "§15.5.1", "TCIF3", 27, 27, Any, "read-only", "read-only (silicon ignores a write; so does the guard's stock model): set when the stock model completes a transfer (probed, TVI-WO-1303.measure.md D2), at each wrap of a circular stream (p657; each wrap is inferred from p654 against p665), and by the guard when software clears EN while the stream runs (p654; TVI-WO-1305, ruled 2026-11-24T18:55Z Q6)", 659),
            R("DMA_LISR", 0x00, "§15.5.1", "HTIF3", 26, 26, Any, "read-only", "read-only (silicon ignores a write): set by the guard once half of a circular stream's NDT has been transferred (p657), in each cycle (inferred from p647's 'the DMA requests continue to be served' with p657), served on read and cleared by CHTIFx; never set on a non-circular stream, where HTIE = 1 refuses (TVI-DMA-HALF; ruled 2026-11-25T18:49Z Q3); the stock model never sets it", 659),
            R("DMA_LISR", 0x00, "§15.5.1", "TEIF3", 25, 25, Any, "read-only", "read-only (silicon ignores a write): the stock model never sets it; silicon sets TEIF, DMEIF and FEIF on errors, none modeled", 659),
            R("DMA_LISR", 0x00, "§15.5.1", "DMEIF3", 24, 24, Any, "read-only", "read-only (silicon ignores a write): the stock model never sets it; silicon sets TEIF, DMEIF and FEIF on errors, none modeled", 659),
            R("DMA_LISR", 0x00, "§15.5.1", "Res23", 23, 23, Zero, "reserved", "reserved: must be kept at reset value", 659),
            R("DMA_LISR", 0x00, "§15.5.1", "FEIF3", 22, 22, Any, "read-only", "read-only (silicon ignores a write): the stock model never sets it; silicon sets TEIF, DMEIF and FEIF on errors, none modeled", 659),
            R("DMA_LISR", 0x00, "§15.5.1", "TCIF2", 21, 21, Any, "read-only", "read-only (silicon ignores a write; so does the guard's stock model): set when the stock model completes a transfer (probed, TVI-WO-1303.measure.md D2), at each wrap of a circular stream (p657; each wrap is inferred from p654 against p665), and by the guard when software clears EN while the stream runs (p654; TVI-WO-1305, ruled 2026-11-24T18:55Z Q6)", 659),
            R("DMA_LISR", 0x00, "§15.5.1", "HTIF2", 20, 20, Any, "read-only", "read-only (silicon ignores a write): set by the guard once half of a circular stream's NDT has been transferred (p657), in each cycle (inferred from p647's 'the DMA requests continue to be served' with p657), served on read and cleared by CHTIFx; never set on a non-circular stream, where HTIE = 1 refuses (TVI-DMA-HALF; ruled 2026-11-25T18:49Z Q3); the stock model never sets it", 659),
            R("DMA_LISR", 0x00, "§15.5.1", "TEIF2", 19, 19, Any, "read-only", "read-only (silicon ignores a write): the stock model never sets it; silicon sets TEIF, DMEIF and FEIF on errors, none modeled", 659),
            R("DMA_LISR", 0x00, "§15.5.1", "DMEIF2", 18, 18, Any, "read-only", "read-only (silicon ignores a write): the stock model never sets it; silicon sets TEIF, DMEIF and FEIF on errors, none modeled", 659),
            R("DMA_LISR", 0x00, "§15.5.1", "Res17", 17, 17, Zero, "reserved", "reserved: must be kept at reset value", 659),
            R("DMA_LISR", 0x00, "§15.5.1", "FEIF2", 16, 16, Any, "read-only", "read-only (silicon ignores a write): the stock model never sets it; silicon sets TEIF, DMEIF and FEIF on errors, none modeled", 659),
            R("DMA_LISR", 0x00, "§15.5.1", "Res15_12", 15, 12, Zero, "reserved", "reserved: must be kept at reset value", 659),
            R("DMA_LISR", 0x00, "§15.5.1", "TCIF1", 11, 11, Any, "read-only", "read-only (silicon ignores a write; so does the guard's stock model): set when the stock model completes a transfer (probed, TVI-WO-1303.measure.md D2), at each wrap of a circular stream (p657; each wrap is inferred from p654 against p665), and by the guard when software clears EN while the stream runs (p654; TVI-WO-1305, ruled 2026-11-24T18:55Z Q6)", 659),
            R("DMA_LISR", 0x00, "§15.5.1", "HTIF1", 10, 10, Any, "read-only", "read-only (silicon ignores a write): set by the guard once half of a circular stream's NDT has been transferred (p657), in each cycle (inferred from p647's 'the DMA requests continue to be served' with p657), served on read and cleared by CHTIFx; never set on a non-circular stream, where HTIE = 1 refuses (TVI-DMA-HALF; ruled 2026-11-25T18:49Z Q3); the stock model never sets it", 659),
            R("DMA_LISR", 0x00, "§15.5.1", "TEIF1", 9, 9, Any, "read-only", "read-only (silicon ignores a write): the stock model never sets it; silicon sets TEIF, DMEIF and FEIF on errors, none modeled", 659),
            R("DMA_LISR", 0x00, "§15.5.1", "DMEIF1", 8, 8, Any, "read-only", "read-only (silicon ignores a write): the stock model never sets it; silicon sets TEIF, DMEIF and FEIF on errors, none modeled", 659),
            R("DMA_LISR", 0x00, "§15.5.1", "Res7", 7, 7, Zero, "reserved", "reserved: must be kept at reset value", 659),
            R("DMA_LISR", 0x00, "§15.5.1", "FEIF1", 6, 6, Any, "read-only", "read-only (silicon ignores a write): the stock model never sets it; silicon sets TEIF, DMEIF and FEIF on errors, none modeled", 659),
            R("DMA_LISR", 0x00, "§15.5.1", "TCIF0", 5, 5, Any, "read-only", "read-only (silicon ignores a write; so does the guard's stock model): set when the stock model completes a transfer (probed, TVI-WO-1303.measure.md D2), at each wrap of a circular stream (p657; each wrap is inferred from p654 against p665), and by the guard when software clears EN while the stream runs (p654; TVI-WO-1305, ruled 2026-11-24T18:55Z Q6)", 659),
            R("DMA_LISR", 0x00, "§15.5.1", "HTIF0", 4, 4, Any, "read-only", "read-only (silicon ignores a write): set by the guard once half of a circular stream's NDT has been transferred (p657), in each cycle (inferred from p647's 'the DMA requests continue to be served' with p657), served on read and cleared by CHTIFx; never set on a non-circular stream, where HTIE = 1 refuses (TVI-DMA-HALF; ruled 2026-11-25T18:49Z Q3); the stock model never sets it", 659),
            R("DMA_LISR", 0x00, "§15.5.1", "TEIF0", 3, 3, Any, "read-only", "read-only (silicon ignores a write): the stock model never sets it; silicon sets TEIF, DMEIF and FEIF on errors, none modeled", 659),
            R("DMA_LISR", 0x00, "§15.5.1", "DMEIF0", 2, 2, Any, "read-only", "read-only (silicon ignores a write): the stock model never sets it; silicon sets TEIF, DMEIF and FEIF on errors, none modeled", 659),
            R("DMA_LISR", 0x00, "§15.5.1", "Res1", 1, 1, Zero, "reserved", "reserved: must be kept at reset value", 659),
            R("DMA_LISR", 0x00, "§15.5.1", "FEIF0", 0, 0, Any, "read-only", "read-only (silicon ignores a write): the stock model never sets it; silicon sets TEIF, DMEIF and FEIF on errors, none modeled", 659),
            R("DMA_HISR", 0x04, "§15.5.2", "Res31_28", 31, 28, Zero, "reserved", "reserved: must be kept at reset value", 660),
            R("DMA_HISR", 0x04, "§15.5.2", "TCIF7", 27, 27, Any, "read-only", "read-only (silicon ignores a write; so does the guard's stock model): set when the stock model completes a transfer (probed, TVI-WO-1303.measure.md D2), at each wrap of a circular stream (p657; each wrap is inferred from p654 against p665), and by the guard when software clears EN while the stream runs (p654; TVI-WO-1305, ruled 2026-11-24T18:55Z Q6)", 660),
            R("DMA_HISR", 0x04, "§15.5.2", "HTIF7", 26, 26, Any, "read-only", "read-only (silicon ignores a write): set by the guard once half of a circular stream's NDT has been transferred (p657), in each cycle (inferred from p647's 'the DMA requests continue to be served' with p657), served on read and cleared by CHTIFx; never set on a non-circular stream, where HTIE = 1 refuses (TVI-DMA-HALF; ruled 2026-11-25T18:49Z Q3); the stock model never sets it", 660),
            R("DMA_HISR", 0x04, "§15.5.2", "TEIF7", 25, 25, Any, "read-only", "read-only (silicon ignores a write): the stock model never sets it; silicon sets TEIF, DMEIF and FEIF on errors, none modeled", 660),
            R("DMA_HISR", 0x04, "§15.5.2", "DMEIF7", 24, 24, Any, "read-only", "read-only (silicon ignores a write): the stock model never sets it; silicon sets TEIF, DMEIF and FEIF on errors, none modeled", 660),
            R("DMA_HISR", 0x04, "§15.5.2", "Res23", 23, 23, Zero, "reserved", "reserved: must be kept at reset value", 660),
            R("DMA_HISR", 0x04, "§15.5.2", "FEIF7", 22, 22, Any, "read-only", "read-only (silicon ignores a write): the stock model never sets it; silicon sets TEIF, DMEIF and FEIF on errors, none modeled", 660),
            R("DMA_HISR", 0x04, "§15.5.2", "TCIF6", 21, 21, Any, "read-only", "read-only (silicon ignores a write; so does the guard's stock model): set when the stock model completes a transfer (probed, TVI-WO-1303.measure.md D2), at each wrap of a circular stream (p657; each wrap is inferred from p654 against p665), and by the guard when software clears EN while the stream runs (p654; TVI-WO-1305, ruled 2026-11-24T18:55Z Q6)", 660),
            R("DMA_HISR", 0x04, "§15.5.2", "HTIF6", 20, 20, Any, "read-only", "read-only (silicon ignores a write): set by the guard once half of a circular stream's NDT has been transferred (p657), in each cycle (inferred from p647's 'the DMA requests continue to be served' with p657), served on read and cleared by CHTIFx; never set on a non-circular stream, where HTIE = 1 refuses (TVI-DMA-HALF; ruled 2026-11-25T18:49Z Q3); the stock model never sets it", 660),
            R("DMA_HISR", 0x04, "§15.5.2", "TEIF6", 19, 19, Any, "read-only", "read-only (silicon ignores a write): the stock model never sets it; silicon sets TEIF, DMEIF and FEIF on errors, none modeled", 660),
            R("DMA_HISR", 0x04, "§15.5.2", "DMEIF6", 18, 18, Any, "read-only", "read-only (silicon ignores a write): the stock model never sets it; silicon sets TEIF, DMEIF and FEIF on errors, none modeled", 660),
            R("DMA_HISR", 0x04, "§15.5.2", "Res17", 17, 17, Zero, "reserved", "reserved: must be kept at reset value", 660),
            R("DMA_HISR", 0x04, "§15.5.2", "FEIF6", 16, 16, Any, "read-only", "read-only (silicon ignores a write): the stock model never sets it; silicon sets TEIF, DMEIF and FEIF on errors, none modeled", 660),
            R("DMA_HISR", 0x04, "§15.5.2", "Res15_12", 15, 12, Zero, "reserved", "reserved: must be kept at reset value", 660),
            R("DMA_HISR", 0x04, "§15.5.2", "TCIF5", 11, 11, Any, "read-only", "read-only (silicon ignores a write; so does the guard's stock model): set when the stock model completes a transfer (probed, TVI-WO-1303.measure.md D2), at each wrap of a circular stream (p657; each wrap is inferred from p654 against p665), and by the guard when software clears EN while the stream runs (p654; TVI-WO-1305, ruled 2026-11-24T18:55Z Q6)", 660),
            R("DMA_HISR", 0x04, "§15.5.2", "HTIF5", 10, 10, Any, "read-only", "read-only (silicon ignores a write): set by the guard once half of a circular stream's NDT has been transferred (p657), in each cycle (inferred from p647's 'the DMA requests continue to be served' with p657), served on read and cleared by CHTIFx; never set on a non-circular stream, where HTIE = 1 refuses (TVI-DMA-HALF; ruled 2026-11-25T18:49Z Q3); the stock model never sets it", 660),
            R("DMA_HISR", 0x04, "§15.5.2", "TEIF5", 9, 9, Any, "read-only", "read-only (silicon ignores a write): the stock model never sets it; silicon sets TEIF, DMEIF and FEIF on errors, none modeled", 660),
            R("DMA_HISR", 0x04, "§15.5.2", "DMEIF5", 8, 8, Any, "read-only", "read-only (silicon ignores a write): the stock model never sets it; silicon sets TEIF, DMEIF and FEIF on errors, none modeled", 660),
            R("DMA_HISR", 0x04, "§15.5.2", "Res7", 7, 7, Zero, "reserved", "reserved: must be kept at reset value", 660),
            R("DMA_HISR", 0x04, "§15.5.2", "FEIF5", 6, 6, Any, "read-only", "read-only (silicon ignores a write): the stock model never sets it; silicon sets TEIF, DMEIF and FEIF on errors, none modeled", 660),
            R("DMA_HISR", 0x04, "§15.5.2", "TCIF4", 5, 5, Any, "read-only", "read-only (silicon ignores a write; so does the guard's stock model): set when the stock model completes a transfer (probed, TVI-WO-1303.measure.md D2), at each wrap of a circular stream (p657; each wrap is inferred from p654 against p665), and by the guard when software clears EN while the stream runs (p654; TVI-WO-1305, ruled 2026-11-24T18:55Z Q6)", 660),
            R("DMA_HISR", 0x04, "§15.5.2", "HTIF4", 4, 4, Any, "read-only", "read-only (silicon ignores a write): set by the guard once half of a circular stream's NDT has been transferred (p657), in each cycle (inferred from p647's 'the DMA requests continue to be served' with p657), served on read and cleared by CHTIFx; never set on a non-circular stream, where HTIE = 1 refuses (TVI-DMA-HALF; ruled 2026-11-25T18:49Z Q3); the stock model never sets it", 660),
            R("DMA_HISR", 0x04, "§15.5.2", "TEIF4", 3, 3, Any, "read-only", "read-only (silicon ignores a write): the stock model never sets it; silicon sets TEIF, DMEIF and FEIF on errors, none modeled", 660),
            R("DMA_HISR", 0x04, "§15.5.2", "DMEIF4", 2, 2, Any, "read-only", "read-only (silicon ignores a write): the stock model never sets it; silicon sets TEIF, DMEIF and FEIF on errors, none modeled", 660),
            R("DMA_HISR", 0x04, "§15.5.2", "Res1", 1, 1, Zero, "reserved", "reserved: must be kept at reset value", 660),
            R("DMA_HISR", 0x04, "§15.5.2", "FEIF4", 0, 0, Any, "read-only", "read-only (silicon ignores a write): the stock model never sets it; silicon sets TEIF, DMEIF and FEIF on errors, none modeled", 660),
            R("DMA_LIFCR", 0x08, "§15.5.3", "Res31_28", 31, 28, Zero, "reserved", "reserved: must be kept at reset value", 660),
            R("DMA_LIFCR", 0x08, "§15.5.3", "CTCIF3", 27, 27, Any, "acknowledged by name", "the stock model: writing 1 clears TCIFx and its interrupt (probed, TVI-WO-1303.measure.md D2; ArduPilot writes it); read for 0x0,0x1: a 1 clears the stream's TCIF and a 0 does nothing, on both sides; the guard then redraws the stream's interrupt line (TVI-WO-1206 A17; p657, p659, p661; STM32DMA.cs L105; STM32DMA.cs L106)", 660),
            R("DMA_LIFCR", 0x08, "§15.5.3", "CHTIF3", 26, 26, Any, "modeled by the guard", "writing 1 clears the guard's HTIFx and its interrupt (p660-661); HTIF sets on circular streams only (ruled 2026-11-25T18:49Z Q3)", 660),
            R("DMA_LIFCR", 0x08, "§15.5.3", "CTEIF3", 25, 25, Any, "stock, wrong (the stock model never sets TEIF, DMEIF or FEIF, so clearing one changes nothing, where silicon sets them on errors; acknowledged by name, ruled 2026-11-24T14:10Z Q6; ArduPilot writes them)", "a stock tag: dropped; the flag it clears never sets in the twin", 660),
            R("DMA_LIFCR", 0x08, "§15.5.3", "CDMEIF3", 24, 24, Any, "stock, wrong (the stock model never sets TEIF, DMEIF or FEIF, so clearing one changes nothing, where silicon sets them on errors; acknowledged by name, ruled 2026-11-24T14:10Z Q6; ArduPilot writes them)", "a stock tag: dropped; the flag it clears never sets in the twin", 660),
            R("DMA_LIFCR", 0x08, "§15.5.3", "Res23", 23, 23, Zero, "reserved", "reserved: must be kept at reset value", 660),
            R("DMA_LIFCR", 0x08, "§15.5.3", "CFEIF3", 22, 22, Any, "stock, wrong (the stock model never sets TEIF, DMEIF or FEIF, so clearing one changes nothing, where silicon sets them on errors; acknowledged by name, ruled 2026-11-24T14:10Z Q6; ArduPilot writes them)", "a stock tag: dropped; the flag it clears never sets in the twin", 660),
            R("DMA_LIFCR", 0x08, "§15.5.3", "CTCIF2", 21, 21, Any, "acknowledged by name", "the stock model: writing 1 clears TCIFx and its interrupt (probed, TVI-WO-1303.measure.md D2; ArduPilot writes it); read for 0x0,0x1: a 1 clears the stream's TCIF and a 0 does nothing, on both sides; the guard then redraws the stream's interrupt line (TVI-WO-1206 A17; p657, p659, p661; STM32DMA.cs L105; STM32DMA.cs L106)", 660),
            R("DMA_LIFCR", 0x08, "§15.5.3", "CHTIF2", 20, 20, Any, "modeled by the guard", "writing 1 clears the guard's HTIFx and its interrupt (p660-661); HTIF sets on circular streams only (ruled 2026-11-25T18:49Z Q3)", 660),
            R("DMA_LIFCR", 0x08, "§15.5.3", "CTEIF2", 19, 19, Any, "stock, wrong (the stock model never sets TEIF, DMEIF or FEIF, so clearing one changes nothing, where silicon sets them on errors; acknowledged by name, ruled 2026-11-24T14:10Z Q6; ArduPilot writes them)", "a stock tag: dropped; the flag it clears never sets in the twin", 660),
            R("DMA_LIFCR", 0x08, "§15.5.3", "CDMEIF2", 18, 18, Any, "stock, wrong (the stock model never sets TEIF, DMEIF or FEIF, so clearing one changes nothing, where silicon sets them on errors; acknowledged by name, ruled 2026-11-24T14:10Z Q6; ArduPilot writes them)", "a stock tag: dropped; the flag it clears never sets in the twin", 660),
            R("DMA_LIFCR", 0x08, "§15.5.3", "Res17", 17, 17, Zero, "reserved", "reserved: must be kept at reset value", 660),
            R("DMA_LIFCR", 0x08, "§15.5.3", "CFEIF2", 16, 16, Any, "stock, wrong (the stock model never sets TEIF, DMEIF or FEIF, so clearing one changes nothing, where silicon sets them on errors; acknowledged by name, ruled 2026-11-24T14:10Z Q6; ArduPilot writes them)", "a stock tag: dropped; the flag it clears never sets in the twin", 660),
            R("DMA_LIFCR", 0x08, "§15.5.3", "Res15_12", 15, 12, Zero, "reserved", "reserved: must be kept at reset value", 660),
            R("DMA_LIFCR", 0x08, "§15.5.3", "CTCIF1", 11, 11, Any, "acknowledged by name", "the stock model: writing 1 clears TCIFx and its interrupt (probed, TVI-WO-1303.measure.md D2; ArduPilot writes it); read for 0x0,0x1: a 1 clears the stream's TCIF and a 0 does nothing, on both sides; the guard then redraws the stream's interrupt line (TVI-WO-1206 A17; p657, p659, p661; STM32DMA.cs L105; STM32DMA.cs L106)", 660),
            R("DMA_LIFCR", 0x08, "§15.5.3", "CHTIF1", 10, 10, Any, "modeled by the guard", "writing 1 clears the guard's HTIFx and its interrupt (p660-661); HTIF sets on circular streams only (ruled 2026-11-25T18:49Z Q3)", 660),
            R("DMA_LIFCR", 0x08, "§15.5.3", "CTEIF1", 9, 9, Any, "stock, wrong (the stock model never sets TEIF, DMEIF or FEIF, so clearing one changes nothing, where silicon sets them on errors; acknowledged by name, ruled 2026-11-24T14:10Z Q6; ArduPilot writes them)", "a stock tag: dropped; the flag it clears never sets in the twin", 660),
            R("DMA_LIFCR", 0x08, "§15.5.3", "CDMEIF1", 8, 8, Any, "stock, wrong (the stock model never sets TEIF, DMEIF or FEIF, so clearing one changes nothing, where silicon sets them on errors; acknowledged by name, ruled 2026-11-24T14:10Z Q6; ArduPilot writes them)", "a stock tag: dropped; the flag it clears never sets in the twin", 660),
            R("DMA_LIFCR", 0x08, "§15.5.3", "Res7", 7, 7, Zero, "reserved", "reserved: must be kept at reset value", 660),
            R("DMA_LIFCR", 0x08, "§15.5.3", "CFEIF1", 6, 6, Any, "stock, wrong (the stock model never sets TEIF, DMEIF or FEIF, so clearing one changes nothing, where silicon sets them on errors; acknowledged by name, ruled 2026-11-24T14:10Z Q6; ArduPilot writes them)", "a stock tag: dropped; the flag it clears never sets in the twin", 660),
            R("DMA_LIFCR", 0x08, "§15.5.3", "CTCIF0", 5, 5, Any, "acknowledged by name", "the stock model: writing 1 clears TCIFx and its interrupt (probed, TVI-WO-1303.measure.md D2; ArduPilot writes it); read for 0x0,0x1: a 1 clears the stream's TCIF and a 0 does nothing, on both sides; the guard then redraws the stream's interrupt line (TVI-WO-1206 A17; p657, p659, p661; STM32DMA.cs L105; STM32DMA.cs L106)", 660),
            R("DMA_LIFCR", 0x08, "§15.5.3", "CHTIF0", 4, 4, Any, "modeled by the guard", "writing 1 clears the guard's HTIFx and its interrupt (p660-661); HTIF sets on circular streams only (ruled 2026-11-25T18:49Z Q3)", 660),
            R("DMA_LIFCR", 0x08, "§15.5.3", "CTEIF0", 3, 3, Any, "stock, wrong (the stock model never sets TEIF, DMEIF or FEIF, so clearing one changes nothing, where silicon sets them on errors; acknowledged by name, ruled 2026-11-24T14:10Z Q6; ArduPilot writes them)", "a stock tag: dropped; the flag it clears never sets in the twin", 660),
            R("DMA_LIFCR", 0x08, "§15.5.3", "CDMEIF0", 2, 2, Any, "stock, wrong (the stock model never sets TEIF, DMEIF or FEIF, so clearing one changes nothing, where silicon sets them on errors; acknowledged by name, ruled 2026-11-24T14:10Z Q6; ArduPilot writes them)", "a stock tag: dropped; the flag it clears never sets in the twin", 660),
            R("DMA_LIFCR", 0x08, "§15.5.3", "Res1", 1, 1, Zero, "reserved", "reserved: must be kept at reset value", 660),
            R("DMA_LIFCR", 0x08, "§15.5.3", "CFEIF0", 0, 0, Any, "stock, wrong (the stock model never sets TEIF, DMEIF or FEIF, so clearing one changes nothing, where silicon sets them on errors; acknowledged by name, ruled 2026-11-24T14:10Z Q6; ArduPilot writes them)", "a stock tag: dropped; the flag it clears never sets in the twin", 660),
            R("DMA_HIFCR", 0x0C, "§15.5.4", "Res31_28", 31, 28, Zero, "reserved", "reserved: must be kept at reset value", 661),
            R("DMA_HIFCR", 0x0C, "§15.5.4", "CTCIF7", 27, 27, Any, "acknowledged by name", "the stock model: writing 1 clears TCIFx and its interrupt (probed, TVI-WO-1303.measure.md D2; ArduPilot writes it); read for 0x0,0x1: a 1 clears the stream's TCIF and a 0 does nothing, on both sides; the guard then redraws the stream's interrupt line (TVI-WO-1206 A17; p657, p660, p661; STM32DMA.cs L114; STM32DMA.cs L115)", 661),
            R("DMA_HIFCR", 0x0C, "§15.5.4", "CHTIF7", 26, 26, Any, "modeled by the guard", "writing 1 clears the guard's HTIFx and its interrupt (p660-661); HTIF sets on circular streams only (ruled 2026-11-25T18:49Z Q3)", 661),
            R("DMA_HIFCR", 0x0C, "§15.5.4", "CTEIF7", 25, 25, Any, "stock, wrong (the stock model never sets TEIF, DMEIF or FEIF, so clearing one changes nothing, where silicon sets them on errors; acknowledged by name, ruled 2026-11-24T14:10Z Q6; ArduPilot writes them)", "a stock tag: dropped; the flag it clears never sets in the twin", 661),
            R("DMA_HIFCR", 0x0C, "§15.5.4", "CDMEIF7", 24, 24, Any, "stock, wrong (the stock model never sets TEIF, DMEIF or FEIF, so clearing one changes nothing, where silicon sets them on errors; acknowledged by name, ruled 2026-11-24T14:10Z Q6; ArduPilot writes them)", "a stock tag: dropped; the flag it clears never sets in the twin", 661),
            R("DMA_HIFCR", 0x0C, "§15.5.4", "Res23", 23, 23, Zero, "reserved", "reserved: must be kept at reset value", 661),
            R("DMA_HIFCR", 0x0C, "§15.5.4", "CFEIF7", 22, 22, Any, "stock, wrong (the stock model never sets TEIF, DMEIF or FEIF, so clearing one changes nothing, where silicon sets them on errors; acknowledged by name, ruled 2026-11-24T14:10Z Q6; ArduPilot writes them)", "a stock tag: dropped; the flag it clears never sets in the twin", 661),
            R("DMA_HIFCR", 0x0C, "§15.5.4", "CTCIF6", 21, 21, Any, "acknowledged by name", "the stock model: writing 1 clears TCIFx and its interrupt (probed, TVI-WO-1303.measure.md D2; ArduPilot writes it); read for 0x0,0x1: a 1 clears the stream's TCIF and a 0 does nothing, on both sides; the guard then redraws the stream's interrupt line (TVI-WO-1206 A17; p657, p660, p661; STM32DMA.cs L114; STM32DMA.cs L115)", 661),
            R("DMA_HIFCR", 0x0C, "§15.5.4", "CHTIF6", 20, 20, Any, "modeled by the guard", "writing 1 clears the guard's HTIFx and its interrupt (p660-661); HTIF sets on circular streams only (ruled 2026-11-25T18:49Z Q3)", 661),
            R("DMA_HIFCR", 0x0C, "§15.5.4", "CTEIF6", 19, 19, Any, "stock, wrong (the stock model never sets TEIF, DMEIF or FEIF, so clearing one changes nothing, where silicon sets them on errors; acknowledged by name, ruled 2026-11-24T14:10Z Q6; ArduPilot writes them)", "a stock tag: dropped; the flag it clears never sets in the twin", 661),
            R("DMA_HIFCR", 0x0C, "§15.5.4", "CDMEIF6", 18, 18, Any, "stock, wrong (the stock model never sets TEIF, DMEIF or FEIF, so clearing one changes nothing, where silicon sets them on errors; acknowledged by name, ruled 2026-11-24T14:10Z Q6; ArduPilot writes them)", "a stock tag: dropped; the flag it clears never sets in the twin", 661),
            R("DMA_HIFCR", 0x0C, "§15.5.4", "Res17", 17, 17, Zero, "reserved", "reserved: must be kept at reset value", 661),
            R("DMA_HIFCR", 0x0C, "§15.5.4", "CFEIF6", 16, 16, Any, "stock, wrong (the stock model never sets TEIF, DMEIF or FEIF, so clearing one changes nothing, where silicon sets them on errors; acknowledged by name, ruled 2026-11-24T14:10Z Q6; ArduPilot writes them)", "a stock tag: dropped; the flag it clears never sets in the twin", 661),
            R("DMA_HIFCR", 0x0C, "§15.5.4", "Res15_12", 15, 12, Zero, "reserved", "reserved: must be kept at reset value", 661),
            R("DMA_HIFCR", 0x0C, "§15.5.4", "CTCIF5", 11, 11, Any, "acknowledged by name", "the stock model: writing 1 clears TCIFx and its interrupt (probed, TVI-WO-1303.measure.md D2; ArduPilot writes it); read for 0x0,0x1: a 1 clears the stream's TCIF and a 0 does nothing, on both sides; the guard then redraws the stream's interrupt line (TVI-WO-1206 A17; p657, p660, p661; STM32DMA.cs L114; STM32DMA.cs L115)", 661),
            R("DMA_HIFCR", 0x0C, "§15.5.4", "CHTIF5", 10, 10, Any, "modeled by the guard", "writing 1 clears the guard's HTIFx and its interrupt (p660-661); HTIF sets on circular streams only (ruled 2026-11-25T18:49Z Q3)", 661),
            R("DMA_HIFCR", 0x0C, "§15.5.4", "CTEIF5", 9, 9, Any, "stock, wrong (the stock model never sets TEIF, DMEIF or FEIF, so clearing one changes nothing, where silicon sets them on errors; acknowledged by name, ruled 2026-11-24T14:10Z Q6; ArduPilot writes them)", "a stock tag: dropped; the flag it clears never sets in the twin", 661),
            R("DMA_HIFCR", 0x0C, "§15.5.4", "CDMEIF5", 8, 8, Any, "stock, wrong (the stock model never sets TEIF, DMEIF or FEIF, so clearing one changes nothing, where silicon sets them on errors; acknowledged by name, ruled 2026-11-24T14:10Z Q6; ArduPilot writes them)", "a stock tag: dropped; the flag it clears never sets in the twin", 661),
            R("DMA_HIFCR", 0x0C, "§15.5.4", "Res7", 7, 7, Zero, "reserved", "reserved: must be kept at reset value", 661),
            R("DMA_HIFCR", 0x0C, "§15.5.4", "CFEIF5", 6, 6, Any, "stock, wrong (the stock model never sets TEIF, DMEIF or FEIF, so clearing one changes nothing, where silicon sets them on errors; acknowledged by name, ruled 2026-11-24T14:10Z Q6; ArduPilot writes them)", "a stock tag: dropped; the flag it clears never sets in the twin", 661),
            R("DMA_HIFCR", 0x0C, "§15.5.4", "CTCIF4", 5, 5, Any, "acknowledged by name", "the stock model: writing 1 clears TCIFx and its interrupt (probed, TVI-WO-1303.measure.md D2; ArduPilot writes it); read for 0x0,0x1: a 1 clears the stream's TCIF and a 0 does nothing, on both sides; the guard then redraws the stream's interrupt line (TVI-WO-1206 A17; p657, p660, p661; STM32DMA.cs L114; STM32DMA.cs L115)", 661),
            R("DMA_HIFCR", 0x0C, "§15.5.4", "CHTIF4", 4, 4, Any, "modeled by the guard", "writing 1 clears the guard's HTIFx and its interrupt (p660-661); HTIF sets on circular streams only (ruled 2026-11-25T18:49Z Q3)", 661),
            R("DMA_HIFCR", 0x0C, "§15.5.4", "CTEIF4", 3, 3, Any, "stock, wrong (the stock model never sets TEIF, DMEIF or FEIF, so clearing one changes nothing, where silicon sets them on errors; acknowledged by name, ruled 2026-11-24T14:10Z Q6; ArduPilot writes them)", "a stock tag: dropped; the flag it clears never sets in the twin", 661),
            R("DMA_HIFCR", 0x0C, "§15.5.4", "CDMEIF4", 2, 2, Any, "stock, wrong (the stock model never sets TEIF, DMEIF or FEIF, so clearing one changes nothing, where silicon sets them on errors; acknowledged by name, ruled 2026-11-24T14:10Z Q6; ArduPilot writes them)", "a stock tag: dropped; the flag it clears never sets in the twin", 661),
            R("DMA_HIFCR", 0x0C, "§15.5.4", "Res1", 1, 1, Zero, "reserved", "reserved: must be kept at reset value", 661),
            R("DMA_HIFCR", 0x0C, "§15.5.4", "CFEIF4", 0, 0, Any, "stock, wrong (the stock model never sets TEIF, DMEIF or FEIF, so clearing one changes nothing, where silicon sets them on errors; acknowledged by name, ruled 2026-11-24T14:10Z Q6; ArduPilot writes them)", "a stock tag: dropped; the flag it clears never sets in the twin", 661),
            R("DMA_SxCR", 0x10, "§15.5.5", "Res31_25", 31, 25, Zero, "reserved", "reserved: must be kept at reset value", 662),
            R("DMA_SxCR", 0x10, "§15.5.5", "MBURST[1:0]", 24, 23, Zero, "tag", "00 only: a stock tag; burst transfers are not modeled", 662),
            R("DMA_SxCR", 0x10, "§15.5.5", "PBURST[1:0]", 22, 21, Zero, "tag", "00 only: a stock tag; burst transfers are not modeled", 662),
            R("DMA_SxCR", 0x10, "§15.5.5", "TRBUFF", 20, 20, Any, "stock, wrong (TRBUFF is a stock tag: bufferable transfers are not modeled, and its value is kept by the guard and served on read; acknowledged by name, ruled 2026-11-24T14:10Z Q6; ArduPilot writes it)", "kept by the guard and served on read; no effect modeled", 662),
            R("DMA_SxCR", 0x10, "§15.5.5", "CT", 19, 19, Zero, "tag", "0 only: a stock tag; double-buffer mode is not modeled", 662),
            R("DMA_SxCR", 0x10, "§15.5.5", "DBM", 18, 18, Zero, "tag", "0 only: a stock tag; double-buffer mode is not modeled", 663),
            R("DMA_SxCR", 0x10, "§15.5.5", "PL[1:0]", 17, 16, Any, "stock, wrong (PL is a stock tag: no priority between streams is modeled, and its value is kept by the guard and served on read; acknowledged by name, ruled 2026-11-24T14:10Z Q6; ArduPilot writes it)", "kept by the guard and served on read; no effect modeled; protected under EN (TVI-DMA-EN)", 663),
            R("DMA_SxCR", 0x10, "§15.5.5", "PINCOS", 15, 15, Zero, "tag", "0 only: a stock tag; the fixed 4-byte peripheral increment is not modeled", 663),
            R("DMA_SxCR", 0x10, "§15.5.5", "MSIZE[1:0]", 14, 13, Sizes, "acknowledged by name", "the stock model: the memory data size, byte, half-word or word (probed: word D2, half-word msize16, byte ArduPilot); 11 is reserved; protected under EN; read for 0x0,0x1,0x2 (0x2, word, on probe evidence (TVI-WO-1309 S6a, ruled 2026-12-06T16:46Z): dma `axi`, a memory-to-memory stream of 4 words from 0x11111111, 0x22222222, 0x33333333, 0x44444444, reads its 4 destination words as those, in order, and dma `msize16`, the same of 4 half-words, reads its first 2 destination words as the source's and the next 2 as untouched (0): each item a word, stepped one word on both sides; p648, p663): for the values written each request moves one item of PSIZE from an address stepped as written (PINC 0; MSIZE equal to PSIZE on every enabled stream; direct mode with DMDIS 0), as silicon's peripheral-to-memory transfers do (TVI-WO-1206 A18; p648, p663; STM32DMA.cs L205; STM32DMA.cs L365)", 663),
            R("DMA_SxCR", 0x10, "§15.5.5", "PSIZE[1:0]", 12, 11, Sizes, "acknowledged by name", "the stock model: the peripheral data size, byte, half-word or word (probed: word D2, half-word msize16, byte ArduPilot); 11 is reserved; protected under EN; read for 0x0,0x1,0x2 (0x2, word, on probe evidence (TVI-WO-1309 S6a, ruled 2026-12-06T16:46Z): dma `axi`, a memory-to-memory stream of 4 words from 0x11111111, 0x22222222, 0x33333333, 0x44444444, reads its 4 destination words as those, in order, and dma `msize16`, the same of 4 half-words, reads its first 2 destination words as the source's and the next 2 as untouched (0): each item a word, stepped one word on both sides; p648, p663): for the values written each request moves one item of PSIZE from an address stepped as written (PINC 0; MSIZE equal to PSIZE on every enabled stream; direct mode with DMDIS 0), as silicon's peripheral-to-memory transfers do (TVI-WO-1206 A18; p648, p663; STM32DMA.cs L204; STM32DMA.cs L363)", 663),
            R("DMA_SxCR", 0x10, "§15.5.5", "MINC", 10, 10, Any, "stock, wrong (on a memory-to-peripheral stream with MINC = 0 and NDT > 1 the stock model sends the memory item once and then zeros, where silicon sends the item NDT times (p663); recorded at that path only (TVI-DMA-MINC: at EN, with more than one item to move from memory to a peripheral, or to memory at a fixed address, or memory to memory with PINC = MINC = 0 (1309-F10), never on a stream a timer's update request paces, which the guard moves item by item (TVI-WO-1315); the stock engine, DmaEngine.cs L66-74, L148-185), never for a value; non-failing, unaffected: the armed run's 32 such streams (DMA1 stream 4, SPI1 TX, NDT 256, 0xFF) are the dummy bytes of Read commands to U4, the stock GenericSpiFlash, which ignores MOSI while it reads (8,192 Read bytes handled), as is the fixture's one (stream 1, request 38, NDT 256); a device that reads MOSI there would see the difference (a finding, TVI-WO-1206 FEEDBACK))", "the stock model: memory address increment (probed, D2); protected under EN; read for 0x0,0x1 (TVI-WO-1206; p646, p653, p657, p663; STM32DMA.cs L203; STM32DMA.cs L294)", 663, null, "TVI-DMA-MINC"),
            R("DMA_SxCR", 0x10, "§15.5.5", "PINC", 9, 9, Any, "acknowledged by name", "the stock model: peripheral address increment (probed, D2); protected under EN; read for 0x0,0x1 (0x1 on probe evidence (TVI-WO-1309 S6a, ruled 2026-12-06T16:46Z): dma `axi`, a memory-to-memory stream of 4 words from 0x11111111, 0x22222222, 0x33333333, 0x44444444, reads its 4 destination words as those, in order, and dma `msize16`, the same of 4 half-words, reads its first 2 destination words as the source's and the next 2 as untouched (0): the source address steps one item per request, as p646 says; p648, p663): for the values written each request moves one item of PSIZE from an address stepped as written (PINC 0; MSIZE equal to PSIZE on every enabled stream; direct mode with DMDIS 0), as silicon's peripheral-to-memory transfers do (TVI-WO-1206 A18; p646, p663; STM32DMA.cs L202; STM32DMA.cs L295)", 663),
            R("DMA_SxCR", 0x10, "§15.5.5", "CIRC", 8, 8, Any, "modeled by the guard", "the guard (the stock model drops it): on a peripheral-to-memory stream, at the request that leaves NDT = 0, the programmed NDT is reloaded and requests go on being served (§15.3.10 p647; NDT p665); EN stays 1 and TCIF is set at each wrap (both inferred from p654 against p665: RM0433 states neither), HTIF at half (p657); at EN, refused on memory-to-peripheral (the twin moves it unpaced) and memory-to-memory (p645) (TVI-DMA-CIRC) and with an odd NDT (TVI-DMA-HALF); changed while the stream is enabled, TVI-DMA-CIRC (p664 states no rule; p665); ruled 2026-11-25T18:49Z Q1-Q5", 664),
            R("DMA_SxCR", 0x10, "§15.5.5", "DIR[1:0]", 7, 6, Directions, "stock, wrong (a memory-to-peripheral transfer completes at the EN write, unpaced by any request, where silicon moves one item per request: acknowledged for requests 38 spi1_tx_dma, 40 spi2_tx_dma, 42 usart1_tx_dma, 46 usart3_tx_dma and 72 usart6_tx_dma, as ArduPilot's recorded boot and armed run use them (72: Sentinel-03's WIFI MAVLink port); on 15 TIM1_UP and 51 TIM8_UP the guard moves one item per access while the timer guard holds its update DMA request, as silicon does, the request's level read at the timer at PAR (TVI-WO-1315); a peripheral-to-memory stream on request 41 usart1_rx_dma, 43 usart2_rx_dma, 45 usart3_rx_dma or 71 usart6_rx_dma moves the bytes the USART guard's ReceiveDmaRequest raises where the platform wires it, and nothing where it does not: acknowledged by name; any other request no model raises refuses TVI-DMA-REQUEST; ruled 2026-11-24T14:10Z Q5 (c); 43, 45, 46 ruled 2026-11-24T18:55Z Q6; 71, 72 ruled 2026-12-01T05:16Z Q2, TVI-WO-1300d)", "the stock model: 00 peripheral-to-memory, 01 memory-to-peripheral, 10 memory-to-memory (probed, D2, D9, D11); 11 is reserved; protected under EN", 664),
            R("DMA_SxCR", 0x10, "§15.5.5", "PFCTRL", 5, 5, Zero, "tag", "0 only: a stock tag; the peripheral as flow controller is not modeled", 664),
            R("DMA_SxCR", 0x10, "§15.5.5", "TCIE", 4, 4, Any, "modeled by the guard", "the transfer-complete interrupt: the guard drives the stream's line from its copy of TCIE and the stock model's TCIF, so a TCIE write moves the line (Table 116 p658), where the stock model recomputes its own line only when TCIF changes (STM32DMA.cs L119-137); ArduPilot's streams take it", 664),
            R("DMA_SxCR", 0x10, "§15.5.5", "HTIE", 3, 3, Any, "modeled by the guard", "the guard (the stock model drops it): the half-transfer interrupt of a circular stream, on the stream's line, which the guard drives (p657; Table 116 p658); 1 on a non-circular stream refuses at EN, and set while one is enabled (TVI-DMA-HALF): HTIF is modeled on circular streams only (ruled 2026-11-25T18:49Z Q3)", 664),
            R("DMA_SxCR", 0x10, "§15.5.5", "TEIE", 2, 2, Any, "stock, wrong (TEIE is a stock tag: no transfer error is modeled, so its interrupt never fires; its value is kept by the guard and served on read; acknowledged by name, ruled 2026-11-24T14:10Z Q6; ArduPilot writes it)", "kept by the guard and served on read; no transfer error is modeled", 664),
            R("DMA_SxCR", 0x10, "§15.5.5", "DMEIE", 1, 1, Any, "stock, wrong (DMEIE is a stock tag: no direct-mode error is modeled, so its interrupt never fires; its value is kept by the guard and served on read; acknowledged by name, ruled 2026-11-24T14:10Z Q6; ArduPilot writes it)", "kept by the guard and served on read; no direct-mode error is modeled", 664),
            R("DMA_SxCR", 0x10, "§15.5.5", "EN", 0, 0, Any, "stock, wrong (the stock model completes a memory-to-peripheral transfer inside the EN write and never clears EN (TVI-WO-1315: the guard clears EN at a memory-to-memory transfer's end, D2, and paces requests 15 and 51), where silicon moves the data as its requests pace it and then clears EN (p654, p665; measure.md D2, D9): in that completed state a CR read returns EN = 1, which the twin cannot say is silicon's; unaffected: ArduPilot reads CR there only to clear EN by read-modify-write, a write that clears it on both sides, then waits reading CR for EN = 0, which both sides give (measure.md §2.1: every disable is one CR write from EN = 1); no path predicate: the path is that read, and ArduPilot's every disable takes it)", "the stock model starts the stream; at its rise the guard checks its sizes (TVI-DMA-SIZE, p663), its addresses (TVI-DMA-TCM, TVI-DMA-ADDRESS, p108, Table 7 p131), a reload (TVI-DMA-RELOAD, p665), its circular mode and half-transfer flag (TVI-DMA-CIRC, TVI-DMA-HALF) and its DMAMUX1 request (TVI-DMA-ROUTE, TVI-DMA-SHARED, TVI-DMA-REQUEST, TVI-DMA-MUX); while it is set, a changed protected field refuses (TVI-DMA-EN running, TVI-DMA-DONE once the twin completed the transfer); the guard clears it at the end of a non-circular peripheral-to-memory transfer, which requests pace (p654, p665; ruled 2026-11-25T18:49Z Q4), and it stays 1 at a circular wrap (inferred from p654 against p665); the stock model never clears it at the end of a memory-to-peripheral transfer, which it completes at the EN write (stock-wrong, p665); the guard clears it at the end of a memory-to-memory transfer (TVI-WO-1315, D2) and of a transfer request 15 or 51 paces (p654); cleared by software while the stream runs, the guard sets TCIF and restarts the stream's next transfer at its programmed addresses, as silicon's suspension does (p654, p666; TVI-WO-1305, ruled 2026-11-24T18:55Z Q6)", 665),
            R("DMA_SxNDTR", 0x14, "§15.5.6", "Res31_16", 31, 16, Zero, "reserved", "reserved: must be kept at reset value", 665),
            R("DMA_SxNDTR", 0x14, "§15.5.6", "NDT[15:0]", 15, 0, Any, "stock, wrong (in the completed state, a memory-to-peripheral or memory-to-memory transfer the stock model finished inside the EN write, NDT reads 0 at once, where silicon's counts down as the requests pace the transfer (p665; measure.md D2): the twin cannot say what silicon's reads; unaffected: a peripheral-to-memory stream, which requests pace on both sides, counts down as silicon's; no path predicate: whether such a read differs from silicon's turns on how long silicon's transfer takes, a rate the twin does not model; TVI-WO-1309 S8 F12.5)", "the stock model: the number of items, counted down by its transfers (probed, D2); reloaded with the programmed value by the guard at each wrap of a circular stream (p647, p665), otherwise never reloaded; protected under EN", 665),
            R("DMA_SxPAR", 0x18, "§15.5.7", "PAR[31:0]", 31, 0, Any, "modeled by the guard", "the stock model's peripheral address (probed, D2, D9); at EN the guard refuses a span in ITCM or DTCM (p108) and one in no mapped region (Table 7 p131); protected under EN", 666),
            R("DMA_SxM0AR", 0x1C, "§15.5.8", "M0A[31:0]", 31, 0, Any, "modeled by the guard", "the stock model's memory address (probed, D2); at EN the guard refuses a span in ITCM or DTCM (p108) and one in no mapped region (Table 7 p131); protected under EN", 666),
            R("DMA_SxM1AR", 0x20, "§15.5.9", "M1A[31:0]", 31, 0, Zero, "tag", "0 only: a stock tag that reads 0; double-buffer mode is not modeled", 666),
            R("DMA_SxFCR", 0x24, "§15.5.10", "Res31_8", 31, 8, Zero, "reserved", "reserved: must be kept at reset value", 667),
            R("DMA_SxFCR", 0x24, "§15.5.10", "FEIE", 7, 7, Zero, "tag", "0 only: a stock tag; FIFO errors are not modeled", 667),
            R("DMA_SxFCR", 0x24, "§15.5.10", "Res6", 6, 6, Zero, "reserved", "reserved: must be kept at reset value", 667),
            R("DMA_SxFCR", 0x24, "§15.5.10", "FS[2:0]", 5, 3, Any, "read-only", "read-only: served by the guard as 100 (FIFO empty, the reset value; not relevant in direct mode); the stock model reads 000", 667),
            R("DMA_SxFCR", 0x24, "§15.5.10", "DMDIS", 2, 2, Any, "stock, wrong (in FIFO mode on a memory-to-peripheral stream silicon fills the FIFO from memory at EN and refills it at the threshold, ahead of the requests (§15.3.8 p644), where the twin reads each item at its request; and at EN on a memory-to-memory stream silicon sets DMDIS (p667), where the twin reads back the value written; unaffected: FIFO mode passes only there and on a stream a timer's update request paces, with single bursts (MBURST, PBURST: 00 only) and PSIZE = MSIZE (TVI-DMA-SIZE), where each request moves one PSIZE item to the peripheral (§15.3.13 p649-650) and FTH governs only memory bursts (Table 114 p652), so the two differ only if memory under the transfer changes while it runs (TVI-WO-1315, the #124 review); and a memory-to-memory stream, where they differ in what FCR reads after EN, is not on the flight path: Sentinel-03's HSE boot enables none, and reads no DMA_SxFCR on either controller (both access-logged, TVI-WO-1318))", "0, direct mode, or 1, FIFO mode, judged at EN (TVI-WO-1315): FIFO mode passes on a memory-to-memory stream and on a paced timer stream (the class says where the twin differs); on any other stream 1 refuses at EN (TVI-DMA-FIELD, unmodeled); protected under EN; read for 0x0,0x1 (0x1: TVI-WO-1315, those streams only): for the values written each request moves one item of PSIZE from an address stepped as written (PINC 0; MSIZE equal to PSIZE on every enabled stream; direct mode with DMDIS 0), as silicon's peripheral-to-memory transfers do (TVI-WO-1206 A18; p648, p653, p667; STM32DMA.cs L230; STM32DMA.cs L354)", 667),
            R("DMA_SxFCR", 0x24, "§15.5.10", "FTH[1:0]", 1, 0, Any, "stock, wrong (the stock model resets FCR to 0x00 where silicon resets it to 0x21 (p667); the guard serves FCR from its copy, reset 0x21)", "kept by the guard and served on read; not used in direct mode (p667); in FIFO mode, allowed only where DMDIS's row says (TVI-WO-1315), it governs memory bursts only, which are single there (Table 114 p652); protected under EN", 667),
        };
    }
}
