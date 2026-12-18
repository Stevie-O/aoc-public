#!intcode-assembler
jf 0 &start
@raw raw_output: 0 use_dle:1
@raw test_parser: 0  verify_consistency: 0
@raw trace_eval: 0
start: rbo &seen_map

####################################################
#
# AOC 2026 Day 5 Intcode Solver (both parts)

#
# This one is thorny in its own way.
#
# V2: JIT!
#
# Input is in ASCII (UTF-32/UCS-4), output is in ASCII (UTF-32/UCS-4).
#
# Features:
#
# - Solves both parts
# - No hard limit on input size, although the 4-digit display limit is a very severe practical limitation
#   and also it will slow down quite a bit if you give it a lot of duplicate buttons
# - For fun and excitement, add a button labeled "[/0]" to your input!
#
# Limitations:
# - Only supports buttons that do single-digit operations.
# - The input must contain at least one button
# 
# CRs ('\r' aka 13 or 0x0D) in input are completely ignored.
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
# [5]: test_parser: Default 0. 1 = Instead of running, print information about the parsed input.

#############################################################################

# 10000 * STRUCT_SIZE
rbo visited_array_size:60000
add &seen_map visited_array_size buttons_ptr
add buttons_ptr 1 buttons_ptr

#############################################################################
#
# Read puzzle input
#

read_next_button:
@call &read_button_spec
jf btn_read_ok &input_complete
add input_button_count 1 input_button_count
add button_count 1 button_count
rbo BUTTON_STRUCT_SIZE
@jmp &read_next_button

input_complete:

jt test_parser &report_parse_status
jt will_explode &microwave_explodes
jf button_count &boring_microwave

press_more_buttons:
@call &kid_in_elevator
add iter_count 1 iter_count
@jne iter_count 3 &not_part1
@cpy part2_answer part1_answer
not_part1:
@jgt visit_head_ptr 0 &press_more_buttons
jt part1_answer &print_answers

jf part2_answer &boring_microwave
@cpy part2_answer part1_answer

print_answers:

@cpy &str_part1_answer_fmt ~1
@cpy part1_answer ~2
@call &printf

@cpy &str_part2_answer_fmt ~1
@cpy part2_answer ~2
@call &printf

hlt

@str str_boring_microwave: "What a boring, useless microwave.\n"

boring_microwave:
# the microwave buttons are a subset of the following: [*0] [*1] [/1] [0] [oct] [bksp] [nonzero->any] [0->0]
@cpy &str_boring_microwave ~1
@tailcall &print_string &print_answers

#############################################################################
#
# kid_in_elevator()
#

@fn 0 kid_in_elevator() local(tmp, nextptr, btnfunc, b_cx, cur_val, cur_len, cur_d1, cur_d2, cur_d3, cur_d4) global(buttons_ptr, button_count, seen_map, visit_head_ptr, next_head_ptr, SEEN_STRUCT_SIZE, BUTTON_STRUCT_SIZE, assertion_failed, assertion_failed_line, val, len, d1, d2, d3, d4, record_display_value, trace_eval, print_current_state, read_button_info, print_button_info, print_button_result)

@cpy -1 next_head_ptr 
next_dispval:
@cpy visit_head_ptr cur_val
mul cur_val SEEN_STRUCT_SIZE tmp
add &seen_map tmp sm_read_ptr_0
add sm_read_ptr_0 1 sm_read_ptr_1
add sm_read_ptr_0 2 sm_read_ptr_2
add sm_read_ptr_0 3 sm_read_ptr_3
add sm_read_ptr_0 4 sm_read_ptr_4
add sm_read_ptr_0 5 sm_read_ptr_5
@cpy sm_read_ptr_0:*0 nextptr
@cpy sm_read_ptr_1:*0 cur_len
@cpy sm_read_ptr_2:*0 cur_d1
@cpy sm_read_ptr_3:*0 cur_d2
@cpy sm_read_ptr_4:*0 cur_d3
@cpy sm_read_ptr_5:*0 cur_d4

jf trace_eval &no_trace_head
@cpy cur_val val
@cpy cur_len len
@cpy cur_d1 d1
@cpy cur_d2 d2
@cpy cur_d3 d3
@cpy cur_d4 d4
@call &print_current_state
no_trace_head:

@cpy buttons_ptr btnfunc
@cpy button_count b_cx
next_button:
jf trace_eval &no_trace_button
@cpy btnfunc ~1
@call &read_button_info
@call &print_button_info
no_trace_button:

