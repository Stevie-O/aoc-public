#!/usr/bin/env perl
use strict;
use warnings FATAL => 'all';
use v5.20;

use Getopt::Long;

# compile.pl [-o=BASE|-] [-trace] [-labels] [-randomize] [-mapfile=PATH] [-srcmap=PATH] source.intcodeS
#
#   -o=BASE:    if BASE is '-', writes to stdout and preserves old behavior
#               If not specified as "-o=-", defaults to BASE='a'
#               Writes the compiled code to (BASE).intcode
#               Writes the mapfile to (BASE).map
#               Writes the srcmap to (BASE).srcmap
#   -trace: print the code after macro expantions
#   -randomize:  @cpy randomly maps to "add x 0" and "mul y 1", and @jmp randomly uses jf 0 or jt 1
#                useful for puzzle inputs.  a huge pain when writing actual code
#   -mapfile=PATH:   Overrides the default mapfile path
#   -srcmap=PATH:    Overrides the default srcmap path

my %opt;
my $out_path;
die unless GetOptions(\%opt, 'o=s', 'trace', 'labels', 'randomize', 'mapfile=s');

unless (defined $opt{o}) { $opt{o} = 'a'; }
if ($opt{o} ne '-') {
    my $base = $opt{o};
    $out_path = $base . '.intcode';
    unless (defined $opt{mapfile}) { $opt{mapfile} = $base . '.map'; }
    unless (defined $opt{srcmap}) { $opt{srcmap} = $base . '.srcmap'; }
}

my $asm = do { local $/; <> };
my ($bytecode, $label_addr, $linemap) = compile($asm,\%opt);
if ($opt{trace}) {
  warn "\n";
}
if ($opt{labels} || defined $opt{mapfile}) {
  my $mapfile;
  if (!defined $opt{mapfile}) { $mapfile = *STDERR; }
  else { open($mapfile, '>', $opt{mapfile}) or die "can't write to $opt{mapfile}: $!"; }
  print $mapfile "$label_addr->{$_}\t$_\n" for sort { $label_addr->{$a} <=> $label_addr->{$b} || $a cmp $b } keys %$label_addr;
  print $mapfile "\n";
  if (defined $mapfile) { warn "Wrote $opt{mapfile}\n"; }
}

if (defined $opt{srcmap}) {
  my $mapfile;
  open($mapfile, '>', $opt{srcmap}) or die "can't write to $opt{srcmap}: $!";
  print $mapfile map "$_\n", @$linemap;
  warn "Wrote $opt{srcmap}\n";
}


my $out_file;
if (defined $out_path) {
    open($out_file, '>', $out_path) or die "Can't write to $out_path: $!"; 
} else {
    $out_file = *STDOUT;
}

print $out_file join(",", @$bytecode)."\n";

if (defined $out_path) { print "Wrote $out_path\n"; }

sub flipcoin() { !($opt{randomize}) || rand()<.5 }

sub split_vals($) {
    my ($line) = @_;
    my @vals;
    my $ends_in_label = 0;
    $line =~ s/^\s+//;
    while (length $line) {
        die "error during parse of '$line'" unless $line =~ s/^\s*("(?:\\.|[^"\\])+"|'(?:\\.|[^'\\])+'|[^"']\S*)\s*//;
        if ($ends_in_label) {
           $vals[-1] .= $1;
           $ends_in_label = 0; 
        } else {
            push @vals, $1;
            $ends_in_label = $1 =~ /:$/
        }
    }
    #warn "'$_[0]' => ", map("[$_]", @vals), "\n";
    return @vals;
}

