# The matrix package

`cl-oqs/matrices` is internal. Its interface can change in any release, and no function of `cl-oqs` takes or
returns one of its matrices.

It has all of the library's linear algebra, so that a better one can replace it one day
([ROADMAP.md](https://github.com/thephoeron/cl-oqs/blob/main/ROADMAP.md#linear-algebra-now-and-later)). Four rules make that possible:

1. No file outside `src/matrices.lisp`, `src/factors.lisp` and `src/sparse.lisp` touches the storage of a matrix.
   [storage.lisp](https://github.com/thephoeron/cl-oqs/blob/main/tests/storage.lisp) checks the sources for it.
2. The operations below work on whole matrices, and what each does is all that callers may rely on.
3. The contract has [tests of its own](https://github.com/thephoeron/cl-oqs/blob/main/tests/contract.lisp), against plain code by the definitions on ordinary
   arrays, as have the [maps between Hermitian matrices](https://github.com/thephoeron/cl-oqs/blob/main/tests/sparse.lisp). A replacement has to pass them.
4. Every operation works in floats, and all but the exponential, the eigenvectors, the steps of a solver and the maps between
   Hermitian matrices work in rationals too, without rounding.

A matrix is dense or sparse, and has double-floats or rationals. A mixture of floats and rationals gives floats. This
page is made from the docstrings by [reference.lisp](https://github.com/thephoeron/cl-oqs/blob/main/tests/tools/reference.lisp).

## Numbers that are too small

### Macro `without-underflow`

```text
without-underflow &body body

The values of BODY, in which a result too small for a double-float is 0 on every Lisp, and no error.
```

## The kinds of matrix

### Class `matrix`

```text
A matrix of any kind.
```

### Function `matrix-rows`

```text
matrix-rows object

The number of rows of a matrix.
```

### Function `matrix-columns`

```text
matrix-columns object

The number of columns of a matrix.
```

### Function `exact-p`

```text
exact-p matrix

True when MATRIX holds rationals.
```

### Function `sparse-p`

```text
sparse-p matrix

True when MATRIX is sparse.
```

## Making matrices

### Function `matrix-of`

```text
matrix-of array &key (kind :any) (operator nil) (name (quote matrix))

A fresh dense matrix with the entries of ARRAY, a two-dimensional array of numbers.
KIND is :FLOAT, or :ANY for rationals when every entry is rational and floats otherwise.
Signals ARGUMENT-ERROR for anything else, about the argument NAME of OPERATOR.
```

### Generic function `sparse-of`

```text
sparse-of matrix

MATRIX as a sparse matrix of the same kind of number.
```

### Generic function `dense-of`

```text
dense-of matrix

MATRIX as a dense matrix of the same kind of number.  It may be MATRIX
itself, so the caller must not change it.
```

### Function `array-of`

```text
array-of matrix

A fresh two-dimensional array with the entries of MATRIX: complex double-floats, or
rationals and complex rationals.
```

### Generic function `floating`

```text
floating matrix

MATRIX in double-floats, sparse when it is sparse.  It may be MATRIX itself.
```

### Function `zero-matrix`

```text
zero-matrix rows columns &optional exact

A fresh dense matrix of zeros, of rationals when EXACT is true.
```

### Function `zero-like`

```text
zero-like matrix

A fresh dense matrix of zeros with the size and the kind of number of MATRIX.
```

### Function `identity-matrix`

```text
identity-matrix size &optional exact

A fresh dense identity matrix, of rationals when EXACT is true.
```

### Function `unit-column`

```text
unit-column size place &optional exact

A fresh matrix of one column and SIZE rows, with a 1 in row PLACE.
```

### Function `copy-of`

```text
copy-of matrix

A fresh dense matrix with the entries of MATRIX.
```

### Function `copy-into`

```text
copy-into target source

Give the dense matrix TARGET the entries of SOURCE, a dense matrix of the same kind and
size.  Returns TARGET.
```

## Arithmetic

### Function `clear`

```text
clear target

Make every entry of the dense matrix TARGET 0.  Returns TARGET.
```

### Generic function `add-scaled`

```text
add-scaled target scale matrix

Add SCALE times MATRIX to the dense matrix TARGET, and return TARGET.
Both hold the same kind of number, and SCALE is a rational number when they are exact.
```

### Function `add-product`

```text
add-product target scale a b

Add SCALE times the product of A and B to the dense matrix TARGET, and return TARGET.
Either of A and B may be sparse, and neither may be TARGET.  All hold the same kind of
number, and SCALE is a rational number when they are exact.
```

### Function `add-kronecker`

```text
add-kronecker target scale a b

Add SCALE times the Kronecker product of A and B to the dense matrix TARGET, and return
TARGET.  The entry in row (I, K) and column (J, L) of the product is A[I, J] B[K, L], and the
pair (I, K) counts K fastest.
```

### Generic function `add-adjoint`

```text
add-adjoint target

Add to the dense square matrix TARGET its own adjoint, in place.
Returns TARGET.
```

### Function `product`

```text
product a &rest more

The product of the matrix A and MORE, from left to right, as a fresh dense matrix.  It
holds rationals when all of them do.
```

### Function `scaled`

```text
scaled scale matrix

SCALE times MATRIX, as a fresh dense matrix.  A float SCALE makes it floats.
```

### Function `combination`

```text
combination weights matrices

The sum of MATRICES, a list that isn't empty, each times its member of the list WEIGHTS,
as a fresh dense matrix.  It holds rationals when all of them do.
```

### Function `adjoint`

```text
adjoint matrix

The conjugate transpose of MATRIX, fresh, and sparse when MATRIX is.
```

### Function `transposed`

```text
transposed matrix

The transpose of MATRIX, fresh, and sparse when MATRIX is.
```

### Function `conjugated`

```text
conjugated matrix

MATRIX with each entry conjugated, fresh, and sparse when MATRIX is.
```

### Function `kronecker`

```text
kronecker a b

The Kronecker product of A and B, as ADD-KRONECKER orders it, fresh and dense.
```

## Rearranging

### Function `reshaped`

```text
reshaped matrix rows columns

A fresh dense matrix of ROWS and COLUMNS with the entries of MATRIX in the same row-major
order.
```

### Function `realigned`

```text
realigned matrix k l i j

The matrix with the entry of MATRIX in row (A, B) and column (C, D) in row (A, C) and
column (B, D), fresh and dense.  A is below K, B below L, C below I and D below J, and the
second of each pair counts fastest.  With the sizes K, I, L and J it undoes itself.  It takes
the matrix of a map on states to its Choi matrix, and back.
```

### Function `submatrix`

```text
submatrix matrix rows columns

The entries of MATRIX in the lists ROWS and COLUMNS of row and column numbers, as a fresh
dense matrix in their order.
```

### Function `traced-out`

```text
traced-out matrix before size after

The trace of the square MATRIX over the middle one of three factors, whose dimensions are
BEFORE, SIZE and AFTER, as a fresh dense matrix.
```

## Numbers from matrices

### Function `matrix-trace`

```text
matrix-trace matrix

The trace of the square dense matrix MATRIX.
```

### Function `trace-of-product`

```text
trace-of-product a b

The trace of the product of A, which may be sparse, and the dense matrix B.
```

### Function `inner-product`

```text
inner-product a b

The sum of the entries of the dense matrix B, each times the conjugate of the entry of the
dense matrix A in its place.  Both have the same size and kind.
```

### Function `largest-entry`

```text
largest-entry matrix

The largest absolute value among the entries of the dense MATRIX, a double-float.
```

### Function `one-norm`

```text
one-norm matrix

The largest sum of the absolute values in a column of the dense MATRIX, a double-float.
```

### Function `frobenius-norm`

```text
frobenius-norm matrix

The root of the sum of the squared absolute values of the dense MATRIX, a double-float.
```

### Function `asymmetry`

```text
asymmetry matrix

The largest absolute value in the difference between the square MATRIX and its adjoint: a
double-float, or the integer 0 when an exact MATRIX is its own adjoint.
```

## Factors

### Function `factorise`

```text
factorise matrix &key (tolerance (* 16 (matrix-rows matrix) double-float-epsilon)) (scale 0)

The FACTORISATION of the square MATRIX.  Each pivot in floats is the largest entry that is
left, and elimination stops at the first that is at most TOLERANCE times the first of all, or times SCALE
when that is larger: the size of the terms that MATRIX is a sum of, whose rounding it has.
FACTORISATION-SMALLEST-KEPT and FACTORISATION-LARGEST-DROPPED then tell how clear that cut
was.  In rationals only a pivot of 0 stops it, and both are NIL.
```

### Function `factorisation-rank`

```text
factorisation-rank object

The number of pivots that count as different from 0.
```

### Function `factorisation-smallest-kept`

```text
factorisation-smallest-kept object

The absolute value of the smallest pivot that counts as different from 0, or NIL in rationals.
```

### Function `factorisation-largest-dropped`

```text
factorisation-largest-dropped object

The absolute value of the largest pivot that counts as 0, or NIL in rationals.  It is 0 when none does.
```

### Function `solve`

```text
solve factorisation right

The matrix X with A X = RIGHT, fresh and dense, for the matrix A of FACTORISATION; or NIL
when its rank is below its size.  RIGHT is dense and has the kind of number of A.
```

### Function `null-vectors`

```text
null-vectors factorisation

A list of columns, fresh dense matrices, that span what the matrix of FACTORISATION takes
to 0.  There are as many as its rank falls short of its size.
```

### Function `ldl`

```text
ldl matrix &key (tolerance (* 16 (matrix-rows matrix) double-float-epsilon))

A list of conses (D . V) of a real number that isn't 0 and a fresh dense column, with the
square Hermitian MATRIX the sum of all D V V*.  The columns are independent, so MATRIX has as
many negative eigenvalues as there are negative Ds.  In floats what is left counts as 0 once no
entry of it is larger than TOLERANCE times the largest entry of MATRIX; in rationals the sum is
exact.
```

### Function `exponential`

```text
exponential matrix

The exponential of the square MATRIX, in floats, as a fresh dense matrix, by scaling, a Pade
approximant and squaring.
```

### Function `exponential-derivative`

```text
exponential-derivative matrix direction

The exponential of the square MATRIX, and as the second value its derivative there along DIRECTION, a matrix of the same
size: the part of first order in H of the exponential of MATRIX + H DIRECTION.  Both are fresh dense matrices in floats.  It is
the derivative of the steps of EXPONENTIAL (Al-Mohy and Higham 2009, SIAM J. Matrix Anal. Appl. 30, 1639).
```

### Function `hermitian-eigen`

```text
hermitian-eigen matrix

The eigenvalues of the Hermitian MATRIX, a list of double-floats in rising order, and a fresh
dense matrix whose columns are orthonormal eigenvectors in the same order, by Jacobi's
method.
```

## Maps that are functions

### Function `exponential-action`

```text
exponential-action action state length &key (tolerance 1.0d-10) (dimension 24) (limit 100000)

The exponential of LENGTH times the map ACTION, of the dense float matrix STATE, as a fresh matrix.  LENGTH is cut into
steps, in each of which the estimated error is at most its share of TOLERANCE.  DIMENSION is the most applications of ACTION
for each step.  The second value is the number of them in all, or NIL, with NIL for the first value too, when there would
be more than LIMIT.
```

### Function `solve-by-iteration`

```text
solve-by-iteration action right start &key (tolerance 1.0d-10) (dimension 40) (limit 2000)

The matrix X, near START, for which ACTION of X is RIGHT, by the method of generalised minimal residuals (Saad and Schultz 1986,
SIAM J. Sci. Stat. Comput. 7, 856), started again after every DIMENSION applications of ACTION.  It ends when the
norm of the residual is TOLERANCE times that of RIGHT, after LIMIT applications, or when a round brings
less than a hundredth of an improvement.  Returns X, the norm of its residual over that of RIGHT, and the
number of applications.
```

## Sparse maps between Hermitian matrices

### Class `hermitian-map`

```text
A linear map from Hermitian matrices to Hermitian matrices, as the square matrix on their real numbers, by columns.  The numbers
of column J are those of VALUES from (AREF STARTS J) below (AREF STARTS (1+ J)), and PLACES has their rows, each once.
```

### Function `hermitian-map`

```text
hermitian-map left jumps &key (most most-positive-fixnum)

The map that takes a Hermitian S to K S + S K* and the sum of R L S L*, for the square matrix K = LEFT and the lists (R L) of a
real number and a matrix in JUMPS.  It works in floats.  The value is NIL when its terms, before those at one place are added, are more
than MOST numbers.
```

### Function `map-image`

```text
map-image map matrix

What the Hermitian MAP makes of the Hermitian part of the square dense MATRIX: a fresh dense matrix, equal to its own adjoint.
```

### Function `map-norm`

```text
map-norm map

The largest sum of the absolute values in a column of the Hermitian MAP, a double-float.
```

### Function `traced-map`

```text
traced-map map size

The Hermitian MAP, but with SIZE times the trace of a matrix as the first entry of its image.  When MAP keeps the trace and takes
only one matrix, whose trace isn't 0, to 0, this map has an inverse.
```

### Function `reached-steady-matrix`

```text
reached-steady-matrix left jumps

A Hermitian matrix of the trace 1 that the map of HERMITIAN-MAP for LEFT and JUMPS takes to about 0, when the map keeps the trace: a
dense matrix.  It is looked for among those with zeros where the map can't lead to from the matrix with a 1 in its first place alone.  A
symmetry leaves many such zeros.  The value is NIL when it leaves fewer than half of all numbers 0, when one of them is on the diagonal,
or when there isn't exactly one such matrix.
```

### Function `approximate-inverse`

```text
approximate-inverse map &key (drop 0.001d0) (most most-positive-fixnum)

A function that takes a Hermitian matrix to about the one that MAP makes it from, or NIL when there are no such factors.  In them
numbers up to DROP times the largest in their column of MAP are left out (Saad 1994), but for a few steps of an iteration they are
often good enough.  Neither factor gets room for more than MOST numbers.  The first row of MAP may be full.
```

### Function `steady-directions`

```text
steady-directions map &key (size (map-norm map)) (tolerance (* 16 (matrix-rows map) double-float-epsilon))

How many linearly independent Hermitian matrices the MAP takes to about 0, when none of its eigenvalues has a positive real part
and 0 has as many eigenvectors as its multiplicity.  One counts when its rate, about the absolute value of an eigenvalue, is at most
TOLERANCE times SIZE: the size of the terms that MAP is a sum of, whose rounding it has.

The second value is one of them, a dense matrix that comes from the identity by solves with MAP alone, so it has zeros where MAP
keeps them.  When there is none, it is for the smallest rate.  The third value is the smallest rate that didn't count, or NIL, and
the fourth the largest that did, or 0.
```

### Function `resolvent`

```text
resolvent map &key (size (map-norm map))

A function that solves A(X) + i W X = R, for A the Hermitian MAP of SIZE that keeps the trace, so that A(X) has the trace 0.  Its
arguments are the real number W and the square matrix R of the trace 0.  Its value is the X of the trace 0, a dense matrix of any
kind, or NIL when there is no single one: when MAP takes a matrix of the trace 0 to about -i W times itself.
```

## Steps without garbage

### Function `make-numbers`

```text
make-numbers count

A fresh vector of COUNT zeros, for the numbers that COMBINE-INTO and ERROR-SIZE take.
```

### Function `combine-into`

```text
combine-into target base weights matrices count

Give the dense float matrix TARGET the entries of BASE plus the sum of the first COUNT members of
the simple vector MATRICES, each times its member of the vector of double-floats WEIGHTS.  All are
dense, in floats and of one size, and TARGET may be BASE.  Returns TARGET.
```

### Function `error-size`

```text
error-size result error a b tolerances

Set the first number of RESULT, a vector of double-floats, to the size of the dense float matrix
ERROR: the root of the mean over its entries of (|E| / (ABSOLUTE + RELATIVE M))^2, where M is the
larger absolute value of the entries of A and B in that place.  TOLERANCES holds ABSOLUTE and
RELATIVE.  Returns RESULT.
```