@cpy cur_val val
@cpy cur_len len
@cpy cur_d1  d1
@cpy cur_d2  d2
@cpy cur_d3  d3
@cpy cur_d4  d4

# ~1 is reserved so that btnarg1 doesn't collide with the return value location
@call btnfunc
@callt trace_eval &print_button_result
@callt ~1 &record_display_value

#operation_failed:
add btnfunc BUTTON_STRUCT_SIZE btnfunc
add b_cx -1 b_cx
jt b_cx &next_button

@cpy __LINE__ assertion_failed_line
jf nextptr &assertion_failed
@cpy nextptr visit_head_ptr
@jgt visit_head_ptr 0 &next_dispval

@cpy next_head_ptr visit_head_ptr

@endfn

#############################################################################
#
# record_display_value()
#

@fn 0 record_display_value() local(tmp, lenck, valck) global(next_head_ptr, seen_map, SEEN_STRUCT_SIZE, part2_answer, val, len, d1, d2, d3, d4, assertion_failed_line, assertion_failed, verify_consistency)
mul val SEEN_STRUCT_SIZE tmp
add &seen_map tmp sm_read_ptr_0
jt sm_read_ptr_0:*0 &auto__return

@cpy __LINE__ assertion_failed_line
@jlt len 1 &assertion_failed
@jgt len 4 &assertion_failed

jf verify_consistency &skip_consistency_check

@cpy __LINE__ assertion_failed_line
@jlt val 1 &assertion_failed
@cpy __LINE__ assertion_failed_line
@jgt val 9999 &assertion_failed

# make sure that the length is valid
lt 999 val lenck
lt 99 val tmp
add lenck tmp lenck
lt 9 val tmp
add lenck tmp lenck
add lenck 1 lenck
@cpy __LINE__ assertion_failed_line
@jne lenck len &assertion_failed

# make sure the digit string and the integer value match
mul d1 10 valck
add valck d2 valck
mul valck 10 valck
add valck d3 valck
mul valck 10 valck
add valck d4 valck
@cpy __LINE__ assertion_failed_line
@jne valck val &assertion_failed
skip_consistency_check:

@cpy sm_read_ptr_0 sm_write_ptr_0
add sm_write_ptr_0 1 sm_write_ptr_1
add sm_write_ptr_0 2 sm_write_ptr_2
add sm_write_ptr_0 3 sm_write_ptr_3
add sm_write_ptr_0 4 sm_write_ptr_4
add sm_write_ptr_0 5 sm_write_ptr_5
@cpy next_head_ptr sm_write_ptr_0:*0
@cpy len sm_write_ptr_1:*0
@cpy d1 sm_write_ptr_2:*0
@cpy d2 sm_write_ptr_3:*0
@cpy d3 sm_write_ptr_4:*0
@cpy d4 sm_write_ptr_5:*0
@cpy val next_head_ptr

add part2_answer val part2_answer

@endfn

@raw btn_read_ok:0
#############################################################################
#
# read_button_spec()
#
#   unused
#
# returns: ~1-: hoo boy
#          global btn_read_ok is set to 1 if button was read, 0 if EOF/newline

@fn 15 read_button_spec() local(u1, u2, u3, u4, u5, u6, u7, u8, u9, u10, u11, u12, u13, u14, u15, btnfunc, digit1, digit2, arg3) global(report_unexpected_character_in_1, input_line, input_column, input_button_count, read_button_char, will_explode, btn_append, btn_replace, btn_div, btn_mul, btn_oct, btn_bksp, have_oct, have_bksp, btn_read_ok, baseconv)
@reference u1 u2 u3 u4 u5 u6 u7 u8 u9 u10 u11 u12 u13 u14 u15

look_for_button:
@cpy 1 ~2
@call &read_button_char
jf ~1 &got_eoi
@jeq ~1 32 &look_for_button
@jne ~1 '[' &report_unexpected_character_in_1
# at this point, no newlines/EOF permitted
@cpy 0 ~2
@cpy 0 digit1
@cpy 0 digit2

#read_label:
@call &read_button_char
@jeq ~1 'o' &oct_s2
@jeq ~1 'b' &bksp_s2
@jeq ~1 '/' &div_s2
@jeq ~1 '*' &mul_s2
@jlt ~1 '0' &report_unexpected_character_in_1
@jgt ~1 '9' &report_unexpected_character_in_1

add ~1 -'0' digit1

