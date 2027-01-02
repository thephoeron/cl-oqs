# Changelog

Versions follow [Semantic Versioning 2.0.0](https://semver.org/). From 1.0.0 on, only a new major version may break what the
[stable surface](README.md#stable-surface) covers. Below 1.0.0 any release could change the interface.

## Unreleased

CL-OQS is in [Ultralisp](https://ultralisp.org/) now, and the README and the manual say how to [install it](README.md#installing) from there.

Everything below is for 1.1.0, the release for speed.

- Arrays that cross the interface are checked and copied by typed loops. An array is refused exactly when it was before, with the same condition.
- `steady-state-by-iteration` solves directly for the few numbers of a state that matter, where a symmetry leaves most of them at 0. Its third value is 1 then. Where
  a system has several steady states, it may find another one than in 1.0.0. Its documentation promises one of them.
- A generator in Lindblad form with sparse operators is followed as one sparse real matrix.
- On SBCL with AVX2 or AVX-512 the innermost loops are vector code, by SBCL's own `sb-simd`. They give the same bits as the plain loops, which every other Lisp runs.
- `*fused-multiply-add*`, false by default, lets SBCL round once instead of twice. That changes last digits. Where there is no such instruction, the new warning
  `no-fused-multiply-add` says so.
- `:method` has the new value `:automatic`, which is the default of `evolve`, `evolve-means` and `two-time-means` now. It takes a series of Faber polynomials for a
  generator that doesn't change in time, and otherwise Runge-Kutta steps, in a frame that turns with the Hamiltonian's diagonal where that helps. Means come from the
  numbers of a state that they depend on. `:method :runge-kutta` gives the steps of 1.0.0.
- `run-trajectory` and `trajectory-means` follow a generator that doesn't change in time by matrices that are made once, and several runs at a time. There is no
  error but that of rounding then, and `:tolerance` has no effect. A seed draws the numbers that it drew in 1.0.0, so its jumps come at times that differ by about the tolerance there. Generators
  that change in time, systems of more than 200 levels and lists with more than eight different times between outputs go by Runge-Kutta steps, as before.
- Systems of a few levels that don't change between breakpoints are followed by exponentials, made once for each different time between outputs, without any error but
  that of rounding. `:tolerance` and `:step-limit` have no effect then.
- `evolution-matrix`, `evolution-channel` and everything built on them work with real matrices, which takes less than a quarter of the time.
- `steady-state-by-iteration` solves systems of many small parts, as chains of spins, by applications of the generator alone (BiCGStab), in the memory of nine
  states.
- `photon-pulse-figures` takes all pairs of times from one solution back in time, for systems of up to eight levels in Lindblad form.
- `run-measurement`, `measurement-means` and `states-of-record` make the matrices of their steps once for each length, when the generator doesn't change in time.

Documents, tests and tools:

- [The manual](https://thephoeron.github.io/cl-oqs/) is in the Minimal theme, begins with the titles of the README, and has no more links that lead nowhere.
- [Benchmarks](docs/benchmarks.md) is a page of the manual now, with charts that [charts.lisp](benchmarks/charts.lisp) draws from [the numbers](benchmarks/figures/measurements.sexp).
- The times are measured with 1.0.0, which the page lacked, by a new tool, [measure.lisp](benchmarks/measure.lisp). They stand beside those of the other three libraries and of 0.9.0, 0.8.0,
  0.5.0, 0.4.0 and 0.3.0, all measured again on one machine in one session. The page said that 0.9.0 is 8 to 12 percent slower than 0.8.0 at trajectories, and that no longer shows.
- `charts.lisp` stops when the page or a table of times lacks the current version.
- The four diagrams of the classes are images, which [diagrams.lisp](tests/tools/diagrams.lisp) draws from the classes, since the site shows Mermaid as text. The test that
  holds them against the classes reads the images now.
- The [roadmap](ROADMAP.md#110-speed-again) and the [build plan](BUILD-PLAN.md#m22-arrays-and-needed-numbers-110) have a release for speed after 1.0.0, with six milestones.
- The maintainer's e-mail address is a new one.
- The table of the [benchmark's problems](benchmarks/README.md#the-problems) was broken in two by an empty line.

## 1.0.0

The interface is frozen. The code is that of 0.9.0, and the version number is all that changes in it.

- Both suites pass on LispWorks 8.1.2 on Windows, in a run of 0.9.0. Nothing had to be mended for it.
- The [stable surface](README.md#stable-surface) covers every exported symbol now.
- The [benchmark page](docs/benchmarks.md#results-of-100) gave numbers for `oscillator-iterated` and `oscillator-steady` that were too small. They are from this version now.

## 0.9.0

Steady states and spectra come from sparse matrices, and no exported name changes. What a function returns changes in one place:

- **Changed:** the second and third values of `steady-state` in floats, for generators in Lindblad form, are rates now, and no pivots of an elimination: about the slowest
  rate at which the system relaxes, and the largest that counted as 0. So are `several-steady-states-smallest-kept`, `several-steady-states-largest-dropped` and
  `no-steady-state-smallest-kept`. `:tolerance` is a part of the largest column sum of the generator's matrix, and no longer of its largest entry.
- `steady-state` and `emission-spectrum` in floats, for generators in Lindblad form, factorise a sparse matrix. [The times](docs/benchmarks.md#from-080-to-100)
  say how much faster that is. They still tell whether there is more than one steady state, and count them. Rationals and other kinds of generator go the old way.
- `steady-state-by-iteration` starts from sparse factors without their small numbers when these fit into the memory that it promises, and from the losses
  otherwise. It stops as soon as the goal is reached, and counts its applications against `:limit` in every round.

Mended:

- `steady-state` in floats said that there is no steady state when the terms of a generator cancel, as for a system of one level that decays or for a
  jump that is a multiple of 1. What rounding leaves of such terms counts as 0 now.
- `emission-spectrum` of a rational generator at a rational frequency was an error when the operator was in floats.
- `steady-state-by-iteration` with a `:limit` of 1 was a division by zero, and is a `not-converged` now.
- The reference shows the class that a reader reads from, and no name of SBCL's own.

## 0.8.0

The interface is settled, and nothing is added to the library. Some names change, most of them because another library that is used
beside this one exports the same name:

| Old | New | Why |
| --- | --- | --- |
| `generator` | `evolution-generator` | SERIES and CL-FALSIFY export `generator` |
| `generator-action`, `-breakpoints`, `-dimension`, `-exact-p`, `-hamiltonian`, `-jumps`, `-matrix`, `-time-dependence` | `evolution-generator-` and the same endings | They go with the class |
| `make-generator-from-coefficients`, `generators-equal-p` | `make-evolution-generator-from-coefficients`, `evolution-generators-equal-p` | They go with the class |
| `channel`, `make-channel` | `quantum-channel`, `make-quantum-channel` | lparallel exports both |
| `channel-choi`, `-dimension`, `-kraus`, `-matrix` | `quantum-channel-` and the same endings | They go with the class |
| `pulse-figures` | `photon-pulse-figures` | It is about a pulse of light, and the other names with `pulse` are about pulses that control a system |

`tests/tools/lispworks.lisp` runs every test on LispWorks by one command. [The tests](tests/README.md) have a page of their own, with the
tools and the two branches that no test reaches on SBCL.

On Clasp, sizes of matrices with entries above 1e154 or below 1e-154 are right now, where Clasp's own `abs` fails.

## 0.7.0

- `make-bloch-redfield-generator`: a system that touches baths weakly, from their spectra. It works in every solver but trajectories,
  channels and measurements, which need the Lindblad form.
- `make-secular-generator`: the same system in the secular approximation, in Lindblad form.

## 0.6.0

- `make-detector`, `run-measurement` and `measurement-means`: systems that homodyne and heterodyne detectors and photon counters watch,
  which may miss a part of the light.
- `measurement-record`: what the detectors showed in each step, and `states-of-record`, the states that belong to it, bit for bit those
  of the run that made it, or those of a record from elsewhere.
- Normal deviates from CL-ISAAC's numbers.

## 0.5.0

- The solvers do the same work in less time, with the same results. [The times](docs/benchmarks.md#from-040-to-100) say by how much.
- The optional system `cl-oqs/parallel`: `with-workers` runs trajectories, the frequencies of a spectrum, the slices of a pulse and the
  products of large matrices on several threads, by lparallel. The results have the same bits with any number of threads.
- The warning `no-threads`, on a Lisp where lparallel doesn't load, and `oqs-warning`, the root of warnings.

## 0.4.0

- `:method :exponential-action`: exponentials applied to a state in a Krylov space, for stiff systems that are too large for the
  matrix of the evolution.
- `:method :kraus` and `:second-order-kraus`: steps that keep every state positive at any length, without that matrix.
- `steady-state-by-iteration`: steady states of systems with a hundred levels and more, with the condition `not-converged`.

## 0.3.0

- The package `cl-oqs/control`, whose names `cl-oqs` exports as well.
- Goals: a state, a gate on some of the levels, or a channel. Problems with bounds for the amplitudes and a penalty for leaving the
  levels.
- `optimise-slices`: pulses that are constant in slices, by the exact gradient, with and without jumps (GRAPE).
- `optimise-functions`: pulses that are sums of a few functions, by a direct search (CRAB).
- `pulse-generator` and `pulse-cost`: any pulse in the other solvers, and its cost from them alone.
- Fixed: `exact-channel` with `:leakage :lost` could scale all weights down by far more than its rounding asks for, though it reported so.
- Fixed: on ABCL and CLISP the solvers signalled a floating-point underflow where a pulse or a state had all but gone. It is now 0, as
  on the other Lisps.

## 0.2.0

- `two-time-means`: the averages ⟨A(t) B(t+s) C(t)⟩, also under a drive that changes in time.
- `emission-spectrum`: the spectrum of what a system sends out in its steady state, by a linear solve for each frequency, in
  rationals for rational input. What the system only scatters is returned apart.
- `pulse-figures`: the mean number of photons of a pulse, their g2 and the overlap of the photons of two pulses, from the emitter.
- `photon-source-arguments`: the same as arguments for a source of cl-photonic, with the condition `no-such-source` where there is none.

## 0.1.0

The first release.

- Spaces and their operators: ladders of levels, oscillators, spins, products of them, and partial traces.
- Generators in Lindblad form, with coefficients and rates that can change in time, or from a Hermitian matrix of
  coefficients. In rationals when the input is rational. Other kinds of generator by one method.
- Evolution by adaptive Runge-Kutta steps of order 5, and by exponentials of order 4 without a commutator, which keep every
  state positive.
- Steady states by one elimination, exact for exact generators, which says so when there is more than one.
- Quantum trajectories, each of which can be made again alone, and their means with standard errors.
- Channels as matrices, Choi matrices and weighted Kraus matrices, their fidelities, and exact rational channels with a bound on
  what the rounding changed.
- Entropy, trace distance and fidelity of states.
- A benchmark, and a comparison with QuTiP, QuantumOptics.jl and QuantumToolbox.jl.
