#!/usr/bin/env python3
"""
Stress tester for the AoC 2026 day 5 "fancy microwave" button input.

The oracle is built straight from the Graphviz DFA in DOT below (so it can't
drift from the grammar), and is cross-checked against an independent regex in
`selftest`.

Input format (DOT below is the real grammar, with the two operand ranges
widened from the shortcut version: mul 0-9, div 1-9):
  * a sequence of buttons; (SPC) is skipped in the start state, so buttons may
    be separated by any number of spaces, including none ("[1][2]" is valid),
    and spaces may lead/trail
  * [A]  [*A]  [/A]  [A->B]  [oct]  [bksp]   (A, B single ASCII digits;
    mul takes 0-9, div takes 1-9 -- [/0] is the only operand-range reject)
  * no other whitespace: tab / newline / CR between buttons is INVALID.
    (One trailing "\\n" is tolerated, since files end with one.)
  * at least one button (ALLOW_EMPTY below flips this)

Subcommands
-----------
  gen valid|invalid [--seed S] [--n N]    print generated input to stdout
  fuzz --cmd "python3 sol.py" [...]       differential-test your program
  selftest                                sanity-check oracle + generators

`fuzz` contract for your program: input on stdin; exit 0 = valid input,
non-zero = invalid input. Crash/timeout on a valid input is also a failure.
"""
import argparse
import os
import random
import re
import subprocess
import sys

ALLOW_EMPTY = False   # does a button-less (or all-space) input count as valid?

DOT = r'''
# aoc 2026 day 5
digraph elven_microwave {
	{
		node [shape=Mdiamond];
		append_digit; replace_digit; divide_by; multiply_by; oct_convert; backspace;
    }
	start -> button_label [label="["];
	start -> start [label="(SPC)"];
	button_label -> append_or_replace [label="0-9"];
	append_or_replace -> append_digit [label="]"];
	append_or_replace -> replace_s2 [label="-"];
	replace_s2 -> replace_s3 [label=">"];
	replace_s3 -> replace_s4 [label="0-9"];
	replace_s4 -> replace_digit [label="]"];
	button_label -> divide_s2 [label="/"];
	divide_s2 -> divide_s3 [label="1-9"];
	divide_s3 -> divide_by [label="]"];
	button_label -> multiply_s2 [label="*"];
	multiply_s2 -> multiply_s3 [label="0-9"];
	multiply_s3 -> multiply_by [label="]"];
	button_label -> oct_s2 [label="o"];
	oct_s2 -> oct_s3 [label="c"];
	oct_s3 -> oct_s4 [label="t"];
	oct_s4 -> oct_convert [label="]"];
	button_label -> bs_s2 [label="b"];
	bs_s2 -> bs_s3 [label="k"];
	bs_s3 -> bs_s4 [label="s"];
	bs_s4 -> bs_s5 [label="p"];
	bs_s5 -> backspace [label="]"];
}
'''

# ------------------------------------------------- oracle 1: DFA from DOT ----
def build_dfa(dot):
    m = re.search(r"shape=Mdiamond\];(.*?)\}", dot, re.S)
    terminals = set(re.findall(r"\w+", m.group(1)))
    delta = {}
    for a, b, lab in re.findall(r'(\w+)\s*->\s*(\w+)\s*\[label="([^"]*)"\]', dot):
        if lab == "(SPC)":
            chars = " "
        elif len(lab) == 3 and lab[1] == "-" and lab[0].isdigit():
            chars = "".join(map(str, range(int(lab[0]), int(lab[2]) + 1)))
        else:
            assert len(lab) == 1, lab
            chars = lab
        for c in chars:
            assert (a, c) not in delta, f"nondeterministic at {a!r},{c!r}"
            delta[(a, c)] = b
    return terminals, delta


TERMINALS, DELTA = build_dfa(DOT)
KIND = {"append_digit": "append", "replace_digit": "replace", "divide_by": "div",
        "multiply_by": "mul", "oct_convert": "oct", "backspace": "bksp"}


