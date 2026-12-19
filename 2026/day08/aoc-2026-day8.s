#!intcode-assembler
jf 0 &start
@raw raw_output: 0 use_dle:1
@raw part2_bias: 100000000000000
start: rbo &seed_chars

####################################################
#
# AOC 2026 Day 8 Intcode Solver (both parts)
#
# This might actually be among the easiest ones this year.
# kind of a tie with day 3.
#
# Input is in ASCII (UTF-32/UCS-4), output is in ASCII (UTF-32/UCS-4).
#
# Features:
#
# - Solves both parts
# - No hard upper limit on seed length
# - O(m log^2 n) with m = password length and n = (offset + password length)
#
# Limitations:
# - 
# - Only supports buttons that do single-digit operations.
# - The input must contain at least one button
# 
# CRs ('\r' aka 13 or 0x0D) in input are completely ignored **EXCEPT** as part of the seed.  No
# carriage returns in your password, sorry.
#
# If the input does not end in a newline, EOF may be reported via any of these means:
#
# - 0x00 (ASCII NUL)
# - 0x1A (Ctrl-Z, ASCII SB; MS-DOS or CPM end-of-file indicator)
# - 0x04 (Ctrl-D, ASCII EOT; Default EOF replacement character on *nix-style TTY drivers)
# - a negative number (`EOF` constant returned by `fgetc`, `getc`, or `getchar`; see `stdio.h`)

##########################
#
# EXECUTION OPTIONS BLOCK - Memory addresses 4-20
#
# CONFIGURATION OPTIONS:
#
# [3]: raw_output: Default 0. 0 = ASCII output for integers. 1 = Output all integers as raw integer values.
# [4]: use_dle:    Default 1. 1 = Prefix all raw integer outputs with a a DLE (0x10) character.
#                             This flag will normally have no effect unless RawOutput is enabled.
# [5]: part2_bias: Default 100000000000000. Input adjustment for part 2

#############################################################################

#############################################################################
#
# Read puzzle input
#

# read "Seed: "
@cpy &seed_match ~1
@call &read_fixed_string

@reference read_seed
# ================== read the seed itself
@fn naked read_seed() global(input_column, input_line, pending_newline, report_unexpected_character, report_unexpected_eof, report_seed_len, seed_len)

read_seed_loop:
# NOTE: works around a limitation of my intcode implementation, which means other implementations might have the same limitation
in in_ch
@cpy in_ch:0 ~0
@jge ~0 32 &input_char
eq ~0 '\n' pending_newline
jt pending_newline &finished_reading
@jlt ~0 0 &got_eof
@jeq ~0 4 &got_eof
@jeq ~0 26 &got_eof
@jeq ~0 '\t' &input_char
@cpy ~0 ~3
# sorry, no control characters in your password. not even vertical tabs or carriage returns
@jmp &bad_seed_char
input_char:
add seed_len 1 seed_len
rbo 1
@jmp &read_seed_loop

bad_seed_char:
add input_column seed_len input_column
seed_is_blank:
# we haven't counted the character we just read
add input_column 1 input_column
@jmp &report_unexpected_character

got_eof:
add input_column seed_len input_column
@jmp &report_unexpected_eof

finished_reading:
@cpy ~0 ~3
jf seed_len &seed_is_blank
@cpy 0 pending_newline
add 1 input_line input_line
@cpy 0 input_column

@endfn

# we'll need this later
mul seed_len -1 seed_len_neg

# read "Password start: "
@cpy &pw_start_match ~1
@call &read_fixed_string

# read an integer followed by a newline
@cpy '\n' ~1
@cpy 0 ~2
@cpy 0 ~3
@cpy 0 ~4
@call &read_unsigned_integer_checked
# input is 1-based
add ~1 -1 password_start 

# read "Password length: "
@cpy &pw_len_match ~1
@call &read_fixed_string