# append_or_replace:
@call &read_button_char
@jeq ~1 ']' &make_append_button
@jeq ~1 '-' &replace_s2
@jmp &report_unexpected_character_in_1

replace_s2:
@call &read_button_char
@jne ~1 '>' &report_unexpected_character_in_1

# replace_s3
@call &read_button_char
@jlt ~1 '0' &report_unexpected_character_in_1
@jgt ~1 '9' &report_unexpected_character_in_1
add ~1 -'0' digit2

# make_replace_button:
@call &read_button_char
@jne ~1 ']' &report_unexpected_character_in_1
@jeq digit1 digit2 &useless_button

@cpy &btn_replace btnfunc
@jmp &build_2arg

oct_s2:
@call &read_button_char
@jne ~1 'c' &report_unexpected_character_in_1
# oct_s3:
@call &read_button_char
@jne ~1 't' &report_unexpected_character_in_1
# oct_s4:
@call &read_button_char
@jne ~1 ']' &report_unexpected_character_in_1

# make_oct_button:
jt have_oct &useless_button
@cpy 1 have_oct
@cpy &btn_oct btnfunc
@jmp &build_0arg

# -----------------------------

bksp_s2:
@call &read_button_char
@jne ~1 'k' &report_unexpected_character_in_1
# bksp_s3:
@call &read_button_char
@jne ~1 's' &report_unexpected_character_in_1
# bksp_s4:
@call &read_button_char
@jne ~1 'p' &report_unexpected_character_in_1
# bksp_s5:
@call &read_button_char
@jne ~1 ']' &report_unexpected_character_in_1

# make_bksp_bgutton:
jt have_bksp &useless_button
@cpy 1 have_bksp
@cpy &btn_bksp btnfunc
#@jmp &build_0arg

build_0arg:
# 0: 1106,0,dest,?
# 4:    ?,0,?,?
# 8:    0,?,dest,?

@cpy 1106 return0
@cpy 0 return1
@cpy btnfunc return2
@cpy 0 return5
@cpy 0 return8
@cpy btnfunc return10
@jmp &built_button

# -----------------------------

div_s2:
@call &read_button_char
@jlt ~1 '0' &report_unexpected_character_in_1
@jgt ~1 '9' &report_unexpected_character_in_1
add ~1 -'0' digit1
# div_s3:
@call &read_button_char
@jne ~1 ']' &report_unexpected_character_in_1

eq digit1 0 ~0
add will_explode ~0 will_explode
@jlt digit1 2 &useless_button

# precalculate division parameters -- this used to happen at the start of every btn_div call
add digit1 -1 digit2
# thorny math
mul digit1 -2 ~3
add digit1 1 ~1
add digit1 -2 ~2
mul ~1 ~2 ~1
mul ~1  9 ~1
add ~1 ~3 ~1
add ~1 &baseconv arg3
@cpy &btn_div btnfunc
@jmp &build_3arg

mul_s2:
@call &read_button_char
@jlt ~1 '0' &report_unexpected_character_in_1
@jgt ~1 '9' &report_unexpected_character_in_1
add ~1 -'0' digit1
# mul_s3:
@call &read_button_char
@jne ~1 ']' &report_unexpected_character_in_1

# make_mul_button:
@jlt digit1 2 &useless_button
@cpy &btn_mul btnfunc
@jmp &build_1arg

make_append_button:
@cpy &btn_append btnfunc

build_1arg:
# 4: 1106,0,dest,?
# 8:    0,?,dest,?
@cpy 1106 return4
@cpy 0 return5
@cpy btnfunc return6
@cpy 0 return8
@cpy btnfunc return10
@jmp &add_arg1

build_2arg:
# 8: 1106,0,dest
@cpy 1106 return8
@cpy 0 return9
@cpy btnfunc return10
@jmp &add_arg2

build_3arg:
# 12: 1106, 0, dest
@cpy 1106 return12
@cpy 0 return13
@cpy btnfunc return14

#add_arg3:
# 8: 21101,arg2,0,4
@cpy 21101 return8
@cpy arg3 return9
@cpy 0 return10
@cpy 4 return11

add_arg2:
# 4: 21101,arg2,0,3
@cpy 21101 return4
@cpy digit2 return5
@cpy 0 return6
@cpy 3 return7

add_arg1:
# 0: 21101,arg1,0,2
@cpy 21101 return0
@cpy digit1 return1
@cpy 0 return2
@cpy 2 return3

built_button:
@cpy 1 btn_read_ok
@return