def make_token(node, lex):
    k = KIND[node]
    if k == "append":
        return ("append", int(lex[1]))
    if k == "replace":
        return ("replace", lex[1], lex[4])      # "[1->2]"
    if k in ("div", "mul"):
        return (k, int(lex[2]))                 # "[/3]"
    return (k,)


def dfa_parse(text):
    st, buf, out = "start", "", []
    for ch in text:
        nxt = DELTA.get((st, ch))
        if nxt is None:
            return None
        if st == "start" and nxt == "start":    # skipped space
            continue
        buf += ch
        if nxt in TERMINALS:
            out.append(make_token(nxt, buf))
            buf, st = "", "start"
        else:
            st = nxt
    return out if st == "start" else None


def _strip_nl(text):
    return text[:-1] if text.endswith("\n") else text


def parse_input(text):
    """List of parsed buttons, or None if the input is invalid."""
    r = dfa_parse(_strip_nl(text))
    if r is None or (not r and not ALLOW_EMPTY):
        return None
    return r


# ----------------------------------------- oracle 2: independent regex ----
TOKEN = r"\[(?:[0-9]|\*[0-9]|/[1-9]|[0-9]->[0-9]|oct|bksp)\]"
RE_INPUT = re.compile(rf" *(?:{TOKEN} *)+", re.ASCII)


def re_valid(text):
    return RE_INPUT.fullmatch(_strip_nl(text)) is not None


# ------------------------------------------------------------ simulator ----
def press(v, b):
    """Apply a parsed button to a non-negative int display value.
    Assumes leading zeros collapse (display is an int)."""
    k = b[0]
    if k == "append":
        return int(str(v) + str(b[1]))
    if k == "mul":
        return v * b[1]
    if k == "div":
        return v // b[1]
    if k == "replace":
        return int(str(v).replace(b[1], b[2]))
    if k == "oct":
        return int(format(v, "o"))
    if k == "bksp":
        return v // 10
    raise ValueError(k)


# ------------------------------------------------------ valid generators ----
def pick(rng, edge, lo=0):
    return rng.choice(edge) if rng.random() < 0.3 else rng.randint(lo, 9)


def rand_button(rng):
    k = rng.choice(["append", "mul", "div", "replace", "oct", "bksp"])
    if k == "append":
        return f"[{pick(rng, [0, 1, 9])}]"
    if k == "mul":
        return f"[*{pick(rng, [0, 1, 9])}]"
    if k == "div":
        return f"[/{pick(rng, [1, 2, 9], 1)}]"
    if k == "replace":
        return f"[{pick(rng, [0, 9])}->{pick(rng, [0, 9])}]"
    return f"[{k}]"


def join_tokens(rng, toks, style="normal"):
    if style == "packed":
        return "".join(toks)
    if style == "ragged":
        return " " * rng.randint(0, 3) + "".join(
            t + " " * rng.choice([0, 1, 1, 2, 4]) for t in toks)
    return " ".join(toks)


def gen_valid(rng):
    """Returns (text, label)."""
    style = rng.choice(["small", "medium", "large", "singleton", "allkinds",
                        "edge", "duplicates", "packed", "ragged", "no_trailing_nl"])
    if style == "singleton":
        toks = [rand_button(rng)]
    elif style == "medium":
        toks = [rand_button(rng) for _ in range(rng.randint(10, 60))]
    elif style == "large":
        toks = [rand_button(rng) for _ in range(rng.randint(1000, 20000))]
    elif style == "allkinds":
        toks = ["[oct]", "[bksp]", f"[{rng.randint(0, 9)}]", f"[*{rng.randint(0, 9)}]",
                f"[/{rng.randint(1, 9)}]", f"[{rng.randint(0, 9)}->{rng.randint(0, 9)}]"]
        rng.shuffle(toks)
    elif style == "edge":
        pool = ["[0]", "[9]", "[*0]", "[*1]", "[*9]", "[/1]", "[/9]", "[0->0]", "[0->9]",
                "[9->0]", "[1->1]", "[oct]", "[bksp]"]
        toks = [rng.choice(pool) for _ in range(rng.randint(1, 12))]
    elif style == "duplicates":
        toks = [rand_button(rng)] * rng.randint(2, 10)
    else:  # small / packed / ragged / no_trailing_nl
        toks = [rand_button(rng) for _ in range(rng.randint(2, 6))]
    text = join_tokens(rng, toks, style if style in ("packed", "ragged") else "normal")
    if style != "no_trailing_nl" and rng.random() < 0.8:
        text += "\n"
    return text, f"valid/{style}"