# read an integer followed by a newline OR eof
@cpy '\n' ~1
@cpy 0 ~2
@cpy -1 ~3
@cpy -1 ~4
@call &read_unsigned_integer_checked
@cpy ~1 password_len

#############################################################################
#
# Solve the puzzle & print the results


@cpy &str_part1_prefix ~1
@call &print_string

add password_start 0 ~1
@callt password_len &print_password
out '\n'

@cpy &str_part2_prefix ~1
@call &print_string

add password_start part2_bias ~1
@callt password_len &print_password
out '\n'
hlt

# ------------------------------------------------

#############################################################################
#
# print_password()
#
#   O(m log^2 n) with m=len, n=(start+len)
#   upon return, ~0 is the offset into the seed 
#

@fn 0 print_password(password_start) local(pos, cx) global(seed_chars, password_len, find_password_char)

@cpy password_len cx
@cpy password_start pos

print_next_char:
@cpy pos ~1
@call &find_password_char
add &seed_chars ~1 seed_char_ptr
out seed_char_ptr:*0
add pos 1 pos
add cx -1 cx
jt cx &print_next_char

@endfn

#############################################################################
#
# isqrt(x)
#  PRECONDITION: x>=0
#
# O(log^2 x)
#   
#   returns:
#   ~1 = floor(sqrt(x))
#

@fn 1 isqrt(x) local(ltflag, cand_low, cand_high, tmp) global(divrem_positive)

# life pro tip: unlike 0 and 1, sqrt(2) < 2
lt x 2 ltflag
# NOTE: this relies on x aliasing return0
jt ltflag &auto__return

@cpy x ~1
@cpy 4 ~2
@call &divrem_positive
@call &isqrt
mul ~1 2 cand_low
add cand_low 1 cand_high 
mul cand_high cand_high tmp
lt x tmp ltflag
eq ltflag 0 ltflag
add cand_low ltflag return0
@endfn

#############################################################################
#
# invert_triangle(x)
#  PRECONDITION: x>=0
#   find the triangle number that x belongs to
#
# O(log^2 x + log x) => O(log^2 x)
#   
#   returns:
#   ~1 = largest n such that n(n+1)/2 <= x

@fn 1 invert_triangle(x) local(rad, inexact) global(divrem_positive, isqrt)

mul x 8 rad
add rad 1 rad
@cpy rad ~1
@call &isqrt
mul ~1 ~1 ~2
lt ~2 rad inexact
add ~1 inexact ~1
@cpy 2 ~2
@call &divrem_positive
@cpy ~1 return0

@endfn

#############################################################################
#
# find_password_char(pos)
#  PRECONDITION: x>=0
#
#   find the offset into the seed where @pos comes from
#
#   O(log^2 x) (from the top-level invert_triangle)
#   
#   returns:
#   ~1 = offset into the seed
@fn 1 find_password_char(pos) local(copy_index, range_start_pos, offset, tmp) global(seed_len, seed_len_neg, invert_triangle, divrem_positive)

# this relies on pos aliasing return0
@jlt pos seed_len &auto__return

seek_again:

add pos 1 ~1
add ~1 seed_len_neg ~1
@call &invert_triangle
add ~1 -1 copy_index
mul ~1 copy_index ~1
@cpy 2 ~2
@call &divrem_positive
add ~1 seed_len range_start_pos
mul range_start_pos -1 range_start_pos
add pos range_start_pos offset
mul offset -1 offset
mul copy_index 2 tmp
add tmp offset pos

@jge pos seed_len &seek_again

@reference return0

@endfn


#############################################################################
#
# read_fixed_string(str_address)
#
# Read the exact string supplied, or report an invalid character & abort.
#
# NOTE: will not adjust input_line properly if the string contains embedded newlines

@fn 0 read_fixed_string(address) local(expected, in_ch, len, nleft) global(report_unexpected_character, report_unexpected_eof, prev_line_column, input_line, input_column, pending_newline)

@cpy address read_len_ptr
@cpy read_len_ptr:*0 len
# we're going to read this many characters
add input_column len input_column

