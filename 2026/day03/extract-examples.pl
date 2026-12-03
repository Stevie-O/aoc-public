#!/usr/bin/perl

my $part;
my $answer;
my $examplenum = 0;
my @rows;
while (<>) {
    my $line = $_;
    chomp;
    if (/^%(\w+)$/) {
        $part = $1;
        $examplenum=0;
        die "need blank line after each map" if @rows;
    }
    elsif (/^(\d+):$/) {
        $answer = $1;
        die "need blank line after each map" if @rows;
    }
    elsif (/^[.#]+$/) {
        push @rows, $line
    }
    elsif (!length) {
        if (@rows) {
            ++$examplenum;
            my $filename = "${part}-example${examplenum}-${answer}.txt";
            open(my $f, '>', $filename);
            print $f @rows;
            print "Wrote: $filename\n";
            
            @rows = ()
        }
    }
    else { die "unexpected input"; }
}
