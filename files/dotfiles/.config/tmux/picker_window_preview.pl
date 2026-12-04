#!/usr/bin/perl
# fzf preview for find_project.sh: every pane of a window, tiled by the
# window's layout, colors kept.
# $1 = tmux window target.
#
# Each pane is captured on its own (tmux can't capture a whole window) and
# placed at its layout position. A window wider than the preview is scaled down
# by cutting every pane to its share of the width (the left part of each
# line), so all panes stay visible. Panes keep their full height; only the last
# rows of the window are shown, after dropping the blank rows at its end, so a
# mostly empty shell pane shows its prompt.
use strict;
use warnings;
use utf8;

binmode STDOUT, ':utf8';

my $target = shift // exit;
my $cols = $ENV{FZF_PREVIEW_COLUMNS} || 80;
my $rows = $ENV{FZF_PREVIEW_LINES} || 40;

my $BORDER = "\e[38;2;84;84;109m";
my $RESET = "\e[0m";
my $ESC = qr/\e\[[0-9;:?]*[ -\/]*[@-~]/;

my @fields = qw(pane_id pane_left pane_top pane_width pane_height window_width);
open my $list, '-|', 'tmux', 'list-panes', '-t', $target, '-F',
  join("\t", map {"#{$_}"} @fields)
  or exit;
my @panes;
my $win_w = 0;
while (<$list>) {
  chomp;
  my %p;
  @p{qw(id left top w h)} = split /\t/;
  $win_w = (split /\t/)[5];
  push @panes, \%p;
}
close $list;
exit unless @panes;

# The preview is never wider than its content: a window narrower than it is
# shown at its own width, a wider one is scaled down to the preview.
my $width = $win_w < $cols ? $win_w : $cols;
my $scale = $win_w > $width ? $width / $win_w : 1;

my $last = -1;
for my $p (@panes) {
  open my $cap, '-|:utf8', 'tmux', 'capture-pane', '-ep', '-t', $p->{id}
    or next;
  chomp(my @lines = <$cap>);
  close $cap;
  $p->{lines} = \@lines;
  for my $i (reverse 0 .. $#lines) {
    (my $plain = $lines[$i]) =~ s/$ESC//g;
    next unless $plain =~ /\S/;
    $last = $p->{top} + $i if $p->{top} + $i > $last;
    last;
  }
  $p->{start} = int($p->{left} * $scale);
  $p->{cut} = int($p->{w} * $scale) || 1;
}
exit if $last < 0;

# $line cut or padded to $n visible columns, escapes kept and closed.
sub fit {
  my ($line, $n) = @_;
  my ($out, $vis) = ('', 0);
  while ($line =~ /\G($ESC)|\G(.)/gcs) {
    if (defined $1) { $out .= $1 }
    elsif ($vis < $n) { $out .= $2; $vis++ }
  }
  return $out . $RESET . (' ' x ($n - $vis));
}

@panes = sort { $a->{left} <=> $b->{left} } @panes;
my $first = $last - $rows + 1;
$first = 0 if $first < 0;

for my $y ($first .. $last) {
  my @row = grep { $_->{top} <= $y && $y < $_->{top} + $_->{h} } @panes;
  unless (@row) {
    print $BORDER, '─' x $width, $RESET, "\n";
    next;
  }
  my ($at, $out) = (0, '');
  for my $p (@row) {
    my $start = $p->{start};
    if ($p->{left} > 0) {
      # The tmux border column sits left of the pane.
      $start = $at + 1 if $start < $at + 1;
      last if $start >= $width;
      $out .= ' ' x ($start - 1 - $at) . $BORDER . '│' . $RESET;
    } else {
      $start = 0;
    }
    my $n = $p->{cut};
    $n = $width - $start if $start + $n > $width;
    next if $n < 1;
    $out .= fit($p->{lines}[$y - $p->{top}] // '', $n);
    $at = $start + $n;
  }
  print $out, "\n";
}