mul len -1 nleft
add read_len_ptr 1 read_ptr
read_loop:
in in_ch
eq in_ch read_ptr:*0 expected
add nleft 1 nleft
jf expected &mismatch
add read_ptr 1 read_ptr
jt nleft &read_loop
@jmp &auto__return

mismatch:
add input_column nleft input_column
@jle in_ch 0 &report_unexpected_eof
@jeq in_ch 4 &report_unexpected_eof
@jeq in_ch 26 &report_unexpected_eof
eq in_ch '\n' pending_newline
@cpy in_ch ~3
@jmp &report_unexpected_character

@endfn

#!intcode-include
############################################################################################
# name: read_unsigned_integer_checked.lib
# version: 20261218-0001
# requires: output.lib input_vars.lib

#############################################################################
#
# read_unsigned_integer_checked(expected_terminator, empty_mode, newline_mode, eof_mode)
#
# Read an unsigned integer from stdin, doing additional validation
#
# expected_terminator (~1): the character that is expected to terminate the number
# empty_mode          (~2): behavior if no characters are read
#       0 = zero-length input is invalid. even if the expected terminator is read, it counts as unexpected.
#       1 = zero-length input is valid, the returned value is zero
# newline_mode        (~2): behavior if terminated by '\n'
#       set to -1 if expected_terminator is '\n' and eof_mode is -1
#       0 = newline is invalid and will be treated as any other invalid character
#       1 = newline is valid if and only if it was the only character read
#      -1 = newline is a valid alternate to expected_terminator
# eof_mode            (~3): behavior if terminated by EOF
#      -1 = treat EOF as newline
#       0 = EOF is invalid and will generate an "unexpected EOF"
#       1 = EOF is valid if it was read immediately
#
# Return values:
#       ~1 = the value that was read (or 0 if no digits were read, but the read was still considered successful)
#       ~2 = 1 if a value was successfully read
#            0 if a blank input was successfully read (if empty_mode=0, this can only happen if newline_mode=1 or eof_mode=0 and we got newline/EOF)
#           -1 if a value was successfully read and terminated by a newline instead of expected_terminator
#           -2 if a value was successfully read and terminated by an EOF instead of expected_terminator

@fn 2 read_unsigned_integer_checked(expected_terminator, empty_mode, newline_mode, eof_mode) local(status) global(read_unsigned_integer, report_unexpected_character, report_unexpected_eof)

@call &read_unsigned_integer
# set status to 1 if we read a value, else 0
lt 0 ~2 status
@jeq ~3 expected_terminator &got_expected_terminator
@jeq ~3 '\n' &got_newline
jf ~3 &got_eof
# we didn't get the expected terminator, a newline, *or* EOF. bail.
@jmp &report_unexpected_character

got_expected_terminator:
# if empty_mode is 1, we always accept the expected terminator
jt empty_mode &exit_fn
# if empty_mode is 0, we accept only if we read a value
jt status &exit_fn
@jmp &report_unexpected_character

got_eof:
# if eof_mode is 0, eof is unexpected
jf eof_mode &report_unexpected_eof
# if eof_mode is -1, eof is treated like a newline
@jlt eof_mode 0 &got_newline
# if eof_mode is 1, eof is valid only if we didn't read any digits
jf status &exit_fn
@jmp &report_unexpected_eof

got_newline:
# if newline_mode is 0, treat it as an invalid character
jf newline_mode &report_unexpected_character
jf status &no_adjust_status
eq ~3 0 actually_eof
add status actually_eof:0 status
mul status -1 status
no_adjust_status:
# if newline_mode is -1, it acts like expected_terminator
@jlt newline_mode 0 &got_expected_terminator
# otherwise, newline_mode is 1, and it's only valid when we didn't read any digits
jf status &exit_fn
@jmp &report_unexpected_character

exit_fn:
@cpy ~1 return0
@cpy status return1

@endfn

