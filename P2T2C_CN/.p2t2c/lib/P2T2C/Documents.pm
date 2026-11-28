package P2T2C::Documents;
use strict;
use warnings;

use Digest::SHA qw(sha256_hex);
use Errno qw(EEXIST);
use Fcntl qw(:mode :flock O_RDONLY O_WRONLY O_RDWR O_CREAT O_EXCL O_NOFOLLOW);
use File::Basename qw(dirname basename);
use File::Find ();
use JSON::PP ();
use POSIX ();

my $JSON = JSON::PP->new->canonical(1)->utf8(1);
my $DIGEST = qr/\A[0-9a-f]{64}\z/;
my $TX_ROOT = '.p2t2c/documents';
my $MIGRATE_ROOT = '.p2t2c/docs-migrate';
our $READ_OVERLAY;
my ($MUTATION_MUTEX, $MUTATION_PARENT);

sub fail { die "ERROR: documents: $_[0]\n" }
sub tx_fail { die "ERROR: document transaction: $_[0]\n" }
sub json { return $JSON }

# ---------------------------------------------------------------------------
# Safe filesystem primitives (self-contained; zero dependency on legacy-compat)
# ---------------------------------------------------------------------------

sub fs_safe_rel {
    my ($path, $label) = @_;
    $label //= 'path';
    fail("unsafe $label") if !defined($path) || $path eq '' || length($path) > 768
        || $path =~ m{\A/|(?:\A|/)\.\.?(?:/|\z)|//|[\x00-\x1f\x7f]};
    return 1;
}

sub fs_check_root {
    my @st = lstat q(.);
    fail('unsafe project root') if !@st || S_ISLNK($st[2]) || !S_ISDIR($st[2]) || $st[4] != $< || ($st[2] & 0022);
    return 1;
}

sub fs_in_directory {
    my ($path, $create, $label, $code) = @_;
    $label //= 'directory';
    fs_safe_rel($path, $label) if $path ne '.' && $path ne '';
    opendir(my $root, q(.)) or fail('cannot hold project root');
    my @root = stat $root;
    fail('unsafe project root') if !@root || !S_ISDIR($root[2]) || $root[4] != $< || ($root[2] & 0022);
    my ($result, $error);
    my $ok = eval {
        chdir $root or fail('cannot enter held project root');
        my $current = '';
        for my $part ($path eq '.' || $path eq '' ? () : split(m{/}, $path)) {
            $current = length($current) ? "$current/$part" : $part;
            my @visible = lstat $part;
            if (!@visible && $create) {
                my $mode = $current =~ m{\A\.p2t2c(?:/|\z)} ? 0700 : 0755;
                mkdir $part, $mode or fail("cannot create directory $current");
                @visible = lstat $part;
            }
            fail("unsafe $label component: $current")
                if !@visible || S_ISLNK($visible[2]) || !S_ISDIR($visible[2]) || $visible[4] != $< || ($visible[2] & 0022);
            opendir(my $next, $part) or fail("cannot hold $label component: $current");
            my @held = stat $next;
            fail("$label component changed: $current") if !@held || $held[0] != $visible[0] || $held[1] != $visible[1];
            chdir $next or fail("cannot enter $label component: $current");
            my @dot = stat q(.);
            fail("$label component changed after entry: $current") if !@dot || $dot[0] != $held[0] || $dot[1] != $held[1];
            closedir $next;
        }
        $result = $code->();
        1;
    };
    $error = $@ if !$ok;
    my $restored = chdir $root;
    my $close_ok = closedir $root;
    $error .= "ERROR: documents: cannot restore held project root\n" if !$restored;
    $error .= "ERROR: documents: cannot close held project root\n" if !$close_ok;
    die $error if !$ok || !$restored || !$close_ok;
    return $result;
}

sub fs_check_dir { my ($path, $label) = @_; return fs_in_directory($path, 0, $label, sub { 1 }); }
sub fs_ensure_dir { return fs_in_directory($_[0], 1, 'directory', sub { 1 }); }

sub fs_check_existing_parent_prefix {
    my ($path) = @_;
    fs_safe_rel($path, 'target');
    fs_check_root();
    my $parent = dirname($path);
    return 1 if $parent eq '.';
    my $current = '';
    for my $part (split m{/}, $parent) {
        $current = length($current) ? "$current/$part" : $part;
        my @st = lstat $current;
        return 1 if !@st;
        fail("unsafe target parent component: $current")
            if S_ISLNK($st[2]) || !S_ISDIR($st[2]) || $st[4] != $< || ($st[2] & 0022);
    }
    return 1;
}

sub fs_read_leaf {
    my ($leaf, $allow_links, $label) = @_;
    my @visible = lstat $leaf;
    fail("missing $label: $leaf") if !@visible;
    fail("unsafe $label: $leaf")
        if S_ISLNK($visible[2]) || !S_ISREG($visible[2]) || $visible[4] != $< || ($visible[2] & 0022) || (!$allow_links && $visible[3] != 1);
    sysopen(my $fh, $leaf, O_RDONLY | O_NOFOLLOW) or fail("cannot read $label: $leaf");
    my @held = stat $fh;
    fail("$label changed while opening: $leaf")
        if !@held || $held[0] != $visible[0] || $held[1] != $visible[1] || !S_ISREG($held[2]) || $held[4] != $< || ($held[2] & 0022) || (!$allow_links && $held[3] != 1);
    binmode $fh;
    local $/;
    my $raw = <$fh> // '';
    close $fh or fail("cannot close $label: $leaf");
    my @after = lstat $leaf;
    fail("$label changed while reading: $leaf") if !@after || $after[0] != $held[0] || $after[1] != $held[1];
    return $raw;
}

sub fs_read_raw {
    my ($path, $allow_links, $label) = @_;
    $label //= 'file';
    fs_safe_rel($path, $label);
    return fs_in_directory(dirname($path), 0, "$label parent", sub {
        return fs_read_leaf(basename($path), $allow_links, $label);
    });
}

sub fs_write_leaf_new {
    my ($leaf, $raw, $mode, $label) = @_;
    fail("$label exists: $leaf") if -e $leaf || -l $leaf;
    sysopen(my $fh, $leaf, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0600) or fail("cannot create $label: $leaf");
    binmode $fh;
    my $ok = eval {
        print {$fh} $raw or fail("cannot write $label: $leaf");
        close $fh or fail("cannot close $label: $leaf");
        chmod $mode, $leaf or fail("cannot chmod $label: $leaf");
        1;
    };
    my $error = $@;
    close $fh if !$ok;
    unlink $leaf if !$ok && -f $leaf && !-l $leaf;
    die $error if !$ok;
    return 1;
}

sub fs_write_new {
    my ($path, $raw, $mode) = @_;
    fs_safe_rel($path, 'write target');
    fs_ensure_dir(dirname($path));
    return fs_in_directory(dirname($path), 0, 'write parent', sub {
        return fs_write_leaf_new(basename($path), $raw, $mode, $path);
    });
}

sub fs_write_atomic {
    my ($path, $raw, $mode) = @_;
    $mode //= 0600;
    fs_safe_rel($path, 'write target');
    fs_ensure_dir(dirname($path));
    return fs_in_directory(dirname($path), 0, 'write parent', sub {
        my $leaf = basename($path);
        if (-e $leaf || -l $leaf) {
            my @st = lstat $leaf;
            fail("unsafe write target: $path")
                if !@st || S_ISLNK($st[2]) || !S_ISREG($st[2]) || $st[4] != $< || $st[3] != 1 || ($st[2] & 0022);
        }
        my $tmp = ".p2t2c-doc-write-$$-" . int(rand(1_000_000));
        sysopen(my $fh, $tmp, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0600) or fail("cannot create write temporary for $path");
        binmode $fh;
        my $ok = eval {
            print {$fh} $raw or fail("cannot write temporary for $path");
            close $fh or fail("cannot close temporary for $path");
            chmod $mode, $tmp or fail("cannot chmod temporary for $path");
            rename $tmp, $leaf or fail("cannot install $path");
            1;
        };
        my $error = $@;
        close $fh if !$ok;
        unlink $tmp if !$ok && -f $tmp && !-l $tmp;
        die $error if !$ok;
        return 1;
    });
}

sub fs_walk_files {
    my ($root) = @_;
    return () if !-e $root && !-l $root;
    fs_check_dir($root, 'scan root');
    my @files;
    File::Find::find({
        no_chdir => 1,
        wanted   => sub {
            my $path = $File::Find::name;
            $path =~ s{\A\./}{};
            my @st = lstat $File::Find::name;
            fail("unsafe scanned path: $path") if !@st || S_ISLNK($st[2]);
            if (S_ISDIR($st[2])) {
                fail("unsafe scanned directory: $path") if $st[4] != $< || ($st[2] & 0022);
                return;
            }
            fail("unsafe scanned leaf: $path") if !S_ISREG($st[2]) || $st[4] != $< || $st[3] != 1 || ($st[2] & 0022);
            push @files, $path;
        },
    }, $root);
    return sort @files;
}

# ---------------------------------------------------------------------------
# Path checks, project lock, and runtime/rollback guards
# ---------------------------------------------------------------------------

sub safe_rel {
    my ($path, $allow_missing, $label) = @_;
    $label //= 'path';
    fail("$label path is unsafe") if !defined($path) || $path eq '' || length($path) > 512
        || $path =~ m{\A/|(?:\A|/)\.\.(?:/|\z)|//|[\x00-\x1f\x7f]};
    my $current = '';
    my @parts = split m{/}, $path;
    for my $i (0 .. $#parts) {
        $current = length($current) ? "$current/$parts[$i]" : $parts[$i];
        my @st = lstat $current;
        if (!@st) {
            fail("$label has a missing parent: $current") if $i < $#parts || !$allow_missing;
            next;
        }
        fail("$label traverses a symlink: $current") if S_ISLNK($st[2]);
        fail("$label parent is not a directory: $current") if $i < $#parts && !S_ISDIR($st[2]);
        fail("$label leaf is not a regular file: $current") if $i == $#parts && !S_ISREG($st[2]);
    }
    return 1;
}

sub read_safe {
    my ($path, $label) = @_;
    $label //= 'file';
    return $READ_OVERLAY->{$path} if ref($READ_OVERLAY) eq 'HASH' && exists $READ_OVERLAY->{$path};
    safe_rel($path, 0, $label);
    sysopen(my $fh, $path, O_RDONLY | O_NOFOLLOW) or fail("cannot open $label: $path");
    my @st = stat $fh;
    fail("$label has unsafe identity: $path") if !S_ISREG($st[2]) || $st[3] != 1 || $st[4] != $< || ($st[2] & 0022);
    binmode $fh;
    local $/;
    my $raw = <$fh> // '';
    close $fh or fail("cannot close $label: $path");
    my @visible = lstat $path;
    fail("$label changed while reading: $path") if !@visible || S_ISLNK($visible[2]) || $visible[0] != $st[0] || $visible[1] != $st[1];
    return $raw;
}

sub safe_dir {
    my ($path, $label) = @_;
    $label //= 'directory';
    fail("$label path is unsafe") if !defined($path) || $path eq '' || $path =~ m{\A/|(?:\A|/)\.\.(?:/|\z)|//|[\x00-\x1f\x7f]};
    my $current = '';
    for my $part (split m{/}, $path) {
        $current = length($current) ? "$current/$part" : $part;
        my @st = lstat $current;
        fail("$label is missing or unsafe: $current")
            if !@st || S_ISLNK($st[2]) || !S_ISDIR($st[2]) || $st[4] != $< || ($st[2] & 0022);
    }
    return 1;
}

sub acquire_lock {
    my ($mutex, $parent);
    fs_in_directory('.p2t2c', 0, 'document lock parent', sub {
        opendir($parent, q(.)) or fail('cannot hold document lock parent');
        mkdir 'upgrade', 0700 or fail('cannot create document mutex directory') if !-e 'upgrade' && !-l 'upgrade';
        fs_in_directory('upgrade', 0, 'document mutex parent', sub {
            sysopen($mutex, '.documents-mutex', O_RDWR | O_CREAT | O_NOFOLLOW, 0600) or fail('cannot open document mutex');
            my @held = stat $mutex;
            my @visible = lstat '.documents-mutex';
            fail('unsafe document mutex')
                if !@held || !@visible || !S_ISREG($held[2]) || $held[3] != 1 || $held[4] != $<
                || ($held[2] & 07777) != 0600 || S_ISLNK($visible[2]) || $visible[0] != $held[0] || $visible[1] != $held[1];
            flock($mutex, LOCK_EX | LOCK_NB) or fail('another document mutation owns the project');
            return 1;
        });
        # Keep the PID-directory protocol alongside the kernel mutex for older runtimes and rollback.
        my $lock = '.documents-lock';
        my $owner = "$lock/owner";
        if (-d $lock && !-l $lock) {
            my $pid = eval { my $r = read_safe($owner, 'document lock'); $r =~ s/\s+\z//; $r };
            fail('incomplete legacy document lock requires inspection') if !defined($pid) || $pid !~ /\A[1-9][0-9]*\z/;
            fail('another document mutation owns the project') if kill(0, $pid);
            unlink $owner or fail('cannot remove stale document lock owner');
            rmdir $lock or fail('stale document lock cannot be recovered');
        }
        mkdir $lock, 0700 or fail('another document mutation owns the project');
        sysopen(my $fh, $owner, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0600) or fail('cannot record document lock owner');
        print {$fh} "$$\n";
        close $fh or fail('cannot close document lock owner');
        return 1;
    });
    my @held = stat $parent;
    my @visible = lstat '.p2t2c';
    fail('document lock parent changed') if !@visible || S_ISLNK($visible[2]) || $held[0] != $visible[0] || $held[1] != $visible[1];
    $MUTATION_MUTEX = $mutex;
    $MUTATION_PARENT = $parent;
    return '.p2t2c/.documents-lock';
}

sub release_lock {
    my $lock = $_[0] // '.p2t2c/.documents-lock';
    fail('invalid document lock ownership') if $lock ne '.p2t2c/.documents-lock' || !defined($MUTATION_PARENT) || !defined($MUTATION_MUTEX);
    opendir(my $root, q(.)) or fail('cannot hold release root');
    my $error;
    my $ok = eval {
        chdir $MUTATION_PARENT or fail('cannot enter held lock parent');
        my $owner = read_safe('.documents-lock/owner', 'document lock owner');
        $owner =~ s/\s+\z//;
        fail('document lock owner changed') if $owner ne "$$";
        unlink '.documents-lock/owner' or fail('cannot remove document lock owner');
        rmdir '.documents-lock' or fail('cannot release document lock');
        1;
    };
    $error = $@ if !$ok;
    my $restored = chdir $root;
    closedir $root;
    closedir $MUTATION_PARENT;
    undef $MUTATION_PARENT;
    flock($MUTATION_MUTEX, LOCK_UN) or fail('cannot unlock document mutex');
    close $MUTATION_MUTEX;
    undef $MUTATION_MUTEX;
    die $error if !$ok;
    fail('cannot restore release root') if !$restored;
    return 1;
}

sub assert_no_pending_migration {
    return 1 if !-e $MIGRATE_ROOT && !-l $MIGRATE_ROOT;
    safe_dir($MIGRATE_ROOT, 'document migration state');
    opendir my $dh, $MIGRATE_ROOT or fail('cannot list document migration state');
    my @ops = sort grep { $_ ne '.' && $_ ne '..' } readdir $dh;
    closedir $dh;
    for my $op (@ops) {
        fail('document migration operation id is unsafe') if $op !~ /\A[A-Za-z0-9._-]+\z/;
        my $dir = "$MIGRATE_ROOT/$op";
        safe_dir($dir, 'document migration operation');
        my $report = "$dir/report.json";
        fail("document migration operation lacks a report: $dir") if !-f $report || -l $report;
        my $obj = eval { $JSON->decode(read_safe($report, 'document migration report')) };
        fail("document migration report is invalid: $report")
            if $@ || ref($obj) ne 'HASH' || ($obj->{action} // '') ne 'docs-migrate' || ($obj->{operation_id} // '') ne $op
            || ($obj->{status} // '') !~ /\A(?:applying|applied|rolling_back|rolled_back)\z/;
        fail("unfinished document migration blocks this mutation: $report") if $obj->{status} =~ /\A(?:applying|rolling_back)\z/;
    }
    return 1;
}

sub template_rollback_ready {
    my ($supports_core, $lock_held) = @_;
    if ($lock_held) {
        my $owner = read_safe('.p2t2c/.documents-lock/owner', 'runtime lock');
        $owner =~ s/\s+\z//;
        fail('invalid inherited runtime lock')
            if $owner ne ($ENV{P2T2C_RUNTIME_LOCK_OWNER} // '') || $owner !~ /\A[1-9][0-9]*\z/ || !kill(0, $owner);
    }
    my $lock = $lock_held ? undef : acquire_lock();
    my $error;
    my $ok = eval {
        assert_no_pending_migration();
        if (!$supports_core) {
            if (-d $MIGRATE_ROOT) {
                opendir my $dh, $MIGRATE_ROOT or fail('cannot list document migration state');
                my @ops = sort grep { $_ ne '.' && $_ ne '..' } readdir $dh;
                closedir $dh;
                for my $op (@ops) {
                    my $path = "$MIGRATE_ROOT/$op/report.json";
                    my $report = eval { $JSON->decode(read_safe($path, 'document migration report')) };
                    fail("invalid migration report: $path") if $@ || ref($report) ne 'HASH';
                    fail("document layout must be rolled back first: $path") if ($report->{status} // '') ne 'rolled_back';
                    for my $move (@{ $report->{moves} || [] }) {
                        fail("document layout target still exists: $move->{target}") if -e $move->{target} || -l $move->{target};
                        fail("document layout source is not restored: $move->{source}") if !-f $move->{source} || -l $move->{source};
                    }
                }
            }
            if (-d 'docs/proposals') {
                fail('core proposal instances block template rollback')
                    if grep { m{\Adocs/proposals/SP-[^/]+\.md\z} } fs_walk_files('docs/proposals');
            }
            if (-d 'docs/specs') {
                fail('core specs instances block template rollback')
                    if grep { m{\Adocs/specs/[^/]+/(?:design|tasks)\.md\z} } fs_walk_files('docs/specs');
            }
            for my $root (qw(docs/reference/archive/proposals docs/reference/archive/specs docs/reference/archive/adr docs/reference/archive/change_packs docs/reference/archive/closure)) {
                next if !-d $root;
                my @files = fs_walk_files($root);
                fail("migrated document layout blocks template rollback: $root") if @files;
            }
        }
        1;
    };
    $error = $@ if !$ok;
    my $released = eval { release_lock($lock) if defined $lock; 1 };
    $error .= $@ if !$released;
    die $error if !$ok || !$released;
    return 1;
}

# ---------------------------------------------------------------------------
# Frontmatter and Core v1 / Compact v2 document validation
# ---------------------------------------------------------------------------

sub yaml_scalar {
    my ($raw) = @_;
    $raw //= '';
    $raw =~ s/^\s+|\s+$//g;
    if ($raw =~ /\A"/) {
        my $v = eval { JSON::PP->new->allow_nonref(1)->decode($raw) };
        fail('invalid quoted scalar') if $@ || ref($v);
        return $v;
    }
    if ($raw =~ /\A'(.*)'\z/s) {
        my $v = $1;
        $v =~ s/''/'/g;
        return $v;
    }
    return $raw;
}

sub frontmatter {
    my ($path, $original) = @_;
    $original = read_safe($path, 'document') if !defined $original;
    my $raw = $original;
    $raw =~ s/\r\n/\n/g;
    my ($head, $body) = $raw =~ /\A---\n(.*?)\n---\n?(.*)\z/s;
    fail("$path has malformed frontmatter") if !defined $head;
    my (%fm, %rawfm, %seen);
    for my $line (split /\n/, $head, -1) {
        next if $line =~ /^\s*(?:#.*)?$/;
        my ($key, $value) = $line =~ /^([A-Za-z0-9_]+):[ \t]*(.*?)\s*$/;
        fail("$path frontmatter must use scalar fields") if !defined $key;
        fail("$path repeats frontmatter field: $key") if $seen{$key}++;
        $rawfm{$key} = $value;
        $fm{$key} = yaml_scalar($value);
    }
    return (\%fm, \%rawfm, $body, $original);
}

sub exact_fields {
    my ($path, $fm, $required, $optional) = @_;
    my %allowed = map { $_ => 1 } (@$required, @$optional);
    fail("$path missing frontmatter field: $_") for grep { !exists $fm->{$_} } @$required;
    fail("$path has unsupported frontmatter field: $_") for grep { !$allowed{$_} } keys %$fm;
}

sub section {
    my ($path, $body, @names) = @_;
    my $re = join '|', map { quotemeta($_) } @names;
    my @matches = $body =~ /^##\s+(?:$re)\s*\n(.*?)(?=^##\s+|\z)/gms;
    fail("$path must contain exactly one section: $names[0]") if @matches != 1;
    my $text = $matches[0];
    $text =~ s/^\s+|\s+$//g;
    fail("$path section is empty: $names[0]") if $text eq '';
    return $text;
}

sub optional_section {
    my ($path, $body, @names) = @_;
    my $re = join '|', map { quotemeta($_) } @names;
    my @matches = $body =~ /^##\s+(?:$re)\s*\n(.*?)(?=^##\s+|\z)/gms;
    return undef if @matches == 0;
    fail("$path must contain at most one section: $names[0]") if @matches > 1;
    my $text = $matches[0];
    $text =~ s/^\s+|\s+$//g;
    fail("$path section is empty: $names[0]") if $text eq '';
    return $text;
}

sub inline_string_list {
    my ($path, $field, $raw) = @_;
    $raw //= '';
    $raw =~ s/^\s+|\s+$//g;
    fail("$path $field must be an inline YAML array") if $raw !~ /\A\[(.*)\]\z/s;
    my $inner = $1;
    $inner =~ s/^\s+|\s+$//g;
    fail("$path $field cannot be empty") if $inner eq '';
    my @items;
    my $rest = $inner;
    while ($rest ne '') {
        if ($rest =~ /\A"((?:\\.|[^"\\])*)"\s*(?:,\s*|\z)/) {
            my $v = eval { JSON::PP->new->allow_nonref(1)->decode("\"$1\"") };
            fail("$path $field has invalid quoted item") if $@ || ref($v) || $v eq '';
            push @items, $v;
            $rest = substr($rest, $+[0]);
        } elsif ($rest =~ /\A'((?:''|[^'])*)'\s*(?:,\s*|\z)/) {
            my $v = $1;
            $v =~ s/''/'/g;
            fail("$path $field has empty item") if $v eq '';
            push @items, $v;
            $rest = substr($rest, $+[0]);
        } else {
            fail("$path $field must contain quoted string elements");
        }
    }
    fail("$path $field cannot be empty") if !@items;
    return \@items;
}

sub without_fences {
    my ($body) = @_;
    my ($character, $length);
    my @lines;
    for my $line (split /\n/, $body, -1) {
        if (defined $character) {
            if ($line =~ /^ {0,3}(\Q$character\E{$length,})\s*$/) {
                undef $character;
                undef $length;
            }
            push @lines, '';
            next;
        }
        if ($line =~ /^ {0,3}(`{3,}|~{3,})/) {
            $character = substr($1, 0, 1);
            $length = length($1);
            push @lines, '';
            next;
        }
        push @lines, $line;
    }
    return join "\n", @lines;
}

sub validate_proposal {
    my ($path, $allow_legacy, $require_current) = @_;
    fail("proposal path is invalid: $path") if $path !~ m{\Adocs/proposals/(SP-[0-9]{8}-[a-z0-9]+(?:-[a-z0-9]+)*)\.md\z};
    my $path_id = $1;
    my $raw = read_safe($path, 'proposal');
    if ($raw !~ /\A---\r?\n/) {
        fail("$path declares controlled metadata without frontmatter")
            if without_fences($raw) =~ /^(?:artifact|schema_version|shape|work_status):/m;
        fail("$path legacy proposal heading is invalid") if !$allow_legacy || $raw !~ /^#\s+\Q$path_id\E\s*$/m;
        return { path => $path, legacy => 1, raw => $raw };
    }
    my ($fm, $rawfm, $body) = frontmatter($path, $raw);
    my @required = qw(artifact schema_version id status risk decision decision_ref specs_ref truth_ref truth_digest);
    my $version = $rawfm->{schema_version} // '';
    my $compact = $version eq '2';
    fail("$path has unsupported proposal schema_version") if $version !~ /\A[12]\z/;
    push @required, qw(shape work_status) if $compact;
    exact_fields($path, $fm, \@required, [qw(truth_refs truth_digests)]);
    fail("$path artifact must be proposal") if $fm->{artifact} ne 'proposal';
    fail("$path id does not match filename") if $fm->{id} ne $path_id;
    fail("$path status must be proposed or approved") if $fm->{status} !~ /\A(?:proposed|approved)\z/;
    fail("$path risk must be R1 or R2") if $fm->{risk} !~ /\AR[12]\z/;
    fail("$path decision is invalid") if $fm->{decision} !~ /\A(?:not_required|pending|approved)\z/;
    fail("$path decision_ref is unsafe")
        if !defined($fm->{decision_ref}) || ref($fm->{decision_ref}) || length($fm->{decision_ref}) > 512 || $fm->{decision_ref} =~ /[\x00-\x1f\x7f]/;
    if ($compact) {
        fail("$path compact shape must be compact") if $fm->{shape} ne 'compact';
        fail("$path compact specs_ref must be none") if $fm->{specs_ref} ne 'none';
        fail("$path compact work_status is invalid") if $fm->{work_status} !~ /\A(?:planned|in_progress|completed)\z/;
    } else {
        fail("$path specs_ref is invalid") if $fm->{specs_ref} !~ m{\Adocs/specs/[0-9]{3,4}-[a-z0-9]+(?:-[a-z0-9]+)*\z};
    }
    my $parsed_refs;
    if ($fm->{risk} eq 'R1') {
        fail("$path R1 decision fields are invalid") if $fm->{decision} ne 'not_required' || $fm->{decision_ref} ne 'none';
        fail("$path R1 Truth fields must be none") if $fm->{truth_ref} ne 'none' || $fm->{truth_digest} ne 'none';
        fail("$path R1 truth_refs must be none when present") if exists($fm->{truth_refs}) && $fm->{truth_refs} ne 'none';
        fail("$path R1 truth_digests must be none when present") if exists($fm->{truth_digests}) && $fm->{truth_digests} ne 'none';
    } else {
        fail("$path R2 decision must be pending or approved") if $fm->{decision} !~ /\A(?:pending|approved)\z/;
        fail("$path R2 truth_ref must point into docs/sot") if $fm->{truth_ref} !~ m{\Adocs/sot/[A-Za-z0-9._/-]+\.md\z};
        if (exists($fm->{truth_refs}) && $fm->{truth_refs} ne 'none') {
            $parsed_refs = inline_string_list($path, 'truth_refs', $rawfm->{truth_refs});
            my %seen_ref;
            for my $r (@$parsed_refs) {
                fail("$path R2 truth_refs entry must point into docs/sot: $r") if $r !~ m{\Adocs/sot/[A-Za-z0-9._/-]+\.md\z};
                fail("$path R2 truth_refs contains duplicate path: $r") if $seen_ref{$r}++;
            }
            fail("$path R2 truth_ref must match the first truth_refs entry") if $parsed_refs->[0] ne $fm->{truth_ref};
        }
        if ($fm->{decision} eq 'pending') {
            fail("$path pending decision_ref/truth_digest must be none") if $fm->{decision_ref} ne 'none' || $fm->{truth_digest} ne 'none';
            fail("$path pending truth_digests must be none when present") if exists($fm->{truth_digests}) && $fm->{truth_digests} ne 'none';
            fail("$path pending R2 cannot be approved") if $fm->{status} eq 'approved';
        } else {
            fail("$path approved R2 requires decision_ref") if $fm->{decision_ref} eq 'none';
            my @pairs;
            if (defined $parsed_refs) {
                fail("$path approved R2 with truth_refs requires truth_digests") if !exists($fm->{truth_digests}) || $fm->{truth_digests} eq 'none';
                my $parsed_digs = inline_string_list($path, 'truth_digests', $rawfm->{truth_digests});
                fail("$path R2 truth_refs and truth_digests count mismatch") if @$parsed_digs != @$parsed_refs;
                fail("$path R2 truth_digest must match the first truth_digests entry") if $parsed_digs->[0] ne $fm->{truth_digest};
                for my $i (0 .. $#$parsed_refs) { push @pairs, [ $parsed_refs->[$i], $parsed_digs->[$i] ]; }
            } else {
                fail("$path approved R2 truth_digests requires truth_refs") if exists($fm->{truth_digests}) && $fm->{truth_digests} ne 'none';
                @pairs = ([ $fm->{truth_ref}, $fm->{truth_digest} ]);
            }
            my $check_current = $require_current && (!$compact || $fm->{work_status} ne 'completed');
            my $manifest = $check_current ? read_safe('docs/sot/manifest.yaml', 'Truth manifest') : undef;
            for my $pair (@pairs) {
                my ($tref, $tdig) = @$pair;
                fail("$path approved R2 truth_ref cannot target history") if $tref =~ m{(?:\A|/)_history(?:/|\z)|(?:_HISTORY|/history)\.md\z}i;
                safe_rel($tref, 0, 'Truth');
                fail("$path approved R2 truth_digest is invalid") if $tdig !~ $DIGEST;
                if ($check_current) {
                    my ($declared) = $manifest =~ /^\s*-\s+path:\s*"\Q$tref\E"\s*\n\s+sha256:\s*"([0-9a-f]{64})"\s*$/m;
                    fail("$path approved R2 truth_ref is not indexed by the SOT manifest") if !defined $declared;
                    fail("$path approved R2 truth_digest differs from the SOT manifest") if $declared ne $tdig;
                    fail("$path approved R2 Truth digest is stale") if sha256_hex(read_safe($tref, 'Truth')) ne $tdig;
                }
            }
        }
    }
    if ($compact) {
        my $machine = without_fences($body);
        my $entries = $machine =~ /^##\s+(?:Tasks|任务)\s*$/m ? task_entries($path, $machine) : [];
        my $completion = completion($path, $machine);
        my $doc = {
            path       => $path,
            fm         => $fm,
            body       => $body,
            raw        => $raw,
            shape      => 'compact',
            entries    => $entries,
            completion => $completion,
            truth_refs => $parsed_refs,
        };
        assert_compact_complete($doc) if $fm->{work_status} eq 'completed';
        return $doc;
    }
    section($path, $body, 'Why', '为什么');
    section($path, $body, 'What changes', '变更内容');
    optional_section($path, $body, 'Non-goals', '非目标');
    section($path, $body, 'Observable outcomes', '可观察结果');
    section($path, $body, 'Truth impact', 'Truth 影响');
    section($path, $body, 'Decision', '决策');
    return { path => $path, fm => $fm, body => $body, raw => $raw, shape => 'standard', truth_refs => $parsed_refs };
}

sub assert_compact_complete {
    my ($doc) = @_;
    my ($path, $fm, $c) = @{$doc}{qw(path fm completion)};
    fail("$path cannot complete from planned status") if $fm->{work_status} eq 'planned';
    fail("$path proposal is not approved") if $fm->{status} ne 'approved';
    fail("$path R2 decision is still pending") if $fm->{risk} eq 'R2' && $fm->{decision} ne 'approved';
    fail("$path contains incomplete tasks") if grep { $_->{state} eq ' ' } @{ $doc->{entries} };
    fail("$path records failed tests") if $c->{Tests} eq 'failed';
    fail("$path records unresolved Verify Critical") if $c->{Verify} eq 'critical';
    fail("$path records known blockers") if $c->{Known_blockers} ne 'none';
    fail("$path records pending dangerous operations") if $c->{Dangerous_operations} eq 'pending';
    fail("$path completion summary is still pending") if lc($c->{Summary}) eq 'pending';
    return 1;
}

sub validate_design {
    my ($path, $require_current) = @_;
    fail("design path is invalid: $path") if $path !~ m{\A(docs/specs/[0-9]{3,4}-[a-z0-9]+(?:-[a-z0-9]+)*)/design\.md\z};
    my $dir = $1;
    my ($fm, $rawfm, $body, $raw) = frontmatter($path);
    exact_fields($path, $fm, [qw(artifact schema_version proposal status)], []);
    fail("$path artifact must be design") if $fm->{artifact} ne 'design';
    fail("$path schema_version must be unquoted integer 1") if $rawfm->{schema_version} ne '1';
    fail("$path status must be draft or ready") if $fm->{status} !~ /\A(?:draft|ready)\z/;
    my $proposal = validate_proposal($fm->{proposal}, 0, $require_current);
    fail("$path proposal points to a different specs directory") if $proposal->{fm}{specs_ref} ne $dir;
    section($path, $body, 'Context references', '上下文引用');
    section($path, $body, 'Technical decisions', '技术决策');
    optional_section($path, $body, 'Interfaces and data flow', '接口与数据流');
    optional_section($path, $body, 'Data or migration design', '数据或迁移设计');
    optional_section($path, $body, 'Risks and trade-offs', '风险与权衡');
    optional_section($path, $body, 'Open questions', '未决问题');
    return { path => $path, dir => $dir, fm => $fm, proposal => $proposal, body => $body, raw => $raw };
}

sub task_entries {
    my ($path, $body) = @_;
    my $task_text = section($path, $body, 'Tasks', '任务');
    my @entries;
    for my $line (split /\n/, $task_text) {
        next if $line =~ /^\s*(?:#.*)?$/;
        my ($state, $text) = $line =~ /^\s*-\s+\[([ xX-])\]\s+(.+?)\s*$/;
        fail("$path Tasks may contain only checkbox items") if !defined $state;
        $state = lc $state;
        $state = 'x' if $state eq 'x';
        if ($state eq '-') {
            my ($ref) = $text =~ /(?:ref|decision)\s*:\s*([A-Za-z0-9][A-Za-z0-9._:\/#-]*)/i;
            ($ref) = $text =~ /依据(?:：|:)\s*([A-Za-z0-9][A-Za-z0-9._:\/#-]*)/ if !defined $ref;
            fail("$path deferred task lacks a stable user-decision reference")
                if !defined($ref) || lc($ref) =~ /\A(?:none|pending|not_required|unknown)\z/;
        }
        push @entries, { state => $state, text => $text };
    }
    fail("$path must contain at least one task") if !@entries;
    return \@entries;
}

sub completion {
    my ($path, $body) = @_;
    my $text = section($path, $body, 'Completion', '完成记录');
    my %value;
    for my $key (qw(Tests Verify Known_blockers Summary)) {
        my $label = $key;
        $label =~ s/_/ /g;
        my @v = $text =~ /^-\s+\Q$label\E:\s*(.+?)\s*$/gmi;
        fail("$path Completion must contain exactly one $label") if @v != 1 || $v[0] eq '';
        $value{$key} = $v[0];
    }
    for my $key (qw(Dangerous_operations Authorization_ref)) {
        my $label = $key;
        $label =~ s/_/ /g;
        my @v = $text =~ /^-\s+\Q$label\E:\s*(.+?)\s*$/gmi;
        fail("$path Completion repeats $label") if @v > 1;
        if (@v == 1) {
            fail("$path Completion $label is empty") if $v[0] eq '';
            $value{$key} = $v[0];
        } else {
            $value{$key} = 'none';
        }
    }
    fail("$path Tests value is invalid") if $value{Tests} !~ /\A(?:not_run|passed|failed)\z/;
    fail("$path Verify value is invalid") if $value{Verify} !~ /\A(?:not_run|clear|critical)\z/;
    fail("$path Known blockers value is invalid") if $value{Known_blockers} !~ /\A(?:none|present)\z/;
    fail("$path Dangerous operations value is invalid") if $value{Dangerous_operations} !~ /\A(?:none|pending|approved)\z/;
    fail("$path authorization binding is invalid") if ($value{Dangerous_operations} eq 'approved') == ($value{Authorization_ref} eq 'none');
    fail("$path approved dangerous operation lacks a stable authorization reference")
        if $value{Dangerous_operations} eq 'approved' && lc($value{Authorization_ref}) =~ /\A(?:pending|unknown|not_required)\z/;
    return \%value;
}

sub validate_tasks {
    my ($path, $require_complete, $force_truth_current) = @_;
    fail("tasks path is invalid: $path") if $path !~ m{\A(docs/specs/[0-9]{3,4}-[a-z0-9]+(?:-[a-z0-9]+)*)/tasks\.md\z};
    my $dir = $1;
    my ($fm, $rawfm, $body, $raw) = frontmatter($path);
    exact_fields($path, $fm, [qw(artifact schema_version proposal design status)], []);
    fail("$path artifact must be implementation_tasks") if $fm->{artifact} ne 'implementation_tasks';
    fail("$path schema_version must be unquoted integer 1") if $rawfm->{schema_version} ne '1';
    fail("$path status is invalid") if $fm->{status} !~ /\A(?:planned|in_progress|completed)\z/;
    fail("$path design reference mismatch") if $fm->{design} ne "$dir/design.md";
    my $require_truth_current = $force_truth_current || ($require_complete && $fm->{status} ne 'completed');
    my $design = validate_design($fm->{design}, $require_truth_current);
    fail("$path proposal reference mismatch") if $fm->{proposal} ne $design->{fm}{proposal};
    my $entries = task_entries($path, $body);
    my $completion = completion($path, $body);
    if ($require_complete || $fm->{status} eq 'completed') {
        fail("$path cannot complete from planned status") if $require_complete && $fm->{status} eq 'planned';
        fail("$path contains incomplete tasks") if grep { $_->{state} eq ' ' } @$entries;
        fail("$path proposal is not approved") if $design->{proposal}{fm}{status} ne 'approved';
        fail("$path design is not ready") if $design->{fm}{status} ne 'ready';
        fail("$path records failed tests") if $completion->{Tests} eq 'failed';
        fail("$path records unresolved Verify Critical") if $completion->{Verify} eq 'critical';
        fail("$path records known blockers") if $completion->{Known_blockers} ne 'none';
        fail("$path records pending dangerous operations") if $completion->{Dangerous_operations} eq 'pending';
        fail("$path completion summary is still pending") if lc($completion->{Summary}) eq 'pending';
    }
    return {
        path       => $path,
        dir        => $dir,
        fm         => $fm,
        design     => $design,
        entries    => $entries,
        completion => $completion,
        body       => $body,
        raw        => $raw,
    };
}

sub validate_layout {
    tx_assert_no_pending();
    return 1 if !-d 'docs/proposals' && !-d 'docs/specs';
    my @proposals;
    if (-d 'docs/proposals') {
        opendir my $pdh, 'docs/proposals' or fail('cannot list docs/proposals');
        my @names = sort grep { $_ ne '.' && $_ ne '..' } readdir $pdh;
        closedir $pdh;
        for my $name (@names) {
            next if $name eq 'README.md';
            fail("docs/proposals contains an unsupported entry: $name")
                if $name !~ /\ASP-[0-9]{8}-[a-z0-9]+(?:-[a-z0-9]+)*\.md\z/;
            push @proposals, validate_proposal("docs/proposals/$name", 1);
        }
    }
    if (-d 'docs/specs') {
        opendir my $dh, 'docs/specs' or fail('cannot list docs/specs');
        my @names = sort grep { $_ ne '.' && $_ ne '..' && $_ ne 'README.md' } readdir $dh;
        closedir $dh;
        for my $name (@names) {
            my $dir = "docs/specs/$name";
            my @st = lstat $dir;
            fail("$dir is not a safe directory") if !@st || !S_ISDIR($st[2]) || S_ISLNK($st[2]) || $st[4] != $< || ($st[2] & 0022);
            opendir my $sdh, $dir or fail("cannot list $dir");
            my @files = sort grep { $_ ne '.' && $_ ne '..' } readdir $sdh;
            closedir $sdh;
            fail("$dir must contain exactly design.md and tasks.md") if join(',', @files) ne 'design.md,tasks.md';
            validate_tasks("$dir/tasks.md", 0);
        }
    }
    for my $proposal (@proposals) {
        next if $proposal->{legacy} || ($proposal->{shape} // '') eq 'compact';
        my $dir = $proposal->{fm}{specs_ref};
        fail("$proposal->{path} references missing specs directory: $dir") if !-d $dir;
    }
    return 1;
}

# ---------------------------------------------------------------------------
# Standard v1 atomic Archive helpers
# ---------------------------------------------------------------------------

sub install_candidate {
    my ($path, $raw, $expected) = @_;
    my $dir = dirname($path);
    safe_dir($dir, 'write parent');
    my @before = lstat $path;
    fail('document disappeared before Archive') if !@before;
    my $nonce = "$$-" . int(rand(1_000_000));
    my $tmp = "$dir/.p2t2c-doc-new-$nonce";
    my $guard = "$dir/.p2t2c-doc-original-$nonce";
    my $ok = eval {
        sysopen(my $fh, $tmp, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0600) or fail('cannot create temporary document');
        binmode $fh;
        print {$fh} $raw or fail('cannot write temporary document');
        close $fh or fail('cannot close temporary document');
        chmod($before[2] & 07777, $tmp) or fail('cannot set document mode');
        rename($path, $guard) or fail('cannot reserve original document');
        fail('document changed during Archive') if sha256_hex(read_safe($guard, 'original document')) ne sha256_hex($expected);
        link($tmp, $path) or fail($! == EEXIST ? 'concurrent document preserved' : 'cannot install document candidate');
        unlink $tmp or fail('cannot remove linked candidate');
        fail('installed document candidate is invalid') if sha256_hex(read_safe($path, 'candidate document')) ne sha256_hex($raw);
        1;
    };
    return $guard if $ok;
    my $error = $@;
    my $cleanup = eval {
        my $conflict;
        if (-e $guard && !-l $guard) {
            if (!-e $path) {
                rename($guard, $path) or fail('cannot restore original document');
            } elsif (-f $path && !-l $path) {
                my $d = sha256_hex(read_safe($path, 'Archive recovery document'));
                if ($d eq sha256_hex($raw)) {
                    unlink $path or fail('cannot remove failed candidate');
                    rename($guard, $path) or fail('cannot restore original document');
                } elsif ($d ne sha256_hex($expected)) {
                    $conflict = "$dir/.p2t2c-doc-conflict-original-$nonce";
                    rename($guard, $conflict) or fail('cannot preserve original after concurrent edit');
                } else {
                    unlink $guard or fail('cannot remove duplicate Archive guard');
                }
            }
        }
        unlink $tmp if -f $tmp && !-l $tmp;
        $error .= "ERROR: documents: original preserved at $conflict\n" if defined $conflict;
        1;
    };
    $error .= $@ if !$cleanup;
    die $error;
}

sub rollback_candidate {
    my ($path, $guard, $candidate) = @_;
    my $dir = dirname($path);
    if (!-e $path) {
        rename $guard, $path or fail('cannot restore original document');
        return;
    }
    if (-f $path && !-l $path && sha256_hex(read_safe($path, 'candidate document')) eq sha256_hex($candidate)) {
        unlink $path or fail('cannot remove failed candidate');
        rename $guard, $path or fail('cannot restore original document');
        return;
    }
    my $conflict = "$dir/.p2t2c-doc-conflict-original-$$-" . int(rand(1_000_000));
    rename $guard, $conflict or fail('cannot preserve original after concurrent edit');
    fail("concurrent document edit preserved; original preserved at $conflict");
}

sub remove_archive_temp {
    my ($tmp) = @_;
    my @st = lstat $tmp;
    return if !@st;
    fail('interrupted Archive temporary is unsafe') if S_ISLNK($st[2]) || !S_ISREG($st[2]) || $st[4] != $< || ($st[2] & 0022);
    unlink $tmp or fail('cannot clean interrupted Archive temporary');
}

sub recover_archive_guard {
    my ($path) = @_;
    my $dir = dirname($path);
    my @guards = glob("$dir/.p2t2c-doc-original-*");
    my @temps = glob("$dir/.p2t2c-doc-new-*");
    if (!@guards) {
        remove_archive_temp($_) for @temps;
        return;
    }
    fail('multiple interrupted Archive guards require manual recovery') if @guards > 1;
    my $guard = $guards[0];
    if (!-e $path) {
        rename $guard, $path or fail('cannot restore interrupted Archive');
        remove_archive_temp($_) for @temps;
        return;
    }
    my $doc = eval { validate_tasks($path, 1, 1) };
    if ($doc && $doc->{fm}{status} eq 'completed') {
        my $original = read_safe($guard, 'interrupted Archive original');
        my $expected = $original;
        $expected =~ s/^(status:\h*)in_progress(\h*)(\r?)$/${1}completed${2}${3}/m
            or fail('interrupted Archive original lacks in_progress status');
        if (sha256_hex($expected) eq sha256_hex($doc->{raw})) {
            unlink $guard or fail('cannot clean completed Archive guard');
            remove_archive_temp($_) for @temps;
            return;
        }
        rollback_candidate($path, $guard, $doc->{raw});
        remove_archive_temp($_) for @temps;
        fail('concurrent edit to the Archive original was restored');
    }
    fail("interrupted Archive conflicts with current tasks; original preserved at $guard");
}

sub archive_test_pause {
    my $ms = $ENV{P2T2C_TEST_ARCHIVE_PAUSE_BEFORE_FINAL_CHECK_MS} // '';
    return if $ms eq '';
    fail('invalid Archive test pause') if $ms !~ /\A[1-9][0-9]{0,3}\z/ || $ms > 5000;
    print STDERR "P2T2C_TEST_MARKER:archive_before_final_check\n";
    select undef, undef, undef, $ms / 1000;
}

sub recover_standard_archive { return recover_archive_guard($_[0]); }

sub archive_spec {
    my ($spec, $expected_digest) = @_;
    fail('invalid spec id') if !defined($spec) || $spec !~ /\A[0-9]{3,4}-[a-z0-9]+(?:-[a-z0-9]+)*\z/;
    my $path = "docs/specs/$spec/tasks.md";
    recover_archive_guard($path);
    my $doc = validate_tasks($path, 1);
    fail('main record changed after external acceptance checks')
        if defined($expected_digest) && sha256_hex($doc->{raw}) ne $expected_digest;
    return {
        schema_version => 1,
        action         => 'archive',
        state          => 'completed',
        spec           => $spec,
        tasks          => $path,
        proposal       => $doc->{fm}{proposal},
        design         => $doc->{fm}{design},
        tests          => $doc->{completion}{Tests},
        verify         => $doc->{completion}{Verify},
        idempotent     => $JSON->true,
    } if $doc->{fm}{status} eq 'completed';
    fail("$path must be in_progress before archive") if $doc->{fm}{status} ne 'in_progress';
    my $updated = $doc->{raw};
    $updated =~ s/^(status:\h*)in_progress(\h*)(\r?)$/${1}completed${2}${3}/m
        or fail("$path lacks in_progress status");
    my $original = $doc->{raw};
    my $guard = install_candidate($path, $updated, $original);
    archive_test_pause();
    my $ok = eval { validate_tasks($path, 1, 1); 1 };
    if (!$ok) {
        my $error = $@;
        my $rolled = eval { rollback_candidate($path, $guard, $updated); 1 };
        $error .= $@ if !$rolled;
        die $error;
    }
    if (sha256_hex(read_safe($guard, 'Archive original')) ne sha256_hex($original)) {
        my $error = 'concurrent edit to the Archive original detected';
        my $rolled = eval { rollback_candidate($path, $guard, $updated); 1 };
        $error .= $@ if !$rolled;
        fail($error);
    }
    if (!unlink $guard) {
        my $e = 'cannot remove archived original guard';
        my $r = eval { rollback_candidate($path, $guard, $updated); 1 };
        $e .= $@ if !$r;
        fail($e);
    }
    return {
        schema_version => 1,
        action         => 'archive',
        state          => 'completed',
        spec           => $spec,
        tasks          => $path,
        proposal       => $doc->{fm}{proposal},
        design         => $doc->{fm}{design},
        tests          => $doc->{completion}{Tests},
        verify         => $doc->{completion}{Verify},
    };
}

# ---------------------------------------------------------------------------
# Journaled document transactions (create / bind_truth / archive)
# Historical committed/rolled_back expand journals remain readable for upgrades
# ---------------------------------------------------------------------------

sub tx_identity { my @s = @_; return [ $s[0] + 0, $s[1] + 0 ]; }
sub tx_same_identity {
    my ($a, $b) = @_;
    return ref($a) eq 'ARRAY' && ref($b) eq 'ARRAY' && @$a == 2 && @$b == 2 && $a->[0] == $b->[0] && $a->[1] == $b->[1];
}
sub valid_id {
    fail('invalid proposal identity') if !defined($_[0]) || $_[0] !~ /\ASP-[0-9]{8}-[a-z0-9]+(?:-[a-z0-9]+)*\z/;
    return $_[0];
}
sub tx_work_root { return "$TX_ROOT/" . valid_id($_[0]); }
sub exists_leaf { return -e $_[0] || -l $_[0]; }

sub tx_hook {
    my ($stage) = @_;
    POSIX::_exit(91) if ($ENV{P2T2C_TEST_DOCUMENT_EXIT_AT} // '') eq $stage;
    tx_fail("injected failure at $stage") if ($ENV{P2T2C_TEST_DOCUMENT_FAIL_AT} // '') eq $stage;
    if (($ENV{P2T2C_TEST_DOCUMENT_PAUSE_AT} // '') eq $stage) {
        my $ms = $ENV{P2T2C_TEST_DOCUMENT_PAUSE_MS} // 1000;
        tx_fail('invalid document test pause') if $ms !~ /\A[1-9][0-9]{0,3}\z/ || $ms > 5000;
        print STDERR "P2T2C_TEST_MARKER:document_$stage\n";
        select undef, undef, undef, $ms / 1000;
    }
}

sub tx_save {
    my ($dir, $r) = @_;
    fs_write_atomic("$dir/journal.json", $JSON->encode($r) . "\n", 0600);
}

sub tx_scope_paths {
    my ($r) = @_;
    my $proposal = "docs/proposals/$r->{proposal_id}.md";
    return [$proposal] if $r->{action} eq 'archive' || $r->{action} eq 'bind_truth' || ($r->{action} eq 'create' && !defined($r->{specs_ref}));
    my $spec = $r->{specs_ref};
    tx_fail('invalid transaction specs reference') if !defined($spec) || $spec !~ m{\Adocs/specs/[0-9]{3,4}-[a-z0-9]+(?:-[a-z0-9]+)*\z};
    return [ "$spec/design.md", "$spec/tasks.md", $proposal ];
}

sub tx_validate {
    my ($dir, $r) = @_;
    tx_fail("invalid journal: $dir")
        if ref($r) ne 'HASH' || ($r->{schema_version} // 0) != 1 || ($r->{action} // '') !~ /\A(?:create|expand|archive|bind_truth)\z/;
    valid_id($r->{proposal_id});
    tx_fail('invalid operation identity') if ($r->{operation_id} // '') !~ /\A[0-9a-f]+-[0-9a-f]+-[0-9a-f]+\z/;
    tx_fail('journal identity/path mismatch') if $dir ne tx_work_root($r->{proposal_id}) . "/$r->{operation_id}";
    tx_fail('invalid journal state') if ($r->{status} // '') !~ /\A(?:prepared|applying|committed|rolled_back|conflict)\z/;
    my $paths = tx_scope_paths($r);
    tx_fail('invalid transaction entries') if ref($r->{entries}) ne 'ARRAY' || @{ $r->{entries} } != @$paths;
    for my $i (0 .. $#$paths) {
        my $e = $r->{entries}[$i];
        tx_fail('transaction path/order mismatch') if ref($e) ne 'HASH' || ($e->{path} // '') ne $paths->[$i];
        tx_fail('invalid transaction digest') if ($e->{after_digest} // '') !~ $DIGEST || (defined($e->{before_digest}) && $e->{before_digest} !~ $DIGEST);
        tx_fail('invalid transaction mode') if ($e->{mode} // '') !~ /\A0[0-7]{3}\z/ || (oct($e->{mode}) & 0022);
        tx_fail('invalid parent identity') if defined($e->{parent_identity}) && (ref($e->{parent_identity}) ne 'ARRAY' || @{ $e->{parent_identity} } != 2);
        tx_fail('existing document requires a parent identity') if defined($e->{before_digest}) && !defined($e->{parent_identity});
        tx_fail('invalid before identity') if defined($e->{before_digest}) && ref($e->{before_identity}) ne 'ARRAY';
        tx_fail('unexpected update in creation') if $r->{action} eq 'create' && defined($e->{before_digest});
        tx_fail('unexpected update in expansion') if $r->{action} eq 'expand' && (($i == $#$paths) != defined($e->{before_digest}));
        tx_fail("$r->{action} requires an existing record") if ($r->{action} eq 'archive' || $r->{action} eq 'bind_truth') && !defined($e->{before_digest});
        for my $which (qw(after before)) {
            next if !defined $e->{"${which}_digest"};
            next if $r->{status} =~ /\A(?:committed|rolled_back)\z/ && $r->{cleanup_done} && !exists_leaf("$dir/$which-$i");
            my $raw = fs_read_raw("$dir/$which-$i", 0, 'transaction image');
            tx_fail("transaction image changed: $dir/$which-$i") if sha256_hex($raw) ne $e->{"${which}_digest"};
        }
    }
    return $r;
}

sub tx_reports {
    my ($id) = @_;
    return [] if !exists_leaf($TX_ROOT);
    fs_check_dir($TX_ROOT, 'document transactions');
    my @ids;
    if (defined $id) {
        push @ids, valid_id($id);
    } else {
        opendir(my $dh, $TX_ROOT) or tx_fail('cannot list document transactions');
        @ids = sort grep { $_ ne '.' && $_ ne '..' } readdir $dh;
        closedir $dh;
    }
    my @reports;
    for my $work (@ids) {
        my $base = tx_work_root($work);
        next if !exists_leaf($base);
        fs_check_dir($base, 'work transactions');
        opendir(my $dh, $base) or tx_fail('cannot list work transactions');
        my @ops = sort grep { $_ ne '.' && $_ ne '..' } readdir $dh;
        closedir $dh;
        for my $op (@ops) {
            tx_fail('unsafe transaction operation') if $op !~ /\A[0-9a-f]+-[0-9a-f]+-[0-9a-f]+\z/;
            my $dir = "$base/$op";
            fs_check_dir($dir, 'operation');
            next if !exists_leaf("$dir/journal.json");
            my $r = eval { $JSON->decode(fs_read_raw("$dir/journal.json", 0, 'document journal')) };
            tx_fail("unreadable document journal: $dir") if $@;
            tx_validate($dir, $r);
            push @reports, [ $dir, $r ];
        }
    }
    return \@reports;
}

sub tx_assert_no_pending {
    my ($id) = @_;
    for my $pair (@{ tx_reports($id) }) {
        my ($dir, $r) = @$pair;
        tx_fail("unfinished $r->{action} for $r->{proposal_id}; retry that operation or recover --proposal $r->{proposal_id}: $dir")
            if $r->{status} !~ /\A(?:committed|rolled_back)\z/ || ($r->{status} eq 'committed' && !$r->{cleanup_done});
    }
    return 1;
}

sub tx_reserved_spec {
    my ($id, $action) = @_;
    for my $pair (reverse @{ tx_reports($id) }) {
        my $r = $pair->[1];
        return $r->{specs_ref} if $r->{action} eq $action && defined $r->{specs_ref};
    }
    return;
}

sub tx_names {
    my ($r, $i) = @_;
    my $tag = sha256_hex($r->{entries}[$i]{path});
    my $prefix = ".p2t2c-document-$r->{operation_id}-$tag";
    return ("$prefix-new", "$prefix-original", "$prefix-rollback");
}

sub tx_in_parent {
    my ($e, $code) = @_;
    return fs_in_directory(dirname($e->{path}), 0, 'document parent', sub {
        my @st = stat q(.);
        tx_fail("document parent changed: $e->{path}") if !tx_same_identity(tx_identity(@st), $e->{parent_identity});
        return $code->();
    });
}

sub tx_clean_temp {
    my ($e, $tmp, $after) = @_;
    return if !exists_leaf($tmp);
    my $raw = fs_read_leaf($tmp, 0, 'document temporary');
    my @st = lstat $tmp;
    if (ref($e->{candidate_identity}) eq 'ARRAY') {
        tx_fail('temporary identity changed; preserved') if !tx_same_identity(tx_identity(@st), $e->{candidate_identity});
    } else {
        tx_fail('unrecognized interrupted temporary; preserved')
            if length($raw) > length($after) || substr($after, 0, length($raw)) ne $raw;
    }
    unlink $tmp or tx_fail('cannot remove document temporary');
}

sub tx_purge_images {
    my ($dir, $r) = @_;
    for my $i (0 .. $#{ $r->{entries} }) {
        for my $which (qw(before after)) {
            next if !defined $r->{entries}[$i]{"${which}_digest"};
            fs_in_directory($dir, 0, 'completed transaction', sub {
                my $leaf = "$which-$i";
                return 1 if !exists_leaf($leaf);
                my $raw = fs_read_leaf($leaf, 0, 'completed transaction image');
                tx_fail('changed transaction image preserved') if sha256_hex($raw) ne $r->{entries}[$i]{"${which}_digest"};
                unlink $leaf or tx_fail('cannot remove completed transaction image');
                return 1;
            });
        }
    }
}

sub tx_cleanup {
    my ($dir, $r) = @_;
    for my $i (0 .. $#{ $r->{entries} }) {
        my $e = $r->{entries}[$i];
        my ($tmp, $guard, $rollback) = tx_names($r, $i);
        my $after = fs_read_raw("$dir/after-$i", 0, 'after image');
        tx_in_parent($e, sub {
            tx_clean_temp($e, $tmp, $after);
            if (exists_leaf($guard)) {
                my $raw = fs_read_leaf($guard, 0, 'original guard');
                my @st = lstat $guard;
                tx_fail('concurrent original edit preserved in guard')
                    if !defined($e->{before_digest}) || sha256_hex($raw) ne $e->{before_digest} || !tx_same_identity(tx_identity(@st), $e->{before_identity});
                unlink $guard or tx_fail('cannot clean original guard');
            }
            tx_fail('rollback guard requires recovery') if exists_leaf($rollback);
            return 1;
        });
    }
    $r->{cleanup_done} = JSON::PP::true;
    tx_save($dir, $r);
    tx_purge_images($dir, $r);
}

sub tx_rollback {
    my ($dir, $r) = @_;
    my @states;
    for my $i (0 .. $#{ $r->{entries} }) {
        my $e = $r->{entries}[$i];
        my ($tmp, $guard, $removed) = tx_names($r, $i);
        if (!defined $e->{parent_identity}) {
            tx_fail("unfinished directory reservation requires inspection; preserved: " . dirname($e->{path}))
                if exists_leaf(dirname($e->{path}));
            push @states, { skip => 1 };
            next;
        }
        my $state = tx_in_parent($e, sub {
            my $leaf = basename($e->{path});
            my $result = {};
            if (exists_leaf($removed)) {
                my $raw = fs_read_leaf($removed, 0, 'rollback candidate');
                my @st = lstat $removed;
                tx_fail("unrecognized rollback candidate: $e->{path}")
                    if !tx_same_identity(tx_identity(@st), $e->{candidate_identity}) || sha256_hex($raw) ne $e->{after_digest};
                $result->{removed} = 1;
            }
            if (exists_leaf($leaf)) {
                my $raw = fs_read_leaf($leaf, 0, 'rollback target');
                my @st = lstat $leaf;
                if (defined($e->{before_digest}) && tx_same_identity(tx_identity(@st), $e->{before_identity})) {
                    $result->{original} = 1;
                } elsif (tx_same_identity(tx_identity(@st), $e->{candidate_identity}) && sha256_hex($raw) eq $e->{after_digest}) {
                    $result->{candidate} = 1;
                } else {
                    tx_fail("concurrent edit preserved; resolve $e->{path} using $dir");
                }
            }
            if (exists_leaf($guard)) {
                fs_read_leaf($guard, 0, 'original guard');
                my @st = lstat $guard;
                tx_fail('original guard identity changed') if !tx_same_identity(tx_identity(@st), $e->{before_identity});
                $result->{guard} = 1;
            }
            tx_fail("missing original record and guard: $e->{path}") if defined($e->{before_digest}) && !$result->{original} && !$result->{guard};
            return $result;
        });
        push @states, $state;
    }
    for my $i (reverse 0 .. $#{ $r->{entries} }) {
        my $e = $r->{entries}[$i];
        my ($tmp, $guard, $removed) = tx_names($r, $i);
        my $state = $states[$i];
        next if $state->{skip};
        my $after = fs_read_raw("$dir/after-$i", 0, 'after image');
        tx_in_parent($e, sub {
            my $leaf = basename($e->{path});
            if ($state->{candidate}) {
                tx_fail('rollback reservation already exists') if exists_leaf($removed);
                rename $leaf, $removed or tx_fail('cannot reserve rollback candidate');
                my $raw = fs_read_leaf($removed, 0, 'reserved rollback candidate');
                my @st = lstat $removed;
                if (!tx_same_identity(tx_identity(@st), $e->{candidate_identity}) || sha256_hex($raw) ne $e->{after_digest}) {
                    link $removed, $leaf if !exists_leaf($leaf);
                    tx_fail("concurrent candidate preserved at $removed");
                }
                $state->{removed} = 1;
            }
            if ($state->{guard} && !$state->{original}) {
                link $guard, $leaf or tx_fail("concurrent target preserved; original at $guard");
                unlink $guard or tx_fail('cannot detach restored guard');
            }
            if ($state->{removed}) {
                unlink $removed or tx_fail('cannot remove rolled-back candidate');
            }
            tx_clean_temp($e, $tmp, $after);
            return 1;
        });
    }
    $r->{status} = 'rolled_back';
    $r->{cleanup_done} = JSON::PP::true;
    tx_save($dir, $r);
    tx_purge_images($dir, $r);
    if (defined($r->{specs_ref}) && $r->{created_spec}) {
        my $spec = $r->{specs_ref};
        fs_in_directory(dirname($spec), 0, 'spec parent', sub {
            rmdir basename($spec) if -d basename($spec);
            return 1;
        });
    }
}

sub tx_recover {
    my ($id) = @_;
    my $count = 0;
    for my $pair (@{ tx_reports($id) }) {
        my ($dir, $r) = @$pair;
        next if $r->{status} eq 'rolled_back' || ($r->{status} eq 'committed' && $r->{cleanup_done});
        my $ok = eval { $r->{status} eq 'committed' ? tx_cleanup($dir, $r) : tx_rollback($dir, $r); 1 };
        if (!$ok) {
            my $err = $@;
            $r->{status} = 'conflict' if $r->{status} ne 'committed';
            tx_save($dir, $r);
            die $err;
        }
        $count++;
    }
    return $count;
}

sub tx_run {
    my (%a) = @_;
    valid_id($a{proposal_id});
    tx_assert_no_pending($a{proposal_id});
    my $id = sprintf('%016x-%x-%08x', time, $$, int(rand(0xffffffff)));
    my $dir = tx_work_root($a{proposal_id}) . "/$id";
    fs_ensure_dir($dir);
    my $r = {
        schema_version => 1,
        operation_id   => $id,
        proposal_id    => $a{proposal_id},
        action         => $a{action},
        status         => 'prepared',
        cleanup_done   => JSON::PP::false,
        entries        => [],
    };
    $r->{specs_ref} = $a{specs_ref} if defined $a{specs_ref};
    my $paths = tx_scope_paths($r);
    tx_fail('wrong number of candidates') if @{ $a{entries} } != @$paths;
    for my $i (0 .. $#$paths) {
        my $input = $a{entries}[$i];
        tx_fail('candidate path/order mismatch') if $input->{path} ne $paths->[$i];
        my $path = $input->{path};
        fs_check_existing_parent_prefix($path);
        my $before = $input->{before};
        my $e = {
            path          => $path,
            before_digest => defined($before) ? sha256_hex($before) : undef,
            after_digest  => sha256_hex($input->{after}),
            mode          => '0644',
        };
        if (exists_leaf(dirname($path))) {
            fs_in_directory(dirname($path), 0, 'candidate parent', sub {
                my @parent = stat q(.);
                $e->{parent_identity} = tx_identity(@parent);
                my $leaf = basename($path);
                if (defined $before) {
                    my $raw = fs_read_leaf($leaf, 0, 'candidate source');
                    my @st = lstat $leaf;
                    tx_fail("source changed before transaction: $path") if sha256_hex($raw) ne $e->{before_digest};
                    $e->{before_identity} = tx_identity(@st);
                    $e->{mode} = sprintf('%04o', $st[2] & 07777);
                } else {
                    tx_fail("target already exists: $path") if exists_leaf($leaf);
                }
                return 1;
            });
        } else {
            tx_fail('an existing candidate parent is missing') if defined $before;
            tx_fail('only a new spec directory may be created') if !defined($r->{specs_ref}) || dirname($path) ne $r->{specs_ref};
            $e->{parent_identity} = undef;
        }
        fs_write_new("$dir/after-$i", $input->{after}, 0600);
        fs_write_new("$dir/before-$i", $before, 0600) if defined $before;
        push @{ $r->{entries} }, $e;
    }
    tx_validate($dir, $r);
    tx_save($dir, $r);
    tx_hook('prepared');
    my $ok = eval {
        $r->{status} = 'applying';
        tx_save($dir, $r);
        if (grep { !defined($_->{parent_identity}) } @{ $r->{entries} }) {
            my $spec = $r->{specs_ref};
            my $parent_id;
            fs_in_directory(dirname($spec), 0, 'spec allocation parent', sub {
                mkdir basename($spec), 0755 or tx_fail("spec directory already exists: $spec");
                my @st = lstat basename($spec);
                $parent_id = tx_identity(@st);
                return 1;
            });
            $_->{parent_identity} = $parent_id for grep { !defined($_->{parent_identity}) } @{ $r->{entries} };
            $r->{created_spec} = JSON::PP::true;
            tx_save($dir, $r);
            tx_hook('after_directory');
        }
        for my $i (0 .. $#{ $r->{entries} }) {
            my $e = $r->{entries}[$i];
            my ($tmp, $guard, $removed) = tx_names($r, $i);
            my $after = fs_read_raw("$dir/after-$i", 0, 'after image');
            tx_in_parent($e, sub {
                tx_fail('reserved document file already exists') if exists_leaf($tmp) || exists_leaf($guard) || exists_leaf($removed);
                fs_write_leaf_new($tmp, $after, oct($e->{mode}), 'document temporary');
                my @st = lstat $tmp;
                $e->{candidate_identity} = tx_identity(@st);
                return 1;
            });
            tx_save($dir, $r);
            tx_in_parent($e, sub {
                my $leaf = basename($e->{path});
                if (defined $e->{before_digest}) {
                    my $raw = fs_read_leaf($leaf, 0, 'document source');
                    my @st = lstat $leaf;
                    tx_fail('document changed before replacement')
                        if sha256_hex($raw) ne $e->{before_digest} || !tx_same_identity(tx_identity(@st), $e->{before_identity});
                    rename $leaf, $guard or tx_fail('cannot reserve original document');
                    tx_hook('after_detach_' . ($i + 1));
                    tx_fail('original changed during replacement')
                        if sha256_hex(fs_read_leaf($guard, 0, 'original guard')) ne $e->{before_digest};
                }
                link $tmp, $leaf or tx_fail("concurrent target preserved: $e->{path}");
                unlink $tmp or tx_fail('cannot detach document temporary');
                return 1;
            });
            tx_hook('after_write_' . ($i + 1));
        }
        tx_hook('before_commit');
        $a{validate}->();
        for my $i (0 .. $#{ $r->{entries} }) {
            my $e = $r->{entries}[$i];
            my ($tmp, $guard) = tx_names($r, $i);
            tx_in_parent($e, sub {
                my $leaf = basename($e->{path});
                my $raw = fs_read_leaf($leaf, 0, 'published document');
                my @st = lstat $leaf;
                tx_fail('published document changed before commit')
                    if sha256_hex($raw) ne $e->{after_digest} || !tx_same_identity(tx_identity(@st), $e->{candidate_identity});
                tx_fail('concurrent edit to original document')
                    if defined($e->{before_digest}) && sha256_hex(fs_read_leaf($guard, 0, 'original guard')) ne $e->{before_digest};
                return 1;
            });
        }
        $r->{status} = 'committed';
        tx_save($dir, $r);
        tx_hook('after_commit');
        tx_cleanup($dir, $r);
        1;
    };
    if (!$ok) {
        my $error = $@;
        if ($r->{status} ne 'committed') {
            my $rolled = eval { tx_rollback($dir, $r); 1 };
            if (!$rolled) {
                $error .= $@;
                $r->{status} = 'conflict';
                tx_save($dir, $r);
            }
        }
        die $error;
    }
    return $dir;
}

# ---------------------------------------------------------------------------
# High-level document actions (create / bind-truth / archive / validate / recover)
# ---------------------------------------------------------------------------

sub proposal_path { return 'docs/proposals/' . valid_id($_[0]) . '.md'; }
sub spec_id {
    my ($value) = @_;
    fail('invalid spec id') if !defined($value) || $value !~ /\A[0-9]{3,4}-[a-z0-9]+(?:-[a-z0-9]+)*\z/;
    return $value;
}
sub yaml_list {
    my ($items) = @_;
    return '[' . join(', ', map { my $s = $_; $s =~ s/\\/\\\\/g; $s =~ s/"/\\"/g; '"' . $s . '"' } @$items) . ']';
}

sub work {
    my ($identity, $ready, $inside_transaction) = @_;
    my $path = proposal_path($identity);
    tx_assert_no_pending($identity) if !$inside_transaction;
    my $p = validate_proposal($path, 0, 0);
    if ($p->{shape} eq 'compact') {
        if ($ready) {
            $p = validate_proposal($path, 0, 1) if $p->{fm}{work_status} ne 'completed';
            assert_compact_complete($p);
        }
        return {
            proposal                => $p,
            record                  => $p,
            path                    => $path,
            shape                   => 'compact',
            status                  => $p->{fm}{work_status},
            document_schema_version => 2,
        };
    }
    my $dir = $p->{fm}{specs_ref};
    my $tasks = validate_tasks("$dir/tasks.md", $ready || 0);
    fail('proposal/tasks ownership mismatch') if $tasks->{fm}{proposal} ne $path;
    return {
        proposal                => $p,
        record                  => $tasks,
        path                    => $tasks->{path},
        shape                   => 'standard',
        status                  => $tasks->{fm}{status},
        spec                    => basename($dir),
        document_schema_version => 1,
    };
}

sub public_work {
    my ($w) = @_;
    my $out = {
        proposal                => $w->{proposal}{path},
        record                  => $w->{path},
        shape                   => $w->{shape},
        work_status             => $w->{status},
        document_schema_version => $w->{document_schema_version},
        source_digest           => sha256_hex($w->{proposal}{raw}),
        record_digest           => sha256_hex($w->{record}{raw}),
    };
    @{$out}{qw(spec tasks design)} = ($w->{spec}, $w->{path}, $w->{record}{fm}{design}) if $w->{shape} eq 'standard';
    $out->{truth_refs} = $w->{proposal}{truth_refs} if ref($w->{proposal}{truth_refs}) eq 'ARRAY' && @{ $w->{proposal}{truth_refs} };
    return $out;
}

sub locked {
    my ($code) = @_;
    my $lock = acquire_lock();
    my ($out, $error);
    my $ok = eval { assert_no_pending_migration(); $out = $code->(); 1 };
    $error = $@ if !$ok;
    my $released = eval { release_lock($lock); 1 };
    $error .= $@ if !$released;
    die $error if !$ok || !$released;
    return $out;
}

sub template {
    my ($name, $identity, $spec) = @_;
    my $raw = read_safe(".p2t2c/templates/core/$name", 'template');
    $raw =~ s/SP-YYYYMMDD-short-title/$identity/g;
    $raw =~ s/NNN-short-title/$spec/g if defined $spec;
    return $raw;
}

sub field {
    my ($raw, $key, $value) = @_;
    my ($head, $body) = $raw =~ /\A(---\r?\n.*?\r?\n---)(.*)\z/s;
    fail('malformed generated frontmatter') if !defined $head;
    my $count = $head =~ s/^\Q$key\E:[^\r\n]*/$key: $value/mg;
    fail("missing or duplicate generated field: $key") if $count != 1;
    return $head . $body;
}

sub upsert_field {
    my ($raw, $key, $value, $after_key) = @_;
    my ($head, $body) = $raw =~ /\A(---\r?\n.*?)(\r?\n---.*)\z/s;
    fail('malformed frontmatter') if !defined $head;
    if ($head =~ /^\Q$key\E:/m) {
        $head =~ s/^\Q$key\E:[^\r\n]*/$key: $value/m;
        return $head . $body;
    }
    my $eol = ($head =~ /\r\n/) ? "\r\n" : "\n";
    if (defined($after_key) && $head =~ /^\Q$after_key\E:[^\r\n]*/m) {
        $head =~ s/^(\Q$after_key\E:[^\r\n]*)/$1$eol$key: $value/m;
    } else {
        $head .= "$eol$key: $value";
    }
    return $head . $body;
}

sub remove_field {
    my ($raw, $key) = @_;
    my ($head, $body) = $raw =~ /\A(---\r?\n.*?)(\r?\n---.*)\z/s;
    fail('malformed frontmatter') if !defined $head;
    $head =~ s/\r?\n\Q$key\E:[^\r\n]*//mg;
    return $head . $body;
}

sub validate_candidates {
    my ($identity, $map, $require_current) = @_;
    local $READ_OVERLAY = $map;
    my $w = work($identity, 0, 1);
    validate_proposal(proposal_path($identity), 0, 1) if $require_current;
    if ($w->{shape} eq 'standard' && $w->{proposal}{fm}{risk} eq 'R2' && $w->{proposal}{fm}{decision} eq 'approved') {
        validate_design($w->{record}{fm}{design}, 1);
    }
    return $w;
}

sub allocate_spec {
    my ($identity, $requested) = @_;
    return spec_id($requested) if defined $requested;
    my $reserved = tx_reserved_spec($identity, 'create');
    return basename($reserved) if defined $reserved;
    fs_check_dir('docs/specs', 'specs root');
    opendir(my $dh, 'docs/specs') or fail('cannot allocate spec');
    my @names = readdir $dh;
    closedir $dh;
    my $max = 0;
    for (@names) { $max = $1 if /\A([0-9]{3,4})-/ && $1 > $max; }
    fail('spec number space exhausted') if $max >= 9999;
    my ($slug) = $identity =~ /\ASP-[0-9]{8}-(.+)\z/;
    return sprintf('%03d-%s', $max + 1, $slug);
}

sub normalize_truth_refs {
    my ($raw_refs, $single) = @_;
    my @list = ref($raw_refs) eq 'ARRAY' ? @$raw_refs : (defined($single) ? ($single) : ());
    my (%seen, @out);
    for my $r (@list) {
        fail("invalid truth-ref path (expected docs/sot/...md): $r") if !defined($r) || $r !~ m{\Adocs/sot/[A-Za-z0-9._/-]+\.md\z};
        fail("duplicate truth-ref: $r") if $seen{$r}++;
        push @out, $r;
    }
    return \@out;
}

sub action_validate {
    my (%a) = @_;
    my $mode = $a{ready} ? 'ready' : 'structure';
    if (defined $a{proposal}) {
        my $w = work($a{proposal}, $a{ready});
        return { schema_version => 1, action => 'validate', state => 'valid', mode => $mode, %{ public_work($w) } };
    }
    tx_assert_no_pending();
    validate_layout();
    if ($a{ready} && -d 'docs/proposals') {
        opendir(my $dh, 'docs/proposals') or fail('cannot list proposals');
        my @names = sort grep { /^SP-.*\.md$/ } readdir $dh;
        closedir $dh;
        for my $name (@names) {
            my $p = validate_proposal("docs/proposals/$name", 1, 0);
            work($p->{fm}{id}, 1) if !$p->{legacy};
        }
    }
    return { schema_version => 1, action => 'validate', state => 'valid', mode => $mode };
}

sub action_create {
    my (%a) = @_;
    my $identity = valid_id($a{id});
    my $shape = $a{shape} // 'standard';
    my $risk = $a{risk} // 'R1';
    fail('shape must be compact or standard') if $shape !~ /\A(?:compact|standard)\z/;
    fail('risk must be R1 or R2') if $risk !~ /\AR[12]\z/;
    fail('compact does not allocate a spec') if $shape eq 'compact' && defined $a{spec};
    my $refs = normalize_truth_refs($a{truth_refs}, $a{truth_ref});
    fail('R1 does not bind a new Truth file') if $risk eq 'R1' && @$refs;
    fail('R2 creation requires --truth-ref docs/sot/...md') if $risk eq 'R2' && !@$refs;
    return locked(sub {
        tx_recover($identity);
        my $path = proposal_path($identity);
        if (exists_leaf($path)) {
            my $w = work($identity, 0);
            fail('existing identity has a different shape or risk') if $w->{shape} ne $shape || $w->{proposal}{fm}{risk} ne $risk;
            fail('existing identity has a different spec') if defined($a{spec}) && $a{spec} ne ($w->{spec} // '');
            if (@$refs) {
                my $existing_refs = $w->{proposal}{truth_refs} || [ $w->{proposal}{fm}{truth_ref} ];
                fail('existing identity has a different Truth target') if join("\0", @$refs) ne join("\0", @$existing_refs);
            }
            return { schema_version => 1, action => 'create', state => 'existing', idempotent => JSON::PP::true, %{ public_work($w) } };
        }
        fs_check_dir('docs/proposals', 'proposal root');
        my (%map, @entries, $spec);
        if ($shape eq 'compact') {
            $map{$path} = template('COMPACT_SP_TEMPLATE.md', $identity);
            if ($risk eq 'R2') {
                for my $pair ([ risk => 'R2' ], [ status => 'proposed' ], [ decision => 'pending' ], [ truth_ref => $refs->[0] ], [ work_status => 'planned' ]) {
                    $map{$path} = field($map{$path}, @$pair);
                }
                if (@$refs > 1) {
                    $map{$path} = upsert_field($map{$path}, 'truth_refs', yaml_list($refs), 'truth_digest');
                    $map{$path} = upsert_field($map{$path}, 'truth_digests', 'none', 'truth_refs');
                }
            }
        } else {
            $spec = allocate_spec($identity, $a{spec});
            my $dir = "docs/specs/$spec";
            fail("spec directory already exists: $dir") if exists_leaf($dir);
            $map{$path} = template('SP_TEMPLATE.md', $identity, $spec);
            if ($risk eq 'R2') {
                for my $pair ([ risk => 'R2' ], [ status => 'proposed' ], [ decision => 'pending' ], [ truth_ref => $refs->[0] ]) {
                    $map{$path} = field($map{$path}, @$pair);
                }
                if (@$refs > 1) {
                    $map{$path} = upsert_field($map{$path}, 'truth_refs', yaml_list($refs), 'truth_digest');
                    $map{$path} = upsert_field($map{$path}, 'truth_digests', 'none', 'truth_refs');
                }
            }
            $map{"$dir/design.md"} = template('design.md', $identity, $spec);
            $map{"$dir/tasks.md"}  = template('tasks.md', $identity, $spec);
            push @entries, map { { path => $_, after => $map{$_} } } ("$dir/design.md", "$dir/tasks.md");
        }
        push @entries, { path => $path, after => $map{$path} };
        validate_candidates($identity, \%map);
        tx_run(
            action      => 'create',
            proposal_id => $identity,
            defined($spec) ? (specs_ref => "docs/specs/$spec") : (),
            entries     => \@entries,
            validate    => sub { validate_candidates($identity, {}) },
        );
        my $w = work($identity, 0);
        return { schema_version => 1, action => 'create', state => 'created', %{ public_work($w) } };
    });
}

sub action_bind_truth {
    my (%a) = @_;
    my $identity = valid_id($a{proposal});
    my $decision_ref = $a{decision_ref};
    fail('bind-truth requires --decision-ref REF')
        if !defined($decision_ref) || $decision_ref eq '' || length($decision_ref) > 512 || $decision_ref =~ /[\x00-\x1f\x7f]/;
    fail('bind-truth decision-ref must be a concrete user decision reference')
        if lc($decision_ref) =~ /\A(?:none|pending|not_required|unknown)\z/;
    my $override_refs = normalize_truth_refs($a{truth_refs}, $a{truth_ref});
    return locked(sub {
        tx_recover($identity);
        my $w = work($identity, 0);
        my $p = $w->{proposal};
        fail('bind-truth applies to R2 proposals only') if $p->{fm}{risk} ne 'R2';
        fail('cannot rebind a completed record') if $w->{status} eq 'completed';
        my $refs = @$override_refs ? $override_refs : ($p->{truth_refs} || [ $p->{fm}{truth_ref} ]);
        fail('bind-truth requires at least one docs/sot/...md target') if !@$refs;

        my $manifest = read_safe('docs/sot/manifest.yaml', 'Truth manifest');
        my (@digests, @bound);
        for my $tref (@$refs) {
            fail("bind-truth cannot target cold history: $tref") if $tref =~ m{(?:\A|/)_history(?:/|\z)|(?:_HISTORY|/history)\.md\z}i;
            my $bytes = read_safe($tref, 'Truth');
            my $actual = sha256_hex($bytes);
            my ($declared) = $manifest =~ /^\s*-\s+path:\s*"\Q$tref\E"\s*\n\s+sha256:\s*"([0-9a-f]{64})"\s*$/m;
            fail("Truth file is not indexed by docs/sot/manifest.yaml: $tref; run p2t2c sot sync first") if !defined $declared;
            fail("SOT manifest digest is stale for $tref; run p2t2c sot sync first") if $declared ne $actual;
            push @digests, $actual;
            push @bound, { path => $tref, sha256 => $actual };
        }

        my $updated = $p->{raw};
        $updated = field($updated, 'status', 'approved');
        $updated = field($updated, 'decision', 'approved');
        $updated = field($updated, 'decision_ref', $decision_ref);
        $updated = field($updated, 'truth_ref', $refs->[0]);
        $updated = field($updated, 'truth_digest', $digests[0]);
        if (@$refs > 1) {
            $updated = upsert_field($updated, 'truth_refs', yaml_list($refs), 'truth_digest');
            $updated = upsert_field($updated, 'truth_digests', yaml_list(\@digests), 'truth_refs');
        } else {
            $updated = remove_field($updated, 'truth_refs');
            $updated = remove_field($updated, 'truth_digests');
        }
        if ($w->{shape} eq 'compact' && $p->{fm}{work_status} eq 'planned') {
            $updated = field($updated, 'work_status', 'in_progress');
        }
        my %map = ($p->{path} => $updated);
        validate_candidates($identity, \%map, 1);
        tx_run(
            action      => 'bind_truth',
            proposal_id => $identity,
            entries     => [ { path => $p->{path}, before => $p->{raw}, after => $updated } ],
            validate    => sub { validate_candidates($identity, {}, 1) },
        );
        my $after = work($identity, 0);
        return { schema_version => 1, action => 'bind-truth', state => 'bound', bound_truth => \@bound, %{ public_work($after) } };
    });
}

sub action_archive {
    my (%a) = @_;
    fail('record-digest must be a SHA-256') if defined($a{record_digest}) && $a{record_digest} !~ $DIGEST;
    fail('choose exactly one of --proposal or --spec') if (defined($a{proposal}) ? 1 : 0) + (defined($a{spec}) ? 1 : 0) != 1;
    valid_id($a{proposal}) if defined $a{proposal};
    spec_id($a{spec}) if defined $a{spec};
    return locked(sub {
        my $identity = $a{proposal};
        if (defined $a{spec}) {
            my $path = "docs/specs/$a{spec}/tasks.md";
            recover_standard_archive($path);
            my ($fm) = frontmatter($path);
            ($identity) = ($fm->{proposal} // '') =~ m{\Adocs/proposals/(SP-[0-9]{8}-[a-z0-9]+(?:-[a-z0-9]+)*)\.md\z};
            valid_id($identity);
        }
        tx_recover($identity);
        my $proposal = validate_proposal(proposal_path($identity), 0, 0);
        if ($proposal->{shape} eq 'standard') {
            my $dir = $proposal->{fm}{specs_ref};
            my $design = validate_design("$dir/design.md", 0);
            fail('proposal/design ownership mismatch') if $design->{fm}{proposal} ne $proposal->{path};
            recover_standard_archive("$dir/tasks.md");
        }
        my $w = work($identity, 1);
        fail('main record changed after external acceptance checks')
            if defined($a{record_digest}) && sha256_hex($w->{record}{raw}) ne $a{record_digest};
        if ($w->{shape} eq 'standard') {
            fail('spec/proposal identity mismatch') if defined($a{spec}) && $w->{spec} ne $a{spec};
            my $out = archive_spec($w->{spec}, $a{record_digest});
            return $out if defined $a{spec};
            return { %$out, %{ public_work(work($identity, 1)) } };
        }
        fail('compact has no spec; use --proposal') if defined $a{spec};
        my $result = {
            schema_version => 1,
            action         => 'archive',
            state          => 'completed',
            tests          => $w->{record}{completion}{Tests},
            verify         => $w->{record}{completion}{Verify},
        };
        return { %$result, %{ public_work($w) }, idempotent => JSON::PP::true } if $w->{status} eq 'completed';
        my $updated = field($w->{record}{raw}, 'work_status', 'completed');
        tx_run(
            action      => 'archive',
            proposal_id => $identity,
            entries     => [ { path => $w->{path}, before => $w->{record}{raw}, after => $updated } ],
            validate    => sub { work($identity, 1, 1) },
        );
        return { %$result, %{ public_work(work($identity, 1)) } };
    });
}

sub action_recover {
    my (%a) = @_;
    my $identity = valid_id($a{proposal});
    return locked(sub {
        my $n = tx_recover($identity);
        return {
            schema_version => 1,
            action         => 'recover',
            state          => $n ? 'recovered' : 'not_applicable',
            proposal       => proposal_path($identity),
            operations     => $n,
        };
    });
}

sub runtime_capabilities {
    my ($runtime) = @_;
    fail('runtime directory is required') if !defined($runtime) || !-d $runtime || -l $runtime;
    my $supports_compact = 0;
    my $supports_compact_r2 = 0;
    my $supports_standard = (-f "$runtime/.p2t2c/lib/P2T2C/Documents.pm")
        && (-f "$runtime/.p2t2c/bin/p2t2c_documents.pl" || -f "$runtime/.p2t2c/bin/p2t2c");
    my $manifest = "$runtime/.p2t2c/manifest.yaml";
    if (-f $manifest && !-l $manifest) {
        open my $fh, '<', $manifest or fail('cannot read runtime capabilities');
        local $/;
        my $raw = <$fh> // '';
        close $fh;
        $supports_standard   = 1 if $raw =~ /^  (?:document_formats: "[^"\n]*standard-v1[^"\n]*"|new_work_profile: "p2t2c-core-v1")\s*$/m;
        $supports_compact    = 1 if $raw =~ /^  document_formats: "standard-v1,compact-v2"\s*$/m;
        $supports_compact_r2 = 1 if $raw =~ /^  compact_status: "stable"\s*$/m;
    }
    return {
        standard   => $supports_standard ? 1 : 0,
        compact    => $supports_compact ? 1 : 0,
        compact_r2 => $supports_compact_r2 ? 1 : 0,
    };
}

sub assert_runtime_compatible {
    my ($runtime) = @_;
    tx_assert_no_pending();
    my $cap = runtime_capabilities($runtime);
    my @blocked;
    if (-d 'docs/proposals') {
        opendir(my $dh, 'docs/proposals') or fail('cannot inspect formats for downgrade');
        my @names = sort grep { /^SP-.*\.md$/ } readdir $dh;
        closedir $dh;
        for my $name (@names) {
            my $path = "docs/proposals/$name";
            my $p = validate_proposal($path, 1, 0);
            next if $p->{legacy};
            my $needs_v1  = $p->{fm}{schema_version} eq '1' && !$cap->{standard};
            my $needs_v2  = $p->{fm}{schema_version} eq '2' && !$cap->{compact};
            my $needs_018 = !$cap->{compact_r2} && (
                ($p->{fm}{schema_version} eq '2' && $p->{fm}{risk} eq 'R2')
                || (ref($p->{truth_refs}) eq 'ARRAY' && @{ $p->{truth_refs} })
            );
            push @blocked, $path if $needs_v1 || $needs_v2 || $needs_018;
        }
    }
    fail('target runtime cannot read these records (completed included): ' . join(', ', @blocked)) if @blocked;
    return 1;
}

# ---------------------------------------------------------------------------
# Pure Core + SOT Integrity Checker (replaces legacy Checker.pm + evidence.pl)
# ---------------------------------------------------------------------------

sub _raw_file {
    my ($path) = @_;
    return undef if !-f $path || -l $path;
    open my $fh, '<:raw', $path or return undef;
    local $/;
    my $raw = <$fh> // '';
    close $fh;
    return $raw;
}

sub _list_files {
    my ($root, $test) = @_;
    my @files;
    return @files if !-d $root;
    File::Find::find({
        no_chdir => 1,
        wanted   => sub {
            my $p = $File::Find::name;
            $p =~ s{\A\./}{};
            push @files, $p if -f $File::Find::name && !-l $File::Find::name && $test->($p);
        },
    }, $root);
    return sort @files;
}

sub check_project {
    my (%opts) = @_;
    my $root = $opts{root} // '.';
    require P2T2C::SOT;
    my (@errors, @warnings);
    my $err  = sub { push @errors, $_[0] };
    my $warn = sub { push @warnings, $_[0] };
    my $phrase = sub {
        my ($file, $text) = @_;
        my $raw = _raw_file($file);
        return if !defined $raw;
        $err->("$file missing phrase: $text") if index($raw, $text) < 0;
    };

    # 1. Managed file inventory
    my $manifest = '.p2t2c/managed-files.txt';
    my $mraw = _raw_file($manifest);
    my @required;
    if (!defined $mraw) {
        $err->("missing managed file manifest: $manifest");
    } else {
        for my $line (split /\r?\n/, $mraw) {
            next if $line =~ /^\s*(?:#.*)?$/;
            $line =~ s/^\s+|\s+$//g;
            if ($line =~ m{\A/|(?:\A|/)\.\.(?:/|\z)|//}) {
                $err->("$manifest contains unsafe path: $line");
                next;
            }
            push @required, $line;
        }
    }
    $err->("$manifest contains no managed paths") if !@required;
    $err->("missing required file: $_") for grep { !-f $_ || -l $_ } @required;

    # 2. Version, core manifest contract, and localized entrypoints
    $phrase->('.p2t2c/VERSION', '0.20.0');
    $phrase->('.p2t2c/manifest.yaml', 'version: "0.20.0"');
    $phrase->('.p2t2c/manifest.yaml', 'document_formats: "standard-v1,compact-v2"');
    $phrase->('.p2t2c/manifest.yaml', 'default_shape: "standard"');
    $phrase->('.p2t2c/manifest.yaml', 'compact_status: "stable"');
    $phrase->('docs/sot/manifest.yaml', 'truth_root: "docs/sot"');
    $phrase->('docs/sot/governance/P2T2C_GOVERNANCE.md', 'RULE-GOV-009');
    $phrase->('docs/sot/governance/P2T2C_GOVERNANCE.md', 'RULE-GOV-018');

    my $sot_raw = _raw_file('docs/sot/manifest.yaml') // '';
    my $language = '';
    $language = $1 if $sot_raw =~ /^language:\s*"?([^"\s]+)"?/m;
    if ($language eq 'en-US') {
        $phrase->('P2T2C_README.md', 'Core Workflow');
        $phrase->('P2T2C_AGENTS.md', 'AI Entry');
    } elsif ($language eq 'zh-CN') {
        $phrase->('P2T2C_README.md', '核心工作流');
        $phrase->('P2T2C_AGENTS.md', 'AI 入口');
    } else {
        $err->("unknown docs/sot/manifest.yaml language: $language");
    }

    # 3. Project-owned config sanity check (when present)
    if (-e '.p2t2c/project_config.yaml' || -l '.p2t2c/project_config.yaml') {
        my $cfg_ok = eval {
            my $cfg = read_safe('.p2t2c/project_config.yaml', 'project configuration');
            fail('.p2t2c/project_config.yaml must not contain tab indentation') if $cfg =~ /^\t/m;
            fail('.p2t2c/project_config.yaml must declare workflow or project section')
                if $cfg !~ /^(?:project|workflow):/m;
            1;
        };
        if (!$cfg_ok) {
            my $e = $@;
            $e =~ s/^ERROR: documents:\s*//;
            $e =~ s/\s+\z//;
            $err->("invalid project configuration: $e");
        }
    }

    # 4. Core document layout (proposals + specs)
    my $core_ok = eval { validate_layout(); 1 };
    if (!$core_ok) {
        my $e = $@;
        $e =~ s/^ERROR: documents:\s*//;
        $e =~ s/\s+\z//;
        $err->("invalid core document layout: $e");
    }

    # 5. Truth manifest validation
    $err->('docs/sot/manifest.yaml schema_version must be 1') if $sot_raw !~ /^schema_version:\s*1\s*$/m;
    $err->('docs/sot/manifest.yaml workflow is required') if $sot_raw !~ /^workflow:\s*"[^"]+"\s*$/m;
    $err->('docs/sot/manifest.yaml truth_root must be docs/sot') if $sot_raw !~ /^truth_root:\s*"docs\/sot"\s*$/m;
    my @blocks = $sot_raw =~ /(?:^|\n)  - path:\s*"([^"]+)"\n    sha256:\s*"([0-9a-f]{64})"\n    rule_ids:\s*\[([^\]]*)\]/g;
    my %declared_truth;
    for (my $i = 0; $i < @blocks; $i += 3) {
        my ($path, $declared, $ids_raw) = @blocks[$i .. $i + 2];
        $declared_truth{$path} = 1;
        if (!-f $path || -l $path) {
            $err->("docs/sot/manifest.yaml references missing or unsafe Truth: $path");
            next;
        }
        my $bytes = _raw_file($path) // '';
        $err->("docs/sot/manifest.yaml digest mismatch for $path") if sha256_hex($bytes) ne $declared;
        my $decoded = P2T2C::SOT::decode_utf8_safe($bytes);
        my $defs = P2T2C::SOT::extract_definitions($decoded);
        no warnings 'once';
        my @declared_ids = sort($ids_raw =~ /"($P2T2C::SOT::RULE_ID_RE)"/g);
        my @actual_ids = sort(@{ $defs->{rules} });
        $err->("docs/sot/manifest.yaml rule_ids mismatch for $path") if join("\0", @declared_ids) ne join("\0", @actual_ids);
        my ($truth_block) = $sot_raw =~ /(^  - path:\s*"\Q$path\E"\s*\n.*?)(?=^  - path:|^adrs:|^cold_roots:|\z)/ms;
        my ($decision_raw) = ($truth_block // '') =~ /^\s*decision_ids:\s*\[([^\]]*)\]/m;
        my @declared_decisions = sort(($decision_raw // '') =~ /"($P2T2C::SOT::DEC_ID_RE)"/g);
        my @actual_decisions = sort(@{ $defs->{decisions} });
        $err->("docs/sot/manifest.yaml decision_ids mismatch for $path") if join("\0", @declared_decisions) ne join("\0", @actual_decisions);
        my ($inv_raw) = ($truth_block // '') =~ /^\s*invariant_ids:\s*\[([^\]]*)\]/m;
        if (defined $inv_raw) {
            my @declared_invs = sort(($inv_raw // '') =~ /"($P2T2C::SOT::INV_ID_RE)"/g);
            my @actual_invs = sort(@{ $defs->{invariants} });
            $err->("docs/sot/manifest.yaml invariant_ids mismatch for $path") if join("\0", @declared_invs) ne join("\0", @actual_invs);
        }
        if (($truth_block // '') =~ /^\s*kind:\s*"?([^"\s]+)"?\s*$/m) {
            my $kind = $1;
            $err->("docs/sot/manifest.yaml invalid kind '$kind' for $path") if $kind !~ /\A(?:prose|exact_resource)\z/;
        }
        if (($truth_block // '') =~ /^\s*applies_to:\s*(\[[^\n]*\])/m) {
            my $pats = P2T2C::SOT::parse_inline_string_list($1);
            for my $pat (@$pats) {
                $err->("docs/sot/manifest.yaml unsafe applies_to pattern '$pat' for $path")
                    if !defined($pat) || $pat eq '' || $pat =~ m{\A/|(?:\A|/)\.\.(?:/|\z)|//|[\x00-\x1f\x7f]};
            }
        }
        $err->("docs/sot/manifest.yaml topics missing for $path") if ($truth_block // '') !~ /^\s*topics:\s*\[[^\]]*"[^\]]+\]/m;
    }
    $err->('docs/sot/manifest.yaml must declare at least one Truth locator with digest and rule_ids') if !@blocks;
    for my $path (_list_files('docs/sot', sub { $_[0] =~ /\.md\z/ && !P2T2C::SOT::is_cold_history($_[0]) })) {
        next if P2T2C::SOT::is_derived_index_bytes(_raw_file($path));
        $warn->("UNINDEXED_PROJECT_TRUTH: $path") if !$declared_truth{$path};
    }
    my @adrs = $sot_raw =~ /(?:^|\n)  - path:\s*"([^"]+)"\n    id:\s*"([^"]+)"\n    sha256:\s*"([0-9a-f]{64})"\n    status:\s*"([^"]+)"\n    topics:\s*\[([^\]]*)\]/g;
    for (my $i = 0; $i < @adrs; $i += 5) {
        my ($path, $id, $digest, $status, $topics) = @adrs[$i .. $i + 4];
        if (!-f $path || -l $path) {
            $err->("docs/sot/manifest.yaml references missing or unsafe ADR: $path");
            next;
        }
        $err->("docs/sot/manifest.yaml ADR digest mismatch for $path") if sha256_hex(_raw_file($path) // '') ne $digest;
        $err->("docs/sot/manifest.yaml ADR id/path mismatch for $path") if basename($path) !~ /^\Q$id\E(?:-|\.)/;
        $err->("docs/sot/manifest.yaml ADR status invalid for $path") if $status !~ /\A(?:Accepted|Superseded|Deprecated|Proposed)\z/;
        $err->("docs/sot/manifest.yaml ADR topics missing for $path") if $topics !~ /"[^"]+"/;
    }

    # 6. Obsolete locked managed files
    my %locked;
    my $lock_raw = _raw_file('.p2t2c/lock.sha256') // '';
    $locked{$2} = $1 while $lock_raw =~ /^([0-9a-f]{64})\s+(.+)$/mg;
    for my $migration (_list_files('.p2t2c/migrations', sub { $_[0] =~ /\.md\z/ })) {
        my $raw = _raw_file($migration) // '';
        my ($list) = $raw =~ /BEGIN_OBSOLETE_MANAGED\s*\n(.*?)\nEND_OBSOLETE_MANAGED/s;
        next if !defined $list;
        for my $path (split /\r?\n/, $list) {
            next if $path =~ /^\s*(?:```|#|$)/;
            $path =~ s/^\s+|\s+$//g;
            $err->("obsolete locked managed file still exists: $path") if $locked{$path} && -e $path;
        }
    }

    # 7. English monolingual guard (applies to release-managed active docs only, not consumer-owned SOT)
    if ($language eq 'en-US') {
        for my $path (@required) {
            next if !-f $path || $path =~ m{\Adocs/reference/archive(?:/|\z)} || $path =~ m{\Adocs/sot/_history(?:/|\z)};
            next if $path =~ m{\A\.p2t2c/(?:bin|lib)/};
            my $decoded = P2T2C::SOT::decode_utf8_safe(_raw_file($path) // '');
            $err->("English release root contains CJK text in managed docs: $path") if $decoded =~ /\p{Han}/;
        }
    }

    # 8. Core SOT integrity (unique IDs, no dangling active refs, no active Superseded)
    my ($sot_errors, $sot_warnings) = eval { P2T2C::SOT::check_core_integrity($root) };
    if ($@) {
        my $e = $@;
        $e =~ s/^ERROR: sot:\s*//;
        $e =~ s/\s+\z//;
        $err->("SOT integrity scan failed: $e");
    } else {
        $err->($_) for @{ $sot_errors || [] };
        $warn->($_) for @{ $sot_warnings || [] };
    }

    # 9. Advisory notice if unmigrated legacy 0.14.x artifacts exist in a 0.20+ project
    my @legacy_dirs = grep { -d $_ } ('docs/change_packs', 'docs/closure', 'specs');
    my $has_legacy = 0;
    $has_legacy = 1 if grep { m{/(?:CPK-|CR-|spec\.md\z|work\.md\z)} } map { _list_files($_, sub { 1 }) } @legacy_dirs;
    if (-d '.p2t2c/runs') {
        opendir my $rdh, '.p2t2c/runs';
        if ($rdh) {
            $has_legacy = 1 if grep { $_ ne '.' && $_ ne '..' && $_ ne '.gitignore' } readdir $rdh;
            closedir $rdh;
        }
    }
    if ($has_legacy) {
        $warn->('legacy 0.14.x artifacts detected; use legacy-compat/bin/p2t2c_legacy_upgrade.sh to check, close, or archive them');
    }

    return (\@errors, \@warnings);
}

1;
