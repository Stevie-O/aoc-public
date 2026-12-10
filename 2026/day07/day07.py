#!/usr/bin/env python3

# here you go, "#1 on 2023 day 17 part 2"
# it was a lot of work

import numpy as np
import scipy.sparse as spp
import re 
import sys

class Equation:
    coeffs: list[int]
    labels: list[str]
    coord_x: int
    coord_y: int

    const_re = re.compile(r"^([A-Z]+) is at (\d+),(\d+)$")
    ofs_re   = re.compile(r"^([A-Z]+) is ([+-]\d+),([+-]\d+) from ([A-Z]+)$")
    mid_re   = re.compile(r"^([A-Z]+) is between ([A-Z]+) and ([A-Z]+)$")
    def __init__(self, terms : list[tuple[int, str]], coord_x: int, coord_y:int):
        self.coeffs, self.labels = zip(*terms)
        self.coord_x = int(coord_x)
        self.coord_y = int(coord_y)
    def parse(line: str) -> Equation:
        if m := Equation.const_re.match(line):
            # "A is at <position>"
		    # A = <distance> + origin
            terms = [(1, m.group(1))]
            coord_x, coord_y  = int(m.group(2)), int(m.group(3))
        elif m := Equation.ofs_re.match(line):
            #"B is delta from C"
            # B     = C + delta
        	# B - C =     delta
            terms = [(1, m.group(1)), (-1, m.group(4))]
            coord_x, coord_y = int(m.group(2)), int(m.group(3))
        elif m := Equation.mid_re.match(line):
            # "D is between E and F"
            #  D         = (E + F) / 2
            # 2D         = E + F
            # 2D - E - F = 0
            # PointEquation(2, label, -1, ref1, -1, ref2, Velocity.Zero);
            terms = [(2, m.group(1)),
                   (-1, m.group(2)),
                   (-1, m.group(3))]
            coord_x, coord_y = 0, 0
        else:
            raise ValueError(f"invalid expression: '{line}'")
        return Equation(terms, coord_x, coord_y)

if len(sys.argv) > 1:
    infile = open(sys.argv[1], 'rt')
else:
    infile = sys.stdin

with infile:
    all_equations = [Equation.parse(line) for line in infile.readlines() if line.strip()]

# find necessary variables
def find_transitive_closure(equations : list[Equation], key_nodes: list[str]) -> tuple[list[str], list[Equation]]:
    # create node -> equation mapping
    from collections import defaultdict
    node2eqn : defaultdict[str, set[Equation]] = defaultdict(set);
    for eqn in equations:
        for label in eqn.labels:
            node2eqn[label].add(eqn);

    visitedeqn : set[Equation] = set()
    visited    : set[str] = set()
    reachable_nodes : list[str] = []
    reachable_equations : list[Equation] = []
    # search order doesn't matter, so we can use a regular list
    nodes_to_visit : list[str] = []

    def schedule_visit(label: str):
        if label not in visited:
            visited.add(label)
            reachable_nodes.append(label)
            nodes_to_visit.append(label)

    for label in key_nodes:
        schedule_visit(label)

    while nodes_to_visit:
        label = nodes_to_visit.pop()
        for eqn in node2eqn[label]:
            if eqn not in visitedeqn:
                visitedeqn.add(eqn)
                reachable_equations.append(eqn)
                for eqn_unknown in eqn.labels:
                    schedule_visit(eqn_unknown)

    return reachable_nodes, reachable_equations

# find all unknowns and equations needed to solve SHOVEL and X
unknowns, equations = find_transitive_closure(all_equations, ['SHOVEL', 'X'])
label2column = { s:i for i, s in enumerate(unknowns) }

