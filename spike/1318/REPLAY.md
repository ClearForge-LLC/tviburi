# TVI-WO-1318: Sentinel-03's HSE replay on the branch, dma1 and dma2 access-logged (P3, P4)

Tree 3c7bcc1 (items 1, 3, 4 and 5; item 2 changes ledger text only). The kit loads DMAMUX1's restatement before the timer,
DMA and ADC restatements. Run 2026-12-25 20:16-20:24Z, load 10.10 before, 11.07 after; capped at 8 GiB, swap 0.

    cap=r5 n=1 mode=guarded tag=full-hse-1318 rc=0 wall_s=483.36 peak_tree_vmrss_kib=725904 check=0 instances=34
    kinds {'witness': 34, 'acknowledged': 506, 'end': 34}

No refusal and no would-refuse. On the last run without logging (TVI-WO-1315, 6bea312), the counts were the same: witness 34, acknowledged 506, end 34. That run took 557.73 s, at load 13.9 to 13.2.

Every EN write (CR bit 0 = 1) in the access log, by controller, stream, direction (CR bits 7:6), CR value and the stream's last PAR:

    ('dma1', 0, 'P2M', '0x100417', '0x40011024') 8321
    ('dma1', 1, 'P2M', '0x100417', '0x40004424') 1
    ('dma1', 2, 'P2M', '0x100417', '0x40004824') 1
    ('dma1', 3, 'P2M', '0x100417', '0x40011424') 1
    ('dma1', 4, 'P2M', '0x22d1f', '0x40022040') 1
    ('dma1', 5, 'M2P', '0x10447', '0x40003820') 29391
    ('dma1', 7, 'M2P', '0x100457', '0x40011028') 211
    ('dma2', 0, 'M2P', '0x100457', '0x40011428') 19
    ('dma2', 1, 'M2P', '0x100457', '0x40004828') 19
    ('dma2', 2, 'M2P', '0x10047', '0x40013020') 32
    ('dma2', 2, 'M2P', '0x10447', '0x40013020') 2690
    ('dma2', 3, 'M2P', '0x35455', '0x4001004c') 7323
    ('dma2', 4, 'P2M', '0x10017', '0x40003830') 32
    ('dma2', 4, 'P2M', '0x10417', '0x40003830') 29359
    ('dma2', 5, 'P2M', '0x10017', '0x40013030') 1998
    ('dma2', 5, 'P2M', '0x10417', '0x40013030') 724

DMA_SxFCR reads, either controller, any stream: 0.

- **P4:** no stream is memory to memory (none has bits 7:6 = 10), and nothing reads FCR back.
- **P3:** the paced stream is dma2 stream 3. Its PAR is TIM1's DMAR (0x4001004C) and it was enabled 7,323 times. Every DCR write the boot made went through the new rule, and none refused. The timers were not access-logged, so this run does not show when those writes fell relative to the stream.
