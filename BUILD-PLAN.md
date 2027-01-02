# CL-OQS build plan

This is the implementation plan for [PITCH.md](PITCH.md), laid out as a
hierarchy three levels deep:

1. **Milestones** (`M1`, `M2`, ...): each becomes a GitHub milestone.
2. **Features** (`F1.1`, `F1.2`, ...): each becomes an issue in its milestone.
3. **Tasks** (the bullets under a feature): each becomes a sub-issue of
   that feature's issue. A feature with only one task stays a single issue,
   with no sub-issue.

Colin approved the whole plan on 2026-12-27, and M1 to M21 are built, in one pass on one
pull request, which holds each milestone's list and the choices made on the
way. M20 and M21 were added on 2026-12-29 and came before M19. LispWorks was tested at the end, in M19. The novelty survey is done; see
[SURVEY.md](SURVEY.md). [ROADMAP.md](ROADMAP.md) says what each release is for,
what it risks and when it counts as done; this plan has the work. M22 to M27 were added on 2027-01-02, for
speed after 1.0.0. M22's plan waits for Colin's approval, and the other five are a first cut. M1 to M6 make
up v0.1. M7 to M21 lead to 1.0.0, and are a first cut that each milestone's own
plan may change.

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
| M7, two-time averages and spectra | M6 |
| M8, pulsed sources | M7 |
| M9, GRAPE | M6 |
| M10, CRAB | M9, whose goals and pulses it shares |
| M11, exponentials without the matrix | M6 |
| M12, positive steppers and iterative steady states | M11 |
| M13, serial speed | M8, M10 and M12 |
| M14, threads | M13 |
| M15, diffusive trajectories | M6 |
| M16, records | M15, and M7 for a test |
| M17, weak coupling | M6 |
| M18, one interface | M14, M16 and M17 |
| M20, sparse factors | M18 |
| M21, a faster iteration and 0.9.0 | M20 |
| M19, full code review and 1.0.0 | M21 |
| M22, arrays and needed numbers | M19 |
| M23, faster loops | M19 |
| M24, series and turning frame | M22 and M23 |
| M25, trajectories, sources and small systems | M24 |
| M26, sparse factors with dense blocks | M22 and M23 |
| M27, dense systems | M25 |
| ME, the move to EigenLisp's linear algebra | EigenLisp's libraries; no milestone waits for ME |

M6 stands for the release of 0.1.0. One pull request is open at a time, so
milestones that could run side by side still go one after another.

## Settled at the approval

- **The name** is CL-OQS, for the system and the main package. It is read as
  CLOQS, and no package nickname is planned.
- **It is its own library,** and depends on none of Colin's quantum libraries.
- **v0.1** holds solvers, trajectories, steady states and channels.
  Correlations and control come after it.
- **Matrix code** stays here, in a package of its own, with cl-dmrg's storage
  of real and imaginary parts in separate vectors.
- **Exact mode** is in v0.1.
- **Open chains** get a line on cl-dmrg's roadmap, and nothing here.

Settled since, on 2026-12-27:

- **D4, ordinary arrays** at the interface, with the storage internal.
- **D2, a general class of generators,** with the Lindblad ones under it.
- **D3, commutator-free exponentials** for smooth pulses in v0.1.
- **D1, leakage out of a qubit:** an error, until the caller says that the
  weight is lost or names the level that it returns to.
- **D9, LispWorks at the end:** one stop for the run and its fixes, in M19. Until
  then every release says that it is untested there.
- **D5, the order of the releases** after v0.1, as in the table above.
- **D10, control as a package** in the main system.
- **D15, a sparse solver before 1.0.0,** settled on 2026-12-29: chosen by the library, for the iteration too, and with rates in place of pivots
  as the second and third values of `steady-state`.
