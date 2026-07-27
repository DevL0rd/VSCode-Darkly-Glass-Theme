#!/usr/bin/env perl

use strict;
use warnings;
use File::Basename qw(dirname);
use File::Spec;
use File::Temp qw(tempfile);
use JSON::PP qw(decode_json);

my $WINDOW_MARKER = '/*darkly-glass:transparent-window*/';
my $BACKING_MARKER = '/*darkly-glass:transparent-backing*/';
my $WORKBENCH_MARKER = '/*darkly-glass:transparent-workbench*/';
my $IDENT = qr/[A-Za-z_\$][A-Za-z0-9_\$]*/;
my $WORKBENCH_PATCH = 'this._win.webContents.on("did-finish-load",()=>{this._win&&!this._win.isDestroyed()&&this._win.webContents.insertCSS(".monaco-workbench{background-color:transparent!important}.monaco-workbench .part.titlebar{background-color:var(--vscode-titleBar-activeBackground)!important}.monaco-workbench .part.titlebar.inactive{background-color:var(--vscode-titleBar-inactiveBackground)!important}",{cssOrigin:"user"}).catch(()=>{})})' . $WORKBENCH_MARKER;

my $mode = 'status';
my $quiet = 0;
my $best_effort = 0;
my @requested_paths;

for my $argument (@ARGV) {
    if ($argument eq '--apply') {
        $mode = 'apply';
    } elsif ($argument eq '--remove') {
        $mode = 'remove';
    } elsif ($argument eq '--status') {
        $mode = 'status';
    } elsif ($argument eq '--all') {
        next;
    } elsif ($argument eq '--quiet') {
        $quiet = 1;
    } elsif ($argument eq '--best-effort') {
        $best_effort = 1;
    } elsif ($argument eq '--help' || $argument eq '-h') {
        print <<'USAGE';
Usage: patch-vscode.pl [--apply|--remove|--status] [--all] [--quiet] [--best-effort] [main.js ...]

Applies, removes, or reports the marked Darkly Glass Electron transparency
patch. With no explicit path, all known Code installation paths are checked.
USAGE
        exit 0;
    } elsif ($argument =~ /^-/) {
        die "Unknown option: $argument\n";
    } else {
        push @requested_paths, $argument;
    }
}

my @known_paths = (
    '/usr/share/code/resources/app/out/main.js',
    '/usr/share/code-insiders/resources/app/out/main.js',
    '/usr/lib/code/out/main.js',
    '/opt/visual-studio-code/resources/app/out/main.js',
    '/opt/visual-studio-code-insiders/resources/app/out/main.js',
);

my @paths = @requested_paths ? @requested_paths : grep { -f $_ } @known_paths;
die "No supported Code main.js installation was found.\n" unless @paths;

my %seen;
@paths = grep { !$seen{$_}++ } @paths;

my $failed = 0;
for my $path (@paths) {
    eval {
        my $status = process_file($path, $mode);
        print "$path: $status\n" unless $quiet;
        1;
    } or do {
        my $error = $@ || 'unknown error';
        chomp $error;
        warn "$path: $error\n";
        $failed = 1;
    };
}

exit($failed && !$best_effort ? 1 : 0);

sub process_file {
    my ($path, $requested_mode) = @_;
    die "File does not exist" unless -f $path;
    die "File is not writable; run through sudo" if $requested_mode ne 'status' && !-w $path;

    refuse_checksum_protected_main($path) if $requested_mode eq 'apply';

    open my $input, '<:raw', $path or die "Unable to read: $!";
    local $/;
    my $source = <$input>;
    close $input or die "Unable to close after reading: $!";

    my $status = source_status($source);
    return $status if $requested_mode eq 'status';

    my $updated = $source;
    if ($requested_mode eq 'apply') {
        return 'already patched' if $status eq 'patched';
        if ($status eq 'workbench-incomplete-patched') {
            $updated = apply_workbench_patch($updated);
        } elsif ($status eq 'legacy-patched') {
            $updated = apply_workbench_patch(normalize_legacy_patch($updated));
        } elsif ($status eq 'unpatched') {
            $updated = apply_patch($updated);
        } else {
            die "Unsupported or partially patched source layout; file was not changed";
        }
        die "Patch verification failed" unless source_status($updated) eq 'patched';
    } elsif ($requested_mode eq 'remove') {
        return 'already unpatched' if $status eq 'unpatched';
        if ($status eq 'patched') {
            $updated = remove_patch($updated);
        } elsif ($status eq 'workbench-incomplete-patched') {
            $updated = remove_workbench_incomplete_patch($updated);
        } elsif ($status eq 'legacy-patched') {
            $updated = remove_legacy_patch($updated);
        } else {
            die "Unsupported or partially patched source layout; file was not changed";
        }
        die "Unpatch verification failed" unless source_status($updated) eq 'unpatched';
    } else {
        die "Unsupported mode: $requested_mode";
    }

    atomic_write($path, $updated);
    return $requested_mode eq 'apply' ? 'patched' : 'unpatched';
}

