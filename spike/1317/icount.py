# TVI-WO-1317 (a) step 0, option (1): after every RunFor whose nominal end (the sum of RunFor durations so far) is at or past
# FROM seconds, add `log "R-IC"` (a line with the virtual stamp) and `cpu ExecutedInstructions`. It edits the replay's own copy
# of input.resc in place; the kit's capture is never touched. Usage: icount.py INPUT.resc FROM
import re, sys
p, frm = sys.argv[1], float(sys.argv[2])
out, t = [], 0.0
for line in open(p):
    out.append(line)
    m = re.match(r'emulation RunFor "([0-9.]+)"', line)
    if m:
        t += float(m[1])
        if t >= frm:
            out.append('log "R-IC"\ncpu ExecutedInstructions\n')
open(p, 'w').writelines(out)