#############################################################################
#
# Read a unsigned integer from input.
#
# Return values:
#    ~1 - the value that was read, -or- 0 if no digits were read
#    ~2 - the number of digits that were read
#    ~3 - the (non-digit) input value that terminated the read, or 0 if the input was terminated by an EOF indicator
#
# Revision history:
# - Version 20261218-0001:
#   Replaced pending_newline with prev_line_column, which reduces the need for complex coordination with other input routines
#   Also added saw_eof, which is *also* simplifies coordination between multiple input routines
# - Version 20251227-0001:
#   Most inputs are digits, so check for >= '0' FIRST.
#   This increases the size of the program slightly, but it reduces the number of instructions that
#   must be executed for each digit by 6.  That adds up a *lot*
# - Initial version: 
#    I didn't think to keep track of it

@fn 3 read_unsigned_integer() local(acc, digit_count, ch) global(prev_line_column, saw_eof, input_line, input_column)

@cpy 0 acc
@cpy 0 digit_count

read_loop:
in ch
add input_column 1 input_column
@jge ch '0' &probably_digit
@jeq ch '\n' &handle_newline
@jle ch 4 &handle_eof
@jeq ch 26 &handle_eof
@jne ch '\r' &terminate
add input_column -1 input_column
@jmp &terminate

probably_digit:
add input_column 1 input_column
@jgt ch '9' &terminate
add digit_count 1 digit_count
add ch -'0' ch
mul acc 10 acc
add acc ch acc
@jmp &read_loop

handle_newline:
@cpy input_column prev_line_column
@cpy 0 input_column
add input_line 1 input_line
@jmp &terminate

handle_eof:
@cpy 1 saw_eof
@cpy 0 ch

terminate:

# with no parameters:
# 	acc and return0 are aliased
#   digit_count and return1 are aliased
#   ch and return2 are aliased
#
# also, in retrospect, topaz should've made them return1, return2, return3 -- that way their names would match the ~1 ~2 ~3 you use
# in the code.

@reference return0 return1 return2

@endfn

# report_unexpected_character: ~3 is the character (0 if EOF)

@str str_unexpected_character_in_input_fmt: "Unexpected character '%C' in input at line %d, column %d\n"
# - Version 20261218-0001:
report_unexpected_character:
# having this jump makes eof_mode easier to implement
jf ~3 &report_unexpected_eof
@jne ~3 '\n' &skip_nl_fixup
jt pending_newline &skip_nl_fixup
# rewind 
add input_line -1 input_line
@cpy prev_line_column input_column
skip_nl_fixup:
@cpy &str_unexpected_character_in_input_fmt ~1
@cpy ~3 ~2
add input_line 1 ~3
add input_column 0 ~4
@jmp &printf_error_and_die

@str str_unexpected_end_of_file_fmt: "Unexpected end-of-file in input at line %d, column %d\n"
report_unexpected_eof:
@cpy &str_unexpected_end_of_file_fmt ~1
add input_line 1 ~2
add input_column 0 ~3
@jmp &printf_error_and_die

# end of read_unsigned_Integer_checked.lib
############################################################################################

#!intcode-include
############################################################################################
# name: input_vars.lib
# version: 20261218-0001

# input_line: number of newlines read since start
# input_column: number of characters read since the beginning of the line
# prev_line_column: number of characters read since the beginning of the *previous* line (+1 if EOF was read)
# saw_eof: 1 if EOF was read
@raw prev_line_column: 0 input_line: 0 input_column: 0 saw_eof: 0 pending_newline: 0

# end of input_vars.lib
############################################################################################

#!intcode-include
############################################################################################
# output.lib
# version 20251205-0001

############################################################################################
#
#  output_integer(value)
#
# in ASCII mode, prints value in ASCII
# in raw mode, outputs value directly
# if raw mode is enabled and use_dle is on, raw values are prefixed with 0x10 (DLE)

@fn 0 output_integer(value) global(print_decimal, raw_output, use_dle)