# ---------------------------------------------------- invalid generators ----
BAD_TOKENS = [
    # multi-digit operands (single-digit constraint)
    "[12]", "[10]", "[00]", "[*11]", "[*10]", "[/10]", "[/12]",
    "[12->3]", "[1->23]", "[10->5]", "[1->10]", "[00->1]",
    # division by zero (the only operand-range violation)
    "[/0]",
    # negatives / signs
    "[-3]", "[*-2]", "[/-1]", "[-1->2]", "[1->-2]", "[+3]", "[*+3]",
    # empty operands
    "[]", "[*]", "[/]", "[->]", "[1->]", "[->2]",
    # bracket problems
    "3]", "[3", "3", "*3", "oct", "bksp", "[[3]]", "(3)", "{3}", "[3]]", "[[3]",
    # truncated at every DFA state
    "[", "]", "[o", "[oc", "[oct", "[b", "[bk", "[bks", "[bksp", "[*", "[/",
    "[1-", "[1->", "[1->2", "[*3", "[/3",
    # spaces inside a button
    "[ 3]", "[3 ]", "[* 3]", "[ *3]", "[/ 3]", "[1 -> 2]", "[1-> 2]", "[1 ->2]",
    "[o ct]", "[oct ]", "[b ksp]",
    # whitespace other than SPC
    "\t[3]", "[3]\t", "\v[3]", "\f[3]", "\r[3]", "[3]\r", " [3]", "[3] ",
    "[3]\n[4]",
    # wrong arrows / separators
    "[1=>2]", "[1-->2]", "[1>2]", "[1→2]", "[1-2]", "[1,2]", "[1:2]",
    "[1->2->3]", "[1->2]]",
    # unknown / case-variant / decorated ops
    "[hex]", "[OCT]", "[Oct]", "[BKSP]", "[Bksp]", "[bksp3]", "[oct1]",
    "[%3]", "[^3]", "[**3]", "[//3]", "[*/3]", "[x3]", "[dec]", "[bin]",
    "[back]", "[backspace]", "[oc]", "[bks]", "[octal]",
    # non-ASCII digits (isdigit()/\d traps)
    "[٣]", "[３]", "[²]", "[*٣]", "[/３]",
    "[١->2]", "[1->２]",
    # non-integer numerals
    "[1.5]", "[*2.5]", "[/0.5]", "[0x3]", "[3e1]", "[1_0]",
    # junk adjacent to a button / separators
    "[3]x", "x[3]", "[3]#c", "[1],[2]", "[1];[2]",
    # control characters / NUL
    "[3\x00]", "\x00[3]", "[\x0b3]",
]

BLOCK_BAD = [
    ("", "empty-input"), ("\n", "only-newline"), ("\n\n", "two-newlines"),
    ("   ", "only-spaces"), ("   \n", "spaces+newline"), (" \n ", "space-nl-space"),
]


