# CL-OQS build plan

This is the implementation plan for [PITCH.md](PITCH.md), laid out as a
hierarchy three levels deep:

1. **Milestones** (`M1`, `M2`, ...): each becomes a GitHub milestone.
2. **Features** (`F1.1`, `F1.2`, ...): each becomes an issue in its milestone.
3. **Tasks** (the bullets under a feature): each becomes a sub-issue of
   that feature's issue. A feature with only one task stays a single issue,
   with no sub-issue.

Each milestone starts only after Colin approves it, and is built on a draft
pull request opened at its start. The novelty survey is done; see
[SURVEY.md](SURVEY.md). This plan covers v0.1. "After v0.1" lists what comes
later, and a full code review follows the last of those releases.

Every feature's tests use cl-falsify and follow the same evidence standard as
Colin's other public libraries: every exported symbol tested, branch coverage
measured on SBCL with sb-cover, and each test shown able to fail.
Floating-point results are compared by tolerance, exact ones by equality.

## Order

| Milestone | Waits for |
|---|---|
| M1, matrices and spaces | nothing |
| M2, generators and exact mode | M1 |
| M3, evolution and steady states | M2 |
| M4, trajectories | M3, which its results are tested against |
| M5, channels | M3 |
| M6, benchmark, documentation and first release | M4 and M5 |

## Settled at the approval

- **The name** is CL-OQS, for the system and the main package. It is read as
  CLOQS, and no package nickname is planned.
- **It is its own library,** and depends on none of Colin's quantum libraries.
- **v0.1** holds solvers, trajectories, steady states and channels.
  Correlations and control wait for v0.2.
- **Matrix code** stays here, in a package of its own, with cl-dmrg's storage
  of real and imaginary parts in separate vectors. Whether it is shared with
  cl-dmrg and cl-photonic is decided after the first releases of this library
  and cl-dmrg.
- **Exact mode** is in v0.1.
- **Open chains** get a line on cl-dmrg's roadmap, and nothing here.

## Open decision

- **D1, leakage out of a qubit** (before M5): open-blackfire's operations act
  on qubits, so a third level has to be folded into them. Its operations may
  add up to less than 1. Either the lost weight counts as a failed run, or
  `exact-channel` returns it to the qubit's levels by a stated rule. This is
  Colin's to make, and the approval of the pitch didn't answer it.

## M1. Matrices and spaces

### F1.1 System, packages and conditions

- Add `cl-oqs.asd`, with Claude as `:author`, Colin as `:maintainer`, the MIT
  licence and a SemVer version.
- Define the main package, the package for matrix code, and the condition
  hierarchy.

### F1.2 Test harness and continuous integration

- Set up the test system on cl-falsify, a test runner that exits non-zero on
  failure, and the sb-cover branch-coverage script.
- Add a GitHub Actions workflow on Linux for the seven Lisps Colin's other
  libraries use (SBCL, CCL, ECL, ABCL, Clasp, CLISP, CMUCL), with only SBCL
  required to pass and every result visible.
- Write a script that runs the tests on LispWorks, for Colin to run, since CI
  has no LispWorks.
- List each implementation, version and result in the README.

### F1.3 Storage and products

- Complex matrices as two double-float vectors, and rational ones as vectors
  of rationals and complex rationals.
- Sparse operators, and the product of a sparse operator with a dense matrix
  from either side.
- Dense products, adjoints and traces.

### F1.4 Linear solve and LDL\*

- A linear solve with pivoting, for double-floats and for rationals, that
  reports the rank it finds.
- LDL\* with pivots for Hermitian matrices, in both kinds of number.
- Test that the factors rebuild the matrix: to a tolerance in floats, exactly
  in rationals.

### F1.5 Matrix exponential

- Scaling and squaring with a Padé approximant.
- Test against closed forms, and that e^A e^(−A) = 1.

### F1.6 Hermitian eigenvalues

- A Jacobi method for Hermitian matrices, for entropies and distances between
  states.

### F1.7 Spaces and operators

- Finite-dimensional factors: qubits, higher levels, spins, and oscillators
  cut off at a stated level.
- Tensor products and partial traces.
- Ladder, number, spin and Pauli operators.

## M2. Generators and exact mode

### F2.1 The generator class

- A Hamiltonian, constant or with coefficients that depend on time, and a
  list of jumps, each a rate and an operator.