sub source_status {
    my ($source) = @_;

    my $marked_window = count_matches($source, qr/\{transparent:!0\}\Q$WINDOW_MARKER\E/);
    my $marked_backing = count_matches($source, qr/"#00000000"\Q$BACKING_MARKER\E/);
    my $marked_workbench = count_matches($source, qr/\Q$WORKBENCH_MARKER\E/);
    return 'patched' if $marked_window == 1 && $marked_backing == 1 && $marked_workbench == 1;
    return 'workbench-incomplete-patched' if $marked_window == 1 && $marked_backing == 1 && $marked_workbench == 0;
    return 'unsupported' if $marked_window || $marked_backing || $marked_workbench;

    my $original_window = count_matches(
        $source,
        qr/\.invokeFunction\($IDENT,this\.windowState,void 0,$IDENT\)/,
    );
    my $original_backing = count_matches(
        $source,
        qr/$IDENT\.setBackgroundColor\($IDENT\.colorInfo\.background\)/,
    );
    return 'unpatched' if $original_window == 1 && $original_backing == 1;

    my $legacy_window = count_matches(
        $source,
        qr/\.invokeFunction\($IDENT,this\.windowState,\{transparent:!0\},$IDENT\)/,
    );
    my $legacy_backing = count_matches(
        $source,
        qr/n\.setBackgroundColor\("#00000000"\)/,
    );
    return 'legacy-patched' if $legacy_window == 1 && $legacy_backing == 1;

    return 'unsupported';
}

sub apply_patch {
    my ($source) = @_;

    my $window_count = ($source =~ s~
        (\.invokeFunction\($IDENT,this\.windowState,)void\ 0(,$IDENT\))
    ~$1 . '{transparent:!0}' . $WINDOW_MARKER . $2~gex);
    die "Expected exactly one BrowserWindow options anchor, found $window_count" unless $window_count == 1;

    my $backing_count = ($source =~ s~
        ($IDENT\.setBackgroundColor\()($IDENT\.colorInfo\.background)(\))
    ~$1 . '(' . $2 . ',"#00000000"' . $BACKING_MARKER . ')' . $3~gex);
    die "Expected exactly one native background anchor, found $backing_count" unless $backing_count == 1;

    return apply_workbench_patch($source);
}

sub remove_patch {
    my ($source) = @_;

    $source = remove_workbench_patch($source);

    return remove_workbench_incomplete_patch($source);
}

sub apply_workbench_patch {
    my ($source) = @_;

    my $workbench_count = ($source =~ s~
        (this\._win=new\ $IDENT\.BrowserWindow\($IDENT\))
    ~$1 . ',' . $WORKBENCH_PATCH~gex);
    die "Expected exactly one workbench window anchor, found $workbench_count" unless $workbench_count == 1;

    return $source;
}

sub remove_workbench_patch {
    my ($source) = @_;

    my $workbench_count = ($source =~ s~
        ,\Q$WORKBENCH_PATCH\E
    ~~gx);
    die "Expected exactly one marked workbench patch, found $workbench_count" unless $workbench_count == 1;

    return $source;
}

