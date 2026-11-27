package P2T2C::SOT;
use strict;
use warnings;
use utf8;

use Digest::SHA qw(sha256_hex);
use Encode qw(decode encode);
use Fcntl qw(:mode O_RDONLY O_WRONLY O_CREAT O_EXCL O_NOFOLLOW);
use File::Basename qw(basename dirname);
use File::Find ();
use File::Path qw(make_path);
use JSON::PP ();

our $RULE_ID_RE = qr/RULE-(?:[A-Z][A-Z0-9]*-)*[0-9][A-Z0-9]*(?:-[A-Z0-9]+)*/;
our $DEC_ID_RE  = qr/DEC-(?:[A-Z][A-Z0-9]*-)*[0-9][A-Z0-9]*(?:[.-][A-Z0-9]+)*/;
our $INV_ID_RE  = qr/INV-[A-Z][A-Z0-9]*(?:-[A-Z0-9]+)*/;
our $ANY_ID_RE  = qr/(?:$RULE_ID_RE|$DEC_ID_RE|$INV_ID_RE)/;

my $JSON = JSON::PP->new->canonical(1)->utf8(1);

sub fail { die "ERROR: sot: $_[0]\n" }

sub json { return $JSON }

sub decode_utf8_safe {
    my ($bytes) = @_;
    $bytes //= '';
    my $decoded = eval { decode('UTF-8', $bytes, Encode::FB_CROAK) };
    return defined($decoded) ? $decoded : decode('UTF-8', $bytes);
}

sub is_cold_history {
    my ($path) = @_;
    return 0 if !defined $path;
    return 1 if $path =~ m{(?:\A|/)_history(?:/|\z)}i;
    return 1 if $path =~ m{(?:_HISTORY|/history)\.md\z}i;
    return 0;
}