jt raw_output &do_raw_output
# this works ONLY when both routines have the same number of locals+parameters
# UPDATE: tail-call doesn't actually work correctly because the relative base register (i.e. stack pointer) isn't adjusted correctly.
@cpy value ~1
@calljmp &print_decimal &no_raw_output

do_raw_output:

jf use_dle &no_dle
out 16
no_dle:
out value

no_raw_output:

@endfn

# print possibly-negative decimal number
print_decimal:
lt ~1 0 _print_decimal_is_negative
jf _print_decimal_is_negative:0 &print_nonnegative_decimal
out '-'
mul ~1 -1 ~1
# fall through to print_nonnegative_decimal

# print nonnegative decimal number (negative numbers will not be printed)
@fn 0 print_nonnegative_decimal(n) global(print_next_decimal_digit)
jf n &print_zero
@cpy n ~1
@cpy 1 ~2
@call &print_next_decimal_digit
@jmp &exitfun
print_zero: out '0'
exitfun:
@endfn

@fn 1 print_next_decimal_digit(n, mask) local(dig, negmask)

# PRECONDITIONS: n >= mask, mask is a power of 10
# POSTCONDITIONS: upon return, ~1 has all powers of 10 greater than mask removed

@cpy n ~1
@jlt n mask &exitfn

mul mask 10 ~2
@call &print_next_decimal_digit
@cpy ~1 n

mul mask -1 negmask
@cpy '0' dig
compute_digit:
@jlt n mask &done_compute_digit
add dig 1 dig
add n negmask n
@jmp &compute_digit
done_compute_digit:

out dig

exitfn:
@cpy n return0
@endfn


# GOTCHA: return parameters and incoming arguments share stack space, so be careful

#########################################################
#
# print_string(&str)

@fn 0 print_string(string_address) local(strlen, tmpchar)

@cpy string_address read_strlen
add read_strlen:*0 0 strlen
add 1 string_address string_reader
message_print_loop:
add string_reader:*0 0 tmpchar
add string_reader 1 string_reader
out tmpchar
add strlen -1 strlen
jt strlen &message_print_loop

@endfn

#########################################################
#
# printf(&str, ...)
#
# TODO: experiment with using NUL-terminated strings instead.

@fn 0 printf(format_string, arg0, arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8, arg9, arg10, arg11, arg12, arg13, arg14, arg15) global(output_integer)

@reference arg1 arg2 arg3 arg4 arg5 arg6 arg7 arg8 arg9 arg10 arg11 arg12 arg13 arg14 arg15
@cpy 0 arg_shift
@cpy format_string read_length_ptr
@cpy read_length_ptr:*0 format_string_length
jf format_string_length:0 &exit_fn
add format_string 1 read_string_ptr

process_next_char:
@cpy read_string_ptr:*0 next_char
add read_string_ptr 1 read_string_ptr
add format_string_length -1 format_string_length
@jeq next_char '%' &process_format
out next_char:0
@jmp &advance_loop
process_format:
@cpy read_string_ptr read_string_ptr2
@cpy read_string_ptr2:*0 next_char
add read_string_ptr 1 read_string_ptr
add format_string_length -1 format_string_length
@jeq next_char '%' &format_literal_percent
@jeq next_char 'c' &format_char
@jeq next_char 'C' &format_printable_char
# assume %d by default

format_integer:
@cpy arg0 ~1
@call &output_integer
rbo 1
add arg_shift -1 arg_shift
@jmp &advance_loop

format_literal_percent:
out '%'
@jmp &advance_loop

format_printable_char:
@jge arg0 32 &format_char
out '\\'
@jeq arg0 '\n' &escape_n
@jeq arg0 '\r' &escape_r
@jeq arg0 0 &escape_0
@jeq arg0 '\t' &escape_t
out 'd'
@jmp &format_integer
escape_n:
@cpy 'n' arg0
@jmp &format_char
escape_r:
@cpy 'r' arg0
@jmp &format_char
escape_0:
@cpy '0' arg0
@jmp &format_char
escape_t:
@cpy 't' arg0
@jmp &format_char