- Refuse a Hamiltonian that isn't Hermitian and a negative rate, each with its
  own condition.

### F2.2 Coefficient matrices

- Build a generator from a coefficient matrix over linearly independent
  traceless operators.
- Refuse an operator that isn't traceless, and a matrix with a negative
  eigenvalue, found through LDL\*.
- Read the 1976 paper of Gorini, Kossakowski and Sudarshan first, if a copy
  can be had, since the theorem is known so far only from a later paper.

### F2.3 Action and matrix

- The generator's action on a state, without building its matrix.
- Its matrix, for exponentials and steady states.
- Equality of two generators by what they do, since the split between
  Hamiltonian and jumps isn't unique.

### F2.4 Exact mode

- The action and the matrix in complex rationals when every entry and rate is
  rational.
- Test on drawn rational generators that trace and Hermiticity are conserved
  exactly, and that the rational and floating-point results agree.

## M3. Evolution and steady states

### F3.1 Adaptive integration

- Dormand and Prince's 5(4) pair with step control and dense output, on two
  unboxed vectors, with no allocation per step on SBCL.
- Read Dormand and Prince's 1980 paper, or a source that reprints the
  coefficients, and compare them with those used in the trials.
- Test that the error falls with the order the method predicts.

### F3.2 Exponential propagation

- Evolution by the exponential for constant and piecewise constant
  generators.
- A check on request that a state has no negative eigenvalue.

### F3.3 Steady states

- One linear solve with the trace condition, in floats and in rationals.
- Report more than one steady state when the rank shows it, and pick none.

### F3.4 Known solutions

- Test decay, dephasing, the driven atom and the damped driven cavity against
  their exact solutions.
- Test closed evolution, with no jumps, against the exponential of the
  Hamiltonian.

## M4. Trajectories

### F4.1 One trajectory

- Evolution under the effective Hamiltonian, with jump times found where the
  norm falls to a drawn number.
- Random numbers from CL-ISAAC, with a seed and a run number, so that any one
  trajectory can be repeated alone.

### F4.2 Averages

- Means of observables over many trajectories, each with its standard error.
- Test the means against the master equation by bounds on the sampling error,
  and the count of jumps against its expected value.

## M5. Channels

### F5.1 Forms of a channel

- The channel of an evolution as a matrix on states, a Choi matrix and Kraus
  matrices, the last through LDL\*.
- Composition, and average and process fidelity against a target.

### F5.2 Exact channels

- `exact-channel`: round the Kraus matrices and weights to rationals, shrink
  the weights by a known amount, and repair the sum so that it is exactly 1.
- Report the weight that the repair added, and a bound on the distance from
  the floating-point channel.
- Test on drawn generators that the sum is exactly 1 and the error stays
  under the reported bound.

### F5.3 Check against the other libraries

- An optional test system that loads open-blackfire and hyperlattices, runs
  exact channels and exact steady states in them, and compares final states.
- An example that hands the same channel, in floats, to qvm.

## M6. Benchmark, documentation and first release

### F6.1 Benchmark

- The cavity, Jaynes–Cummings and particle problems of QuantumOptics.jl's
  public benchmark suite, written in Lisp from the same parameters.
- Collect that suite's published figures and put them beside ours, with links
  to the originals. Copy nothing from it, since no licence was found.
- Explain in prose how to measure the other libraries from their own sources.

### F6.2 Documentation

- README with a worked example, the results on each Lisp, and an "About this
  library" section crediting Claude as author and Colin as orchestrator and
  maintainer.
- API reference for every exported symbol.
- What each solver guarantees and what it doesn't: that Runge–Kutta steps can
  make a state slightly negative, and that an exact channel is only close to
  the physical one.
- CHANGELOG.

### F6.3 Release readiness

- Confirm full branch coverage, or list each branch not reached with the
  reason.
- Set the release version to 0.1.0 by SemVer. Colin makes the tag.

## After v0.1

Each of these gets its own plan for approval.

- **v0.2:** two-time correlations by the quantum regression theorem, then
  pulse shaping by GRAPE and CRAB. The GRAPE documentation says that it finds
  a stationary point and not always the best pulse.
- **v0.3:** steppers in Kraus form that keep states positive, exponentials by
  Krylov subspaces, Bloch–Redfield equations, diffusive trajectories for
  homodyne detection, iterative steady states for larger dimensions, and
  optional threads as a separate system.