sub is_derived_index_bytes {
    my ($raw) = @_;
    return 0 if !defined $raw;
    return ($raw =~ /\A(?:\xEF\xBB\xBF)?\s*#\s*DERIVED\s*\/\s*DO NOT EDIT/m) ? 1 : 0;
}

sub is_exact_resource {
    my ($path, $entry) = @_;
    return 1 if ref($entry) eq 'HASH' && ($entry->{kind} // '') eq 'exact_resource';
    return 1 if defined($path) && $path =~ m{_RESOURCES\.md\z}i;
    return 0;
}

sub safe_rel {
    my ($root, $rel, $allow_missing, $label) = @_;
    $label //= 'path';
    fail("$label path is unsafe") if !defined($rel) || $rel eq '' || length($rel) > 512
        || $rel =~ m{\A/|(?:\A|/)\.\.(?:/|\z)|//|[\x00-\x1f\x7f]};
    my $current = $root;
    my @parts = split m{/}, $rel;
    for my $i (0 .. $#parts) {
        $current .= '/' . $parts[$i];
        my @st = lstat($current);
        if (!@st) {
            fail("$label has a missing parent: $rel") if $i < $#parts || !$allow_missing;
            next;
        }
        fail("$label traverses a symlink: $rel") if S_ISLNK($st[2]);
        fail("$label parent is not a directory: $rel") if $i < $#parts && !S_ISDIR($st[2]);
        fail("$label leaf is not a regular file: $rel") if $i == $#parts && !S_ISREG($st[2]);
    }
    return "$root/$rel";
}

sub read_bytes_safe {
    my ($root, $rel, $label) = @_;
    my $full = safe_rel($root, $rel, 0, $label);
    sysopen(my $fh, $full, O_RDONLY | O_NOFOLLOW) or fail("cannot open $label: $rel");
    my @st = stat($fh);
    fail("$label is not a safe regular file: $rel") if !@st || !S_ISREG($st[2]) || $st[3] != 1;
    binmode $fh;
    local $/;
    my $raw = <$fh> // '';
    close $fh or fail("cannot close $label: $rel");
    return $raw;
}

sub write_bytes_atomic {
    my ($root, $rel, $bytes, $label) = @_;
    $label //= 'file';
    fail("$label path is unsafe") if !defined($rel) || $rel eq '' || length($rel) > 512
        || $rel =~ m{\A/|(?:\A|/)\.\.(?:/|\z)|//|[\x00-\x1f\x7f]};
    my $dir_rel = dirname($rel);
    if ($dir_rel ne '.' && $dir_rel ne '') {
        my $cur = $root;
        for my $part (split m{/}, $dir_rel) {
            $cur .= '/' . $part;
            if (!-e $cur && !-l $cur) {
                make_path($cur, { mode => 0755 });
            }
            my @st = lstat($cur);
            fail("$label parent is unsafe: $dir_rel") if !@st || S_ISLNK($st[2]) || !S_ISDIR($st[2]);
        }
    }
    my $full = safe_rel($root, $rel, 1, $label);
    my $tmp = dirname($full) . '/.p2t2c-sot-tmp-' . $$ . '-' . int(rand(1_000_000));
    sysopen(my $fh, $tmp, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0644)
        or fail("cannot create temporary $label: $rel");
    binmode $fh;
    print {$fh} $bytes or do { close $fh; unlink $tmp; fail("cannot write temporary $label: $rel") };
    close $fh or do { unlink $tmp; fail("cannot close temporary $label: $rel") };
    rename($tmp, $full) or do { unlink $tmp; fail("cannot install $label: $rel") };
    return 1;
}

sub prose_lines {
    my ($text) = @_;
    $text //= '';
    $text =~ s/\r\n/\n/g;
    my @lines = split /\n/, $text, -1;
    my @out;
    my $in_front = (@lines && $lines[0] eq '---') ? 1 : 0;
    my ($fence_char, $fence_len);
    my $in_resource = 0;
    for my $i (0 .. $#lines) {
        my $line = $lines[$i];
        if ($in_front) {
            $in_front = 0 if $i > 0 && $line eq '---';
            next;
        }
        if (defined $fence_char) {
            if ($line =~ /^ {0,3}\Q$fence_char\E{$fence_len,}\s*$/) {
                undef $fence_char;
                undef $fence_len;
            }
            next;
        }
        if ($line =~ /<!--.*(?:_START|:start).*-->/) {
            $in_resource = 1;
        }
        if ($in_resource) {
            $in_resource = 0 if $line =~ /<!--.*(?:_END|:end).*-->/;
            next;
        }
        if ($line =~ /^ {0,3}(`{3,}|~{3,})(.*)$/) {
            my ($run, $rest) = ($1, $2);
            if (!(substr($run, 0, 1) eq '`' && index($rest, '`') >= 0)) {
                $fence_char = substr($run, 0, 1);
                $fence_len  = length($run);
                next;
            }
        }
        push @out, [$i + 1, $line];
    }
    return \@out;
}

sub extract_definitions {
    my ($text) = @_;
    my $plines = prose_lines($text);
    my (@rules, @decisions, @invariants, @all);
    my (%seen_r, %seen_d, %seen_i);
    for my $pair (@$plines) {
        my ($lineno, $line) = @$pair;
        next if $line !~ /^#{2,3}\s+(.+?)\s*$/;
        my $heading = $1;
        if ($heading =~ /\A($RULE_ID_RE)(?:[:：\s]|\z)/) {
            my $id = $1;
            push @rules, $id if !$seen_r{$id}++;
            push @all, { id => $id, kind => 'rule', line => $lineno, title => $heading };
        } elsif ($heading =~ /\A($DEC_ID_RE)(?:[:：\s]|\z)/) {
            my $id = $1;
            push @decisions, $id if !$seen_d{$id}++;
            push @all, { id => $id, kind => 'decision', line => $lineno, title => $heading };
        } elsif ($heading =~ /\A($INV_ID_RE)(?:[:：\s]|\z)/) {
            my $id = $1;
            push @invariants, $id if !$seen_i{$id}++;
            push @all, { id => $id, kind => 'invariant', line => $lineno, title => $heading };
        }
    }
    return {
        rules      => \@rules,
        decisions  => \@decisions,
        invariants => \@invariants,
        all        => \@all,
    };
}

sub strip_cold_history_links {
    my ($text) = @_;
    $text //= '';
    # Strip markdown links pointing to _history/ or *_HISTORY.md / history.md
    $text =~ s{\]\([^)\s]*(?:_history/|(?i:_HISTORY|\/history|^history)\.md)(?:#[^)\s]*)?\)}{]()}g;
    # Strip explicit inline history anchor references such as P2T2C_GOVERNANCE_HISTORY.md#DEC-013
    $text =~ s{(?:[A-Za-z0-9_./-]*_history/[A-Za-z0-9_./-]+\.md|[A-Za-z0-9_./-]*(?i:_HISTORY|history)\.md)#[A-Za-z0-9._-]+}{}g;
    return $text;
}

sub extract_active_references {
    my ($text) = @_;
    my $plines = prose_lines($text);
    my $prose = join("\n", map { $_->[1] } @$plines);
    $prose = strip_cold_history_links($prose);
    $prose =~ s{<a\s+id="[^"]+"\s*>\s*</a>}{}gi;
    my (%refs, @ordered);
    while ($prose =~ /(?<![A-Za-z0-9_\/-])($RULE_ID_RE|$DEC_ID_RE)(?![A-Za-z0-9_-])/g) {
        my $id = $1;
        push @ordered, $id if !$refs{$id}++;
    }
    return \@ordered;
}

sub extract_all_references {
    my ($text) = @_;
    my $plines = prose_lines($text);
    my $prose = join("\n", map { $_->[1] } @$plines);
    $prose = strip_cold_history_links($prose);
    $prose =~ s{<a\s+id="[^"]+"\s*>\s*</a>}{}gi;
    my (%refs, @ordered);
    while ($prose =~ /(?<![A-Za-z0-9_\/-])($ANY_ID_RE)(?![A-Za-z0-9_-])/g) {
        my $id = $1;
        push @ordered, $id if !$refs{$id}++;
    }
    return \@ordered;
}

sub split_units {
    my ($rel, $text) = @_;
    $text //= '';
    $text =~ s/\r\n/\n/g;
    my @lines = split /\n/, $text, -1;
    my $plines = prose_lines($text);
    my @headings;
    for my $pair (@$plines) {
        my ($lineno, $line) = @$pair;
        if ($line =~ /^(#{1,3})\s+(.+?)\s*$/) {
            my ($hashes, $title) = ($1, $2);
            my $level = length($hashes);
            if ($level < 3 || $title =~ /\A$ANY_ID_RE(?:[:：\s]|\z)/) {
                my $id;
                my $kind = 'section';
                if ($title =~ /\A($RULE_ID_RE)(?:[:：\s]|\z)/) {
                    ($id, $kind) = ($1, 'rule');
                } elsif ($title =~ /\A($DEC_ID_RE)(?:[:：\s]|\z)/) {
                    ($id, $kind) = ($1, 'decision');
                } elsif ($title =~ /\A($INV_ID_RE)(?:[:：\s]|\z)/) {
                    ($id, $kind) = ($1, 'invariant');
                }
                push @headings, {
                    idx   => $lineno - 1,
                    line  => $lineno,
                    level => $level,
                    title => $title,
                    id    => $id,
                    kind  => $kind,
                };
            }
        }
    }
    my $front_end = 0;
    if (@lines && $lines[0] eq '---') {
        for my $i (1 .. $#lines) {
            if ($lines[$i] eq '---') {
                $front_end = $i + 1;
                last;
            }
        }
    }
    my @units;
    if (@headings && $headings[0]{idx} > $front_end) {
        my $intro = join("\n", @lines[$front_end .. $headings[0]{idx} - 1]);
        if ($intro =~ /\S/) {
            push @units, {
                path   => $rel,
                order  => 0,
                parent => undef,
                level  => 0,
                line   => $front_end + 1,
                title  => 'Document Scope',
                id     => undef,
                kind   => 'preamble',
                text   => $intro,
                chars  => length($intro),
            };
        }
    }
    my @stack;
    for my $i (0 .. $#headings) {
        my $h = $headings[$i];
        while (@stack && $stack[-1]{level} >= $h->{level}) {
            pop @stack;
        }
        my $order  = $i + 1;
        my $parent = @stack ? $stack[-1]{order} : undef;
        my $end    = ($i + 1 < @headings) ? ($headings[$i + 1]{idx} - 1) : $#lines;
        my $body   = join("\n", @lines[$h->{idx} .. $end]);
        $body =~ s/\s+\z//;
        if ($i + 1 < @headings) {
            $body =~ s/(?:\n[ \t]*<a\s+id="[^"]+"\s*>\s*<\/a>[ \t]*)+\z//gi;
            $body =~ s/\s+\z//;
        }
        push @units, {
            path   => $rel,
            order  => $order,
            parent => $parent,
            level  => $h->{level},
            line   => $h->{line},
            title  => $h->{title},
            id     => $h->{id},
            kind   => $h->{kind},
            text   => $body,
            chars  => length($body),
        };
        push @stack, { level => $h->{level}, order => $order };
    }
    if (!@headings) {
        my $body = join("\n", @lines[$front_end .. $#lines]);
        $body =~ s/\s+\z//;
        if ($body =~ /\S/) {
            push @units, {
                path   => $rel,
                order  => 0,
                parent => undef,
                level  => 0,
                line   => $front_end + 1,
                title  => basename($rel, '.md'),
                id     => undef,
                kind   => 'document',
                text   => $body,
                chars  => length($body),
            };
        }
    }
    return \@units;
}

sub yaml_unquote {
    my ($v) = @_;
    $v //= '';
    $v =~ s/^\s+|\s+$//g;
    if ($v =~ /\A"/) {
        my $d = eval { JSON::PP->new->allow_nonref(1)->decode(encode('UTF-8', $v)) };
        return $d if !$@ && defined($d) && !ref($d);
    }
    if ($v =~ /\A'(.*)'\z/s) {
        my $s = $1;
        $s =~ s/''/'/g;
        return $s;
    }
    return $v;
}

sub yaml_quote {
    my ($s) = @_;
    $s //= '';
    $s =~ s/\\/\\\\/g;
    $s =~ s/"/\\"/g;
    $s =~ s/\n/\\n/g;
    $s =~ s/\r/\\r/g;
    $s =~ s/\t/\\t/g;
    return '"' . $s . '"';
}

sub parse_inline_string_list {
    my ($raw) = @_;
    $raw //= '';
    $raw =~ s/^\s*\[\s*|\s*\]\s*$//g;
    my @items;
    while ($raw =~ /"((?:\\.|[^"\\])*)"|'((?:''|[^'])*)'/g) {
        if (defined $1) {
            my $s = $1;
            $s =~ s/\\"/"/g;
            $s =~ s/\\\\/\\/g;
            push @items, $s;
        } else {
            my $s = $2;
            $s =~ s/''/'/g;
            push @items, $s;
        }
    }
    return \@items;
}

sub parse_manifest {
    my ($root) = @_;
    my $rel = 'docs/sot/manifest.yaml';
    return undef if !-f "$root/$rel";
    my $raw_bytes = read_bytes_safe($root, $rel, 'SOT manifest');
    my $text = decode_utf8_safe($raw_bytes);
    $text =~ s/\r\n/\n/g;
    my %meta = (
        schema_version => '',
        workflow       => '',
        language       => '',
        truth_root     => '',
        entries        => [],
        by_path        => {},
        adrs_raw       => "adrs: []\n",
        cold_roots     => [],
        raw            => $text,
    );
    $meta{schema_version} = $1 if $text =~ /^schema_version:\s*(\S+)\s*$/m;
    $meta{workflow}       = yaml_unquote($1) if $text =~ /^workflow:\s*(.+?)\s*$/m;
    $meta{language}       = yaml_unquote($1) if $text =~ /^language:\s*(.+?)\s*$/m;
    $meta{truth_root}     = yaml_unquote($1) if $text =~ /^truth_root:\s*(.+?)\s*$/m;

    my ($truth_section) = $text =~ /^truth_documents:\s*\n(.*?)(?=^adrs:|^cold_roots:|\z)/ms;
    $truth_section //= '';
    while ($truth_section =~ /(^  - path:\s*"([^"]+)"\s*\n.*?)(?=^  - path:|\z)/gms) {
        my ($block, $path) = ($1, $2);
        my %entry = (
            path          => $path,
            sha256        => '',
            rule_ids      => [],
            decision_ids  => [],
            invariant_ids => [],
            kind          => 'prose',
            topics        => [],
            has_kind      => 0,
        );
        $entry{sha256}        = $1 if $block =~ /^\s+sha256:\s*"([^"]*)"\s*$/m;
        $entry{rule_ids}      = parse_inline_string_list($1) if $block =~ /^\s+rule_ids:\s*(\[[^\n]*\])\s*$/m;
        $entry{decision_ids}  = parse_inline_string_list($1) if $block =~ /^\s+decision_ids:\s*(\[[^\n]*\])\s*$/m;
        $entry{invariant_ids} = parse_inline_string_list($1) if $block =~ /^\s+invariant_ids:\s*(\[[^\n]*\])\s*$/m;
        if ($block =~ /^\s+kind:\s*(.+?)\s*$/m) {
            $entry{kind}     = yaml_unquote($1);
            $entry{has_kind} = 1;
        }
        $entry{topics} = parse_inline_string_list($1) if $block =~ /^\s+topics:\s*(\[[^\n]*\])\s*$/m;
        push @{ $meta{entries} }, \%entry;
        $meta{by_path}{$path} = \%entry;
    }

    if ($text =~ /(^adrs:.*?)(?=^cold_roots:|\z)/ms) {
        my $adrs = $1;
        $adrs =~ s/\s+\z/\n/;
        $meta{adrs_raw} = $adrs;
    }
    if ($text =~ /^cold_roots:\s*(\[[^\n]*\])\s*$/m) {
        $meta{cold_roots} = parse_inline_string_list($1);
    }
    return \%meta;
}

sub load_policy {
    my ($root, $override_profile) = @_;
    my %policy = (
        present                     => 0,
        schema_version              => 1,
        mode                        => 'advisory',
        active_prose_char_budget    => 25000,
        budget_exempt_paths         => [],
        forbid_partially_superseded => 1,
        forbid_stacked_amendments   => 1,
        forbid_temp_noise_patterns  => ['call_[0-9a-f]{10,}'],
        derived_index_path          => 'none',
        custom_forbidden_terms      => [],
    );
    my $rel = '.p2t2c/sot_policy.yaml';
    if (-e "$root/$rel" || -l "$root/$rel") {
        my $text = decode_utf8_safe(read_bytes_safe($root, $rel, 'SOT policy'));
        $text =~ s/\r\n/\n/g;
        $policy{present} = 1;
        my ($in_sot, $current_list);
        my %allowed_scalar = map { $_ => 1 } qw(mode active_prose_char_budget forbid_partially_superseded forbid_stacked_amendments derived_index_path);
        my %allowed_list   = map { $_ => 1 } qw(budget_exempt_paths forbid_temp_noise_patterns custom_forbidden_terms);
        for my $line (split /\n/, $text) {
            my $clean = $line;
            $clean =~ s/\s+#.*$// if $clean !~ /["']/;
            next if $clean =~ /^\s*(?:#.*)?$/;
            if ($clean =~ /^schema_version:\s*(\S+)\s*$/) {
                fail("$rel schema_version must be 1") if $1 ne '1';
                next;
            }
            if ($clean =~ /^sot_policy:\s*$/) {
                $in_sot = 1;
                undef $current_list;
                next;
            }
            if ($in_sot && $clean =~ /^\S/) {
                $in_sot = 0;
                undef $current_list;
            }
            next if !$in_sot;
            if (defined $current_list && $clean =~ /^    -\s+(.+?)\s*$/) {
                my $item = $1;
                $item =~ s/\s+#.*$// if $item !~ /\A["']/;
                push @{ $policy{$current_list} }, yaml_unquote($item);
                next;
            }
            if ($clean =~ /^  ([A-Za-z0-9_]+):\s*(.*)$/) {
                my ($k, $v) = ($1, $2);
                undef $current_list;
                if ($allowed_scalar{$k}) {
                    $v =~ s/\s+#.*$// if $v !~ /\A["']/;
                    my $val = yaml_unquote($v);
                    if ($k eq 'forbid_partially_superseded' || $k eq 'forbid_stacked_amendments') {
                        fail("$rel $k must be true or false") if $val !~ /\A(?:true|false)\z/;
                        $policy{$k} = ($val eq 'true') ? 1 : 0;
                    } elsif ($k eq 'active_prose_char_budget') {
                        fail("$rel active_prose_char_budget must be a non-negative integer") if $val !~ /\A[0-9]+\z/;
                        $policy{$k} = int($val);
                    } elsif ($k eq 'mode') {
                        fail("$rel mode must be off, advisory, or strict") if $val !~ /\A(?:off|advisory|strict)\z/;
                        $policy{$k} = $val;
                    } elsif ($k eq 'derived_index_path') {
                        fail("$rel derived_index_path is unsafe") if $val ne 'none'
                            && ($val eq '' || $val =~ m{\A/|(?:\A|/)\.\.(?:/|\z)|//|[\x00-\x1f\x7f]});
                        $policy{$k} = $val;
                    }
                } elsif ($allowed_list{$k}) {
                    $v =~ s/\s+#.*$// if $v !~ /["']/;
                    if ($v =~ /\A\[.*\]\z/) {
                        $policy{$k} = parse_inline_string_list($v);
                    } elsif ($v eq '') {
                        $policy{$k} = [];
                        $current_list = $k;
                    } else {
                        fail("$rel $k must be a YAML list");
                    }
                } else {
                    fail("$rel has unsupported sot_policy field: $k");
                }
                next;
            }
            fail("$rel contains malformed sot_policy line: $line");
        }
    }
    if (defined $override_profile && $override_profile ne '') {
        fail("invalid lint profile: $override_profile") if $override_profile !~ /\A(?:off|advisory|strict)\z/;
        $policy{mode} = $override_profile;
    }
    return \%policy;
}

sub active_sot_files {
    my ($root, $policy) = @_;
    my $sot_dir = "$root/docs/sot";
    return () if !-d $sot_dir;
    my $derived_path = (ref($policy) eq 'HASH' && ($policy->{derived_index_path} // 'none') ne 'none')
        ? $policy->{derived_index_path} : '';
    my @files;
    File::Find::find({
        no_chdir => 1,
        wanted   => sub {
            return if !-f $_ || -l $_;
            my $full = $File::Find::name;
            my $rel = substr($full, length($root) + 1);
            return if $rel !~ /\.md\z/;
            return if is_cold_history($rel);
            return if $derived_path ne '' && $rel eq $derived_path;
            my $raw = read_bytes_safe($root, $rel, 'SOT document');
            return if is_derived_index_bytes($raw);
            push @files, $rel;
        },
    }, $sot_dir);
    return sort @files;
}

sub build_index {
    my ($root, $policy) = @_;
    $policy //= load_policy($root);
    my $manifest = parse_manifest($root);
    my @files = active_sot_files($root, $policy);
    my (%by_id, %file_units, %file_invs, %file_text, %file_bytes, %unit_by_order);
    for my $rel (@files) {
        my $bytes = read_bytes_safe($root, $rel, 'SOT document');
        my $text  = decode_utf8_safe($bytes);
        $file_bytes{$rel} = $bytes;
        $file_text{$rel}  = $text;
        my $units = split_units($rel, $text);
        $file_units{$rel} = $units;
        my @invs;
        for my $u (@$units) {
            $unit_by_order{$rel}{ $u->{order} } = $u;
            if (defined $u->{id}) {
                push @{ $by_id{ $u->{id} } }, $u;
                push @invs, $u if $u->{kind} eq 'invariant';
            }
        }
        $file_invs{$rel} = \@invs;
    }
    return {
        manifest      => $manifest,
        policy        => $policy,
        files         => \@files,
        by_id         => \%by_id,
        file_units    => \%file_units,
        file_invs     => \%file_invs,
        file_text     => \%file_text,
        file_bytes    => \%file_bytes,
        unit_by_order => \%unit_by_order,
    };
}

sub est_tokens {
    my ($text) = @_;
    my $cjk = () = ($text =~ /[\x{4E00}-\x{9FFF}]/g);
    my $non = length($text) - $cjk;
    return int($cjk * 1.1 + $non * 0.28);
}

sub search_sot {
    my ($root, $query, %opts) = @_;
    my $limit = $opts{limit} // 30;
    fail("limit must be a positive integer") if $limit !~ /\A[1-9][0-9]*\z/;
    $query = decode_utf8_safe($query) if !utf8::is_utf8($query);
    my @terms = grep { length($_) } map { lc($_) } split /\s+/, ($query // '');
    fail("search query is required") if !@terms;

    my $idx = build_index($root);
    my $m = $idx->{manifest};
    my @hits;
    for my $rel (@{ $idx->{files} }) {
        my $mentry = $m ? $m->{by_path}{$rel} : undef;
        next if is_exact_resource($rel, $mentry);
        my $topics_lc = lc(join(' ', @{ ($mentry && $mentry->{topics}) || [] }));
        for my $u (@{ $idx->{file_units}{$rel} }) {
            my $title_lc = lc($u->{title});
            my $body_lc  = lc($u->{text});
            my $score = 0;
            my $ok = 1;
            for my $t (@terms) {
                my $in_title = index($title_lc, $t) >= 0;
                my $in_topic = index($topics_lc, $t) >= 0;
                my $in_body  = index($body_lc, $t) >= 0;
                if (!$in_title && !$in_topic && !$in_body) {
                    $ok = 0;
                    last;
                }
                $score += 10 if $in_title;
                $score += 3  if $in_topic;
                if ($in_body) {
                    my $cnt = 0;
                    my $pos = 0;
                    while (($pos = index($body_lc, $t, $pos)) >= 0) {
                        $cnt++;
                        $pos += length($t);
                        last if $cnt >= 3;
                    }
                    $score += 1 + $cnt;
                }
            }
            next if !$ok;
            push @hits, {
                score => $score,
                id    => $u->{id} // '-',
                title => $u->{title},
                path  => $rel,
                line  => $u->{line},
                chars => $u->{chars},
            };
        }
    }
    @hits = sort { $b->{score} <=> $a->{score} || $a->{path} cmp $b->{path} || $a->{line} <=> $b->{line} } @hits;
    my $total = scalar(@hits);
    @hits = @hits[0 .. $limit - 1] if $total > $limit;
    return {
        schema_version => 1,
        action         => 'search',
        query          => $query,
        total_matches  => $total,
        matches        => \@hits,
    };
}

sub outline_file {
    my ($root, $rel) = @_;
    fail("file path is required") if !defined($rel) || $rel eq '';
    $rel =~ s{\A\./}{};
    my $bytes = read_bytes_safe($root, $rel, 'SOT file');
    my $text  = decode_utf8_safe($bytes);
    my $units = split_units($rel, $text);
    my @rows = map {
        {
            id    => $_->{id} // '-',
            kind  => $_->{kind},
            level => $_->{level},
            line  => $_->{line},
            chars => $_->{chars},
            title => $_->{title},
        }
    } @$units;
    return {
        schema_version => 1,
        action         => 'outline',
        path           => $rel,
        chars          => length($text),
        est_tokens     => est_tokens($text),
        units          => \@rows,
    };
}

sub read_clauses {
    my ($root, $ids, %opts) = @_;
    fail("at least one RULE/DEC/INV ID is required") if !ref($ids) || !@$ids;
    my $compact   = $opts{compact}   ? 1 : 0;
    my $no_inv    = $opts{no_inv}    ? 1 : 0;
    my $with_deps = $opts{with_deps} // 0;
    fail("with-deps depth must be 0, 1, or 2") if $with_deps !~ /\A[012]\z/;
    my $max_chars = $opts{max_chars};
    if (defined $max_chars) {
        fail("max-chars must be a positive integer") if $max_chars !~ /\A[1-9][0-9]*\z/;
    } else {
        $max_chars = $with_deps > 0 ? 24000 : 0;
    }

    my $idx = build_index($root);
    my %emitted;
    my %shown_ids;
    my @clauses;
    my $total_chars = 0;
    my @truncated_deps;
    my %truncated_seen;

    my $emit_id = sub {
        my ($id, $is_dep) = @_;
        my $found = $idx->{by_id}{$id} || [];
        fail("expected one active definition of $id; found " . scalar(@$found)) if @$found != 1;
        my $unit = $found->[0];
        my $rel  = $unit->{path};
        my $by_order = $idx->{unit_by_order}{$rel};

        # Ancestor headings (skip top-level H1 unless it carries content beyond heading line)
        my @scopes;
        my %seen;
        my $parent = $unit->{parent};
        while (defined $parent) {
            fail("cyclic clause scope for $id") if $seen{$parent}++;
            my $pu = $by_order->{$parent};
            last if !$pu;
            push @scopes, $pu if $pu->{level} >= 2 || $pu->{text} =~ /\n\s*\S/;
            $parent = $pu->{parent};
        }
        @scopes = reverse @scopes;

        # Same-file global invariants (INV-*) unless disabled
        my @invs = $no_inv ? () : grep { $_->{order} != $unit->{order} } @{ $idx->{file_invs}{$rel} || [] };

        # Descendant sub-clauses (e.g. H3 rules under an H2 unit)
        my @desc;
        for my $u (@{ $idx->{file_units}{$rel} }) {
            my $par = $u->{parent};
            while (defined $par) {
                if ($par == $unit->{order}) {
                    push @desc, $u;
                    last;
                }
                $par = $by_order->{$par} ? $by_order->{$par}{parent} : undef;
            }
        }

        my @sequence = (@invs, @scopes, $unit, @desc);
        my $dedup = $compact || $is_dep;
        if ($is_dep && $max_chars > 0) {
            my $add_chars = 0;
            for my $u (@sequence) {
                my $key = "$rel:$u->{order}";
                next if $dedup && $emitted{$key};
                $add_chars += $u->{chars};
            }
            if ($add_chars > 0 && ($total_chars + $add_chars) > $max_chars) {
                if (!$truncated_seen{$id}++) {
                    push @truncated_deps, {
                        id    => $id,
                        path  => $rel,
                        line  => $unit->{line},
                        chars => $unit->{chars},
                    };
                }
                return 0;
            }
        }
        my @newly_added;
        for my $u (@sequence) {
            my $key = "$rel:$u->{order}";
            next if $dedup && $emitted{$key};
            $emitted{$key} = 1;
            $shown_ids{ $u->{id} } = 1 if defined $u->{id};
            $total_chars += $u->{chars};
            my $item = {
                id    => $u->{id} // '-',
                kind  => $u->{kind},
                path  => $rel,
                line  => $u->{line},
                chars => $u->{chars},
                title => $u->{title},
                text  => $u->{text},
            };
            push @clauses, $item;
            push @newly_added, $item;
        }
        return \@newly_added;
    };

    my @frontier;
    for my $id (@$ids) {
        my $added = $emit_id->($id, 0);
        push @frontier, @$added if ref($added) eq 'ARRAY';
    }

    if ($with_deps > 0) {
        for my $hop (1 .. $with_deps) {
            last if !@frontier;
            my $frontier_text = join("\n", map { $_->{text} } @frontier);
            my $refs = extract_all_references($frontier_text);
            my @next_frontier;
            for my $ref (@$refs) {
                next if $shown_ids{$ref};
                next if $ref =~ /\ADEC-/;
                my $found = $idx->{by_id}{$ref} || [];
                next if @$found != 1;
                my $added = $emit_id->($ref, 1);
                push @next_frontier, @$added if ref($added) eq 'ARRAY';
            }
            @frontier = @next_frontier;
        }
    }

    my $joined = join("\n", map { $_->{text} } @clauses);
    my $all_refs = extract_all_references($joined);
    my (@rule_deps, @dec_deps, @missing_deps);
    for my $ref (@$all_refs) {
        next if $shown_ids{$ref};
        my $found = $idx->{by_id}{$ref} || [];
        if (@$found == 1) {
            my $target = $found->[0];
            my $item = {
                id    => $ref,
                path  => $target->{path},
                line  => $target->{line},
                chars => $target->{chars},
            };
            if ($ref =~ /\ADEC-/) {
                push @dec_deps, $item;
            } else {
                push @rule_deps, $item;
            }
        } else {
            push @missing_deps, $ref;
        }
    }

    return {
        schema_version         => 1,
        action                 => 'read',
        requested_ids          => $ids,
        compact                => $compact ? $JSON->true : $JSON->false,
        with_deps              => int($with_deps),
        clauses                => \@clauses,
        rule_dependencies      => \@rule_deps,
        decision_dependencies  => \@dec_deps,
        truncated_dependencies => \@truncated_deps,
        unresolved_references  => \@missing_deps,
    };
}

sub default_topic_for {
    my ($rel, $text) = @_;
    my $plines = prose_lines($text);
    for my $pair (@$plines) {
        if ($pair->[1] =~ /^#\s+(.+?)\s*$/) {
            my $h1 = $1;
            $h1 =~ s/\s+[—-]\s+.*$//;
            return $h1 if length($h1) > 0 && length($h1) <= 40;
        }
    }
    return basename($rel, '.md');
}

sub render_manifest_entry {
    my ($e) = @_;
    my $fmt_list = sub { '[' . join(', ', map { yaml_quote($_) } @{$_[0]}) . ']' };
    my $out = "  - path: " . yaml_quote($e->{path}) . "\n";
    $out .= "    sha256: " . yaml_quote($e->{sha256}) . "\n";
    $out .= "    rule_ids: " . $fmt_list->($e->{rule_ids}) . "\n";
    $out .= "    decision_ids: " . $fmt_list->($e->{decision_ids}) . "\n" if @{ $e->{decision_ids} };
    $out .= "    invariant_ids: " . $fmt_list->($e->{invariant_ids}) . "\n" if @{ $e->{invariant_ids} };
    $out .= "    kind: " . yaml_quote($e->{kind}) . "\n" if ($e->{kind} // 'prose') eq 'exact_resource';
    $out .= "    topics: " . $fmt_list->($e->{topics}) . "\n";
    return $out;
}

sub render_manifest {
    my ($m) = @_;
    my $fmt_list = sub { '[' . join(', ', map { yaml_quote($_) } @{$_[0]}) . ']' };
    my $out = "schema_version: 1\n";
    $out .= "workflow: " . yaml_quote($m->{workflow} || 'P2T2C Core Workflow') . "\n";
    $out .= "language: " . yaml_quote($m->{language} || 'en-US') . "\n";
    $out .= "truth_root: " . yaml_quote($m->{truth_root} || 'docs/sot') . "\n\n";
    $out .= "truth_documents:\n";
    for my $e (@{ $m->{entries} }) {
        $out .= render_manifest_entry($e);
    }
    $out .= "\n";
    $out .= $m->{adrs_raw} || "adrs: []\n";
    $out .= "\n";
    my $cold = @{ $m->{cold_roots} } ? $m->{cold_roots} : ['docs/reference/archive/', 'docs/sot/_history/'];
    $out .= "cold_roots: " . $fmt_list->($cold) . "\n";
    return $out;
}

sub refresh_manifest {
    my ($root, %opts) = @_;
    my $check = $opts{check} ? 1 : 0;
    my $policy = load_policy($root);
    my $m = parse_manifest($root) or fail("missing docs/sot/manifest.yaml");
    my @active = active_sot_files($root, $policy);
    my %active_set = map { $_ => 1 } @active;

    my (@new_entries, @added, @updated, @removed);
    my %seen;

    for my $old (@{ $m->{entries} }) {
        my $rel = $old->{path};
        if (!$active_set{$rel}) {
            push @removed, $rel;
            next;
        }
        $seen{$rel} = 1;
        my $bytes = read_bytes_safe($root, $rel, 'SOT document');
        my $text  = decode_utf8_safe($bytes);
        my $defs  = extract_definitions($text);
        my $sha   = sha256_hex($bytes);
        my $kind  = is_exact_resource($rel, $old) ? 'exact_resource' : 'prose';
        my $topics = @{ $old->{topics} } ? $old->{topics} : [ default_topic_for($rel, $text) ];
        my $changed = (
            $sha ne ($old->{sha256} // '')
            || join("\0", @{ $defs->{rules} })      ne join("\0", @{ $old->{rule_ids} })
            || join("\0", @{ $defs->{decisions} })  ne join("\0", @{ $old->{decision_ids} })
            || join("\0", @{ $defs->{invariants} }) ne join("\0", @{ $old->{invariant_ids} })
            || $kind ne ($old->{kind} // 'prose')
        );
        push @updated, $rel if $changed;
        push @new_entries, {
            path          => $rel,
            sha256        => $sha,
            rule_ids      => $defs->{rules},
            decision_ids  => $defs->{decisions},
            invariant_ids => $defs->{invariants},
            kind          => $kind,
            topics        => $topics,
        };
    }

    for my $rel (@active) {
        next if $seen{$rel};
        my $bytes = read_bytes_safe($root, $rel, 'SOT document');
        my $text  = decode_utf8_safe($bytes);
        my $defs  = extract_definitions($text);
        my $kind  = is_exact_resource($rel, undef) ? 'exact_resource' : 'prose';
        push @added, $rel;
        push @new_entries, {
            path          => $rel,
            sha256        => sha256_hex($bytes),
            rule_ids      => $defs->{rules},
            decision_ids  => $defs->{decisions},
            invariant_ids => $defs->{invariants},
            kind          => $kind,
            topics        => [ default_topic_for($rel, $text) ],
        };
    }

    $m->{entries} = \@new_entries;
    my $rendered = render_manifest($m);
    my $rendered_bytes = encode('UTF-8', $rendered);
    my $stale = (@added || @updated || @removed) ? 1 : 0;

    if (!$check && $stale) {
        write_bytes_atomic($root, 'docs/sot/manifest.yaml', $rendered_bytes, 'SOT manifest');
    }

    return {
        schema_version => 1,
        action         => 'refresh-manifest',
        check          => $check ? $JSON->true : $JSON->false,
        state          => ($check && $stale) ? 'stale' : ($stale ? 'updated' : 'current'),
        added          => \@added,
        updated        => \@updated,
        removed        => \@removed,
    };
}

sub sync_governance_manifest {
    my ($root) = @_;
    my $rel = 'docs/sot/manifest.yaml';
    my $gov = 'docs/sot/governance/P2T2C_GOVERNANCE.md';
    return 0 if !-f "$root/$rel" || !-f "$root/$gov";
    my $raw_bytes = read_bytes_safe($root, $rel, 'SOT manifest');
    my $text = decode_utf8_safe($raw_bytes);
    return 0 if $text !~ /^schema_version:\s*1\s*$/m;

    my $gov_bytes = read_bytes_safe($root, $gov, 'governance Truth');
    my $gov_text  = decode_utf8_safe($gov_bytes);
    my $defs = extract_definitions($gov_text);
    my $sha  = sha256_hex($gov_bytes);
    my $fmt_list = sub { '[' . join(', ', map { yaml_quote($_) } @{$_[0]}) . ']' };

    my $updated = $text;
    my $found = ($updated =~ s{(^  - path:\s*"\Q$gov\E"\s*\n)(.*?)(?=^  - path:|^adrs:|^cold_roots:|\z)}{
        my ($head, $block) = ($1, $2);
        $block =~ s/^    sha256:\s*"[0-9a-f]{64}"$/    sha256: "$sha"/m;
        $block =~ s/^    rule_ids:\s*\[[^\n]*\]\n//m;
        $block =~ s/^    decision_ids:\s*\[[^\n]*\]\n//m;
        $block =~ s/^    invariant_ids:\s*\[[^\n]*\]\n//m;
        my $ids = "    rule_ids: " . $fmt_list->($defs->{rules}) . "\n";
        $ids .= "    decision_ids: " . $fmt_list->($defs->{decisions}) . "\n" if @{ $defs->{decisions} };
        $ids .= "    invariant_ids: " . $fmt_list->($defs->{invariants}) . "\n" if @{ $defs->{invariants} };
        if ($block =~ /^    topics:/m) {
            $block =~ s/(?=^    topics:)/$ids/m;
        } else {
            $block .= $ids;
        }
        $head . $block;
    }mse);
    return 0 if !$found;

    # Migrate old governance history path in cold_roots to docs/sot/_history/ when new layout exists
    if (-f "$root/docs/sot/_history/governance/P2T2C_GOVERNANCE_HISTORY.md") {
        $updated =~ s{"docs/sot/governance/P2T2C_GOVERNANCE_HISTORY\.md"}{"docs/sot/_history/"}g;
    }
    my $out_bytes = encode('UTF-8', $updated);
    if ($out_bytes ne $raw_bytes) {
        write_bytes_atomic($root, $rel, $out_bytes, 'SOT manifest');
        return 1;
    }
    return 0;
}

sub render_index {
    my ($root, $policy) = @_;
    $policy //= load_policy($root);
    my $idx = build_index($root, $policy);
    my $m = $idx->{manifest};
    my $lang = ($m && ($m->{language} // '') eq 'zh-CN') ? 'zh-CN' : 'en-US';

    my (%by_domain, @exact);
    my ($total_chars, $total_r, $total_d, $total_i) = (0, 0, 0, 0);
    for my $rel (@{ $idx->{files} }) {
        my $mentry = $m ? $m->{by_path}{$rel} : undef;
        my $text   = $idx->{file_text}{$rel};
        my $defs   = extract_definitions($text);
        my $rc = scalar(@{ $defs->{rules} });
        my $dc = scalar(@{ $defs->{decisions} });
        my $ic = scalar(@{ $defs->{invariants} });
        $total_r += $rc;
        $total_d += $dc;
        $total_i += $ic;
        my $sub = $rel;
        $sub =~ s{\Adocs/sot/}{};
        my $dom = ($sub =~ m{\A([^/]+)/}) ? $1 : '_root';
        if (is_exact_resource($rel, $mentry)) {
            push @exact, sprintf('`%s` (%.0fK)', $sub, length($text) / 1000);
            next;
        }
        $total_chars += length($text);
        my $topics = ($mentry && $mentry->{topics}) ? $mentry->{topics} : [];
        my $stem = basename($rel, '.md');
        my @clean = grep { $_ ne $stem } @$topics;
        @clean = @clean[0 .. 2] if @clean > 3;
        my $tsep = ($lang eq 'zh-CN') ? '、' : ', ';
        my $tstr = @clean ? join($tsep, @clean) : '-';
        my $counts = $ic ? "${rc}R/${dc}D/${ic}I" : "${rc}R/${dc}D";
        push @{ $by_domain{$dom} }, sprintf('- `%s` (%.1fK %s): %s', basename($rel), length($text) / 1000, $counts, $tstr);
    }

    my @lines = (
        '# DERIVED / DO NOT EDIT BUSINESS RULES HERE',
        '',
    );
    my $summary_counts = $total_i ? "${total_r}R/${total_d}D/${total_i}I" : "${total_r}R/${total_d}D";
    if ($lang eq 'zh-CN') {
        push @lines, sprintf('# SOT 轻量索引（正文 %d 字 · %s）', $total_chars, $summary_counts);
        push @lines, '';
        push @lines, '仅作定位，不替代原文；按需用 `.p2t2c/bin/p2t2c sot` 的 `search <词>` / `outline <文件>` / `read ID1 ID2 --compact`。';
    } else {
        push @lines, sprintf('# SOT Compact Index (%d prose chars · %s)', $total_chars, $summary_counts);
        push @lines, '';
        push @lines, 'Locator only, never replaces canonical rules. Use `.p2t2c/bin/p2t2c sot` with `search <terms>`, `outline <file>`, or `read ID1 ID2 --compact`.';
    }
    push @lines, '';

    for my $dom (sort keys %by_domain) {
        my $dir = ($dom eq '_root') ? 'docs/sot/' : "docs/sot/$dom/";
        push @lines, "## `$dir`";
        push @lines, @{ $by_domain{$dom} };
        push @lines, '';
    }

    if (@exact) {
        push @lines, ($lang eq 'zh-CN')
            ? '## 精确与机器资源（按需读取，默认不手读）'
            : '## Exact and Machine Resources (Read on Demand Only)';
        push @lines, join(' · ', sort @exact);
        push @lines, '';
    }

    push @lines, ($lang eq 'zh-CN')
        ? '> 冷历史位于 `docs/sot/_history/`（兼容旧 `*_HISTORY.md`），默认不读。'
        : '> Cold history lives in `docs/sot/_history/` (and legacy `*_HISTORY.md`); do not load by default.';
    push @lines, '';
    return join("\n", @lines);
}

sub build_or_check_index {
    my ($root, %opts) = @_;
    my $policy = load_policy($root);
    my $out_rel = $opts{out};
    if (!defined($out_rel) || $out_rel eq '') {
        $out_rel = (($policy->{derived_index_path} // 'none') ne 'none')
            ? $policy->{derived_index_path}
            : 'docs/sot/INDEX.md';
    }
    $out_rel =~ s{\A\./}{};
    my $check = $opts{check} ? 1 : 0;
    my $rendered = render_index($root, $policy);
    my $bytes = encode('UTF-8', $rendered);
    my $exists = -f "$root/$out_rel";
    my $current = $exists ? read_bytes_safe($root, $out_rel, 'derived SOT index') : '';
    my $stale = (!$exists || $current ne $bytes) ? 1 : 0;

    if (!$check && $stale) {
        write_bytes_atomic($root, $out_rel, $bytes, 'derived SOT index');
    }
    return {
        schema_version => 1,
        action         => 'index',
        path           => $out_rel,
        check          => $check ? $JSON->true : $JSON->false,
        state          => ($check && $stale) ? 'stale' : ($stale ? 'generated' : 'current'),
        chars          => length($rendered),
        est_tokens     => est_tokens($rendered),
    };
}

sub check_core_integrity {
    my ($root, $idx) = @_;
    $idx //= build_index($root);
    my (@errors, @warnings);

    # Duplicate active IDs
    for my $id (sort keys %{ $idx->{by_id} }) {
        my $hits = $idx->{by_id}{$id};
        if (@$hits > 1) {
            my $locs = join(', ', map { "$_->{path}:$_->{line}" } @$hits);
            push @errors, "duplicate active SOT ID $id ($locs)";
        }
    }

    # Active dangling RULE/DEC references and active Status: Superseded
    for my $rel (@{ $idx->{files} }) {
        my $text = $idx->{file_text}{$rel};
        my $plines = prose_lines($text);
        for my $pair (@$plines) {
            my ($lineno, $line) = @$pair;
            if ($line =~ /^Status:\s*Superseded(?:\s|$)/i) {
                push @errors, "active SOT contains Superseded status at $rel:$lineno";
            }
        }
        my $refs = extract_active_references($text);
        for my $ref (@$refs) {
            if (!exists $idx->{by_id}{$ref}) {
                push @errors, "dangling active SOT reference $ref in $rel";
            }
        }
    }

    return (\@errors, \@warnings);
}

sub lint_sot {
    my ($root, %opts) = @_;
    my $policy = load_policy($root, $opts{profile});
    my $idx = build_index($root, $policy);
    my ($core_errors, $core_warnings) = check_core_integrity($root, $idx);
    my @errors   = @$core_errors;
    my @warnings = @$core_warnings;

    # Manifest sync check (core error)
    if ($idx->{manifest}) {
        my $ref_res = refresh_manifest($root, check => 1);
        if ($ref_res->{state} eq 'stale') {
            my @parts;
            push @parts, 'added=' . scalar(@{ $ref_res->{added} }) if @{ $ref_res->{added} };
            push @parts, 'updated=' . scalar(@{ $ref_res->{updated} }) if @{ $ref_res->{updated} };
            push @parts, 'removed=' . scalar(@{ $ref_res->{removed} }) if @{ $ref_res->{removed} };
            my $detail = @parts ? ' (' . join(', ', @parts) . ')' : '';
            push @errors, "docs/sot/manifest.yaml is stale$detail; run p2t2c sot refresh-manifest";
        }
    } else {
        push @errors, 'missing docs/sot/manifest.yaml';
    }

    my $mode = $policy->{mode};
    my $emit_policy = sub {
        my ($msg) = @_;
        return if $mode eq 'off';
        if ($mode eq 'strict') { push @errors, $msg }
        else { push @warnings, $msg }
    };

    if ($mode ne 'off') {
        my %exempt = map { $_ => 1 } (
            'docs/sot/governance/P2T2C_GOVERNANCE.md',
            @{ $policy->{budget_exempt_paths} || [] },
        );
        my $budget = $policy->{active_prose_char_budget} // 0;
        my @noise_res;
        for my $pat (@{ $policy->{forbid_temp_noise_patterns} || [] }) {
            my $re = eval { qr/$pat/ };
            fail("invalid regex in sot_policy.forbid_temp_noise_patterns: $pat") if $@;
            push @noise_res, [$pat, $re];
        }
        my @forbidden_terms = @{ $policy->{custom_forbidden_terms} || [] };
        my $m = $idx->{manifest};

        for my $rel (@{ $idx->{files} }) {
            my $mentry = $m ? $m->{by_path}{$rel} : undef;
            my $exact  = is_exact_resource($rel, $mentry);
            my $text   = $idx->{file_text}{$rel};
            my $plines = prose_lines($text);

            if (!$exact && $budget > 0 && !$exempt{$rel}) {
                my $len = length($text);
                if ($len > $budget) {
                    $emit_policy->("active prose file exceeds budget ($len > $budget chars): $rel");
                }
            }

            if (!$exact) {
                for my $pair (@$plines) {
                    my ($lineno, $line) = @$pair;
                    if ($policy->{forbid_partially_superseded} && $line =~ /^Status:\s*Partially\s+superseded(?:\s|$)/i) {
                        $emit_policy->("active SOT contains Partially superseded status at $rel:$lineno");
                    }
                    if ($policy->{forbid_stacked_amendments}) {
                        if ($line =~ /^<!--\s*Amendment\b/ || $line =~ /^Amendment[:：\s]/ || $line =~ /^>\s*[0-9]+后继/) {
                            $emit_policy->("active SOT contains stacked amendment banner at $rel:$lineno");
                        }
                    }
                    for my $nr (@noise_res) {
                        if ($line =~ $nr->[1]) {
                            $emit_policy->("active SOT matches temporary noise pattern ($nr->[0]) at $rel:$lineno");
                        }
                    }
                    for my $term (@forbidden_terms) {
                        next if !defined($term) || $term eq '';
                        if (index($line, $term) >= 0) {
                            $emit_policy->("active SOT contains forbidden term '$term' at $rel:$lineno");
                        }
                    }
                }
            }
        }

        if (($policy->{derived_index_path} // 'none') ne 'none') {
            my $ires = build_or_check_index($root, out => $policy->{derived_index_path}, check => 1);
            if ($ires->{state} eq 'stale') {
                $emit_policy->("derived SOT index is stale: $policy->{derived_index_path}; run p2t2c sot index");
            }
        }
    }

    return {
        schema_version => 1,
        action         => 'lint',
        profile        => $mode,
        state          => @errors ? 'failed' : (@warnings ? 'warnings' : 'passed'),
        errors         => \@errors,
        warnings       => \@warnings,
    };
}

sub sync_sot {
    my ($root, %opts) = @_;
    my $check = $opts{check} ? 1 : 0;
    my $policy = load_policy($root);
    my $m_res = refresh_manifest($root, check => $check);

    my $should_index = $opts{index}
        || (defined($opts{out}) && $opts{out} ne '')
        || (($policy->{derived_index_path} // 'none') ne 'none');
    my $idx_res;
    if ($should_index) {
        $idx_res = build_or_check_index($root, out => $opts{out}, check => $check);
    }

    my ($core_errors, $core_warnings) = check_core_integrity($root);
    my $is_stale = ($m_res->{state} eq 'stale') || ($idx_res && $idx_res->{state} eq 'stale');
    my $changed  = ($m_res->{state} eq 'updated') || ($idx_res && $idx_res->{state} eq 'generated');
    my $state;
    if (@$core_errors) {
        $state = 'failed';
    } elsif ($check && $is_stale) {
        $state = 'stale';
    } elsif (!$check && $changed) {
        $state = 'synced';
    } else {
        $state = 'current';
    }

    return {
        schema_version => 1,
        action         => 'sync',
        check          => $check ? $JSON->true : $JSON->false,
        state          => $state,
        manifest       => $m_res,
        index          => $idx_res,
        errors         => $core_errors,
        warnings       => $core_warnings,
    };
}

1;