sub remove_workbench_incomplete_patch {
    my ($source) = @_;

    my $window_count = ($source =~ s~
        (\.invokeFunction\($IDENT,this\.windowState,)\{transparent:!0\}\Q$WINDOW_MARKER\E(,$IDENT\))
    ~$1 . 'void 0' . $2~gex);
    die "Expected exactly one marked BrowserWindow patch, found $window_count" unless $window_count == 1;

    my $backing_count = ($source =~ s~
        (?<setter>$IDENT\.setBackgroundColor\()\((?<background>$IDENT\.colorInfo\.background),"\#00000000"\Q$BACKING_MARKER\E\)\)
    ~$+{setter} . $+{background} . ')'~gex);
    die "Expected exactly one marked native background patch, found $backing_count" unless $backing_count == 1;

    return $source;
}

sub normalize_legacy_patch {
    my ($source) = @_;

    my $window_count = ($source =~ s~
        (\.invokeFunction\($IDENT,this\.windowState,)\{transparent:!0\}(,$IDENT\))
    ~$1 . '{transparent:!0}' . $WINDOW_MARKER . $2~gex);
    die "Expected exactly one legacy BrowserWindow patch, found $window_count" unless $window_count == 1;

    my $backing_count = ($source =~ s~
        n\.setBackgroundColor\("\#00000000"\)
    ~'n.setBackgroundColor((t.colorInfo.background,"#00000000"' . $BACKING_MARKER . '))'~gex);
    die "Expected exactly one known legacy native background patch, found $backing_count" unless $backing_count == 1;

    return $source;
}

sub remove_legacy_patch {
    my ($source) = @_;

    my $window_count = ($source =~ s~
        (\.invokeFunction\($IDENT,this\.windowState,)\{transparent:!0\}(,$IDENT\))
    ~$1 . 'void 0' . $2~gex);
    die "Expected exactly one legacy BrowserWindow patch, found $window_count" unless $window_count == 1;

    my $backing_count = ($source =~ s~
        n\.setBackgroundColor\("\#00000000"\)
    ~'n.setBackgroundColor(t.colorInfo.background)'~gex);
    die "Expected exactly one known legacy native background patch, found $backing_count" unless $backing_count == 1;

    return $source;
}

sub count_matches {
    my ($source, $pattern) = @_;
    my $count = 0;
    $count++ while $source =~ /$pattern/g;
    return $count;
}

sub atomic_write {
    my ($path, $contents) = @_;
    my @metadata = stat($path) or die "Unable to stat target: $!";
    my $directory = dirname($path);
    my ($output, $temporary_path) = tempfile(
        '.darkly-glass-main.XXXXXX',
        DIR => $directory,
        SUFFIX => '.js',
        UNLINK => 0,
    );
    binmode $output;

    eval {
        print {$output} $contents or die "Unable to write temporary file: $!";
        close $output or die "Unable to close temporary file: $!";
        chmod($metadata[2] & 07777, $temporary_path) or die "Unable to preserve mode: $!";
        chown($metadata[4], $metadata[5], $temporary_path) or die "Unable to preserve ownership: $!";
        validate_javascript_if_possible($temporary_path);
        rename($temporary_path, $path) or die "Unable to replace target atomically: $!";
        1;
    } or do {
        my $error = $@ || 'unknown write error';
        unlink $temporary_path if -e $temporary_path;
        die $error;
    };
}

sub validate_javascript_if_possible {
    my ($path) = @_;
    my $node = find_executable('node');
    return unless defined $node;
    my $result = system($node, '--check', $path);
    die "JavaScript syntax validation failed" if $result != 0;
}

sub find_executable {
    my ($name) = @_;
    for my $directory (File::Spec->path()) {
        my $candidate = File::Spec->catfile($directory, $name);
        return $candidate if -f $candidate && -x $candidate;
    }
    return undef;
}

sub refuse_checksum_protected_main {
    my ($main_path) = @_;
    my $out_directory = dirname($main_path);
    my $app_directory = dirname($out_directory);
    my $product_path = File::Spec->catfile($app_directory, 'product.json');
    return unless -f $product_path;

    open my $product_file, '<:raw', $product_path or die "Unable to read product.json: $!";
    local $/;
    my $product_source = <$product_file>;
    close $product_file;

    my $product = eval { decode_json($product_source) };
    return unless $product && ref($product->{checksums}) eq 'HASH';
    if (exists $product->{checksums}->{'main.js'}) {
        die "This Code build checksum-protects out/main.js; refusing to create an integrity warning";
    }
}