- **D8, Bloch–Redfield equations** before 1.0.0.
- **D6, no cl-grnm.** The direct search for CRAB is written here.
- **D7, no matrix library shared with cl-dmrg and cl-photonic.** The linear
  algebra is written here, and moves to EigenLisp's standard libraries once they
  have it. ME plans the move, and
  [the roadmap](ROADMAP.md#linear-algebra-now-and-later) says why nothing waits
  for it.
- **D11, EigenLisp as the main Lisp** in CI and for the benchmark, once it can
  support the move.
- **D12, when the code is made fast:** a first profile in M6, serial speed in M13
  before threads, and the benchmark again at every release.
- **D13, a comparison with QuTiP, QuantumOptics.jl and QuantumToolbox.jl** at
  every release, in results and in times. No source code in Python, Julia or C
  goes into this repository.
- **D14, lparallel** for threads, wherever it loads.

[The roadmap](ROADMAP.md#decisions) gives the reasons. No decision is open.

## M1. Matrices and spaces

### F1.1 System, packages and conditions

- Add `cl-oqs.asd`, with Claude as `:author`, Colin as `:maintainer`, the MIT
  licence and a SemVer version.
- Define the main package, the internal package `cl-oqs/matrices` for all
  linear algebra, and the condition hierarchy.

### F1.2 Test harness and continuous integration

- Set up the test system on cl-falsify, a test runner that exits non-zero on
  failure, and the sb-cover branch-coverage script.
- Add a GitHub Actions workflow on Linux for the seven Lisps Colin's other
  libraries use (SBCL, CCL, ECL, ABCL, Clasp, CLISP, CMUCL), with only SBCL
  required to pass and every result visible.
- List each implementation, version and result in the README, with LispWorks as
  untested (D9).

### F1.3 Storage and products

- Complex matrices as two double-float vectors, and rational ones as vectors
  of rationals and complex rationals.
- Take and return ordinary two-dimensional arrays at the interface, and keep
  this storage internal (D4).
- Sparse operators, and the product of a sparse operator with a dense matrix
  from either side.
- Dense products, adjoints and traces.

### F1.4 Linear solve and LDL\*

- A linear solve that pivots over rows and columns, for double-floats and for
  rationals. It reports the rank it finds, and in floats the smallest pivot it
  kept and the largest it dropped.
- LDL\* with pivots for Hermitian matrices, in both kinds of number.
- Test that the factors rebuild the matrix: to a tolerance in floats, exactly
  in rationals.

### F1.5 Matrix exponential

- Scaling and squaring with a Padé approximant.
- Test against closed forms, and that e^A e^(−A) = 1.

### F1.6 Hermitian eigenvalues and eigenvectors

- A Jacobi method for Hermitian matrices that returns both. Entropies and
  distances between states need the values, and M17 needs the vectors too.
- Test that the vectors are orthonormal and rebuild the matrix.

### F1.7 Spaces and operators

- Finite-dimensional factors: qubits, higher levels, spins, and oscillators
  cut off at a stated level.
- Tensor products and partial traces.
- Ladder, number, spin and Pauli operators.

### F1.8 The contract of the matrix package

- Write down, for each function that the rest of the library may call, its
  arguments, result, errors and guarantee. Whole operations only, never access
  to an entry, with a target to write into where a step must not allocate.
- A test suite for the contract that takes the package under test as given. It
  compares results where the answer is unique, and tests properties where it
  isn't, as with pivots and eigenvectors.
- Test that no other file names the storage or an internal symbol of the
  package.

## M2. Generators and exact mode

### F2.1 The generator classes

- A class `evolution-generator` for anything that acts on states linearly, and under it
  `lindblad-generator` (D2).
- For the second, a Hamiltonian, constant or with coefficients that depend on time, and a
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
- Keep the stepper apart from the physics: it takes vectors and a function. It
  may be able to move to EigenLisp's solvers one day.
- Test that the error falls with the order the method predicts.

### F3.2 Exponential propagation

- Evolution by the exponential for constant and piecewise constant
  generators.
- Evolution under a smooth drive by commutator-free exponentials of order 4,
  with two and with three factors (D3).
- Check the combined rates of every step, and take the midpoint exponential
  where one would be negative.
- Weigh, in this milestone's plan, testing the finished channel instead, which
  would keep order 4 where a rate vanishes.
- Let the caller name the times at which a rate or the drive has a kink or a
  jump, and end a step there.
- Chosen: a step with a negative combined rate is tested as a channel, and takes
  the midpoint only when its Choi matrix has a negative eigenvalue.
- Test that the error falls with order 4, also where a rate vanishes.
- Test that no channel has a negative Choi eigenvalue beyond rounding, with
  constant rates and with rates that change.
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

- Means of observables over many trajectories, each with its standard error,
  added up in fixed groups in a fixed order, so that threads can change nothing
  later.
- Test the means against the master equation by bounds on the sampling error,
  and the count of jumps against its expected value.

## M5. Channels

### F5.1 Forms of a channel

- The channel of an evolution as a matrix on states, a Choi matrix and Kraus
  matrices, the last through LDL\*. It always comes from exponentials, never
  from Runge–Kutta steps, which can leave the set of channels.
- Composition, and average and process fidelity against a target.

### F5.2 Exact channels

- `exact-channel`: round the Kraus matrices and weights to rationals, shrink
  the weights by a known amount, and repair the sum so that it is exactly 1.
- Report the weight that the repair added, and a bound on the distance from
  the floating-point channel.
- For a channel on some of a system's levels, signal an error that names the
  leaked weight, unless the caller says that it is lost or names the level that
  it returns to (D1).
- Test on drawn generators that the sum is exactly 1 and the error stays
  under the reported bound.

### F5.3 Check against the other libraries

- An optional test system that loads open-blackfire and hyperlattices, runs
  exact channels and exact steady states in them, and compares final states.
- An example that hands the same channel, in floats, to qvm.

## M6. Benchmark, documentation and first release

### F6.1 Benchmark

- The cavity, Jaynes–Cummings and particle problems of QuantumOptics.jl's
  public benchmark suite, and the driven oscillator of QuantumToolbox.jl's paper,
  written in Common Lisp from the same parameters. Copy no code from the suite,
  since no licence was found.
- Report the error that each run reached beside its time.

### F6.2 Comparison with QuTiP and the Julia libraries

- Ask Colin to allow the download sites that
  [the roadmap](ROADMAP.md#what-it-needs) lists.
- Describe each problem in prose, with every parameter, solver, option and call
  that a reader needs to repeat it in each library. Link the original sources.
- Run the problems in all three on the same machine. Use the published scripts
  as they are where they fit, and a short driver outside this repository for the
  rest.
- Record results, times, versions, machine and date. Explain every difference in
  results beyond the stated tolerance before the release.
- Keep the other libraries' results as data, and test against them.
- Check that the times for the oscillator stand to each other about as in the
  paper.

### F6.3 First profile

- Profile the benchmark on SBCL, for time and allocation.
- Mend only the worst spots, and publish the times before and after.

### F6.4 Documentation

- README with a worked example, the results on each Lisp, and an "About this
  library" section crediting Claude as author and Colin as orchestrator and
  maintainer.
- API reference for every exported symbol.
- What each solver guarantees and what it doesn't: that Runge–Kutta steps can
  make a state slightly negative, and that an exact channel is only close to
  the physical one.
- The stable surface: the generator's constructor, `exact-channel` and the form
  of its result.
- CHANGELOG.

### F6.5 Release readiness

- Confirm full branch coverage, or list each branch not reached with the
  reason.
- Set the release version to 0.1.0 by SemVer. Colin makes the tag.

From here on, every release ends as this one does, with documentation, a
CHANGELOG entry, branch coverage and a version by SemVer. Each also ends with the
benchmark, run beside the release before it with any slowdown explained, and with
the comparison of F6.2, which gains a problem for what is new. The milestones
below don't repeat that.

## M7. Two-time averages and spectra (0.2.0)

### F7.1 Two-time averages

- Averages of the form ⟨A(t) B(t + τ) C(t)⟩ by the quantum regression theorem,
  for generators that are constant and that change in time.
- Test the driven atom's g²(τ) against its closed form.

### F7.2 Spectra

- The spectrum of a steady state by one linear solve for each frequency, with
  the elastic line returned apart. In rationals when the input is rational.
- Test the Mollow triplet against its closed form, and the solve against the
  transform of the correlation.

## M8. Pulsed sources (0.2.0)

### F8.1 The figures of a source

- Write down first what overlap means for an emitter that can give extra
  photons, and derive the figures from that.
- The mean photon number, the g² of a pulse as a double integral over both
  times, and the overlap of photons from two pulses.
- Test the overlap of an emitter with dephasing against Γ/(Γ + 2γ\*).

### F8.2 Check against cl-photonic

- An optional test that builds a source from the figures, and compares its
  Hong–Ou–Mandel visibility with the one computed from the emitter.
- Say so, and clip nothing, when a g² is above the 1/2 that cl-photonic takes.

## M9. GRAPE (0.3.0)

### F9.1 Goals and pulses

- The package `cl-oqs/control`, in the main system, with its names also exported
  from `cl-oqs` (D10).
- Goals: reach a state, a unitary on some of the levels, or a channel.
- Pulses in slices, with bounds on the amplitudes and a penalty on leakage.

### F9.2 The gradient and the search

- The exact derivative of each slice, for closed and open systems.
- A quasi-Newton step within the bounds, in an internal package for optimisers
  apart from the matrices.
- Test the gradient against finite differences, and the X gate of the pitch's
  trial.
- Run every result again through the solvers of v0.1, and report the fidelity
  found there.

## M10. CRAB (0.3.0)

### F10.1 A direct search

- Read the papers on Nelder–Mead and on its variants that are proved to
  converge, and choose one in this milestone's plan.
- Write it from the published method, beside the quasi-Newton step.
- Test it on published functions whose minima are known, and on one where the
  original method is known to fail.

### F10.2 Search over a few functions

- Pulses as sums of a few smooth functions, with the direct search over their
  coefficients.
- The seed of every start, returned with the result.
- Documentation of both methods that says a result is the best found and not
  the best there is.

## M11. Exponentials without the matrix (0.4.0)

### F11.1 Trial

- Chebyshev expansions, Krylov subspaces and scaled Taylor sums on the same
  problems. The trial decides which are built.

### F11.2 The action of an exponential

- The action on a state, with an estimate of its error, for constant and for
  driven generators.
- Test against the dense exponential wherever both fit in memory.
- Put it in the matrix package, and add it to the contract and its tests.

## M12. Positive steppers and iterative steady states (0.4.0)

### F12.1 Steppers in Kraus form

- The schemes of Cao and Lu, which keep a state positive and its trace 1.
- Test both on drawn states after many steps, and the order of each scheme.

### F12.2 Iterative steady states

- A trial of iterative solvers with preconditioners, all written in the matrix
  package and added to the contract. Leave the feature out,
  with a note, if none beats the dense solve at any size that matters.
- Report the residual every time, and say that uniqueness wasn't checked.
- Target: dimension 100, to be confirmed or changed after the trial.

## M13. Serial speed (0.5.0)

### F13.1 Profiles

- Profile every solver on SBCL, for time and allocation, and publish where the
  time goes.
- Choose what to tune from the profiles, in this milestone's plan. The solvers
  come before the matrix code, which EigenLisp's is to replace.

### F13.2 Tuning

- Types, allocation and memory layout, with arguments still checked at the
  interface.
- Move the untuned code to the tests, and compare: exactly in rationals, and
  within the stated tolerance in floats.
- Publish the times before and after, on each Lisp in CI that runs the benchmark
  in reasonable time.

## M14. Threads (0.5.0)

### F14.1 An optional system on lparallel

- `cl-oqs/parallel` for trajectories, the columns of a channel, the frequencies
  of a spectrum and the slices of a pulse. The core starts no thread.
- One thread, with a warning, where lparallel doesn't load: CLISP and CMUCL. Try
  CMUCL again with the later sources of bordeaux-threads.
- Test for the same bits with one, two and four workers.
- Measure the gain, and publish it whatever it is.

## M15. Diffusive trajectories (0.6.0)

### F15.1 Homodyne and heterodyne detection

- A scheme that keeps states positive with detectors that miss some light, with
  that of Rouchon and Ralph as the first candidate.
- Normal deviates from CL-ISAAC.
- Test the mean against the master equation, and the error against the step with
  the same noise at every step size.

## M16. Records (0.6.0)

### F16.1 Records of a measurement

- What the detector showed, returned with each run, for diffusive and for
  counting detection.
- The state that belongs to a given record.
- Test that a record fed back in gives the state of its run, and that the
  spectrum of homodyne records agrees with M7.

## M17. Weak coupling (0.7.0)

### F17.1 Bloch–Redfield generators

- A generator from a constant Hamiltonian, a coupling operator and the spectrum
  of the bath, as another subclass of `evolution-generator` (D2).
- Refuse trajectories and exact channels for it, each with its own condition.
- Test pure dephasing against its exact solution.

### F17.2 The secular approximation

- A `lindblad-generator` from the same input.
- Test that it passes the checks of M2, and that its steady state is the thermal
  one for a bath in equilibrium.

## M18. One interface (0.8.0)

### F18.1 Review of the interface

- A list of every exported name, argument, value and condition, for Colin's
  approval. Colin approved the 167 names of 0.9.0 on 2026-12-30.
- Rename what doesn't fit and take out what nobody needs, with the old and the
  new name in the CHANGELOG.
- Check that no exported name shows how a matrix is stored.

## M20. Sparse factors (0.9.0)

### F20.1 The factorisation, in `cl-oqs/matrices`

- The matrix of a generator in Lindblad form on the D² real numbers of a Hermitian state, by columns and without its zeros.
- An order that keeps the factors sparse, by approximate minimum degree (Amestoy, Davis and Duff 1996).
- An LU by columns (Gilbert and Peierls 1988), with pivots from the diagonal while these are large enough, and solves with it.
- How many directions a matrix takes to about 0, from a few solves with a block of vectors.
- Each as a whole operation of the package's contract, with tests against plain code by the definitions.

### F20.2 Steady states and spectra

- `steady-state` in floats for generators in Lindblad form: the state, one step of refinement, and the number of steady states, all from one
  factorisation. Its second and third values are rates (D15). Parts of a system that don't touch need no step of their own, since the order of the
  columns keeps them apart.
- `emission-spectrum` with one order for all frequencies.
- Test the states and the numbers of steady states against the elimination: drawn blocks with and without a unitary turn, dark
  states, dephasing, a leak that gets slower. Test rational systems against their exact states.
- Stop here if [the limits](ROADMAP.md#090-a-sparse-solver) aren't met.

## M21. A faster iteration, and 0.9.0

### F21.1 Incomplete factors

- The same factorisation without the small entries (Saad's ILUT, 1994), to help GMRES in `steady-state-by-iteration`.
- Keep the old way for when the factors don't fit into the memory that the documentation promises, and test that both give one state.

### F21.2 The release

- The guide, the reference, the list of breaks, and a review of the new code.
- The driven oscillator at 100 levels and a chain of 6 spins as new problems of the benchmark. Times before and after, on one machine in one session,
  and the comparison with the three other libraries.
- All seven Lisps.

## M19. Full code review and 1.0.0

### F19.1 Review

- Read all of the code, the tests and the documentation, and fix or list what
  the milestones missed.
- Check that every guarantee in the documentation has a test that has been shown
  able to fail.

### F19.2 LispWorks

- Write a script that runs the tests on LispWorks with one command, for Colin to
  run, since CI has no LispWorks.
- Fix what fails there, with a test for each fault that the suite had missed.
  Run it again until everything passes, and run all of CI again as well.
- Release another 0.x version first if a fix breaks the interface of 0.9.0.
- Test `cl-oqs/parallel` there too.
- List LispWorks in the README with its version and result.
- Done on 2026-12-30: both suites pass on LispWorks 8.1.2, and nothing needed a fix.

### F19.3 Release

- Go through [the gate](ROADMAP.md#100-review-and-freeze) point by point.
- Set the version to 1.0.0. Colin makes the tag.

## M22. Arrays and needed numbers (1.1.0)

**Status: a plan, waiting for Colin's approval.** No library code of it exists.

It makes two things faster on every Lisp, with no vector code, no new exported name and no new dependency:

1. **Arrays that cross the interface.** Each call with an array tests every entry twice through a condition handler, and then again in the copy. For
   the atom in a cavity of 50 levels, building the problem takes longer than everything that QuantumToolbox.jl does to solve it.
2. **Steady states by iteration.** They carry all D² numbers of a state, although a symmetry often leaves most of them at 0. For that atom 149 of 10,000 are needed.

### What a trial showed

On SBCL 2.7.0, one thread, least of several means, with portable code only. It isn't part of this repository.

| | 1.0.0 | Trial | Faster Julia library |
| --- | ---: | ---: | ---: |
| Build the atom in a cavity, 50 levels | 13 to 20 ms | 5.0 ms | |
| Build the oscillator, 100 levels | 15 to 17 ms | 2.6 ms | |
| Build the chain of 6 spins | 11 to 17 ms | 5.5 ms | |
| `jaynes-cummings-iterated` 5 | 0.40 ms | 0.18 ms | 0.12 ms |
| `jaynes-cummings-iterated` 10 | 1.78 ms | 0.40 ms | 0.56 ms |
| `jaynes-cummings-iterated` 25 | 11.3 ms | 1.99 ms | 2.96 ms |
| `jaynes-cummings-iterated` 50 | 47.2 ms | 6.3 ms | 9.9 ms |
| `jaynes-cummings-steady` 10 | 1.55 ms | 1.10 ms | 0.72 ms |
| `oscillator-steady` 20 | 1.96 ms | 1.55 ms | 1.35 ms |

- The last two rows have the new arrays only.
- With the new arrays alone, 23 timings of the benchmark gave exactly the numbers of 1.0.0. They took up to 30 percent less time.
- The states by iteration are within 2e-15 of a run at a tolerance of 1e-12.

### F22.1 Arrays, in `cl-oqs/matrices`

- **A quick look first.** A loop over an array of complex double-floats, or over a general array of fixnums and double-floats, says either that all entries are
  finite numbers, or that it isn't sure. It never refuses anything.
- **When it isn't sure, the careful check of 1.0.0 decides,** with the same code as now. That covers other kinds of array, ratios, large integers, single-floats, infinities, NaNs and entries that aren't
  numbers. So an invalid array signals the same condition as in 1.0.0, with the same operator, argument name, value and text.
- **One handler for the whole quick look.** On a Lisp that traps it, comparing with a NaN is an error. That counts as not sure. In the trial, 15 arrays had the same outcome as in 1.0.0. Nine of
  them are refused, among them ones with infinities and NaNs.
- **The portable form.** The first trial took an array's storage from SBCL with `sb-ext:array-storage-vector`. The library will use `row-major-aref` on an array whose type is declared, which is standard.
  Three problems took 5.0, 2.6 and 5.5 ms to build that way, against 4.2, 2.4 and 5.1 ms with SBCL's call.
- **Lisps without arrays of complex double-floats.** Where `upgraded-array-element-type` gives `t` for them, the loop for that kind is left out. There a general array would match its type, and the
  loop would read entries as what they aren't.
- The copy into the library's storage and the copy back, as typed loops in the same way.
- Tests: the quick look never passes what the careful check refuses, on drawn arrays with every kind of bad entry at every place. Each condition has the slots that it had. A deliberate break
  for each.

### F22.2 The matrix of a generator

- Assemble it column by column, in place of a list of all terms that is sorted three times.
- Test it against the map of 1.0.0, which goes to the tests. The order of the sums changes, so the last bits may, and the two agree within the rounding of their terms.

### F22.3 Needed numbers

- Start at the state with everything in the first level, and make the columns that its numbers lead to, then those that these lead to. The evolution never leaves that set, so it holds a steady state.
- Put the trace in place of the first row, factorise the small matrix with the sparse LU that is there, and solve, with one step of refinement.
- **Fall back to the way of 1.0.0** when the set holds more than half of all numbers, when the factors are too near to singular, or when the rate that is left misses the goal. So a
  driven oscillator, where all numbers are needed, costs a little more than now, which the target below limits.
- `steady-state-by-iteration` still returns the state, the rate that is left, and how often the generator was applied, which is once then.
- `steady-state` keeps its way. It has to look at every block, since it counts the steady states and returns rates. It gains from F22.1 and F22.2 only.
- Tests: against `steady-state` on drawn systems with and without a symmetry. Systems with two steady states, dark states, levels that nothing leads to. The old way, when forced, gives the same state.

### F22.4 The release

- Times of all problems, of 1.0.0 and of both Julia libraries and QuTiP, on one machine in one session, in every table and chart. Results as well.
- A timing of building the problems joins the measuring tool, since this release is about that.
- The manual: what `steady-state-by-iteration` does now. The reference, the changelog, the list of breaks, a review of the new code, and all seven Lisps.
- The version is 1.1.0: nothing in the interface changes, and SemVer 2 allows a minor version for substantial improvements inside.

### Target, and point to stop

- **Target on SBCL:** building each of the three problems above takes at most half as long. `jaynes-cummings-iterated` 10, 25 and 50 take at most a third. No problem of the benchmark takes more than 6 percent longer.
- **Point to stop:** if the symmetric problems don't get twice as fast, F22.3 stays out, and the release has the arrays alone.

### Premises and assumptions

| Premise | Whose | Status |
| --- | --- | --- |
| Building a problem takes a large part of the time of small and sparse problems | Claude's | **Verified** by a profile. For the atom at 50 levels, 13 to 20 of 47 ms |
| The cheap gains help every Lisp | Claude's, in the plan that Colin approved | **Unverified.** Standard code, tried on SBCL only. CI shows that it works on seven Lisps, not that it is faster there |
| The interface stays frozen | Colin's | **Kept.** No name, argument, value or condition changes |
| Every refused array is refused as before | asked for with this plan | **Verified for 15 arrays in the trial,** and by construction, since the old check decides |
| The set of needed numbers holds a steady state | Claude's | **Argued, and tested in the trial** on the atom. A generator in Lindblad form takes states to states, and the set is closed |

Assumptions, for Colin to correct:

1. **Following a state from the needed numbers alone moves to M24.** The plan that he approved had it in this release. It needs the generator as a real matrix for the series of M24, and would be written twice.
2. When a system has several steady states, `steady-state-by-iteration` may return another one than 1.0.0 does. Its documentation promises one, and says that it doesn't check for others.
3. A run on LispWorks is welcome before the tag, for the tests and the time to build the problems. The release doesn't wait for it.

## M23. Faster loops (1.2.0)

- Products of a sparse and a dense matrix in slices of rows, and dense products in blocks. Portable first, as the reference.
- The same in vector code through `sb-simd`, in files that only SBCL loads (D16). They ask the processor which width it has.
- The same bits in every form (D17), tested at each width.
- The option for fused multiply-add. Its plan settles how it is set: a variable, which Claude recommends, an argument of each solver, or a feature when the library is compiled. It also says what the
  caller hears where there is no such instruction, how the setting reaches worker threads, and within what tolerance the results are tested.
- The manual gives the measured effect on results, by kind of problem, beside the gain.

## M24. Series and turning frame (1.3.0)

- Faber polynomials for generators that are constant in time, on a region that holds the generator's numerical range, with a check that notices when it doesn't.
- A turning frame for generators with a fast diagonal part, such as driven systems (Lawson 1967).
- Means from only the numbers that they need.
- `:automatic` as the new default of `:method`, with `:runge-kutta` as it is (D18).

## M25. Trajectories, sources and small systems (1.4.0)

- Jumps and homodyne steps from maps that are made once, with the same runs for the same seeds up to rounding.
- The figures of a pulse from step maps with weights of higher order.
- Steady states of chains by an iteration that needs no factors. Short pulses and weak coupling without the matrix on states, or with a small one.

## M26. Sparse factors with dense blocks (1.5.0)

- An order by nested dissection for any system, and an LU over dense fronts.
- Stop here if a general order loses the gain that the trial had with one made by hand.

## M27. Dense systems (1.6.0)

- Dense products without padding, and half of them where the result is Hermitian.
- Several trajectories side by side.
- Stop here if neither comes near the Julia libraries.

## ME. The move to EigenLisp's linear algebra (no fixed release)

ME starts when EigenLisp's standard libraries have linear algebra in a released
version. It runs between two releases, never during M18 or M19, and may come
after 1.0.0. If it never comes, nothing here changes.

### FE.1 Entry check

- Read the interface of EigenLisp's linear algebra, which isn't specified yet,
  and list what of the contract it covers.
- Run the contract's tests against it on EigenLisp Core and on every other Lisp
  in CI, through a thin adapter package.
- Run the benchmark. On Core it has to be at least as fast as the code here. The
  times on other Lisps are only reported.
- Put the results, and any part that should stay here, to Colin before going
  on.

### FE.2 EigenLisp in CI

- Add EigenLisp to CI as the main Lisp, which has to pass.
- Measure the benchmark's reference figures on it.

### FE.3 The swap

- Rewrite the inside of `cl-oqs/matrices` to call EigenLisp's functions, and
  change no other file of the library.
- Turn its errors into this library's conditions.
- Pass the contract's tests and the whole suite. Only tests of the storage
  itself may go.

### FE.4 Clean-up

- Move the replaced code to the tests, as the reference.
- Name the new dependency in the README and the CHANGELOG, with the times before
  and after.
- A version by SemVer: the interface stays as it is, so no major version.