def build_matrix(unknowns: list[str], equations: list[Equation], l2c: dict[str, int]) -> spp.csr_array:
    rows = []
    cols = []
    vals = []
    num_unknowns = len(unknowns)
    num_rows = len(equations)
    num_cols = num_unknowns + 2
    for eqn_id, eqn in enumerate(equations):
        for coeff, label in zip(eqn.coeffs, eqn.labels):
            rows.append(eqn_id)
            cols.append(l2c[label])
            vals.append(coeff)
        rows.append(eqn_id); cols.append(num_unknowns + 0); vals.append(eqn.coord_x)
        rows.append(eqn_id); cols.append(num_unknowns + 1); vals.append(eqn.coord_y)
    return spp.coo_array(
            (np.asarray(vals, np.intp),
             (np.asarray(rows, np.intp),
              np.asarray(cols, np.intp))
            ),
            shape=(num_rows, num_cols),
            dtype=np.intp,
    ).tocsr()

matrix = build_matrix(unknowns, equations, label2column)
P=(1<<31)-1
P_BITS=31
from numpy.typing import ArrayLike
from typing import Any
def getmdata(m : ArrayLike | spp.csr.matrix | Any) -> ArrayLike | None:
    if spp.issparse(m):
        return m.data
    if np.ndim(m) == 0:
        return None
    return m
def madd(a : ArrayLike | spp.csr_array, b : ArrayLike | spp.csr_array) -> ArrayLike | spp.csr_array:
    x = a + b
    if (d := getmdata(x)) is not None:
        d[d>=P] -= P
    else:
        if x >= P: x -= P
    return x
def mneg_inplace(x: ArrayLike):
    # only works for mersenne P
    assert np.ndim(x) > 0
    x[x>0] ^= P
def mneg(x : ArrayLike | spp.csr_array) -> ArrayLike | spp.csr_array:
    # NOTE: only works for mersenne P
    if spp.issparse(x) or np.ndim(x)>0:
        x = x.copy()
        m = getmdata(x)
        m ^= P
        return x
    else:
        return x ^ P
def mred_inplace(x: ArrayLike):
    q = x >> P_BITS
    x &= P
    x += q
    np.right_shift(x, P_BITS, out=q)
    x &= P
    x += q
    x[x>=P]-=P
def mred(x: ArrayLike | spp.csr_array) -> ArrayLike | spp.csr_array:
    # NOTE: only works for mersenne P
    if (m := getmdata(x)) is not None:
        q = m >> P_BITS 
        m &= P
        m += q
        q = m >> P_BITS 
        m &= P
        m += q
        m[m>=P]-=P
        return x
    else:
        p = x & P
        q = x >> P_BITS
        x = p + q
        p = x & P
        q = x >> P_BITS
        x = p + q
        return 0 if x==P else x
def mmul(a: int, b: ArrayLike | spp.csr_array) -> ArrayLike | spp.csr_array:
    return mred(b * a)
def minv(b: int, throw_if_not_found: bool = True, N=P) -> int | None:
    # wow. this was a lot more code than I anticipated
    assert b>=0 and b<N
    original_b = b
    a = N
    p2_p, p1_p = 0, 1
    p2_q, p1_q = 0, 0
    # divmod will take care of this for us
    #if b == 0: raise ZeroDivisionError()
    final=False
    while b>0 or final:
        acc = p1_p * p2_q
        if acc <= p2_p:
            # 0 <= acc < p2_p < P
            new_p = p2_p - acc
        else:
            acc = (acc - p2_p) % N
            if acc != 0:
                acc = N-acc
            new_p = acc

        if final:
            return new_p
        
        new_q, new_r = divmod(a, b)
        #print(f"new_q={new_q}, new_r={new_r}, acc={acc}, new_p={new_p}")
        p2_q, p1_q = p1_q, new_q
        p2_p, p1_p = p1_p, new_p

        if new_r == 0:
            if b != 1:
                if throw_if_not_found:
                    raise ValueError(f"{original_b} does not have a modular multiplicative inverse mod {N} (gcd={b})")
                return None
            # set b=0
            b=1
            final=True
        else:
            a = b
            b = new_r
            # run the loop one last time

#print(minv(3, N=7))
matrix_data = getmdata(matrix)
matrix_data[matrix_data<0] += P
assert ((matrix_data>=0) & (matrix_data<P)).all()
np.set_printoptions(linewidth=150)