useless_button:
add input_button_count 1 input_button_count
@jmp &look_for_button

got_eoi:
@cpy 0 btn_read_ok
@endfn

#############################################################################
#
# read_button_char(unused, allow_eof)
#
#     unused: reserved space
#  allow_eof: if 0, newlines and EOF report invalid character
#
# returns:
#       ~0 - the character read, or 0 if EOF or a newline character

@fn 1 read_button_char(unused1, allow_eof) global(input_line, input_column, prev_column, input_button_count, report_unexpected_character_in_3)
@reference return2 unused1
read_char:
in return0
add input_column 1 input_column
@jge return0 32 &auto__return
@jle return0 0 &got_eof
@jeq return0 26 &got_eof
@jeq return0 4 &got_eof
@jeq return0 '\n' &got_newline
@jne return0 '\r' &got_invalid_character
# rewind the CR we just read
add input_column -1 input_column
@jmp &read_char

got_invalid_character:
@cpy return0 ~3
@jmp &report_unexpected_character_in_3

got_eof:
add input_column -1 input_column
@cpy 0 return0
jf allow_eof &got_invalid_character
jf input_button_count &got_invalid_character
@return

got_newline:
@cpy input_column prev_column
@cpy 0 input_column
add input_line 1 input_line
jf allow_eof &got_invalid_character
jf input_button_count &read_char
# treat the newline as EOF
@cpy 0 return0
@endfn

#############################################################################
#
# btn_append(_, digit)
#	returns 0 if failed, nonzero if success

@fn 1 btn_append(_, digit) local(len_incr) global(val, len, d1, d2, d3, d4)
@reference _

lt len 4 return0
jf return0 &auto__return
lt 0 val len_incr

@cpy d2 d1
@cpy d3 d2
@cpy d4 d3
@cpy digit d4
mul val 10 val
add val digit val
add len len_incr len
@cpy 1 return0
@endfn

#############################################################################
#
# btn_replace(_, old, new)
#   returns 0 if failed, nonzero if success
#
# under the spec, a "replace" button cannot fail.
# this function can fail if it produces the value 0.  this is okay, because we *already* counted 0 at the start,
# and we're only counting distinct output states.

@fn 1 btn_replace(_, old, new) local(match, calcd_jump) global(val, len, d1, d2, d3, d4)
@reference _

@cpy 0 val
mul len -26 calcd_jump
# yet another thing that could be a single instruction if I get basic expression evaluator support added
add calcd_jump 104 calcd_jump
add calcd_jump &d1_replace calcd_jump
@jmp calcd_jump

# let's sketch these out:

# EQ D OLD MATCH     -> 4 words
# EQ MATCH 0 NMATCH  -> 4 words
# MUL MATCH OLD TMP1 -> 4 words
# MUL NMATCH D TMP2  -> 4 words
# ADD TMP1 TMP2 D    -> 4 words

# -vs-

# EQ D OLD MATCH     -> 4 words
# JF MATCH NO_UPDATE -> 3 words
# ADD NEW 0 D        -> 4 words
# NO_UPDATE:

# A clear winner: 3 instructions and 11 words for the conditional replacement, versus 5 instructions and 20 words

# MUL VAL 10 VAL  -> 4 words
# ADD VAL D VAL   -> 4 words
# JT VAL &NONZERO -> 3 words
# ADD LEN -1 LEN  -> 4 words
# NONZERO:

# updating from there: 4 instructions and 15 words for postprocessing.

# total: 7 instructions, 26 words

# i'd forgotten about @setpattern until I was looking over compile.pl again. i can definitely leverage it here.

@setpattern d1

# d1
PATTERN___replace:
eq PATTERN__ old match
jf match &PATTERN___no_update
add new 0 PATTERN__
PATTERN___no_update:
mul val 10 val
add val PATTERN__ val
jt val &PATTERN___val_nonzero
add len -1 len
PATTERN___val_nonzero:

@setpattern d2
eq PATTERN__ old match
jf match &PATTERN___no_update
add new 0 PATTERN__
PATTERN___no_update:
mul val 10 val
add val PATTERN__ val
jt val &PATTERN___val_nonzero
add len -1 len
PATTERN___val_nonzero:

@setpattern d3
eq PATTERN__ old match
jf match &PATTERN___no_update
add new 0 PATTERN__
PATTERN___no_update:
mul val 10 val
add val PATTERN__ val
jt val &PATTERN___val_nonzero
add len -1 len
PATTERN___val_nonzero:

@setpattern d4
eq PATTERN__ old match
jf match &PATTERN___no_update
add new 0 PATTERN__
PATTERN___no_update:
mul val 10 val
add val PATTERN__ val
jt val &PATTERN___val_nonzero
add len -1 len
PATTERN___val_nonzero:

@cpy val return0 

@endfn

#############################################################################
#
# btn_div(_, divisor)
#   PRECONDITION: 2 <= divisor < 10
#   returns 0 if failed, nonzero if success
#
# under the spec, a "div" button cannot fail.
# this function can fail if it produces the value 0.  this is okay, because we *already* counted 0 at the start,
# and we're only counting distinct output states.
#
# this might be the most sophisticated one yet. 
#
# I tried a different tack here than I did with btn_replace.

@fn 1 btn_div(_, divisor, dm1, bcbase) local(acc, cx, pq) global(val, len, d1, d2, d3, d4, d4_end)
# it turns out that the 'divisor' parameter is actually unnecessary once we've computed dm1
@reference _ divisor
# val < divisor: the value rounds down to zero.
lt dm1 val return0
jf return0 &auto__return

@cpy 0 val
mul len -1 read_ptr
add read_ptr &d4_end read_ptr

@cpy len cx
@cpy 0 acc

read_next_digit:
mul val 10 val
mul acc 10 acc
add acc read_ptr:*0 acc
lt dm1 acc pq
jf pq &pq0
mul acc 2 acc
add bcbase acc bctbl_read_ptr_q
add bctbl_read_ptr_q 1 bctbl_read_ptr_r
@cpy bctbl_read_ptr_q:*0 pq
@cpy bctbl_read_ptr_r:*0 acc
pq0:
@cpy read_ptr write_ptr
@cpy pq write_ptr:*0
add val pq val
jt val &no_drop_digit
add len -1 len
no_drop_digit:

add read_ptr 1 read_ptr
add cx -1 cx
jt cx &read_next_digit

@cpy val return0

@endfn

#############################################################################
#
# btn_mul(scalar)
#   PRECONDITION: 2 <= divisor < 10
#   returns 0 if failed, nonzero if success
#
# like most others, will fail if it produces the value 0.

@fn 1 btn_mul(_, scalar) local(digit, cx, pq) global(val, len, d1, d2, d3, d4, d4_end, baseconv_10)
@reference _

# multiplying zero by anything is a waste of time
@cpy val return0
jf return0 &auto__return

# can't go past 9999
mul val scalar val
lt val 10000 return0
jf return0 &auto__return

mul d1 scalar d1
mul d2 scalar d2
mul d3 scalar d3
mul d4 scalar d4

@cpy len cx
@cpy 0 pq
@cpy &d4 read_ptr

process_next_digit:
add pq read_ptr:*0 digit
lt 9 digit pq
jf pq &pq0
mul digit 2 digit 
add &baseconv_10 digit bc10_read_ptr_q
add bc10_read_ptr_q 1  bc10_read_ptr_r
@cpy bc10_read_ptr_q:*0 pq
@cpy bc10_read_ptr_r:*0 digit
pq0:
@cpy read_ptr write_ptr
@cpy digit write_ptr:*0

add read_ptr -1 read_ptr
add cx -1 cx
jt cx &process_next_digit

jf pq &no_final_carryout
add write_ptr -1 carryout_write_ptr
@cpy pq carryout_write_ptr:*0
add len 1 len
no_final_carryout:

@cpy val return0

@endfn


#############################################################################
#
# btn_oct()
#	returns 0 if the operation failed, nonzero on success
#

@fn 1 btn_oct() local(digit, pq, cx, d1_7, d1_5, d2_4, d3_2) global(val, len, d1, d2, d3, d4, d4_end, baseconv_8)
# 0-7 are already in octal
@jlt val 8 &done
# values that aren't less than 4096 won't fit onto the screen, and fail
lt val 4096 return0
jf return0 &auto__return

# man, LA can do damn near *everything*, can't it

# [1 0 0 0] [d1]   [d1]             MAX:  4 (d1 <= 4 to even get here)  + 3 carry-in = 7
# [7 1 0 0] [d2] = [7d1 + d2]       MAX: 30 (number beginning with 39)  + 6 carry-in = 36
# [5 4 1 0] [d3]   [5d1 + 4d2 + d3] MAX: 60 (number beginning with 399) + 6 carry-in = 66
# [0 4 2 1] [d4]   [4d2 + 2d3 + d4] MAX: 63 (number ending in 999)

mul d1 7 d1_7
mul d1 5 d1_5
mul d2 4 d2_4
mul d3 2 d3_2

add d2 d1_7 d2

add d3 d2_4 d3
add d3 d1_5 d3

add d4 d2_4 d4
add d4 d3_2 d4

@cpy 0 val
@cpy -4 cx
@cpy 0 len
@cpy &d4_end read_ptr
@cpy 0 pq

loop:
add read_ptr -1 read_ptr
add pq read_ptr:*0 digit
lt 7 digit pq
jf pq &pq0
mul digit 2 digit
add &baseconv_8 digit bc_read_ptr_q
add bc_read_ptr_q 1 bc_read_ptr_r
@cpy bc_read_ptr_q:*0 pq
@cpy bc_read_ptr_r:*0 digit
pq0:
@cpy read_ptr write_ptr
@cpy digit write_ptr:*0
jf digit &zero_digit
add 5 cx len
zero_digit:
add cx 1 cx
jt cx &loop

# now we're ready to recalculate val
mul d1 10 val
add val d2 val
mul val 10 val
add val d3 val
mul val 10 val
add val d4 val

done:
@cpy val return0 
@endfn

#############################################################################
#
# btn_bksp()
#	returns 0 if the operation failed, nonzero on success
#

@fn 1 btn_bksp() global(val, len, d1, d2, d3, d4)
add len -1 len
jf len &zilch

@cpy d3 d4
@cpy d2 d3
@cpy d1 d2
@cpy 0 d1

mul d1 10 val
add val d2 val
mul val 10 val
add val d3 val
mul val 10 val
add val d4 val

zilch:
mul val len return0
@endfn

baseconv:
@raw 1 0 1 1 2 0 2 1 3 0 3 1 4 0 4 1 5 0 5 1 6 0 6 1 7 0 7 1 8 0 8 1 9 0 9 1
@raw 1 0 1 1 1 2 2 0 2 1 2 2 3 0 3 1 3 2 4 0 4 1 4 2 5 0 5 1 5 2 6 0 6 1 6 2 7 0 7 1 7 2 8 0 8 1 8 2 9 0 9 1 9 2
@raw 1 0 1 1 1 2 1 3 2 0 2 1 2 2 2 3 3 0 3 1 3 2 3 3 4 0 4 1 4 2 4 3 5 0 5 1 5 2 5 3 6 0 6 1 6 2 6 3 7 0 7 1 7 2 7 3 8 0 8 1 8 2 8 3 9 0 9 1 9 2 9 3
@raw 1 0 1 1 1 2 1 3 1 4 2 0 2 1 2 2 2 3 2 4 3 0 3 1 3 2 3 3 3 4 4 0 4 1 4 2 4 3 4 4 5 0 5 1 5 2 5 3 5 4 6 0 6 1 6 2 6 3 6 4 7 0 7 1 7 2 7 3 7 4 8 0 8 1 8 2 8 3 8 4 9 0 9 1 9 2 9 3 9 4
@raw 1 0 1 1 1 2 1 3 1 4 1 5 2 0 2 1 2 2 2 3 2 4 2 5 3 0 3 1 3 2 3 3 3 4 3 5 4 0 4 1 4 2 4 3 4 4 4 5 5 0 5 1 5 2 5 3 5 4 5 5 6 0 6 1 6 2 6 3 6 4 6 5 7 0 7 1 7 2 7 3 7 4 7 5 8 0 8 1 8 2 8 3 8 4 8 5 9 0 9 1 9 2 9 3 9 4 9 5
@raw 1 0 1 1 1 2 1 3 1 4 1 5 1 6 2 0 2 1 2 2 2 3 2 4 2 5 2 6 3 0 3 1 3 2 3 3 3 4 3 5 3 6 4 0 4 1 4 2 4 3 4 4 4 5 4 6 5 0 5 1 5 2 5 3 5 4 5 5 5 6 6 0 6 1 6 2 6 3 6 4 6 5 6 6 7 0 7 1 7 2 7 3 7 4 7 5 7 6 8 0 8 1 8 2 8 3 8 4 8 5 baseconv_8: 8 6 9 0 9 1 9 2 9 3 9 4 9 5 9 6
@raw 1 0 1 1 1 2 1 3 1 4 1 5 1 6 1 7 2 0 2 1 2 2 2 3 2 4 2 5 2 6 2 7 3 0 3 1 3 2 3 3 3 4 3 5 3 6 3 7 4 0 4 1 4 2 4 3 4 4 4 5 4 6 4 7 5 0 5 1 5 2 5 3 5 4 5 5 5 6 5 7 6 0 6 1 6 2 6 3 6 4 6 5 6 6 6 7 7 0 7 1 7 2 7 3 7 4 7 5 7 6 7 7 8 0 8 1 8 2 8 3 8 4 8 5 8 6 8 7 9 0 9 1 9 2 9 3 9 4 9 5 9 6 9 7
@raw 1 0 1 1 1 2 1 3 1 4 1 5 1 6 1 7 1 8 2 0 2 1 2 2 2 3 2 4 2 5 2 6 2 7 2 8 3 0 3 1 3 2 3 3 3 4 3 5 3 6 3 7 3 8 4 0 4 1 4 2 4 3 4 4 4 5 4 6 4 7 4 8 5 0 5 1 5 2 5 3 5 4 5 5 5 6 5 7 5 8 6 0 6 1 6 2 6 3 6 4 6 5 6 6 6 7 6 8 7 0 7 1 7 2 7 3 7 4 7 5 7 6 7 7 7 8 8 0 8 1 8 2 8 3 8 4 8 5 8 6 8 7 baseconv_10: 8 8 9 0 9 1 9 2 9 3 9 4 9 5 9 6 9 7 9 8
@raw 1 0 1 1 1 2 1 3 1 4 1 5 1 6 1 7 1 8 1 9 2 0 2 1 2 2 2 3 2 4 2 5 2 6 2 7 2 8 2 9 3 0 3 1 3 2 3 3 3 4 3 5 3 6 3 7 3 8 3 9 4 0 4 1 4 2 4 3 4 4 4 5 4 6 4 7 4 8 4 9 5 0 5 1 5 2 5 3 5 4 5 5 5 6 5 7 5 8 5 9 6 0 6 1 6 2 6 3 6 4 6 5 6 6 6 7 6 8 6 9 7 0 7 1 7 2 7 3 7 4 7 5 7 6 7 7 7 8 7 9 8 0 8 1 8 2 8 3 8 4 8 5 8 6 8 7 8 8 8 9 9 0 9 1 9 2 9 3 9 4 9 5 9 6 9 7 9 8 9 9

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
@cpy &no_raw_output ~0
@jmp &print_decimal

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

############################################################################################
# 0-based line and column number for stdin
# pending_newline is 1 if a previous input operation saw a newline
@raw input_line: 0 input_column: 0 prev_column: 0

# report_unexpected_character_in_1:
# ~1=character read (use 0 if EOF)
# ~2=1 if it's a newline
report_unexpected_character_in_1:
@cpy ~1 ~3
# fall through

# report_unexpected_character_in_3:
# ~3=character read (use 0 if EOF)

report_unexpected_character_in_3:
jf ~3 &report_unexpected_eof
@jne ~3 '\n' &report_unexpected_nonnewline
# rewind 
add input_line -1 input_line
@cpy prev_column input_column
report_unexpected_nonnewline:
@cpy &str_unexpected_character_in_input_fmt ~1
@cpy ~3 ~2
add input_line 1 ~3
add input_column 0 ~4
@jmp &printf_error_and_die

report_unexpected_eof:
@cpy &str_unexpected_end_of_file_fmt ~1
add input_line 1 ~2
add input_column 1 ~3
@jmp &printf_error_and_die

@fn naked microwave_explodes() global(print_and_die)
@localstr msg: "As soon as you press the button labeled [/0] on the microwave, it explodes!\nAs you stand there, looking like Yosemite Sam after smoking a cigar supplied by Bugs Bunny,\nyou idly wonder how this particular configuration got past quality control.\n"
@cpy &msg ~1
@jmp &print_and_die
@endfn

#####################################
#
# get_button_function_name(address)
#

@fn 1 get_button_function_name(address) local(fn_ptr) global(btn_append, btn_replace, btn_div, btn_mul, btn_oct, btn_bksp)

@localstr name_append:"append"
@localstr name_replace:"replace"
@localstr name_div:"div"
@localstr name_mul:"mul"
@localstr name_oct:"oct"
@localstr name_bksp:"bksp"
@localstr name_error:"MISSINGNO"

@cpy address fn_ptr

@cpy &name_append return0
@jeq fn_ptr &btn_append &auto__return

@cpy &name_replace return0
@jeq fn_ptr &btn_replace &auto__return

@cpy &name_div return0
@jeq fn_ptr &btn_div &auto__return

@cpy &name_mul return0
@jeq fn_ptr &btn_mul &auto__return

@cpy &name_oct return0
@jeq fn_ptr &btn_oct &auto__return

@cpy &name_bksp return0
@jeq fn_ptr &btn_bksp &auto__return

@cpy &name_error return0

@endfn

#####################################
#
# print_current_state()
#

@fn 0 print_current_state() global(printf, val, len, d1, d2, d3, d4)
@localstr fmt: "Value: %d length: %d '%c%c%c%c'\n"
@cpy &fmt ~1
@cpy val ~2
@cpy len ~3
add d1 '0' ~4
add d2 '0' ~5
add d3 '0' ~6
add d4 '0' ~7
@call &printf
@endfn

#####################################
#
# read_button_info(addr)
#

@fn 3 read_button_info(addr) local(tmp)

add addr 1 read_arg1_ptr
add addr 5 read_arg2_ptr
add addr 8 read_type_ptr
add addr 10 read_func_ptr
@cpy read_type_ptr:*0 tmp
lt 20000 tmp tmp
mul tmp 4 tmp
add read_func_ptr tmp read_func_ptr
@cpy read_func_ptr:*0 return0
@cpy read_arg1_ptr:*0 return1
@cpy read_arg2_ptr:*0 return2

@endfn

#####################################
#
# print_button_info(func, arg1, arg2)
#

@fn 0 print_button_info(func, arg1, arg2) global(printf, print_string, get_button_function_name)
@localstr fmt: "(%d, %d)"

@cpy func ~1
@call &get_button_function_name
@call &print_string

@cpy &fmt ~1
@cpy arg1 ~2
@cpy arg2 ~3
@call &printf

@endfn


@fn 0 print_button_result(status) local(mask) global(print_string, print_current_state)

@localstr failed: "FAILED\n"
@localstr sequitur: " -> "

out ':'
out 32

eq status 0 mask
@cpy &failed ~1
jf status &misclabel
@cpy &sequitur ~1
misclabel:
@call &print_string

jf status &auto__return

@call &print_current_state

@endfn


#####################################
#
# report_parse_status()
#

@fn naked report_parse_status() global(printf, print_string, buttons_ptr, input_button_count, button_count, BUTTON_STRUCT_SIZE, get_button_function_name, read_button_info, print_button_info)
@localstr header_fmt: "Successfully parsed %d buttons (%d useful).\n"
@cpy &header_fmt ~1
@cpy input_button_count ~2
@cpy button_count ~3
@call &printf

@cpy buttons_ptr button_address
@cpy button_count buttons_left
jt buttons_left &loop
hlt

loop:

@localstr button_id_fmt: "Button ID %d: "
@cpy &button_id_fmt ~1
@cpy button_address ~2
@call &printf

@cpy button_address:0 ~1
@call &read_button_info
@call &print_button_info
out '\n'

add button_address BUTTON_STRUCT_SIZE button_address
add buttons_left:0 -1 buttons_left
jt buttons_left &loop
hlt
@endfn

###################################################################################
# Strings

@str str_error: "Error: "
@str str_unexpected_character_in_input_fmt: "Unexpected character '%C' in input at line %d, column %d\n"
@str str_unexpected_end_of_file_fmt: "Unexpected end-of-file in input at line %d, column %d\n"
@str str_assertion_failed_fmt: "Assertion failed on line %d\n"
@str str_part1_answer_fmt: "Part 1: %d\n"
@str str_part2_answer_fmt: "Part 2: %d\n"

###################################################################################

@raw part1_answer:0 part2_answer:0
#@raw input_column:0 input_line:0
#@raw in_ch:0 saw_eof:0

#@raw scratch:0

@raw val:0 d1:0 d2:0 d3:0 d4:0 d4_end: len: 1

# button struct:
# [0] unused
# [1] &function
# [2] arg1
# [3] arg2

@raw have_oct: 0
@raw have_bksp: 0
@raw BUTTON_STRUCT_SIZE: 16
@raw iter_count: 0
@raw will_explode: 0
@raw buttons_ptr:  0
@raw button_count: 0 input_button_count: 0
@raw visit_head_ptr: 0
@raw next_head_ptr: 0
# next len d1 d2 d3 d4 
@raw SEEN_STRUCT_SIZE: 6
@raw seen_map: -1 1 0 0 0 0
