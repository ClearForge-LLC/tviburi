#!/usr/bin/perl
# TVI-WO-1316 stage 2, P18: for each ledger field row, a field heading (`Bit N NAME` or `Bits A:B[, ...] NAME`, as the held text
# sets them) on its cited page that names its bits and its name: exact, indexed (CDMEIF4 by CDMEIF[7:4]), reserved (Res7_6
# by Reserved), bits-only (its bits, another name) or none. OFF=n looks n pages on. Pages run between footers (N/3329);
# a footerless page shares its neighbours' range (Q3). Prints the misses; the counts to stderr. No held text is printed.
# field-headings.pl HELD FIELDS.tsv, FIELDS.tsv from LEDGER.jsonl: jq -r 'select(.row=="field") | [.peripheral, .register, .field, .bits, .citation] | @tsv'
use strict; use warnings;
my ($held, $rows) = @ARGV; open my $h, '<', $held or die; my @L = <$h>; s/\r?\n$// for @L;
my (%end, $last); for my $i (0..$#L) { if ($L[$i] =~ /(?:^|\s)(\d+)\/3329(?:\s|$)/) { $end{$1} = $i; } }
sub range { my $p = shift; my $q = $p; $q++ until exists $end{$q}; my $o = $p - 1; $o-- until $o == 0 || exists $end{$o};
  return (($o ? $end{$o} + 1 : 0), $end{$q}); }
my (%why, $n, $hit); open my $r, '<', $rows or die;
while (<$r>) { chomp; my ($per, $reg, $f, $bits, $cit) = split /\t/; $n++;
  my ($p) = $cit =~ /p(\d+)$/ or do { $why{nopage}++; next };
  my $off = $ENV{OFF} // 0; my ($a, $b) = range($p + $off); my ($msb, $lsb) = $bits =~ /^(\d+)(?::(\d+))?$/; $lsb //= $msb;
  my $want = $msb == $lsb ? "$msb" : "$msb:$lsb";
  $f =~ s/\[[\d:]+\]$//; my $base = $f; $base =~ s/\d+$//; my $found = '';
  for my $i ($a..$b) { my $l = $L[$i]; next unless $l =~ /^\s*Bits?\s+(\d+(?::\d+)?(?:,\s*\d+(?::\d+)?)*)\s+(\S+?)(?:\[[\d:]+\])?(?::|\s|$)/;
    my ($bl, $name) = ($1, $2); $name =~ s/[,.;]+$//; my @b = map { s/^\s+|\s+$//gr } split /,/, $bl;
    next unless grep { $_ eq $want } @b;
    if ($name eq $f) { $found = 'exact'; last } if ($f =~ /^(Reserved|Res\d)/i && $name =~ /^Reserved/) { $found = 'reserved'; last }
    if ($name =~ /x/i && (my $re = $name) ) { $re =~ s/x/\\d+/gi; if ($f =~ /^$re$/) { $found = 'x'; last } }
    if ($base ne $f && ($name eq $base)) { $found = 'indexed'; last }
    $found ||= "bits-only:$name"; }
  my $k = $found eq '' ? 'none' : ($found =~ /^bits-only/ ? 'bits-only' : $found); $why{$k}++;
  print "MISS\t$k\t$per\t$reg\t$f\t$bits\t$cit\t$found\n" if $k eq 'none' || $k eq 'bits-only'; }
printf STDERR "%d rows: %s\n", $n, join(', ', map { "$_ $why{$_}" } sort keys %why);
