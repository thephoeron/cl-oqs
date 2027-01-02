# Reference

Every symbol that the package `cl-oqs` exports, with its documentation in the code. This page is made
by [reference.lisp](https://github.com/thephoeron/cl-oqs/blob/main/tests/tools/reference.lisp) and not written by hand. In the texts, words in
capitals are arguments or symbols, `V*` is the adjoint of V, and `(x)` the tensor product. The
[other pages](index.md) explain how the parts work together, with examples.

## The conditions

### Condition `oqs-condition`

```text
The root of every condition that CL-OQS signals.
```

### Generic function `oqs-condition-operator`

```text
oqs-condition-operator condition

The exported operator that signalled the condition, or NIL
when it isn't known.
```

### Condition `oqs-error`

```text
The root of the errors of CL-OQS: the call can't go on as asked.
```

### Condition `argument-error`

```text
Signalled when an operator gets an argument that it can't accept.
```

### Generic function `argument-error-name`

```text
argument-error-name condition

The name of the argument that was wrong.
```

### Generic function `argument-error-value`

```text
argument-error-value condition

The value that was given.
```

### Generic function `argument-error-expected`

```text
argument-error-expected condition

A string that says what was expected.
```

### Condition `dimension-mismatch`

```text
Signalled when matrices, states or spaces don't have the
dimensions that an operation needs.
```

### Generic function `dimension-mismatch-expected`

```text
dimension-mismatch-expected condition

The dimensions that the operation needs, as a list, or one number.
```

### Generic function `dimension-mismatch-actual`

```text
dimension-mismatch-actual condition

The dimensions that it was given, in the same form.
```

### Condition `not-hermitian`

```text
Signalled when a Hamiltonian, a state or an observable has to be its
own adjoint and isn't.
```

### Generic function `not-hermitian-deviation`

```text
not-hermitian-deviation condition

The largest absolute value in the difference from the adjoint.
```

### Generic function `not-hermitian-tolerance`

```text
not-hermitian-tolerance condition

The largest deviation that is accepted.
```

### Condition `negative-rate`

```text
Signalled when the rate of a jump is negative, as it is given or, for a rate
that depends on time, when a solver first meets it.
```

### Generic function `negative-rate-rate`

```text
negative-rate-rate condition

The rate, a negative real.
```

### Generic function `negative-rate-time`

```text
negative-rate-time condition

The time at which the rate had that value, or NIL for a constant one.
```

### Condition `not-traceless`

```text
Signalled when an operator that goes with a matrix of coefficients has a trace
other than 0.  With such an operator the test on the matrix would refuse valid generators.
```

### Generic function `not-traceless-index`

```text
not-traceless-index condition

The place of the operator in the list, from 0 on.
```

### Generic function `not-traceless-trace`

```text
not-traceless-trace condition

Its trace.
```

### Condition `not-positive`

```text
Signalled when a Hermitian matrix has a negative eigenvalue where it can't
have one.
```

### Generic function `not-positive-weight`

```text
not-positive-weight condition

A negative weight in the matrix's sum of weighted squares.
```

### Condition `unsupported-generator`

```text
Signalled when an operator is given a kind of generator that it can't
work with, such as one that isn't in Lindblad form for a trajectory.
```

### Generic function `unsupported-generator-generator`

```text
unsupported-generator-generator condition

The generator.
```

### Generic function `unsupported-generator-reason`

```text
unsupported-generator-reason condition

A string that says what it lacks.
```

### Condition `step-limit-reached`

```text
Signalled when a solver would need more steps than it is allowed, or steps so
short that they don't change the time.
```

### Generic function `step-limit-reached-time`

```text
step-limit-reached-time condition

The time that was reached.
```

### Generic function `step-limit-reached-steps`

```text
step-limit-reached-steps condition

The number of steps taken.
```

### Condition `several-steady-states`

```text
Signalled when a generator has more than one steady state.
```

### Generic function `several-steady-states-count`

```text
several-steady-states-count condition

The number of linearly independent ones.
```

### Generic function `several-steady-states-smallest-kept`

```text
several-steady-states-smallest-kept condition

About the smallest rate that wasn't taken for 0, or NIL.
```

### Generic function `several-steady-states-largest-dropped`

```text
several-steady-states-largest-dropped condition

The largest rate that was, or NIL in rationals.
```

### Condition `no-steady-state`

```text
Signalled when no state is steady to within the tolerance.  Every generator in
Lindblad form has one, so then the tolerance is too small.
```

### Generic function `no-steady-state-smallest-kept`

```text
no-steady-state-smallest-kept condition

About the smallest rate, which wasn't taken for 0, or NIL.
```

### Condition `leaked-weight`

```text
Signalled when a channel on some of the levels of a system would lose weight to the
others, and the caller hasn't said what becomes of it.
```

### Generic function `leaked-weight-weight`

```text
leaked-weight-weight condition

The largest probability with which a state is lost.
```

### Generic function `leaked-weight-tolerance`

```text
leaked-weight-tolerance condition

The largest that passes without a word on what becomes of it.
```

### Condition `no-such-source`

```text
Signalled when the light of a system isn't that of a source with a main photon and at
times one extra photon in each pulse.
```

### Generic function `no-such-source-value`

```text
no-such-source-value condition

The number that no such source can have.
```

### Generic function `no-such-source-reason`

```text
no-such-source-reason condition

A sentence that says what is wrong with it.
```

### Condition `not-converged`

```text
Signalled when an iteration ends before it is as close to the solution as it should be.
```

### Generic function `not-converged-residual`

```text
not-converged-residual condition

How far from solved the problem was in the end.
```

### Generic function `not-converged-tolerance`

```text
not-converged-tolerance condition

How close it should have been.
```

### Generic function `not-converged-steps`

```text
not-converged-steps condition

The number of steps that were taken.
```

### Condition `oqs-warning`

```text
The root of the warnings of CL-OQS: the call goes on, but not quite as asked.
```

### Condition `no-threads`

```text
Signalled as a warning when a call asks for threads that this Lisp can't have.  The results are the same.
```

### Generic function `no-threads-requested`

```text
no-threads-requested condition

The number of threads that was asked for.
```

## Spaces and operators

### Class `hilbert-space`

```text
A space of finite dimension.  Its basis vectors are numbered from 0.
```

### Generic function `space-dimension`

```text
space-dimension space

The dimension of SPACE.
```

### Class `levels`

```text
A ladder of levels, the lowest first, such as a qubit or a transmon.
```

### Function `make-levels`

```text
make-levels dimension

A space of DIMENSION levels, an integer that is at least 1.
```

### Function `qubit`

```text
qubit

A space of two levels.  Basis vector 0 is the lower one.
```

### Class `oscillator`

```text
A harmonic oscillator cut off above a level.  Basis vector N has N quanta.
```

### Function `make-oscillator`

```text
make-oscillator dimension

A harmonic oscillator with its lowest DIMENSION levels, so from 0 to DIMENSION - 1 quanta.
```

### Class `spin`

```text
A spin J.  Its basis vectors are those with the z component M, from J down
to -J.
```

### Function `make-spin`

```text
make-spin quantum-number

A spin with QUANTUM-NUMBER J, a multiple of 1/2 that is at least 1/2.
```

### Generic function `spin-quantum-number`

```text
spin-quantum-number spin

The largest value J of the z component, a half or whole number.
```

### Class `product-space`

```text
The tensor product of several spaces.  The number of the last factor's basis
vector counts fastest.
```

### Function `make-product-space`

```text
make-product-space &rest factors

The tensor product of the spaces FACTORS, of which there is at least one.
```

### Function `product-space-factors`

```text
product-space-factors space

A fresh list of the factors of SPACE, or of SPACE alone when it isn't a product.
```

### Function `identity-operator`

```text
identity-operator space

The identity on SPACE, in integers.
```

### Generic function `lowering-operator`

```text
lowering-operator space

The operator that takes one quantum from SPACE.  On an oscillator, or a ladder
of levels, it takes basis vector N to the root of N times basis vector N - 1.  On a spin it lowers
the z component by 1, with the usual factor.
```

### Function `raising-operator`

```text
raising-operator space

The adjoint of the LOWERING-OPERATOR of SPACE.
```

### Function `number-operator`

```text
number-operator space

The number of quanta in SPACE, a ladder of levels or an oscillator: N on basis vector N.
```

### Function `spin-operator`

```text
spin-operator space component

The COMPONENT :X, :Y or :Z of the spin SPACE, in units of h-bar.
```

### Function `pauli-operator`

```text
pauli-operator component

The Pauli matrix COMPONENT, :X, :Y or :Z, in integers.
```

### Function `transition-operator`

```text
transition-operator space to from

The operator on SPACE that takes basis vector FROM to basis vector TO, and all others to 0.
In a product each may be a list with a number for each factor.
```

### Function `basis-vector`

```text
basis-vector space place

Basis vector PLACE of SPACE, in integers.  In a product PLACE may be a list with a number for
each factor.
```

### Function `coherent-vector`

```text
coherent-vector space amplitude

The coherent state of AMPLITUDE, a number, on the oscillator SPACE, in double-floats.  Its
entries go like the powers of AMPLITUDE over the roots of the factorials, and what the cut-off
leaves is scaled to norm 1.  So the cut-off has to be well above the square of AMPLITUDE.
```

### Function `density-operator`

```text
density-operator vector

The state V V* of VECTOR V, rational when VECTOR is.  Its trace is 1 when VECTOR has norm 1.
```

### Function `tensor-product`

```text
tensor-product first &rest more

The Kronecker product of FIRST and MORE, which are all two-dimensional arrays or all vectors,
fresh.  The last factor counts fastest, as in a PRODUCT-SPACE.
```

### Function `operator-on`

```text
operator-on space places operator

The array OPERATOR, which acts on the factors of the product SPACE that PLACES names, as a
fresh array that acts on all of SPACE and leaves the other factors alone.  PLACES is the number of
a factor from 0 on, or a list of several, in the order in which OPERATOR has them.
```

### Function `partial-trace`

```text
partial-trace state space places

The state of the factors of the product SPACE that PLACES names, when all of SPACE is in STATE,
a density matrix or a vector: a fresh array, with the factors in the order of SPACE.  PLACES is the
number of a factor from 0 on, or a list of several.
```

### Function `operator-product`

```text
operator-product operator &rest more

The product of OPERATOR and MORE, from left to right, as a fresh array.
```

### Function `operator-combination`

```text
operator-combination weights operators

The sum of the arrays in the list OPERATORS, each times the number in its place in the list
WEIGHTS, as a fresh array.  There is at least one.
```

### Function `operator-adjoint`

```text
operator-adjoint operator

The conjugate transpose of the array OPERATOR, fresh.
```

### Function `expectation`

```text
expectation operator state

The mean of the array OPERATOR in STATE, a density matrix or a vector: a complex
double-float, or a rational number when both are rational.
```

## Generators

### Class `evolution-generator`

```text
A linear map on states that says how they change in time.  A new kind of
generator is a subclass with a method on EVOLUTION-GENERATOR-ACTION.
```

### Generic function `evolution-generator-dimension`

```text
evolution-generator-dimension evolution-generator

The dimension of the space.
```

### Generic function `evolution-generator-time-dependence`

```text
evolution-generator-time-dependence evolution-generator

:CONSTANT, :PIECEWISE-CONSTANT, when it changes only at
the breakpoints, or :SMOOTH.
```

### Function `evolution-generator-breakpoints`

```text
evolution-generator-breakpoints generator

A fresh list of the times at which GENERATOR may jump or have a kink, in rising order.
```

### Generic function `evolution-generator-action`

```text
evolution-generator-action generator state &optional time

What GENERATOR gives for STATE at TIME: a fresh array.  STATE is a
two-dimensional array and needn't be a density matrix.  A method on a new kind of generator
gets an array and a real number, has to be linear in STATE, and changes nothing.
```

### Generic function `evolution-generator-matrix`

```text
evolution-generator-matrix generator &optional time

The matrix of GENERATOR at TIME, as a fresh array.  It acts on the entries of a
state in row-major order, and has as many rows as there are.
```

### Generic function `evolution-generator-exact-p`

```text
evolution-generator-exact-p generator

True when GENERATOR is computed in rationals on rational states.
```

### Class `lindblad-generator`

```text
A generator with a Hamiltonian and jumps, each a rate and an operator.
```

### Function `make-lindblad-generator`

```text
make-lindblad-generator hamiltonian jumps &key breakpoints piecewise-constant

The generator with HAMILTONIAN and the list JUMPS, in units in which h-bar is 1.

HAMILTONIAN is a Hermitian array, or a list of terms that are added up, or NIL for none.  A term is
an array, or a cons (COEFFICIENT . ARRAY) of a Hermitian array and a real number or a function that
gives one for a time.  Each member of JUMPS is a cons (RATE . OPERATOR) of a real number that isn't
negative, or a function that gives one for a time, and an array.

BREAKPOINTS is a list of the times at which a coefficient or a rate jumps or has a kink.  Every
solver ends a step there.  With PIECEWISE-CONSTANT the functions are constant between them, and are
only called at times in between.

Signals NOT-HERMITIAN, NEGATIVE-RATE, DIMENSION-MISMATCH or ARGUMENT-ERROR.
```

### Function `make-evolution-generator-from-coefficients`

```text
make-evolution-generator-from-coefficients hamiltonian coefficients operators

The Lindblad generator with HAMILTONIAN, as in MAKE-LINDBLAD-GENERATOR, and the rest
sum of A[i, j] (F_i S F_j* - (F_j* F_i S + S F_j* F_i) / 2) on a state S, where A is the Hermitian
array COEFFICIENTS and F_i the members of the list OPERATORS, linearly independent arrays of trace 0.
It is a generator of channels exactly when A has no negative eigenvalue, and signals NOT-POSITIVE
otherwise.  Its jumps come from A = sum of D V V*: each has the rate D and the operator
sum of V_i F_i.  They are rational when all of the input is.
```

### Function `evolution-generator-hamiltonian`

```text
evolution-generator-hamiltonian generator &optional (time 0)

The Hamiltonian of the Lindblad GENERATOR at TIME, as a fresh array.
```

### Function `evolution-generator-jumps`

```text
evolution-generator-jumps generator &optional (time 0)

The jumps of the Lindblad GENERATOR at TIME, in the order in which they were given: a fresh list
of conses (RATE . OPERATOR) of a real number and a fresh array.
```

### Function `evolution-generators-equal-p`

```text
evolution-generators-equal-p a b &key (time 0) (tolerance 1.0d-12)

True when the generators A and B do the same to every state at TIME.  Their Hamiltonians and
jumps may still differ, since one generator can be split into them in many ways.  In floats the
largest difference between their matrices may be TOLERANCE times the largest entry; when both are
exact there may be none.
```

## Generators of weak coupling to baths

### Class `bloch-redfield-generator`

```text
A generator for weak coupling to baths, which isn't in Lindblad form: a state can get negative
probabilities.  So there are no trajectories and no channels for it.
```

### Function `make-bloch-redfield-generator`

```text
make-bloch-redfield-generator hamiltonian couplings

The generator of a system with the constant HAMILTONIAN that is weakly coupled to baths.  COUPLINGS is a list of
conses (A . S), for each bath a Hermitian array and a function: S(W) is the spectrum of the bath at W, the rate at which
it takes the energy W from the system through an entry of A of size 1. When W is negative it gives the system the energy -W.  For a bath
in equilibrium at the temperature T, S(-W) = exp(-W / T) S(W).

Shifts of the energies by the bath are left out.  The result needn't keep states positive: STATE-POSITIVE-P tells.  EVOLVE,
EVOLVE-MEANS, EVOLUTION-MATRIX and STEADY-STATE take it, but trajectories and channels need a generator in Lindblad form, which
MAKE-SECULAR-GENERATOR makes from the same arguments.
```

### Function `make-secular-generator`

```text
make-secular-generator hamiltonian couplings &key (tolerance 1.0d-9)

The generator in Lindblad form for the arguments of MAKE-BLOCH-REDFIELD-GENERATOR, when all frequencies of the system that
differ do so by far more than the rates.  For each difference W of two energies there is a jump, the part of A that takes W from the
system, at the rate S(W).  Differences within TOLERANCE of each other, times the largest one, count as the same.

When the baths are in equilibrium at one temperature, so is the steady state, if there is only one.
```

## Evolution and steady states

### Function `evolve`

```text
evolve generator state times &key (start 0) (method :runge-kutta) steps (tolerance 1.0d-8) (step-limit 1000000)

The states at TIMES, a list that never falls, when STATE at the time START evolves under GENERATOR:
a list of fresh arrays of complex double-floats.  STATE is a density matrix, or a vector V for V V*.

METHOD is :RUNGE-KUTTA, Dormand and Prince's adaptive steps, with an estimated error below TOLERANCE
in each step, as a part of each entry.  Such a step keeps the trace, but it can make a state slightly
negative.  Or METHOD is one of those of EVOLUTION-MATRIX, which also says what STEPS and TOLERANCE
mean then.  Those keep states positive, and don't mind rates of very different sizes, but the matrix
of the evolution has as many entries as the fourth power of the dimension.

Three more methods need memory for a few dozen states only, for larger systems.  Each step is made again as two halves, and halved until the
two agree to within its share of TOLERANCE, or there are STEPS equal steps between breakpoints.

- :EXPONENTIAL-ACTION applies the exponentials of :TWO-EXPONENTIALS to the state without making them.  A generator that is constant between
  breakpoints takes one for each part.
- :KRAUS, of order 4, and :SECOND-ORDER-KRAUS, for generators in Lindblad form.  Every step is a sum of terms A S A*, so no state gets
  a negative probability beyond rounding, however long the steps.

Signals STEP-LIMIT-REACHED when more than STEP-LIMIT steps would be needed.
```

### Function `evolve-means`

```text
evolve-means generator state times observables &key (start 0) (method :runge-kutta) steps (tolerance 1.0d-8) (step-limit 1000000)

The means of the arrays in the list OBSERVABLES at TIMES, for the evolution that EVOLVE follows with
the same arguments: a fresh array with a row for each time and a column for each observable.  A
Hermitian observable has double-floats in its column, and any other complex double-floats.  No state is
kept, so this takes less memory than EVOLVE.
```

### Function `evolution-matrix`

```text
evolution-matrix generator start end &key (method :exponential) steps (tolerance 1.0d-10) (step-limit 100000)

The matrix of the evolution under GENERATOR from the time START to END, as a fresh array.  It takes
the entries of a state in row-major order to those of the state that it becomes.

METHOD is :THREE-EXPONENTIALS, which :EXPONENTIAL means, or :TWO-EXPONENTIALS, both of order 4, or
:ONE-EXPONENTIAL of order 2.  A generator that doesn't change between its breakpoints takes one
exponential for each part, whatever METHOD is.  Otherwise each part between breakpoints is cut into
STEPS equal steps, or, without STEPS, into 4, 8, 16 and so on until twice as many change no entry by
more than TOLERANCE.  A STEP-LIMIT-REACHED is signalled when that would take more than STEP-LIMIT.

For a generator in Lindblad form each step is a channel, so the whole is one, to rounding.  Where a
step of order 4 wouldn't be a channel, because a rate changes fast, it is one of order 2.
```

### Function `steady-state`

```text
steady-state generator &key (time nil) tolerance

The state that GENERATOR leaves as it is, with the trace 1: a fresh array, in rationals when
GENERATOR is exact, and in floats otherwise.

In floats, a state is steady when it changes at no more than a rate that counts as 0: TOLERANCE times the size of GENERATOR, which is the
largest column sum of its matrix, or of its terms when they cancel.  By default it is 16 times the squared dimension times the rounding
error.  The second and third values are then rates: about the slowest at which the system relaxes, or NIL when it doesn't, and the
largest that counted as 0.  So a system which relaxes very slowly can be told from one with two steady states.  In rationals both are
NIL, and there is no doubt.

For a generator in Lindblad form in floats it works with sparse matrices, and takes little time as long as each level or part of the
system touches only a few others.  In rationals, and for generators of other kinds, it is one elimination on the full matrix.  For
other kinds the two values are pivots of that elimination, which are no more than hints at the rates.

When more than one state is steady, it signals SEVERAL-STEADY-STATES and picks none.  When none is
found, it signals NO-STEADY-STATE.  A generator that changes in time has a steady state only at a TIME.
```

### Function `steady-state-by-iteration`

```text
steady-state-by-iteration generator &key (time nil) (tolerance 1.0d-10) (dimension 100) (limit 5000)

A steady state of GENERATOR, in Lindblad form, for systems that are too large for STEADY-STATE: a density matrix as a fresh array, in
floats.  The second value is the Frobenius norm of the rate at which it still changes, and the third how often the generator was applied.

The memory is that of about DIMENSION + 30 states.  A symmetry can leave few numbers of a state for which the state with everything in the
first level matters.  Then a steady state comes from these alone, by a direct solution.  Otherwise, when sparse factors of the generator fit into that, with their small numbers
left out, a few applications are enough.  Otherwise, as for a chain of six spins, it starts from what the losses alone do to a state,
which takes more of them.

It stops when the second value is
TOLERANCE times the largest column sum of the Hamiltonian and the losses, or signals a NOT-CONVERGED when LIMIT applications didn't lead
there, or when they make no more progress.  A larger DIMENSION helps then.  It doesn't check whether this is the only steady state,
and where there are several, which one it finds may differ between versions.
A generator that changes in time is taken as it is at TIME.
```

### Function `state-positive-p`

```text
state-positive-p state &key (tolerance 1.0d-12)

True when the Hermitian array STATE has no negative eigenvalue.  In rationals the answer is exact.
In floats an eigenvalue down to -TOLERANCE passes, and the second value is the least one.
```

## Averages at two times

### Function `two-time-means`

```text
two-time-means generator state times delays a b c &key (start 0) (method :runge-kutta) steps (tolerance 1.0d-8) (step-limit 1000000)

The means <A(t) B(t + s) C(t)> for each t of TIMES and each s of DELAYS, lists that never fall, the
second without a negative member, when STATE at the time START evolves under GENERATOR: a fresh array of
complex numbers with a row for each time and a column for each delay.

A, B and C are square arrays.  With C the identity these are the means <A(t) B(t + s)>.  With an operator
V that takes a photon from the system, A = V*, B = V* V and C = V give the rate of finding one photon at t
and another at t + s, up to the square of the rate of the jump.

The other arguments are those of EVOLVE.  They hold for the evolution from START to each t, and again for
that from t on, which starts from C S(t) A for the state S(t).
```

### Function `emission-spectrum`

```text
emission-spectrum generator operator frequencies &key (time nil)

The spectrum of the light that a system sends out in its steady state under GENERATOR through OPERATOR,
which takes a photon from it, such as a lowering operator: the values at the numbers in the list
FREQUENCIES, as a fresh vector, in rationals when GENERATOR, OPERATOR and the frequency are rational.

For V = OPERATOR the value at W is the integral over all s of e^(i W s) (<V*(0) V(s)> - |<V>|^2).  So the
integral of all values over W, divided by 2 pi, is <V* V> - |<V>|^2.  Times the rate of the jump it is the
number of photons in a unit of time.  Frequencies are in the frame of the Hamiltonian: when that is written
without the frequency of a laser, 0 is the laser.

What the system only scatters, |<V>|^2, is a line without width at the frequency 0, and is no part of the
values.  It is the second value.

A generator that changes in time is taken as it is at TIME.
```

## Pulsed photon sources

### Function `photon-pulse-figures`

```text
photon-pulse-figures generator state operator start end &key (rate 1) (tolerance 1.0d-6) (step-limit 1000000)

The figures of the pulse of light that a system sends out through OPERATOR, which takes a photon from it,
between the times START and END, when it is in STATE at START and evolves under GENERATOR.  Three
double-floats:

- the mean number of photons, for photons that come at RATE times the mean of V* V, V being OPERATOR: give
  the rate of the jump, times the part of the light that is collected;
- g2, the mean number of pairs of photons over the square of the mean number, which is 1 for laser light and
  0 for a single photon;
- the overlap of the photons of two such pulses, from emitters that don't know of each other: the raw
  visibility of Hong, Ou and Mandel's interference on a balanced beam splitter is the overlap less g2.

RATE changes only the first.  The integrals are done by Gauss's rule on 2, 4, 8 and more panels between
breakpoints, until doubling the panels changes no figure by more than TOLERANCE.  A STEP-LIMIT-REACHED says that 128 panels weren't enough,
as when a drive jumps at a time that isn't a breakpoint, or when a solver needs more than STEP-LIMIT steps.  END has to be late enough for
the light to have ended, and nothing checks that.
```

### Function `photon-source-arguments`

```text
photon-source-arguments mean-photons g2 overlap &key (extra-photon :identical)

The keyword arguments with which CL-PHOTONIC's MAKE-PHOTON-SOURCE makes a source with the figures that
PHOTON-PULSE-FIGURES returns: a list of :MEAN-PHOTONS, :G2, :OVERLAP and :EXTRA-PHOTON and their values.

There each pulse holds a main photon and now and then an extra one.  EXTRA-PHOTON says what the extra one is
like: :IDENTICAL, as when the emitter is excited twice, or :DISTINGUISHABLE, as light of the laser.  The
overlap there is that of the main photons alone.  It is chosen so that two pulses have the raw visibility
OVERLAP - G2 in both cases.

Not every light is of that kind.  Signals a NO-SUCH-SOURCE when G2 is above 1/2, which needs more than two
photons in a pulse, when MEAN-PHOTONS is more than such a pulse can hold, or when the overlap would have to be
more than 1.  Nothing is changed to fit, but for errors up to 1e-6.
```

## Trajectories

### Class `trajectory`

```text
One run: a pure state at the times that were asked for, and the jumps.
```

### Function `trajectory-times`

```text
trajectory-times trajectory

A fresh list of the times at which TRAJECTORY was asked for, in double-floats.
```

### Function `trajectory-vectors`

```text
trajectory-vectors trajectory

A fresh list of the states of TRAJECTORY at its times: vectors of norm 1.
```

### Function `trajectory-jumps`

```text
trajectory-jumps trajectory

A fresh list of the jumps of TRAJECTORY in the order in which they came: conses (TIME . NUMBER) of
a double-float and the place of the jump in the generator's list, from 0 on.
```

### Function `run-trajectory`

```text
run-trajectory generator vector times &key (start 0) (seed 0) (run 0) (tolerance 1.0d-6) (step-limit 1000000)

One quantum trajectory under GENERATOR, in Lindblad form, from VECTOR at the time START: a
TRAJECTORY with the state at TIMES, a list that never falls, and the jumps.  VECTOR is scaled to norm 1.

SEED and RUN are integers that aren't negative.  The same pair always gives the same trajectory, and
other pairs give independent ones, so any run of TRAJECTORY-MEANS can be made again alone.  TOLERANCE
and STEP-LIMIT are as in EVOLVE.  Without jumps this solves Schrodinger's equation.
```

### Function `trajectory-means`

```text
trajectory-means generator vector times observables &key (runs 512) (start 0) (seed 0) (tolerance 1.0d-6) (step-limit 1000000)

The means of the arrays in the list OBSERVABLES at TIMES over RUNS trajectories, at least 2, which
are those of RUN-TRAJECTORY with SEED and the run numbers from 0 on.  They estimate what EVOLVE-MEANS
gives, with vectors in place of matrices.

Returns three fresh arrays: the means, with a row for each time and a column for each observable; their
standard errors, in the same places; and the mean number of times that each of the generator's jumps came
up to the last time.  The errors are estimated from the same runs, so they are too small when only a few
of the runs have jumped.
```

## Detectors

### Class `detector`

```text
A detector of what one jump of a generator sends out.
```

### Function `make-detector`

```text
make-detector kind jump &key (efficiency 1) (phase 0)

A detector of the jump with the number JUMP, from 0 on, in the list of a generator.  KIND is

- :HOMODYNE, which shows the part of the light in phase with a laser of the phase PHASE, in radians;
- :HETERODYNE, which shows that part and the one a quarter of a turn on, with half of the light each;
- :COUNTER, which clicks for single photons.

It catches the part EFFICIENCY of the light, from 0 to 1.
```

### Generic function `detector-kind`

```text
detector-kind detector

:HOMODYNE, :HETERODYNE or :COUNTER.
```

### Generic function `detector-jump`

```text
detector-jump detector

The place of the jump in the generator's list.
```

### Generic function `detector-efficiency`

```text
detector-efficiency detector

The part of the light that it catches.
```

### Generic function `detector-phase`

```text
detector-phase detector

The phase of its laser.
```

### Function `run-measurement`

```text
run-measurement generator state times detectors &key (start 0) (step 1/100) (seed 0) (run 0)

One run of a system under GENERATOR, in Lindblad form, from STATE at the time START, while DETECTORS, a list, watch some of its
jumps: a MEASURED-RUN with the states at TIMES, a list that never falls, and the record of what the detectors showed.  A jump that nobody
watches acts as in the master equation, and so does the light that a detector misses.

Time is cut into steps of at most STEP, which has to be short beside every rate and frequency.  The error of the states goes as
STEP.  When several counters click in one step, the state follows the first of them in DETECTORS.  SEED and RUN are as for RUN-TRAJECTORY.
```

### Class `measured-run`

```text
One run of a system that detectors watch.
```

### Function `measured-run-times`

```text
measured-run-times run

The times at which RUN has a state, in a fresh list.
```

### Function `measured-run-states`

```text
measured-run-states run

The states of RUN at its times, a fresh list of density matrices.
```

### Generic function `measured-run-record`

```text
measured-run-record measured-run

What the detectors showed.
```

### Class `measurement-record`

```text
What detectors showed in each of a sequence of short steps in time.
```

### Function `make-measurement-record`

```text
make-measurement-record detectors times numbers

The record in which DETECTORS showed NUMBERS, an array as MEASUREMENT-RECORD-NUMBERS returns it, in the steps between TIMES, a list that
rises.  STATES-OF-RECORD turns it into states, for instance one that comes from an experiment.
```

### Generic function `measurement-record-detectors`

```text
measurement-record-detectors measurement-record

The detectors, in a list.
```

### Function `measurement-record-times`

```text
measurement-record-times record

The ends of the steps of RECORD, the start first: a fresh list.
```

### Function `measurement-record-numbers`

```text
measurement-record-numbers record

What the detectors showed, as a fresh array: a row for each step, and a column for each homodyne detector or counter and two for a
heterodyne one, in the order of the detectors.  A homodyne detector shows in a step of the length D the number
E^1/2 <X> D + W, where E is its efficiency, X the operator L e^(-i P) + L* e^(i P) with L the root of the rate times that of
the jump, and W a normal deviate of the variance D.  A counter shows 0 or 1.
```

### Function `states-of-record`

```text
states-of-record generator state record &key (times (last (%record-times (%check-record (quote states-of-record) record))))

The states at TIMES, a list, that a system under GENERATOR had when its detectors showed RECORD, from STATE at the time when RECORD
starts.  They are those of the run that made the record, to the last bit.  TIMES has to be some of the MEASUREMENT-RECORD-TIMES, and is the last one
when it isn't given.
```

### Function `measurement-means`

```text
measurement-means generator state times observables detectors &key (runs 512) (start 0) (step 1/100) (seed 0)

The means of the arrays in the list OBSERVABLES at TIMES over RUNS runs, at least 2, of RUN-MEASUREMENT with SEED and the run numbers
from 0 on.  They estimate what EVOLVE-MEANS gives, whatever the DETECTORS.  Returns two fresh arrays, with a row for each time and a
column for each observable: the means and their standard errors.
```

## Entropy and distances

### Function `state-entropy`

```text
state-entropy state

The von Neumann entropy of STATE, a density matrix or a vector, in bits: minus the sum of P log P,
with logarithms to the base 2, over its eigenvalues P.
```

### Function `trace-distance`

```text
trace-distance a b

Half of the sum of the absolute values of the eigenvalues of A - B, for the states A and B.  It is
the largest difference between the probabilities that any measurement gives in the two.
```

### Function `state-fidelity`

```text
state-fidelity a b

The fidelity of the states A and B: 1 when they are the same, and 0 when some measurement tells
them apart for certain.  For vectors it is the square of the absolute value of their inner product.
```

## Channels

### Class `quantum-channel`

```text
A completely positive map on states.
```

### Generic function `quantum-channel-dimension`

```text
quantum-channel-dimension quantum-channel

The dimension of the space.
```

### Function `evolution-channel`

```text
evolution-channel generator start end &key (method :exponential) steps (tolerance 1.0d-10) (step-limit 100000)

The channel of the evolution under GENERATOR, in Lindblad form, from the time START to END.  The
arguments are those of EVOLUTION-MATRIX.  Runge-Kutta steps aren't offered, since they can leave the
set of channels.
```

### Function `make-quantum-channel`

```text
make-quantum-channel kraus

The channel S -> sum of W K S K* for KRAUS, a list of conses (W . K) of a real number that isn't
negative and a square array.  It is exact when all of them are rational.  Nothing checks that the sum of
W K* K is 1: when it is less, the rest is lost.
```

### Function `quantum-channel-matrix`

```text
quantum-channel-matrix channel

The matrix of CHANNEL on states, a fresh array.  It acts on the entries of a state in row-major
order.
```

### Function `quantum-channel-choi`

```text
quantum-channel-choi channel

The Choi matrix of CHANNEL, a fresh array: the sum over I and J of E(|I><J|) (x) |I><J|, for E the
channel.  Its trace is the dimension when nothing is lost.
```

### Function `quantum-channel-kraus`

```text
quantum-channel-kraus channel

Weighted Kraus matrices of CHANNEL: a fresh list of conses (W . K) of a positive number and an array,
with CHANNEL the map S -> sum of W K S K*.  There are as few as possible, and rational ones for an exact
channel.  The weights stay apart because their roots needn't be rational.
```

### Function `apply-channel`

```text
apply-channel channel state

What CHANNEL makes of STATE, a density matrix or a vector: a fresh array.
```

### Function `compose-channels`

```text
compose-channels first &rest more

The channel that does FIRST and then MORE, in the order in which they are given.
```

### Function `process-fidelity`

```text
process-fidelity channel target

How close CHANNEL is to TARGET, a square array for the ideal gate U, or another channel: the fidelity
of their Choi matrices over the dimension.  For a gate it is the sum of W |tr(U* K)|^2 / D^2 over the
Kraus matrices of CHANNEL.
```

### Function `average-fidelity`

```text
average-fidelity channel target

The mean over all pure states V of the fidelity of what CHANNEL makes of V with what the gate TARGET, a
unitary array, makes of it: (D F + P) / (D + 1), for the dimension D, the PROCESS-FIDELITY F and the
probability P that nothing is lost.
```

### Function `restrict-channel`

```text
restrict-channel channel levels leakage &key (tolerance 1.0d-9)

CHANNEL on the basis vectors in the list LEVELS alone, in that order, as for a qubit made of two levels
of a larger system.  The second value is the largest probability with which a state on LEVELS leaves them.

LEAKAGE says what becomes of it then.  :LOST drops it, so that the channel no longer keeps the trace.
That is right when a leak is noticed, and the run doesn't count.  A number of one of LEVELS returns it to
that level, which is right for a readout that takes the outer levels for it.  With NIL a leak of more than
TOLERANCE is an error, a LEAKED-WEIGHT, since neither is right without knowing.
```

### Function `exact-channel`

```text
exact-channel channel &key (bits 40) levels leakage (leakage-tolerance 1.0d-9)

CHANNEL in rationals: a fresh list of conses (WEIGHT . MATRIX), of a positive rational number and an
array of rationals and complex rationals, for the map S -> sum of WEIGHT MATRIX S MATRIX*.  The sum of
WEIGHT MATRIX* MATRIX is exactly 1, so it is exactly a channel, close to CHANNEL.  This is the list that
OPEN-BLACKFIRE's MAKE-QUANTUM-OPERATION takes.

Entries and weights are rounded to multiples of 2^-BITS.  The weights are then scaled down by a little,
and a few matrices are added that bring the sum back to 1.

LEVELS, LEAKAGE and LEAKAGE-TOLERANCE take only some of the levels first, as RESTRICT-CHANNEL does with
the last as its tolerance.  When LEAKAGE is :LOST the sum is less than 1 by what is lost, and nothing is
added.  A CHANNEL that loses more than LEAKAGE-TOLERANCE by itself needs :LOST as well.

Returns four values: the list; a rational that bounds the probability of what was added; a double-float
that bounds the sum of the absolute values of the eigenvalues of the difference between what this channel
and CHANNEL, on LEVELS, make of any state, also of a part of a larger system; and the largest probability
with which a state leaks out of LEVELS, or is lost by CHANNEL when LEVELS is NIL.
```

## Control: goals and problems

### Class `control-goal`

```text
What a pulse should do.  Its cost is 0 when it is reached and more otherwise.
```

### Class `state-goal`

```text
To take one state to another.
```

### Class `gate-goal`

```text
To act as a gate on some of the levels.
```

### Class `channel-goal`

```text
To act as a channel on some of the levels.
```

### Function `make-state-goal`

```text
make-state-goal from to &key levels

The goal to take the state FROM to the state TO, each a vector or a density matrix.  When TO is a vector the
cost is 1 less the probability of finding it, and when it is a matrix, half of the square of the Frobenius norm
of the difference.  LEVELS, a list, are the levels that the system should stay on meanwhile, for a
problem with a :LEAKAGE-PENALTY.
```

### Function `make-gate-goal`

```text
make-gate-goal gate &key levels

The goal to act as the unitary array GATE on the basis vectors in the list LEVELS, or on all.  The cost is 1 less the
AVERAGE-FIDELITY, for which a state that leaves the levels is lost.
```

### Function `make-channel-goal`

```text
make-channel-goal channel &key levels

The goal to act as CHANNEL on the basis vectors in the list LEVELS, or on all.  The cost is the square of the
Frobenius norm of the difference of the Choi matrices, over 2 D^2 for the dimension D of CHANNEL.
```

### Class `control-problem`

```text
A system, the terms of its Hamiltonian that a pulse can change, and a goal.
```

### Generic function `control-problem-goal`

```text
control-problem-goal control-problem

What a pulse should do.
```

### Function `make-control-problem`

```text
make-control-problem drift controls goal &key jumps bounds (leakage-penalty 0)

The problem of reaching GOAL with a system whose Hamiltonian is DRIFT and the sum of an amplitude times
each of the arrays in the list CONTROLS.  DRIFT is a Hermitian array or NIL for none.  JUMPS are as for
MAKE-LINDBLAD-GENERATOR, with rates that don't change in time.

BOUNDS is a cons of the least and the largest amplitude, for all controls, or a list with such a cons or NIL for each.

LEAKAGE-PENALTY times the part of the time that the system spends off the levels of GOAL is added to the cost in
a search.  For a goal that starts from many states it is the mean over them.
```

## Control: pulses

### Class `pulse`

```text
The amplitudes of some controls from the time 0 to a duration.
```

### Function `pulse`

```text
pulse time

A smooth pulse around the time 1.
```

### Class `sliced-pulse`

```text
A pulse whose amplitudes are constant in each of a number of slices of the same length.
```

### Class `function-pulse`

```text
A pulse whose amplitudes are sums of a few functions of time, bent to stay between bounds if there are any.
```

### Function `make-sliced-pulse`

```text
make-sliced-pulse duration amplitudes

The pulse from the time 0 to DURATION with AMPLITUDES, an array of reals with a row for each slice and a
column for each control.
```

### Function `make-function-pulse`

```text
make-function-pulse duration functions coefficients

The pulse from the time 0 to DURATION whose amplitudes are sums of FUNCTIONS, a list of functions of time, with
COEFFICIENTS, an array of reals with a row for each control and a column for each function.
```

### Function `random-harmonics`

```text
random-harmonics duration count &key (seed 0) (run 0)

A list of 2 COUNT functions of time that are 0 at the time 0 and at DURATION: a sine and a cosine for each K from 1 to
COUNT, which make K + R turns in DURATION with a random R between -1/2 and 1/2, times sin(pi t / DURATION).  SEED and RUN
give the random numbers, as for RUN-TRAJECTORY.
```

### Generic function `pulse-duration`

```text
pulse-duration pulse

How long it takes, a double-float.
```

### Function `pulse-amplitudes`

```text
pulse-amplitudes pulse

The amplitudes of the sliced PULSE as a fresh array: a row for each slice, a column for each control.
```

### Generic function `pulse-functions`

```text
pulse-functions function-pulse

The functions of time whose sums the amplitudes are, in a list.
```

### Function `pulse-coefficients`

```text
pulse-coefficients pulse

The coefficients of the functions of PULSE, made of functions, as a fresh array: a row for each control.
```

### Function `pulse-amplitude`

```text
pulse-amplitude pulse control time

The amplitude that PULSE gives the control with the number CONTROL, from 0 on, at TIME.
```

### Function `pulse-generator`

```text
pulse-generator problem pulse

The generator of the system of PROBLEM under PULSE, for EVOLVE, EVOLUTION-CHANNEL and the other solvers.
```

### Function `pulse-cost`

```text
pulse-cost problem pulse &key (tolerance 1.0d-10)

The cost of the goal of PROBLEM under PULSE, without any penalty, from the solvers and channels that know nothing of the
search: EVOLUTION-MATRIX to within TOLERANCE.  For a goal that is a vector or a gate, 1 less this is the fidelity.
```

## Control: searches

### Function `optimise-slices`

```text
optimise-slices problem pulse &key (target 1.0d-10) (tolerance 0) (iterations 1000) (check-tolerance 1.0d-10)

Improve the sliced PULSE for PROBLEM, by the gradient of the cost with every amplitude (GRAPE).  Returns the new pulse, its
PULSE-COST, which comes from a separate evolution to within CHECK-TOLERANCE, and a property list of the search:

- :SEARCH-COST, the cost at its end, with the penalty;
- :ITERATIONS, how many steps it took, of at most ITERATIONS;
- :ENDED-BY, :TARGET when the cost was TARGET or less, :FLAT when no amplitude had a slope of more than TOLERANCE,
  :NO-GAIN when no step made the cost less, or :ITERATIONS.

The pulse is the best that this search found from the PULSE given, and not the best there is.  Start from several.  Where
the gradient is exactly 0, as for a pulse of zeros at times, it can't begin.
```

### Function `optimise-functions`

```text
optimise-functions problem duration functions &key coefficients (size 1) (starts 1) (seed 0) (steps 32) (target 1.0d-10) (evaluations 10000) (check-tolerance 1.0d-10)

Look for a pulse of DURATION for PROBLEM whose amplitudes are sums of a few FUNCTIONS, by a direct search over their
coefficients (CRAB).  FUNCTIONS is a list of functions of time, or a positive integer N for the RANDOM-HARMONICS with
the count N, which are drawn anew for each start.  Returns the values of OPTIMISE-SLICES: the best pulse, its
PULSE-COST, and a property list with :SEARCH-COST, :EVALUATIONS, :ENDED-BY, which is :TARGET, :SIZE or :EVALUATIONS, :SEED, and
:RUN, the number of the start that led to the pulse.

There are up to STARTS searches of up to EVALUATIONS costs each, and no more once the cost is TARGET or less.  Each starts from random
coefficients of up to SIZE, the first from the array COEFFICIENTS when that is given, with a row for each control.  A start draws its
random numbers from SEED and its own number, so that a search with the same SEED finds the same pulse again.

In the search, time is cut into STEPS steps of an exponential method of order 4, and into 2, 4 and up to 64 times as many when a search ends
at a pulse for which that isn't enough: when twice the steps change its cost by more than the largest of a tenth of it, a tenth of TARGET
and 1e-13.  When PROBLEM has bounds, with the middle M and the distance 2 D, an amplitude is M + D tanh((S - M) / D) for the sum S, which
is close to S well inside the bounds and never beyond them.

The pulse is the best that these searches found, and not the best there is.
```
