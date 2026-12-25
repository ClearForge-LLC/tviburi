# spike/1311/mutants-1311.py — TVI-WO-1311's mutant rows (diff-sized: one per guard the WO adds or changes), checked against the
# working tree (each old text exactly once) and printed as tests/mutants.tsv rows (\n for a newline).
import sys
G, T, D, X = "model/GuardedSTM32_GPIOPort.cs", "model/GuardedSTM32_Timer.cs", "model/GuardedSTM32DMA.cs", "model/GuardedSTM32H7_DMAMUX.cs"
U, I, A, S = "model/GuardedSTM32F7_USART.cs", "model/GuardedSTM32F7_I2C.cs", "model/GuardedSTM32H7_ADC.cs", "model/GuardedSTM32H7_SPI.cs"
R, F = "model/GuardedSTM32H7_RCC.cs", "model/Refusal.cs"
def refuse(rule): return 'records.BusClock("%s", write,' % rule, 'records.BusClock("%s", false,' % rule
rows = [
 ("CK01-gpioRefuse", G, *refuse("TVI-GPIO-ENABLE"), "enable-gpio"),
 ("CK02-gpioHeld", G, "write && Unchanged(b, word), State(), known, name, page);", "false, State(), known, name, page);", "enable-gpio"),
 ("CK03-gpioBsrr", G, "if(b == BsrrOffset)\n            {\n                var set", "if(false)\n            {\n                var set", "enable-gpio"),
 ("CK04-gpioLckr", G, "return (word & 0x1FFFF) == 0;", "return false;", "enable-gpio"),
 ("CK05-timRefuse", T, *refuse("TVI-TIM-ENABLE"), "enable-tim"),
 ("CK06-timHeld", T, "write && Unchanged(b, word), State(), known, name, page);", "false, State(), known, name, page);", "enable-tim"),
 ("CK07-timSr", T, "if(b == SrOffset)\n            {\n                return (~word", "if(false)\n            {\n                return (~word", "enable-tim"),
 ("CK08-timEgr", T, "return (word & mask) == 0;", "return true;", "enable-tim"),
 ("CK09-dmaRefuse", D, *refuse("TVI-DMA-ENABLE"), "enable-dma"),
 ("CK10-dmaHeld", D, "write && Unchanged(offset, r, word)", "false", "enable-dma"),
 ("CK11-dmaIfcr", D, "if(r == LifcrOffset || r == HifcrOffset)\n            {\n                return (word & mask & Served(", "if(false)\n            {\n                return (word & mask & Served(", "enable-dma"),
 ("CK12-dmamuxRefuse", X, *refuse("TVI-DMAMUX-ENABLE"), "enable-dmamux"),
 ("CK13-dmamuxHeld", X, "write && Unchanged(b, word), State(),\n                true,", "false, State(),\n                true,", "enable-dmamux"),
 ("CK14-dmamuxCfr", X, "if(b == CfrOffset || b == RgcfrOffset)\n            {\n                return (word & mask & Served(b - 4)) == 0;", "if(false)\n            {\n                return (word & mask & Served(b - 4)) == 0;", "enable-dmamux"),
 ("CK15-dmamuxClocked", X, "if(Clocked() || (write && RowOffset(b) < 0))", "if(true || (write && RowOffset(b) < 0))", "enable-dmamux"),
 ("CK16-usartRefuse", U, *refuse("TVI-USART-ENABLE"), "enable-usart"),
 ("CK17-usartHeld", U, "write && Unchanged(offset, value), State(), known, name, page);", "false, State(), known, name, page);", "enable-usart"),
 ("CK18-usartIcr", U, "if(offset == IcrOffset)\n            {\n                var clears", "if(false)\n            {\n                var clears", "enable-usart"),
 ("CK19-usartRqr", U, "return m == 0 || (m == RxfrqBit", "return false || (m == RxfrqBit", "enable-usart"),
 ("CK20-usartTdr", U, "if(offset == TdrOffset)\n            {\n                return false;", "if(offset == TdrOffset)\n            {\n                return true;", "enable-usart"),
 ("CK21-i2cRefuse", I, *refuse("TVI-I2C-ENABLE"), "enable-i2c"),
 ("CK22-i2cHeld", I, "write && Unchanged(offset, value), State(), known, name, page);", "false, State(), known, name, page);", "enable-i2c"),
 ("CK23-i2cIcr", I, "if(offset == IcrOffset)\n            {\n                return (value & mask & Served(IsrOffset)) == 0;", "if(false)\n            {\n                return (value & mask & Served(IsrOffset)) == 0;", "enable-i2c"),
 ("CK24-i2cIsr", I, "if(offset == IsrOffset)\n            {\n                return (value & 3) == 0;", "if(false)\n            {\n                return (value & 3) == 0;", "enable-i2c"),
 ("CK25-i2cTxdr", I, "if(offset == TxdrOffset)\n            {\n                return false;", "if(offset == TxdrOffset)\n            {\n                return true;", "enable-i2c"),
 ("CK26-i2cCr2", I, "return (value & Cr2Actions) == 0 && ((value", "return ((value", "enable-i2c"),
 ("CK27-i2cClearWrite", I, "                    clearedLast = afterClear;   // as in Read: silicon ignores the write, refused (enforcing) or not\n", "", "enable-i2cclear"),
 ("CK28-i2cClearRead", I, "                    clearedLast = afterClear;   // an access silicon ignores is no access between the PE clear and the start\n", "", "enable-i2cclear"),
 ("CK29-adcRefuse", A, *refuse("TVI-ADC-ENABLE"), "enable-adc"),
 ("CK30-adcHeld", A, "write && Unchanged(b, word), State(), known, name, page);", "false, State(), known, name, page);", "enable-adc"),
 ("CK31-adcIsr", A, "if(b == IsrOffset)\n            {\n                return (word & mask & Served(IsrOffset)) == 0;", "if(false)\n            {\n                return (word & mask & Served(IsrOffset)) == 0;", "enable-adc"),
 ("CK32-adcCr", A, "return Commands(word) == 0 && ((word ^ cr) & CrStored) == 0;", "return ((word ^ cr) & CrStored) == 0;", "enable-adc"),
 ("CK33-spiHeld", S, "if(!records.LoadFailed && ClockOff() && Fields.Any", "if(false && ClockOff() && Fields.Any", "enable-spi"),
 ("CK34-spiHole", S, "if(access == \"write\" && !Fields.Any(f => f.Offset == offset))", "if(false)", "enable-spi"),
 ("CK35-spiIfcr", S, "return (value & mask & base.ReadDoubleWord(SrOffset)) == 0;", "return false;", "enable-spi"),
 ("CK36-spiCr1", S, "if(ioLock || (value & Cr1Csusp) != 0 ||", "if(true ||", "enable-spi"),
 ("CK37-spiTxdr", S, "case TxdrOffset:\n                return false;", "case TxdrOffset:\n                return true;", "enable-spi"),
 ("CK38-rccUnlock", R, "foreach(var g in gated.Values)\n            {\n                host.SystemBus.SetPeripheralEnabled(g, true);", "foreach(var g in guarded.Values)\n            {\n                host.SystemBus.SetPeripheralEnabled(g, true);", "enable-gpio"),
 ("CK39-rccBusClock", R, "if(p != null && busClock.TryGetValue(p, out var c))", "if(p != null && false && busClock.TryGetValue(p, out var c))", "enable-dma"),
 ("CK40-heldDropped", F, "if(!write || (known && unchanged))", "if(!write)", "enable-usart"),
 ("CK41-oscRule", R, "            fired |= records.Evaluates(fired) && RefusedOscillator(b, value);\n", "", "enable-oscsys"),
 ("CK42-oscAgree", R, "if(sw == sel || sw == 3)", "if(sw == sel)", "enable-oscpll"),
 ("CK43-oscFeeds", R, "(sw != sel && feeds != sel)", "(sw != sel)", "enable-oscgap"),
 ("CK44-oscPll1On", R, "(old & (1u << 24)) != 0 ? Copy(PllckselrOffset) & 0x3 : 0xFFu", "Copy(PllckselrOffset) & 0x3", "enable-oscfree"),
 ("CK45-oscKept", R, "if((old & bit) == 0 || (value & bit) != 0 ||", "if((old & bit) == 0 ||", "enable-oscsys"),
 ("CK46-adcJdr", A, "            case Jdr1Offset:\n            case Jdr1Offset + 4:\n            case Jdr1Offset + 8:\n            case Jdr1Offset + 12:\n", "", "enable-adcjdr"),
]
bad = 0
for r in rows:
    n = open(r[1]).read().count(r[2])
    if n != 1:
        print("ANCHOR %s: %d" % (r[0], n), file=sys.stderr); bad += 1
if bad: sys.exit(1)
esc = lambda t: t.replace("\\", "\\\\").replace("\n", "\\n") if t else "(empty)"
for r in rows:
    print("\t".join((r[0], r[1], esc(r[2]), esc(r[3]), r[4])))
