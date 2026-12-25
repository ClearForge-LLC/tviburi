#!/usr/bin/perl
# TVI-WO-1316 stage 2, P15: each page citation's document by the line rule (the last document named before it on its line) and by
# the clause rule (that name, unless a bracket, `;`, `: ` or `. ` falls between). Prints the counts per (line rule > clause rule),
# each citation whose rules disagree (D), and each the clause rule puts past DS12117's last page, 357 (B).
# doc-rules.pl FILE...: run from the repository root on the MANIFEST's sources.
use strict; use warnings; use utf8; binmode STDOUT, ':utf8';
my $DOC = qr/RM0433|DS12117|ES0392|AN\d+|PM\d+|UM\d+/;
my $CIT = qr/(?<![A-Za-z0-9_])pp?\.? ?(\d+)(?:(?:-|\x{2013})(\d+))?(?![A-Za-z0-9_])/;
my (%n, %bad);
for my $f (@ARGV) { open my $h, '<:utf8', $f or die; my $ln = 0;
  while (my $l = <$h>) { $ln++;
    while ($l =~ /$CIT/g) { my ($a, $b, $s) = ($1, $2 // $1, $-[0]);
      my $pre = substr($l, 0, $s); my ($ra, $rb) = ('unnamed', 'unnamed');
      while ($pre =~ /($DOC)/g) { $ra = $1; my $gap = substr($pre, $+[0]); $rb = ($gap =~ /[();]|: |\. /) ? 'unnamed' : $1; }
      my $k = "$ra>$rb"; $n{$k}++;
      if ($rb eq 'DS12117' && $b > 357) { $bad{b}++; print "B $f:$ln p$a\n" }
      if ($ra eq 'DS12117' && $b > 357) { $bad{a}++ }
      print "D $f:$ln p$a ($ra -> $rb)\n" if $ra ne $rb && $ra eq 'DS12117'; } } }
print "rule $_ $n{$_}\n" for sort keys %n; print "provably wrong: line-rule ", ($bad{a}//0), ", clause-rule ", ($bad{b}//0), "\n";