def gen_invalid(rng):
    """Returns (text, label). Label is advisory; the oracle decides truth."""
    kind = rng.choice(["corpus"] * 4 + ["mutate", "truncate", "newline_sep",
                                        "tab_sep", "block", "garbage", "garbage"])
    if kind == "block":
        text, lab = rng.choice(BLOCK_BAD)
        return text, f"invalid/{lab}"
    toks = [rand_button(rng) for _ in range(rng.randint(0, 8))]
    sp = rng.choice(["normal", "packed", "ragged"])
    if kind == "corpus":
        bad = rng.choice(BAD_TOKENS)
        toks.insert(rng.randint(0, len(toks)), bad)
        return join_tokens(rng, toks, sp) + rng.choice(["", "\n"]), f"invalid/corpus:{bad!r}"
    if kind == "truncate":
        toks = toks or [rand_button(rng)]
        t = toks[-1]
        toks[-1] = t[:rng.randint(1, len(t) - 1)]       # cut inside last button
        return join_tokens(rng, toks, sp) + rng.choice(["", "\n"]), f"invalid/truncate:{toks[-1]!r}"
    if kind in ("newline_sep", "tab_sep"):
        toks = (toks + [rand_button(rng), rand_button(rng)])[:max(2, len(toks))]
        sep = "\n" if kind == "newline_sep" else "\t"
        return sep.join(toks) + "\n", f"invalid/{kind}"
    if kind == "mutate":
        toks = toks or [rand_button(rng)]
        i = rng.randrange(len(toks))
        s = toks[i]
        ops = [
            lambda s: s[1:],                                   # drop '['
            lambda s: s[:-1],                                  # drop ']'
            lambda s: s[:-1] + s,                              # "[3[3]"
            lambda s: s[:-1] + str(rng.randrange(10)) + "]",   # extra char
            lambda s: s.replace("[", "[ ", 1),
            lambda s: s.upper() if s[1].isalpha() else s + "!",
            lambda s: s[:2] + str(rng.randrange(10)) + s[2:],  # inject digit
        ]
        toks[i] = rng.choice(ops)(s)
        return join_tokens(rng, toks, sp) + "\n", f"invalid/mutate:{toks[i]!r}"
    alpha = "[]*/->0123456789octbksp  "
    text = "".join(rng.choice(alpha) for _ in range(rng.randint(1, 20)))
    return text + rng.choice(["", "\n"]), "invalid/garbage"


# -------------------------------------------------------------- harness ----
def make_case(rng):
    """Mix of valid / invalid; truth always comes from the oracle."""
    text, label = gen_valid(rng) if rng.random() < 0.5 else gen_invalid(rng)
    return text, label, parse_input(text) is not None


def run_target(cmd, text, timeout):
    try:
        p = subprocess.run(cmd, input=text.encode("utf-8", "surrogatepass"),
                           shell=True, capture_output=True, timeout=timeout)
        return p.returncode, p.stderr.decode("utf-8", "replace")
    except subprocess.TimeoutExpired:
        return "timeout", ""


def cmd_fuzz(a):
    os.makedirs(a.out, exist_ok=True)
    seed0 = a.seed if a.seed is not None else random.randrange(1 << 30)
    print(f"base seed {seed0}")
    fails, i = 0, -1
    for i in range(a.iters):
        seed = seed0 + i
        text, label, expect_ok = make_case(random.Random(seed))
        rc, err = run_target(a.cmd, text, a.timeout)
        got_ok = rc == 0
        if rc == "timeout" or got_ok != expect_ok:
            fails += 1
            why = ("TIMEOUT" if rc == "timeout" else
                   f"expected {'accept' if expect_ok else 'reject'}, "
                   f"got {'accept' if got_ok else 'reject'} (rc={rc})")
            path = os.path.join(a.out, f"fail_seed{seed}.txt")
            with open(path, "w", encoding="utf-8", errors="surrogatepass", newline="") as f:
                f.write(text)
            shown = text if len(text) < 200 else text[:200] + "...<trunc>"
            print(f"FAIL seed={seed} [{label}] {why}\n  input={shown!r}\n  saved {path}")
            if err.strip():
                print("  stderr:", err.strip().splitlines()[-1][:200])
            if fails >= a.max_fail:
                print("too many failures, stopping")
                break
    print(f"done: {i + 1} cases, {fails} failures")
    return 1 if fails else 0


