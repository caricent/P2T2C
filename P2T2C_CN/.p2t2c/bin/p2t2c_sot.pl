#!/usr/bin/env perl
use strict;
use warnings;

use Encode qw(encode);
use File::Basename qw(dirname);
use Getopt::Long qw(GetOptionsFromArray Configure);
use JSON::PP ();

my $bin = dirname($0);
unshift @INC, "$bin/../lib";
require P2T2C::SOT;

my $JSON = JSON::PP->new->canonical(1)->utf8(1);
my $sub = shift(@ARGV) // '';
usage(0) if $sub eq '-h' || $sub eq '--help' || $sub eq 'help' || $sub eq '';

my %opts;
Configure(qw(no_auto_abbrev no_ignore_case permute));
GetOptionsFromArray(
    \@ARGV, \%opts,
    'limit=i',
    'compact',
    'no-inv',
    'check',
    'out=s',
    'profile=s',
    'json',
    'help|h',
) or usage(2);
usage(0) if $opts{help};

my %allowed = (
    search             => [qw(limit json)],
    outline            => [qw(json)],
    read               => [qw(compact no-inv json)],
    'refresh-manifest' => [qw(check json)],
    index              => [qw(out check json)],
    lint               => [qw(profile json)],
);
usage(2) if !exists $allowed{$sub};
my %ok = map { $_ => 1 } @{ $allowed{$sub} };
for my $k (keys %opts) {
    usage(2) if !$ok{$k};
}

my $root = '.';
my ($res, $exit_code) = (undef, 0);
my $ran = eval {
    if ($sub eq 'search') {
        usage(2) if !@ARGV;
        $res = P2T2C::SOT::search_sot($root, join(' ', @ARGV), limit => $opts{limit} // 30);
    } elsif ($sub eq 'outline') {
        usage(2) if @ARGV != 1;
        $res = P2T2C::SOT::outline_file($root, $ARGV[0]);
    } elsif ($sub eq 'read') {
        usage(2) if !@ARGV;
        $res = P2T2C::SOT::read_clauses($root, \@ARGV, compact => $opts{compact}, no_inv => $opts{'no-inv'});
    } elsif ($sub eq 'refresh-manifest') {
        usage(2) if @ARGV;
        $res = P2T2C::SOT::refresh_manifest($root, check => $opts{check});
        $exit_code = 1 if $res->{state} eq 'stale';
    } elsif ($sub eq 'index') {
        usage(2) if @ARGV;
        $res = P2T2C::SOT::build_or_check_index($root, out => $opts{out}, check => $opts{check});
        $exit_code = 1 if $res->{state} eq 'stale';
    } elsif ($sub eq 'lint') {
        usage(2) if @ARGV;
        $res = P2T2C::SOT::lint_sot($root, profile => $opts{profile});
        $exit_code = 1 if $res->{state} eq 'failed';
    }
    1;
};

if (!$ran) {
    my $err = $@ || 'unknown sot failure';
    $err =~ s/[\r\n]+\z//;
    if ($opts{json}) {
        print $JSON->encode({ schema_version => 1, action => $sub, state => 'error', error => substr($err, 0, 4096) }), "\n";
    } else {
        print STDERR encode('UTF-8', "$err\n");
    }
    exit 4;
}

if ($opts{json}) {
    print $JSON->encode($res), "\n";
    exit $exit_code;
}

print encode('UTF-8', format_human($sub, $res));
exit $exit_code;

sub format_human {
    my ($action, $data) = @_;
    if ($action eq 'search') {
        my $matches = $data->{matches};
        return "No matches for: $data->{query}\n" if !@$matches;
        my @lines = (sprintf('Matches for "%s" (showing %d of %d; use `p2t2c sot read ID --compact`):',
            $data->{query}, scalar(@$matches), $data->{total_matches}));
        for my $m (@$matches) {
            push @lines, sprintf('- [%s] %s  (%s:%d, %dc)', $m->{id}, $m->{title}, $m->{path}, $m->{line}, $m->{chars});
        }
        return join("\n", @lines) . "\n";
    }
    if ($action eq 'outline') {
        my @lines = (sprintf('Outline: %s (%d chars, ~%d tok, %d units)',
            $data->{path}, $data->{chars}, $data->{est_tokens}, scalar(@{ $data->{units} })));
        for my $u (@{ $data->{units} }) {
            push @lines, sprintf('  L%-4d (%5dc)  %s', $u->{line}, $u->{chars}, $u->{title});
        }
        return join("\n", @lines) . "\n";
    }
    if ($action eq 'read') {
        my @out;
        for my $c (@{ $data->{clauses} }) {
            push @out, sprintf("Source: %s:%d\n\n%s\n", $c->{path}, $c->{line}, $c->{text});
        }
        if (@{ $data->{rule_dependencies} }) {
            push @out, 'Core rule/invariant dependencies (read as affected):';
            for my $d (@{ $data->{rule_dependencies} }) {
                push @out, sprintf('- %s (%dc): %s:%d', $d->{id}, $d->{chars}, $d->{path}, $d->{line});
            }
        }
        if (@{ $data->{decision_dependencies} }) {
            push @out, 'Decision references (DEC, read on demand):';
            for my $d (@{ $data->{decision_dependencies} }) {
                push @out, sprintf('- %s (%dc): %s:%d', $d->{id}, $d->{chars}, $d->{path}, $d->{line});
            }
        }
        if (@{ $data->{unresolved_references} }) {
            push @out, 'Unresolved references (verify before continuing):';
            push @out, "- $_" for @{ $data->{unresolved_references} };
        }
        return join("\n", @out) . "\n";
    }
    if ($action eq 'refresh-manifest') {
        return sprintf("SOT manifest %s (added=%d, updated=%d, removed=%d).\n",
            $data->{state}, scalar(@{ $data->{added} }), scalar(@{ $data->{updated} }), scalar(@{ $data->{removed} }));
    }
    if ($action eq 'index') {
        return sprintf("SOT index %s: %s (%d chars, ~%d tok).\n",
            $data->{state}, $data->{path}, $data->{chars}, $data->{est_tokens});
    }
    if ($action eq 'lint') {
        my @lines;
        push @lines, "WARNING: $_" for @{ $data->{warnings} };
        push @lines, "ERROR: $_"   for @{ $data->{errors} };
        push @lines, sprintf("SOT lint %s (profile=%s, errors=%d, warnings=%d).",
            $data->{state}, $data->{profile}, scalar(@{ $data->{errors} }), scalar(@{ $data->{warnings} }));
        return join("\n", @lines) . "\n";
    }
    return '';
}

sub usage {
    my ($code) = @_;
    print STDERR <<'HELP';
Usage:
  p2t2c sot search <query...> [--limit N] [--json]
  p2t2c sot outline <docs/sot/...md> [--json]
  p2t2c sot read <ID...> [--compact] [--no-inv] [--json]
  p2t2c sot refresh-manifest [--check] [--json]
  p2t2c sot index [--out PATH] [--check] [--json]
  p2t2c sot lint [--profile off|advisory|strict] [--json]
HELP
    exit $code;
}
