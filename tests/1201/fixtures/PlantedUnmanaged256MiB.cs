// tests/1201/fixtures/PlantedUnmanaged256MiB.cs — TVI-WO-1201's planted allocation, re-planted by TVI-WO-1309 (ruled
// 2026-12-02T20:27Z): the memory budget's own test, never part of a release. tests/1201/test-budget.sh copies main's tree to
// scratch, drops this file into that copy's model/, and the copy's release concatenates it into the one file like any model
// (tools/tviburi-release: every model/*.cs). The budget must refuse that copy by name, with a median difference near 256 MiB.
// It runs: a module initializer runs before the first use of any type in the assembly, which is the first guard Renode
// creates; it prints TVIBURI-PLANTED to Renode's console, which the test counts once per boot.
// Unmanaged (Marshal.AllocHGlobal), not a managed array: it is not on the GC heap, so it neither triggers a collection nor is
// absorbed by one. A 64 MiB array on the large-object heap set off a full GC that freed about as much garbage as it added
// (CI on a Xeon 8573: +2.8 MiB). 256 MiB is more than twice the largest boot-to-boot noise CI measured since TVI-WO-1300d F14
// (105 MiB). It stays resident: every page is written, and a static field holds the pointer for the process's life.
using System;
using System.Runtime.InteropServices;
using System.Runtime.CompilerServices;

namespace Antmicro.Renode.Peripherals.Tviburi
{
    internal static class TviburiPlantedUnmanaged256MiB
    {
        internal const int Size = 256 << 20;
        internal static IntPtr Held;

        [ModuleInitializer]
        internal static void Allocate()
        {
            Held = Marshal.AllocHGlobal(Size);
            for (var i = 0; i < Size; i += 4096)
            {
                Marshal.WriteByte(Held, i, 1);
            }
            // Its address, for test-budget.sh's probe of the mapping that holds it (TVI-WO-1310c).
            System.Console.WriteLine("TVIBURI-PLANTED " + Size + " bytes written and held, unmanaged, at 0x" + Held.ToInt64().ToString("x"));
            // The GC so far, for the probe (TVI-WO-1310c): bytes allocated over gen0 collections estimates the gen0 budget.
            System.Console.WriteLine("TVIBURI-PLANTED-GC collections " + GC.CollectionCount(0) + "/" + GC.CollectionCount(1) + "/" + GC.CollectionCount(2) + " allocated " + GC.GetTotalAllocatedBytes(false));
            // The managed heap against what the GC holds committed (ruled 2026-12-25T00:45Z): is the early spike freed heap not yet returned?
            var info = GC.GetGCMemoryInfo();
            System.Console.WriteLine("TVIBURI-PLANTED-GCINFO heap " + info.HeapSizeBytes + " committed " + info.TotalCommittedBytes + " fragmented " + info.FragmentedBytes + " promoted " + info.PromotedBytes + " last-gc index " + info.Index + " generation " + info.Generation);
        }
    }
}