def cmd_gen(a):
    rng = random.Random(a.seed)
    g = gen_valid if a.kind == "valid" else gen_invalid
    for _ in range(a.n):
        text, label = g(rng)
        sys.stderr.write(label + "\n")
        sys.stdout.write(text)
    return 0


def cmd_selftest(_a):
    rng = random.Random(1234)
    # 1. spec examples for the simulator
    assert press(0, ("append", 3)) == 3 and press(3, ("append", 3)) == 33
    assert press(0, ("mul", 1)) == 0 and press(123, ("mul", 1)) == 123
    assert press(118, ("div", 7)) == 16 and press(16, ("div", 7)) == 2
    assert press(101, ("replace", "1", "8")) == 808
    assert press(0, ("replace", "0", "8")) == 8
    assert press(123, ("oct",)) == 173 and press(173, ("oct",)) == 255
    assert press(26, ("bksp",)) == 2 and press(2, ("bksp",)) == 0
    assert press(0, ("bksp",)) == 0
    # 2. DFA parses what we expect
    assert parse_input("[1][2->3] [oct]  [bksp] [*9]\n") == [
        ("append", 1), ("replace", "2", "3"), ("oct",), ("bksp",), ("mul", 9)]
    # 3. generated valid inputs really parse; corpus really rejected
    for _ in range(3000):
        t, lab = gen_valid(rng)
        assert parse_input(t) is not None and re_valid(t), (lab, t[:80])
    for b in BAD_TOKENS:
        assert parse_input(b) is None and not re_valid(b), repr(b)
        assert parse_input("[1] " + b + " [2]\n") is None, repr(b)
    for t, lab in BLOCK_BAD:
        assert parse_input(t) is None, lab
    # 4. DFA oracle vs independent regex oracle on char-level mutations
    alpha = "[]*/->0123456789octbksp \t\n\r"
    n = 0
    for _ in range(30000):
        t, _ = (gen_valid if rng.random() < .5 else gen_invalid)(rng)
        if len(t) > 400:
            continue
        t = list(t)
        for _ in range(rng.randint(0, 3)):
            op, i = rng.choice("ids"), rng.randint(0, len(t))
            if op == "i":
                t.insert(i, rng.choice(alpha))
            elif t and op == "d":
                del t[min(i, len(t) - 1)]
            elif t:
                t[min(i, len(t) - 1)] = rng.choice(alpha)
        t = "".join(t)
        assert (parse_input(t) is not None) == re_valid(t), repr(t)
        n += 1
    # 5. invariant: random walks stay non-negative ints
    for _ in range(300):
        bs = parse_input(gen_valid(rng)[0])
        v = 0
        for _ in range(200):
            v = press(v, rng.choice(bs))
            assert isinstance(v, int) and v >= 0
            if v > 10**30:
                v = 0
    # 6. how often does gen_invalid accidentally produce valid input?
    acc = sum(parse_input(gen_invalid(rng)[0]) is not None for _ in range(5000))
    assert acc < 50, acc
    print(f"selftest ok ({n} oracle cross-checks); gen_invalid accidentally valid: {acc}/5000")
    return 0


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="c", required=True)
    g = sub.add_parser("gen")
    g.add_argument("kind", choices=["valid", "invalid"])
    g.add_argument("--seed", type=int)
    g.add_argument("--n", type=int, default=1)
    g.set_defaults(f=cmd_gen)
    f = sub.add_parser("fuzz")
    f.add_argument("--cmd", required=True, help='e.g. "python3 sol.py"')
    f.add_argument("--iters", type=int, default=2000)
    f.add_argument("--seed", type=int)
    f.add_argument("--timeout", type=float, default=5.0)
    f.add_argument("--out", default="fuzz_failures")
    f.add_argument("--max-fail", type=int, default=10)
    f.set_defaults(f=cmd_fuzz)
    s = sub.add_parser("selftest")
    s.set_defaults(f=cmd_selftest)
    a = ap.parse_args()
    sys.exit(a.f(a))


if __name__ == "__main__":
    main()
