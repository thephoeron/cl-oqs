# Benchmark and comparison

These problems time CL-OQS and compare its results with those of [QuTiP](https://github.com/qutip/qutip),
[QuantumOptics.jl](https://github.com/qojulia/QuantumOptics.jl) and
[QuantumToolbox.jl](https://github.com/qutip/QuantumToolbox.jl). They run once for each release, by hand, and not in CI.
A difference in results is explained before a release is tagged. Times are reported and decide nothing.

The benchmark here is in Common Lisp: [problems.lisp](problems.lisp) has the problems, and [measure.lisp](measure.lisp) times any version of the library on them,
on several threads, and in the search for a pulse. For the other libraries this page says in prose what
to run, and their results are kept [as data](figures/other-libraries.sexp). The ordinary tests compare against that data, so
nobody needs Python or Julia to load or test CL-OQS.

**The results and the times are in the manual,** with charts: [Benchmarks](../docs/benchmarks.md). This page says what is measured and how to repeat it.

```text
(ql:quickload "cl-oqs/benchmark")
(cl-oqs/benchmark:run-benchmark)          ; the times
(cl-oqs/benchmark:compare-with-figures)   ; the differences in results
```

## The problems

ħ is 1. Below, a takes one quantum from an oscillator, n = a†a is their number, σ₋ = |g⟩⟨e| takes an atom from its upper level
e to its lower level g, and [N] is the size: the number of levels of an oscillator, or of points of a line. Each jump is a
rate and an operator J. The other libraries take the root of the rate times J as a collapse operator.

The first four are from the [benchmark suite of
QuantumOptics.jl](https://github.com/qojulia/QuantumOptics.jl-benchmarks), and the oscillator is from the paper on
QuantumToolbox.jl ([its scripts](https://github.com/albertomercurio/QuantumToolbox.jl-Paper-Figures) at 0b4057b). Both were read
for their parameters, and no code was copied.

| Problem | Hamiltonian | Jumps | Start | Numbers |
| --- | --- | --- | --- | --- |
| `cavity` | 0.2 n + 1.5 (a + a†) | 1, a | the coherent state of 0.3 - 0.5i | ⟨n⟩ at the times 0, 1, … 10 |
| `cavity-in-time` | 1.8 n + 1.5 (a e^{2it} + a† e^{-2it}) | 1, a | the same | the same |
| `jaynes-cummings` | n + ½ (\|e⟩⟨e\| - \|g⟩⟨g\|) + 2 (a†σ₋ + a σ₋†) | 0.875, a; 0.375, a†; 0.1, σ₋ | no photon, and the atom in (\|g⟩ + \|e⟩)/√2 | the same |
| `jaynes-cummings-steady` | the same | the same | | In the steady state, ⟨n⟩ and the probability of no photon |
| `particle` | p² + 2 x² | 1, x + i p | see below | ⟨x⟩ at the times 0, 1, … 10 |
| `oscillator` | 0.1 n + 0.025 a†² a² + 2 (a + a†) | 1.2, a; 0.2, a† | no quanta | ⟨n⟩ at 10 of the 100 times 10 k / 99: those with k = 0, 11, … 99 |
| `oscillator-steady` | the same | the same | | In the steady state, ⟨n⟩ and the probability of no quanta |
| `oscillator-trajectories` | the same | the same | the same | The means of 100 runs at the same times, and then their standard errors |
| `gate` | π / (8 √(2π)) exp(-½ ((t - 10) / 4)²) (σ₋ + σ₋†) | 0.01, σ₋; 0.015, \|e⟩⟨e\| | | The average fidelity with σ₋ + σ₋† of the channel from the time 0 to 20, and then the real and imaginary part of each entry of its Choi matrix, row by row, with g before e, and the output's index before the input's |
| `jaynes-cummings-pairs` | the same as `jaynes-cummings` | the same | the same | The real parts of ⟨a†(t) n(t+s) a(t)⟩, for t = 1 and then 2, each at the delays s = 0, 1, … 5 |
| `jaynes-cummings-spectrum` | the same | the same | | In the steady state, the integral over all s of e^{iws} ⟨a†(0) a(s)⟩, at the frequencies w = -4, -1, 0, 1, 2, 3 and 5 |
| `source` | π / (½ √(2π)) exp(-8 (t - 2)²) (σ₋ + σ₋†) | 1, σ₋; 0.1, \|e⟩⟨e\| | g | For the light of σ₋ between the times 0 and 20: the mean number of photons m; twice the integral over t < u of ⟨σ₋†(t) σ₋†(u) σ₋(u) σ₋(t)⟩, over m²; and twice that of \|⟨σ₋†(t) σ₋(u)⟩\|², over m² |
| `slices` | -0.3π a†² a² + A_k (a + a†)/2 + B_k i (a - a†)/2 in the slice k of 20 between the times 0 and 10, with A_k = 0.49 sin(π (k + ½)/20) and B_k = 0.1 sin(π (k + ½)/10) | 0.001, a | see the last column | 1 less the average fidelity with \|0⟩⟨1\| + \|1⟩⟨0\| on the lower two of [N] levels, where leaving them counts as lost; and from \|0⟩ the probabilities of the levels 1 and 2 at the end |
| `jaynes-cummings-iterated` | the same as `jaynes-cummings` | the same | | In the steady state, found by iteration, ⟨n⟩ and the probability of no photon |
| `oscillator-iterated` | the same as `oscillator` | the same | | In the steady state, found by iteration, ⟨n⟩ and the probability of no quanta |
| `chain-iterated` | Σ_k ½ Z_k Z_{k+1} + ¾ X_k + 0.2 Z_k over [N] atoms in a row, with Z = \|g⟩⟨g\| - \|e⟩⟨e\| and X = σ₋ + σ₋† | 1, σ₋ of each atom | | In the steady state, found by iteration, the probability that the first atom is in e, and ⟨Z₁Z₂⟩ |
| `oscillator-by-actions`, `oscillator-by-kraus` | the same as `oscillator` | the same | the same | The same, by exponentials applied to the state, and by steps in Kraus form at a tolerance that is [N] times smaller. The other libraries solve the problem in their usual way |
| `homodyne-trajectories` | 0.1 n + 0.5 (a + a†) | 1, a, watched by a homodyne detector that catches 3/4 of the light | one quantum | The means of ⟨n⟩ over 100 runs at the times 0, ½, 1, 1½ and 2, and then their standard errors |
| `weak-coupling` | n + 0.1 n² + 0.2 (a + a†) | A bath coupled to a + a† with the spectrum S(w) = 0.1 w / (1 - e^{-w}), and 0.1 at w = 0: a Bloch-Redfield equation without the secular approximation | one quantum | ⟨n⟩ at the times 0, 1, … 10 |

**The particle.** The line runs from -5 to 5 with the points x_j = -5 + 10 j / N, j from 0 below N. The momenta are
q_m = -πN/10 + 2π m / 10, m from 0 below N, and the matrix of p has the entries Σ_m q_m exp(i q_m (x_j - x_k)) / N, made
Hermitian by its mean with its adjoint. The start has the entries √(10/N) π^{-1/4} exp(-(x_j - 0.3)²/2 - 0.2 i (x_j - 0.3)).
QuantumOptics.jl has all of this as `PositionBasis(-5, 5, N)`, `momentum` and `gaussianstate(b, 0.3, -0.2, 1)`.

## How to run the other libraries

Set the relative tolerance to the one in question and the absolute one to a hundredth of it, and lift the limit on steps. The
kept results are for 1e-10. The times are the least of many means over calls that fill 0.2 seconds, after one call that isn't
counted, on one thread (`OMP_NUM_THREADS=1`, `OPENBLAS_NUM_THREADS=1`, `JULIA_NUM_THREADS=1` and `BLAS.set_num_threads(1)`), in rounds that take turns with those of CL-OQS.

- **QuTiP.** `mesolve` with the options `rtol`, `atol` and `nsteps`, and `e_ops`. The coherent state has to be made with
  `method='analytic'` and scaled to norm 1. Time dependence is a list `[operator, function]`. `steadystate` with its default
  method. `mcsolve` with `map='serial'`, whose `average_expect` and `std_expect` over the root of the number of runs are the
  means and errors. For the gate, `propagator` with the collapse operators, `average_gate_fidelity`, and the Choi matrix from
  what the propagator makes of each matrix with a single 1. `correlation_3op_2t` for averages at two times, and `spectrum` with
  the operators a† and a.
- **QuantumOptics.jl.** `timeevolution.master` with `reltol` and `abstol`, and `fout` to take the means;
  `timeevolution.master_dynamic` for the cavity in time; `steadystate.eigenvector` with *dense* operators, scaled to the trace
  1, since with sparse ones it stops with an error of Arpack at these sizes; and `timeevolution.mcwf` once for each run with
  the seeds 1, 2 and so on, normalising the state in `fout`. Its first factor counts fastest. For averages at two times, evolve a S a†
  for the state S with the same solver.
- **QuantumToolbox.jl.** `mesolve`, with a tuple of operators and functions for the cavity in time, `steadystate` with its
  default solver, and `mcsolve` with `EnsembleSerial()` and `keep_runs_results`. `correlation_3op_2t`, with a `QobjEvo` for the
  source, and `spectrum` with its default solver.
- **Steady states by iteration.** QuTiP: `steadystate(H, c_ops, method='iterative-gmres', use_precond=True, drop_tol=1e-4, fill_factor=20)`
  with `rtol` as the tolerance and `atol` a thousandth of it. QuantumOptics.jl: `steadystate.iterative(H, J)`, scaled to the trace 1.
  QuantumToolbox.jl: `steadystate(H, c_ops; solver=SteadyStateLinearSolver())` with `reltol` as the tolerance and `abstol` a hundredth of it.
  Take the library's own σ₋ and minus its own σ_z for the chain: with the two levels of an atom the other way round, its incomplete factors of 6 atoms take
  over ten times as long.
  The kept results of the first and the last are from their direct solvers, but for the chain of 6 atoms, where they are from the iteration at 1e-12. That of
  QuantumOptics.jl for the chain of 3 is from `steadystate.eigenvector`: its iteration ends up to 1e-7 from it, at any tolerance from 1e-10 to 1e-14.
- **Homodyne detection.** QuTiP: `smesolve` with `c_ops=[0.5 a]`, `sc_ops=[√0.75 a]` and the options `method='rouchon'`, `dt=0.01` and
  `map='serial'`. QuantumToolbox.jl: `smesolve` with the same operators, at its own step. QuantumOptics.jl: `stochastic.master` with `dt=0.01`, whose
  jumps have to include the watched one, so they are `[a]`, and its stochastic operators `[√0.75 a]`. The kept results are means over 2000
  runs of the first two and 1000 of the last.
- **Weak coupling.** QuTiP: `brmesolve` with `a_ops=[[a + a†, S]]` and `sec_cutoff=-1`. QuantumToolbox.jl: `brmesolve` with the same.
  QuantumOptics.jl: `bloch_redfield_tensor(H, [[a + a†, S]]; use_secular=false)`, and `master_bloch_redfield`.

For the slices, solve from one slice to the next, from each of the four matrices with a single 1 on the lower two levels.

For the source, none of the three has the figures ready-made. Take the integral over t as a sum with the step 0.05, which is as good as
any rule for a pulse that is 0 at both ends, and that over the delay by Gauss's rule with 8 nodes on 16 panels up to a delay of 4 and 8
more up to 20.

## The numbers and their charts

[measurements.sexp](figures/measurements.sexp) has the numbers that the manual shows, as data: the differences in results, the times of version 1.0.0 beside those of the other
libraries and of 0.9.0, 0.8.0, 0.5.0 and 0.4.0, and those on several threads. After a new measurement, change that file and run

```sh
sbcl --non-interactive --no-userinit --load benchmarks/charts.lisp
```

from the root of the repository. [charts.lisp](charts.lisp) draws the images in `docs/assets/images/benchmarks/` and writes the tables of
[docs/benchmarks.md](../docs/benchmarks.md) between their markers. The rest of that page is written by hand. With `CHECK=1` in the environment it writes nothing, and exits 1
when the page or an image isn't what the numbers say.

**Every release is measured anew,** also one with the same code: `charts.lisp` stops when a table of times, or the page, lacks the version that `cl-oqs.asd` has. Measure the
older versions again on the same machine in the same session, so that no row has numbers from two machines.

- **Differences:** `compare-with-figures` prints one for each size, and the file keeps the largest over the sizes.
- **Times of CL-OQS:** [measure.lisp](measure.lisp) prints them at the tolerance 1e-6. Its first lines say how to choose the version, the problems, the threads and the search for a pulse.
- **Several versions:** unpack each tag into a folder of its own, for instance with `git archive v0.9.0`, and time one after the other for each problem, in many rounds. Keep the
  least of the times, and print how far apart two versions with the same code come out.
- **The search for a pulse:** its table is written by hand, from what `measure.lisp` and qutip-qtrl print.

## About this page

Written by Claude (Anthropic), who also ran the comparison. The three libraries are the work of their own authors.