format_char:
out arg0
rbo 1
add arg_shift -1 arg_shift
@jmp &advance_loop

advance_loop:
jt format_string_length &process_next_char

exit_fn:
rbo arg_shift:0
@endfn

#####################################
#
# error routines. call with @jmp, not @call (well, @call is fine, but it's a waste)

####################################
#
# assertion_failed()
#
# Print out "Error: Assertion failed on line <line number>" and halt.


@reference assertion_failed assertion_failed_line
@str str_assertion_failed_fmt: "Assertion failed on line %d\n"
assertion_failed:
@cpy &str_assertion_failed_fmt ~1
@cpy assertion_failed_line:0 ~2
@jmp &printf_error_and_die

#####################################
#
# print_error_and_die(&str_message)
#
# Outputs "Error: " followed by the supplied message, then halts.
#

@reference print_error_and_die
@str str_error: "Error: "
print_error_and_die:
rbo 2
@cpy &str_error ~1
@call &print_string
rbo -2
# fall through to print_and_die
@reference print_and_die

#####################################
#
# print_and_die(&str_message)
#
# Outputs the supplied message, then halts.

print_and_die:
@call &print_string
@reference hlt_instruction
hlt_instruction:
hlt

#####################################
#
# printf_error_and_die(&str_format, ...)
#
# Outputs "Error: " followed by the formatted message, then halts.

printf_error_and_die:
# move the stack pointer far, far away so we don't trash the incoming parameters
rbo 100
@cpy &str_error ~1
@call &print_string
rbo -100
# fall through to print_and_die
@reference printf_and_die

#####################################
#
# printf_and_die(&str_format, ...)
#
# Outputs the formatted message, then halts.

printf_and_die:
@call &printf
hlt

# end of output.lib
############################################################################################

#!intcode-include
############################################################################################
# name: divrem_positive.lib
# version: 20251205-0001

###############################################################################
#
# divrem_positive(a, b)
#
# PRECONDITION: b > 1
#
# (b=1 is also valid, but that will just spend a lot of unnecessary time to return (a, 0))
#
# Upon return:
#       ~1 is q
#		~2 is r
#
# where
#	q is the smallest nonnegative integer such that a = qb + r
#
# if a >= 0, this means ~1 is floor(a / b) and ~2 is (a % b)
# if a < 0, q=0 and r=a
#
# Version 2
#   This version directly manipulates the relative base instead of making recursive calls.

@fn 2 divrem_positive(a, b)

@cpy a r
@cpy 0 q

# a > b
# push b onto the stack
@cpy b ~0
@cpy 1 push_count
@jle a b &pop_loop_start

# push 2b, 4b, 8b, ... onto the stack until it's greater 
double_b:
mul ~0 2 ~1
rbo 1
add push_count 1 push_count
@jlt ~0 r &double_b

# okay, ~0 is (2^n)b for the smallest nonnegative integer n such that (2^n)b >= a
# push_count is the one more than the number of times we did 'rbo 1'

pop_loop:
mul q 2 q
pop_loop_start:
@jlt r ~0 &bit_clear
mul ~0 -1 ~0
add r ~0 r
add q 1 q
bit_clear:
rbo -1
add push_count -1 push_count
jt push_count:0 &pop_loop

# the above loop executes "rbo -1" exactly one time too many
# and I can't figure out an elegant way to avoid that
rbo 1

@cpy q:0 return0
@cpy r:0 return1

@endfn

# end of divrem_positive.lib
############################################################################################


###################################################################################
# Strings

@str seed_match: "Seed: "
@str pw_start_match: "Password start: "
@str pw_len_match: "Password length: "

# quite different from most.
@str str_part1_prefix: "Part 1: "
@str str_part2_prefix: "Part 2: "

###################################################################################

@raw password_start: 0
@raw password_len: 0
@raw seed_len_neg: 0
@raw seed_len: 0
seed_chars: