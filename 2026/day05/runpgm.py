#!/usr/bin/env python3

import sys
import abdel1_intcode

if len(sys.argv) < 2 or sys.argv[1] == '-':    
   input_text = sys.stdin.read()
else:
   with open(sys.argv[1], "rt") as f:
    input_text = f.read()

input_words = list(map(ord, input_text))

with open('a.intcode', 'rt') as f:
    intcode_program = list(map(int, f.read().split(',')))

output = abdel1_intcode.compute(intcode_program, input_words, block=False)
print("".join(map(chr, output)), end=None)