sub compile {
  my ($asm, $opt) = @_;
  my @source_line_numbers;

  $opt ||= {};

  my %instr = (
    hlt => { opcode=>99, args=>0, lvals=>[], },
    add => { opcode=> 1, args=>3, lvals=>[0,0,1], },
    mul => { opcode=> 2, args=>3, lvals=>[0,0,1], },
    in  => { opcode=> 3, args=>1, lvals=>[1], },
    out => { opcode=> 4, args=>1, lvals=>[0], },
    jt  => { opcode=> 5, args=>2, lvals=>[0,0], },
    jf  => { opcode=> 6, args=>2, lvals=>[0,0], },
    lt  => { opcode=> 7, args=>3, lvals=>[0,0,1], },
    eq  => { opcode=> 8, args=>3, lvals=>[0,0,1], },
    rbo => { opcode=> 9, args=>1, lvals=>[0], },
  );

  my %str_escape = (
    '\\' => "\\",
    'n'  => "\n",
    'r'  => "\r",
    't'  => "\t",
    '"' => '"',
    "'" => "'",
    's'  => " ", #so tokens like '\s' have no whitespace for regexes like /(\S+)/
  );

  my @compiled;
  #my @lines = grep {/\S/} split(/\n/, $asm);
  my $linenum = 1;
  my @lines = map { [ $linenum++, $_ ] } split /\n/, $asm;

  my %label_addr;
  my %label_defline;
  my %label_mode;
  my %label_uses;
  my %label_linerefs;
  my $label_prefix = "";
  my $current_pattern = "";
  my @local_strings = ();
  my %label_prefix_except;
 
  my %functions;
 
  # added in v5.20 it looks?
  # get_full_label(label) -> label with any prefix added
  my sub get_full_label {
    my $label = $_[0];
    $label = "$label_prefix$label" unless $label_prefix_except{$label};
    $label
  }
  
  my sub resolve_rb_offset_of {
      my $full_label = get_full_label($_[0]);
      my $addr;
      die "label $full_label not a relative-base label" unless 
            defined($addr = $label_addr{$full_label}) and
            ($label_mode{$full_label} || 0) == 2;
      return $addr;
  }

  # sanity checker for @jmp and @call
  my sub jump_target_looks_sane {
     # allow &label or ~offset
     return 1 if $_[0] =~ /^(?:\w+\:)?(?:\&\w+|~-?\d+)$/;
     if ($_[0] =~ /^(?:\w+\:)?(\w+)$/) {
         my $label = get_full_label($1);
         return 1 if exists $label_mode{$label} && $label_mode{$label} == 2;
     }
     return 0;
  }

  my $warn = sub {
    warn "\e[33m[warn]\e[0m $_[0] at line $.\n";
  };

  my $_cur_uid = 0;
  my $gen_uid = sub { ++$_cur_uid };

  my $condjump_microcode = sub {
        my ($name, $cmpinstr, $jmpinstr, $argswap) = @_;
        return sub {
            my ($line) = @_;
            die "\@$name line invalid: $line" unless $line =~ /^\@$name\s+(\S+)\s+(\S+)\s+(\S+)\s*$/;
            my ($cmp1, $cmp2, $target) = ($1, $2, $3);
            my $label = "condresult".$gen_uid->();
            if ($argswap) { ($cmp1, $cmp2) = ($cmp2, $cmp1); }
            return (
                "$cmpinstr $cmp1 $cmp2 $label",
                "$jmpinstr $label:0 $target"
            )
        };
  };

  my %macro = (
    fn => sub {
      my ($line) = @_;
      die '@fn when not in top scope' unless $label_prefix eq '';
      die if %label_prefix_except;

      die "invalid \@fn declaration" unless $line =~ /^\@fn\s+(naked|\d+)\s+(\w+)\(\s*([^\)]*?)\s*\)(?:\s+local\(\s*([^\)]+?)\s*\))?(?:\s+global\(\s*([^\)]+?)\s*\))?\s*$/;
      my ($retnum, $fnname, $arglist, $locallist, $globallist) = ($1, $2, $3, $4, $5);
      my $retaddr_stack = 1;
      # naked functions have no prologue or epilogue
      my $no_stack = ($retnum eq 'naked');
      if ($no_stack) {
          $retnum = 0;
          $retaddr_stack = 0;
      }

      die "duplicate function $fnname" if $functions{$fnname};
      die "function label $fnname is already used elsewhere" if exists $label_addr{$fnname} || exists $label_mode{$fnname};

      $label_addr{$fnname} = @compiled;
      $label_defline{$fnname} = $.;
      @local_strings = ();
      
      my @args    =                       map { lc } split(/\,\s*/, $arglist   );      die "invalid function $fnname arglist"    if grep {!/^(?!\d)\w+$/} @args;
      my @locals  = defined $locallist  ? map { lc } split(/\,\s*/, $locallist ) : (); die "invalid function $fnname locallist"  if grep {!/^(?!\d)\w+$/} @locals;
      my @globals = defined $globallist ? map { lc } split(/\,\s*/, $globallist) : (); die "invalid function $fnname globallist" if grep {!/^(?!\d)\w+$/} @globals;
      
      die "bare functions may not have parameters or locals" if ($no_stack && (@args + @locals));

      my %use_num; $use_num{$_}++ for (@args, @locals, @globals);
      die "duplicate label [", join(' ', grep {$use_num{$_}>1} keys %use_num), "] in \@fn $fnname declaration" if grep {$_>1} values %use_num;

      die if $fnname =~ /__/;
      $label_prefix = "fn_${fnname}__";
      %label_prefix_except = map {$_=>1} (@globals, $fnname);

      # new labels get prefix, but abort if it matches any global
      # label uses get prefix except globals
      # all args become ~-4, ~-3, ...
      # all locals become ..., ~-2, ~-1
      # return0 is ~-4, return1 is ~-3, ...

      my $mk_label = sub {
        my ($label, $addr, $mode) = @_;
        die unless defined $label && defined $addr && defined $mode;
        $label = $label_prefix.$label;
        die "duplicate label $label during function declaration" if exists $label_addr{$label} || exists $label_mode{$label};
        $label_addr{$label} = $addr;
        $label_defline{$label} = $.;
        $label_mode{$label} = $mode;
      };

      # if @args < $retnum, the normal allocation strategy has the return values
      # overlap with the locals, resulting in nonworking code
      my @pad;
      my $pad_marker = \@pad;
      my $needs_padding = @args < $retnum && @locals;
      # this shouldn't break a properly-written program, but it breaks mine. it has to stay off
      # until I figure out what's wrong.
      if (0 and $needs_padding) {
          warn "adding padding to avoid locals collision in $fnname";
          @pad = ($pad_marker) x ($retnum - @args);
      }
      my @stack_vars = (@args, @pad, @locals);
      for (my $i=0; $i<@stack_vars; $i++) {
       # warn "making label $stack_vars[$i] at address ", $i-@stack_vars if $needs_padding;
        $mk_label->($stack_vars[$i], $i-@stack_vars, 2)
            unless ref($stack_vars[$i]) and $stack_vars[$i] == $pad_marker;
      }

      for (my $i=0; $i<$retnum; $i++) {
        #warn "making label return$i at address ", $i-@stack_vars if $needs_padding;
        $mk_label->("return$i", $i-@stack_vars, 2); #this is allowed to reach ~0, ~1, ~2, ...
      }

      my $stack_size = $retaddr_stack + @stack_vars; #retval + stack vars

      $label_addr{$label_prefix . 'auto__stack_size'} = $stack_size;
      $label_mode{$label_prefix . 'auto__stack_size'} = 1; # MUST be constant
      $label_addr{$label_prefix . 'auto__stack_size_inv'} = -$stack_size;
      $label_mode{$label_prefix . 'auto__stack_size_inv'} = 1; # MUST be constant

      $functions{$fnname} = {
        stack_size => $stack_size,
      };

      return () if $stack_size == 0;

      return (
        "rbo $stack_size",
      );
    },
    return => sub {
      die '@return when not in function' unless $label_prefix =~ /^fn_(\w+?)__/;
      my $fnname = $1;
      my $ss = $functions{$fnname}{stack_size};
      die '@return in naked function' unless $ss;
      return (
            "rbo -$ss",
            '@jmp ~0',
      );      
    },
    endfn => sub {
      my ($line) = @_;
      die unless $line eq '@endfn';
      die '@endfn when not in function' unless $label_prefix =~ /^fn_(\w+?)__/;
      my $fnname = $1;
      die "\@endfn during unknown function $fnname" unless $functions{$fnname};
      my $auto_endfn = 'auto__endfn';
      $label_addr{$label_prefix . 'auto__return'} = scalar @compiled
        if $functions{$fnname}{stack_size};
      
      my @epilogue;
      if ($functions{$fnname}{stack_size}) {
        @epilogue = (
            "rbo -$functions{$fnname}{stack_size}",
            '@jmp ~0',
        );
      }
      push @epilogue, @local_strings;
      # note that we force $. because if there are local strings, processing them will
      # mess with the line number
      push @epilogue, [$., "\@__declare_label $label_prefix$auto_endfn"];
      #print STDERR "epilogue length: ", 0 + @epilogue, "\n";
      #print STDERR join(', ', map qq['$_'], @epilogue), "\n";
      push @epilogue, '@__clear_label_prefix';
      return @epilogue;
    },
    __clear_label_prefix => sub {
      $label_prefix = "";
      %label_prefix_except = ();
      return ();
    },
    setpattern => sub {
        my ($line) = @_;
        die "invalid \@setpattern syntax: $line" unless $line =~ /^\@setpattern\s+(\w+)$/;
        $current_pattern = $1;
        return ();
    },
    clearpattern => sub {
        my ($line) = @_;
        die "invalid \@clearpattern syntax: $line" unless $line =~ /^\@clearpattern\s*$/;
        $current_pattern = "";
        return ();
    },
    __declare_label => sub {
        my ($line) = @_;
        die "invalid \@__declare_label syntax: $line" unless $line =~ /^\@__declare_label (\w+)$/;
        #print STDERR "declaring label $1\n";
        die "duplicate label $1" if exists $label_addr{$1};
        $label_addr{$1} = scalar @compiled;
        $label_defline{$1} = $.;
        return ();
    },
    callt => sub {
      my ($line) = @_;
      die "invalid \@callt syntax: $line" unless $line =~ /^\@callt\s+(\S+\s+)*(\S+)\s*$/;
      my $fullexpr = "$1$2";
      my $fnexpr = $2;
      $warn->("\@callt: $fnexpr is not an address") unless jump_target_looks_sane($fnexpr);
      my $ret_label = "retaddr".$gen_uid->();
      return (
        "\@cpy &$ret_label ~0",
        "jt $fullexpr",
        "$ret_label:",
      );
    },
    callf => sub {
      my ($line) = @_;
      die "invalid \@callt syntax: $line" unless $line =~ /^\@callf\s+(\S+\s+)*(\S+)\s*$/;
      my $fullexpr = "$1$2";
      my $fnexpr = $2;
      $warn->("\@callt: $fnexpr is not an address") unless jump_target_looks_sane($fnexpr);
      my $ret_label = "retaddr".$gen_uid->();
      return (
        "\@cpy &$ret_label ~0",
        "jf $fullexpr",
        "$ret_label:",
      );
    },
    calljmp => sub {
      # call a function, then after it returns, jump to the specified address
      # @calljmp &function &return-to
      my ($line) = @_;
      die "invalid \@calljmp syntax (expected '\@calljmp &destination &return_to'): $line"  unless $line =~ /^\@calljmp\s+(\S+)\s+(\S+)\s*$/;
      my $fnexpr = $1;
      my $raexpr = $2;
      # TODO: set things up so the compiler warns if your return-to is a function
      # and your destination *isn't*
      $warn->("\@calljmp destination $fnexpr is not an address") unless jump_target_looks_sane($fnexpr);
      $warn->("\@calljmp return-to $raexpr is not an address") unless jump_target_looks_sane($raexpr);
      return (
        "\@cpy $raexpr ~0",
        "\@jmp $fnexpr",
      );
    },
    call => sub {
      my ($line) = @_;
      die "invalid \@call syntax: $line"  unless $line =~ /^\@call\s+(\S+)\s*$/;
      my $fnexpr = $1;
      $warn->("\@call $fnexpr is not an address") unless jump_target_looks_sane($fnexpr);
      my $ret_label = "retaddr".$gen_uid->();
      return (
        "\@cpy &$ret_label ~0",
        "\@jmp $fnexpr",
        "$ret_label:",
      );
    },
    cpy => sub {
      my ($line) = @_;
      die "\@cpy line invalid: $line" unless $line =~ /^\@cpy\s+(\S+)\s+(\S+)\s*$/;
      my ($src, $dst) = ($1, $2);
      my ($op, $arg) = flipcoin() ? ("add",0) : ("mul",1);
      return flipcoin() ? "$op $src $arg $dst" : "$op $arg $src $dst";
    },
    jmp => sub {
      my ($line) = @_;
      die unless $line =~ /^\@jmp\s+(\S+)\s*$/;
      my ($addr) = ($1);
      my ($op, $arg) = flipcoin() ? ("jt",1) : ("jf",0);
      return "$op $arg $addr";
    },
    localraw => sub {
      my ($line) = @_;
      die '@localraw when not in function' unless $label_prefix =~ /^fn_(\w+?)__/;
      my $raw_line = $line;
      $raw_line =~ s/^\@localraw/\@raw/ or die "error in \@localraw line";
      push @local_strings, [$., $raw_line];
      return ();
    },
    localstr => sub {
      my ($line) = @_;
      die '@localstr when not in function' unless $label_prefix =~ /^fn_(\w+?)__/;
      die "invalid localstring macro: $line" unless $line =~ /^\@localstr\s+(?:(\w+)\:\s*)?\"(.*?)\"\s*$/;
      my ($label, $str) = ($1,$2);
      $str =~ s#\\(.)#$str_escape{$1} // die "unknown str escape for $1"#ge;
      die "\@localstr needs a label" unless defined $label;
      my $raw_line = '@raw '.(defined $label ? "$label:" : "").join(" ", length($str), map {ord($_)} split(//,$str));
      push @local_strings, [$., $raw_line];
      return ();
    },
    zstr => sub {
      my ($line, $needs_label) = @_;
      die "invalid string macro: $line" unless $line =~ /^\@zstr\s+(?:(\w+)\:\s*)?\"(.*?)\"\s*$/;
      my ($label, $str) = ($1,$2);
      $str =~ s#\\(.)#$str_escape{$1} // die "unknown str escape for $1"#ge;
      
      return '@raw '.(defined $label ? "$label:" : "").join(" ", map({ord($_)} split(//,$str)), 0);
    },
    str => sub {
      my ($line) = @_;
      die "invalid string macro: $line" unless $line =~ /^\@str\s+(?:(\w+)\:\s*)?\"(.*?)\"\s*$/;
      my ($label, $str) = ($1,$2);
      $str =~ s#\\(.)#$str_escape{$1} // die "unknown str escape for $1"#ge;
      
      return '@raw '.(defined $label ? "$label:" : "").join(" ", length($str), map {ord($_)} split(//,$str));
    },
    jeq => $condjump_microcode->('jeq', 'eq', 'jt', 0), # jump if a=b
    jne => $condjump_microcode->('jne', 'eq', 'jf', 0), # jump if not (a=b)

    jlt => $condjump_microcode->('jlt', 'lt', 'jt', 0), # jump if a<b
    jgt => $condjump_microcode->('jgt', 'lt', 'jt', 1), # jump if (a>b) means jump if (b<a)

    jge => $condjump_microcode->('jge', 'lt', 'jf', 0), # jump if not(a<b)
    jle => $condjump_microcode->('jle', 'lt', 'jf', 1), # jump if (a <= b) means jump if (b >= a)
  );

  for (my $line_i=0; $line_i<@lines; $line_i++) {
    my $line = $lines[$line_i];
    if (ref $line eq 'ARRAY') {
        $. = $line->[0];
        $line = $line->[1];
    }
    next unless $line =~ /\S/;
    $line =~ s/^\s+|\s+$//g;
    if ($line =~ s/\bPATTERN__/$current_pattern/g) {
           die "PATTERN__ used but no pattern is defined" unless length $current_pattern;
    }
    next if $line =~ /^\s*(?:\#.*?)?$/;

    if ($line =~ /^\@(\w+)/ && $macro{$1}) {
      warn "\e[1;31m$line\e[0m\n" if $opt->{trace};
      splice(@lines, $line_i, 1, $macro{$1}($line));
      # 2025-12-27: if the very last line is a macro that expands to nothing
      # (i.e. __declare_label), we need to stop here
      last if $line_i >= @lines;
      redo;
    }

    warn "\e[36m", sprintf('%6d ', scalar(@compiled)), "$line\e[0m\n" if $opt->{trace};

    # 2026-12-07: it's easier to patch this here than fix every callsite
    $line =~ s/rb_offset_of\((\w+)\)/resolve_rb_offset_of($1)/ge;
    
    #my @in_vals = grep {/\S/} split(/\s+/, $line);
    # ^ just a smidge too simple, unfortunately
    my @in_vals = split_vals($line);
    my @out_vals;

    my $linemode = '';
    if ($in_vals[0] eq '@raw') {
      shift @in_vals;
      $linemode = 'raw';
    }
    elsif ($in_vals[0] eq '@reference') {
      shift @in_vals;
      $linemode = 'reference'
    }

    for (my $i=0; $i<@in_vals; $i++) {
      while ($in_vals[$i] =~ s/^((?!\d)\w+)\://) {
        my $label = lc $1;
        die "attempted declaration of prefix-excepted label $label (probably overlaps predeclared global)" if $label_prefix_except{$label};
        die "double underscore in labels is reserved" if $label =~ /__/;
        $label = "$label_prefix$label";
        die "duplicate label $label" if exists $label_addr{$label};
        $label_addr{$label} = @compiled + $i;
        $label_defline{$label} = $.;
      }
      if ($in_vals[$i] !~ /\S/) {
        shift @in_vals;
        last unless @in_vals;
        redo;
      }
      if ($in_vals[$i] =~ /^(-)?\'(?:([^\'\\])|\\(.))\'$/) {
        my ($neg, $literal, $escaped) = ($1, $2, $3);
        if (defined $literal) {
          $in_vals[$i] = ord($literal);
        } elsif (defined $escaped) {
          die "unknown escape sequence \\$escaped in char" unless exists $str_escape{$escaped};
          $in_vals[$i] = ord($str_escape{$escaped});
        } else {
          die 'unreachable';
        }
        if (defined($neg) && $neg eq '-') { $in_vals[$i] *= -1; }
      }

      if ($i == 0 && $linemode ne 'raw' && $linemode ne 'reference') {
        if ($in_vals[0] =~ /^\-?\d+$/) {
          $warn->("using literal value as opcode with no parameter validation in line: $line");
          $out_vals[$i] = $in_vals[0];
        } elsif ($in_vals[0] =~ /^!__reference\s+(\w+)$/) {
        } else {
          die "unknown instruction $in_vals[0] in line: $line" unless exists $instr{$in_vals[0]};
          die "wrong number of args for instruction $in_vals[0] of line: $line" unless @in_vals == $instr{$in_vals[0]}{args}+1;
          die "wrong length lval definition for instruction $in_vals[0]" unless $instr{$in_vals[0]}{args} == @{$instr{$in_vals[0]}{lvals}};
          $out_vals[$i] = $instr{$in_vals[0]}{opcode};
          
          $warn->("comparing a value with itself in line: $line")
            if ($in_vals[0] =~ /^(?:eq|lt)$/ && $in_vals[1] eq $in_vals[2]);

          $warn->("jump to variable address in line: $line")
          if $in_vals[0] =~ /^j[tf]$/ && !jump_target_looks_sane($in_vals[2]);
        }
      } else {
        my $addr_mode;

        if ($in_vals[$i] =~ /^([\*\~]?)(\-?\d+)$/) {
          my ($mode_str, $val) = ($1, $2);
          $addr_mode = $mode_str eq '*' ? 0 : $mode_str eq '' ? 1 : $mode_str eq '~' ? 2 : die "invalid mode character '$mode_str'";
          $out_vals[$i] = $val;
        } elsif ($in_vals[$i] eq '__LINE__') {
            $addr_mode = 1;
            $out_vals[$i] = $.;
        } elsif ($in_vals[$i] =~ /^([\&\*]?)([a-z_]\w*)$/i) {
          my ($mode_str, $label) = ($1, lc $2);
          my $mode_str_mode = $mode_str eq '*' ? 0 : $mode_str eq '&' ? 1 : $mode_str eq '' ? 1 : $mode_str eq '~' ? 2 : die "invalid mode character '$mode_str'";
          $label = "$label_prefix$label" unless $label_prefix_except{$label};
          if (exists $label_mode{$label}) {
            my $mode_ok = $mode_str eq '' || ($mode_str_mode == 1 && $label_mode{$label} == 1);
            die "mode flag illegal on label $label with defined mode $label_mode{$label}" unless $mode_ok;
            $addr_mode = $label_mode{$label};
          } else {
            $addr_mode = $mode_str eq '&' ? 1 : 0;
          }
          $out_vals[$i] = "LABEL";
          if ($linemode eq 'reference') {
                push @{$label_uses{$label}}, ();
          } else {
            push @{$label_uses{$label}}, @compiled + $i;
          }
          push @{$label_linerefs{$label}}, $.;
        } else {
                print STDERR "in_vals: ", join(', ', map "[$_]", @in_vals), "\n";
          die "unrecognized value <$in_vals[$i]> at index $i of line: $line";
        }

        if ($linemode eq 'raw') {
          die "values must be immediate in raw line: $line" unless $addr_mode == 1;
        } elsif ($linemode eq 'reference') {
            @out_vals = ();
        } else {
          die "immediate value in lval parameter in line: $line" if $addr_mode == 1 && $instr{$in_vals[0]} && $instr{$in_vals[0]}{lvals}[$i-1];
          $out_vals[0] += $addr_mode * 10**($i+1);
        }
      }
    }

    die "instruction $in_vals[0]} produced wrong number of out vals in line: $line" if $linemode ne 'raw' && @in_vals && $instr{$in_vals[0]} && @out_vals != $instr{$in_vals[0]}{args}+1;

    push @compiled, @out_vals;
    push @source_line_numbers, (($.) x @out_vals);
  }

  $label_addr{auto__end} = scalar @compiled;

  my @issues;
  for my $label (keys %label_uses) {
    for my $use_addr (@{$label_uses{$label}}) {
      push @issues, "label $label addr $use_addr somehow outside of compiled bounds" if $use_addr > $#compiled;
      push @issues, "label $label referenced (line " . join(', ', @{$label_linerefs{$label}}) . ") but never defined" unless exists $label_addr{$label};
      $compiled[$use_addr] = $label_addr{$label};
    }
  }
  for my $label (keys %label_addr) {
    push @issues, "label $label defined (line $label_defline{$label}) but never referenced" unless exists $label_uses{$label} || $label =~ /^auto__/ || $label =~ /_auto__/ || $label =~ /(?:^|_)debugbp__/;
  }

  if (@issues) {
    warn map{"- $_\n"} sort @issues;
    die +(scalar @issues)." issue(s) found";
  }

  die if grep {$_ eq 'LABEL'} @compiled;

  return (\@compiled, \%label_addr, \@source_line_numbers);
}