from scipy.sparse import SparseEfficiencyWarning
import warnings
warnings.simplefilter("ignore", SparseEfficiencyWarning)
def rred(m : spp.csr_array, num_unknowns: int):
    min_pivot_row = 0
    for c in range(num_unknowns):
        m.eliminate_zeros()
        m.sort_indices()
        assert ((m.data>=0)&(m.data<P)).all()
        # find raw memory indices where column c is ~~nonzero~~ **populated**
        # since we called eliminate_zeros(), it does mean c is nonzero
        nzidxs = np.flatnonzero(m.indices == c)
        if nzidxs.size == 0:
            continue
        # find the row index of each element
        # searchsorted(side='right') is necessary in case there are empty rows, but returns the index of the NEXT row
        # so we need to -1 to get back to proper indexing
        row_idxs = np.searchsorted(m.indptr, nzidxs, side='right') - 1

        # m.data: raw CSR data for the whole matrix
        nzvals = m.data[nzidxs]
        # try untangling this, Sonnet
        row_sortkey =  nzvals + P * (row_idxs < min_pivot_row)
        # pivot_element_idx is a sensible index into these parallel arrays: row_sortkey; nzvals; nzidxs
        pivot_element_idx = np.argmin(row_sortkey)
        pivot_element_value = nzvals[pivot_element_idx]
        assert pivot_element_value != 0
        # so we have to subtract 1 
        # NOBODY ~~KNOWS WHAT HAPPENED TO CHIN-PO!~~ ~~GETS TO SEE THE WIZARD!~~ where was I
        # oh right
        # nobody needs row_sortkey or nzidxs anymore
        del row_sortkey; del nzidxs

        # make everything we need contiguous
        nzvals[pivot_element_idx], nzvals[-1] = nzvals[-1], nzvals[pivot_element_idx]
        row_idxs[pivot_element_idx], row_idxs[-1] = row_idxs[-1], row_idxs[pivot_element_idx]
        rows_to_fix = row_idxs[:-1]
        fix_scalars = nzvals[:-1]
        pivot_row = row_idxs[-1]

        if pivot_row < min_pivot_row:
            # this can happen if there is no pivot row for this column
            continue

        #print(f"pivot row for c={c}: {pivot_row} = {m[pivot_row].toarray()}")

        if pivot_element_value >= (P>>1):
            pivot_element_value = mneg(pivot_element_value)
            #m[pivot_row] = mneg(m[pivot_row], True)
            # oh god this doesn't work because it operates on a *copy*.
            #mneg(m[pivot_row], True)
            mneg_inplace(m.data[m.indptr[pivot_row]: m.indptr[pivot_row+1]])
            #print(f"negate pivot row to {m[pivot_row].toarray()}");
            assert ((m.data>=0)&(m.data<P)).all()
        if pivot_element_value > 1:
            # divide by the pivot element (NOTE: this happens frequently on real puzzle input. lots of inverse powers of 2 due to "halfway between")
            pivot_inv = minv(pivot_element_value)
            #m[pivot_row] = mmul(m[pivot_row], pivot_inv)
            row_slice = m.data[m.indptr[pivot_row]: m.indptr[pivot_row+1]] 
            row_slice *= pivot_inv
            mred_inplace(row_slice)
            #print(f"scale pivot row to {m[pivot_row].toarray()}");
            assert ((m.data>=0)&(m.data<P)).all()
        if fix_scalars.size > 0:
            neg_row = mneg(m[pivot_row])
            m[rows_to_fix] += mmul(neg_row, fix_scalars[:, np.newaxis])
            m.data[m.data>=P] -= P
            assert ((m.data>=0)&(m.data<P)).all()
            #print('255 OK')
        if pivot_row != min_pivot_row:
            # ugh this isn't very fast but ughhh
            m[min_pivot_row], m[pivot_row] = m[pivot_row], m[min_pivot_row]
        min_pivot_row += 1

        assert m.data[m.indices==c].sum() == 1
        #print()
        #print(m.toarray())

rred(matrix, len(unknowns))
print(matrix[:2, -2:].toarray())
