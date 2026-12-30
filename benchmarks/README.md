# Benchmark and comparison

These problems time CL-OQS and compare its results with those of [QuTiP](https://github.com/qutip/qutip),
[QuantumOptics.jl](https://github.com/qojulia/QuantumOptics.jl) and
[QuantumToolbox.jl](https://github.com/qutip/QuantumToolbox.jl). They run once for each release, by hand, and not in CI.
A difference in results is explained before a release is tagged. Times are reported and decide nothing.

The benchmark here is in Common Lisp ([problems.lisp](problems.lisp)). For the other libraries this page says in prose what
to run, and their results are kept [as data](figures/other-libraries.sexp). The ordinary tests compare against that data, so
nobody needs Python or Julia to load or test CL-OQS.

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
kept results are for 1e-10. The times are the least of three means over calls that fill 0.2 seconds, after one call that isn't
counted, on one thread (`OMP_NUM_THREADS=1`, `JULIA_NUM_THREADS=1` and `BLAS.set_num_threads(1)`).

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

## Results of 1.0.0

The largest difference between a number of CL-OQS and the same one of the other library, over all sizes, with relative
tolerances of 1e-10 on both sides. For the trajectories it is in standard errors of the difference, over 20 numbers for each size
that aren't independent of each other. `none` means that there is nothing to compare: QuantumOptics.jl and QuantumToolbox.jl have no
channels in this form, and QuantumOptics.jl gets a spectrum from a Fourier transform. That one was run as well, with a step of
π/1000 over a time of 80π, and differs by 0.00145 and 0.00215 at the two sizes. The step times ⟨a†a⟩, which is what its sum has too much from giving the
first value its whole weight, is 0.00145 and 0.00215 too.

The other libraries' delays run on beyond the end of the pulse, and `photon-pulse-figures` stops there. The light that is left then, about
e^{-18}, makes the 4e-9 in the row of `source`.

**One run from a given record.** For the first size of `homodyne-trajectories`, take K steps from 0 to 1 and let the detector show 0.3/K ± √(1/K) in
each, with + where the next x is 2³⁰ or more, for x ← 1103515245 x + 12345 modulo 2³¹ from x = 1. At the end `states-of-record` has ⟨n⟩ = 0.41983 for
K = 1000 and 0.65856 for K = 2000. QuTiP's `SMESolver.run_from_experiment` with `method='milstein'` and `measurement=True`, given the numbers
times K, has 0.41961 and 0.65874: the difference is a fifth of a step or less. Its `method='rouchon'` has 0.42492 and 0.51995. That method doesn't give
back a run of its own in QuTiP 5.4.0: fed with what it measured in 1000 steps, it ends at ⟨n⟩ = 0.2525 and not at the 0.3054 that it had, while
`milstein`, `euler` and `platen` end where they did.

| Problem | QuTiP | QuantumOptics.jl | QuantumToolbox.jl |
| --- | ---: | ---: | ---: |
| `cavity` | 5e-11 | 3e-11 | 3e-11 |
| `cavity-in-time` | 1e-11 | 7e-13 | 7e-13 |
| `jaynes-cummings` | 7e-10 | 5e-11 | 5e-11 |
| `jaynes-cummings-steady` | 1e-16 | 2e-15 | 3e-15 |
| `particle` | 6e-11 | 4e-11 | 3e-11 |
| `oscillator` | 8e-11 | 3e-11 | 3e-11 |
| `oscillator-steady` | 2e-14 | 2e-14 | 9e-14 |
| `oscillator-trajectories` | 2.8 standard errors | 2.5 standard errors | 2.1 standard errors |
| `gate` | 4e-11 | none | none |
| `jaynes-cummings-pairs` | 1e-9 | 5e-11 | 5e-11 |
| `jaynes-cummings-spectrum` | 7e-15 | none | 1e-14 |
| `source` | 4e-9 | 4e-9 | 4e-9 |
| `slices` | 2e-10 | 8e-13 | 8e-13 |
| `jaynes-cummings-iterated` | 9e-13 | 9e-12 | 9e-13 |
| `oscillator-iterated` | 8e-9 | 8e-9 | 8e-9 |
| `chain-iterated` | 3e-11 | 3e-11 | 3e-11 |
| `oscillator-by-actions` | 4e-11 | 6e-11 | 6e-11 |
| `oscillator-by-kraus` | 4e-11 | 6e-11 | 6e-11 |
| `homodyne-trajectories` | 1.2 standard errors | 1.1 standard errors | 1.4 standard errors |
| `weak-coupling` | 3e-12 | 6e-13 | 5e-13 |

An iteration stops when the rate that is left is the tolerance times the size of the generator. For the oscillator with 100 levels that size is
large, and the 8e-9 comes from there: at a tolerance of 1e-12 the difference is 2e-12 or less.

## Times of 0.9.0

Version 1.0.0 has the same code, so these are its times too.

Measured on one thread of an Intel Xeon at 2.3 GHz, a virtual machine with nothing else running: CL-OQS on
SBCL 2.6.11, QuTiP 5.4.0, QuantumOptics.jl 1.2.10 and QuantumToolbox.jl 0.52.0. All of CL-OQS and every steady state was measured on 2026-12-29, three times
over with the least time kept, and the other three on 2026-12-27 for the rest. Each cell has the time at a relative tolerance of 1e-6, and
the largest error that came out, against the same library at 1e-11. For the trajectories it is the largest standard error of 100 runs, whose
steps don't follow the tolerance.

| Problem | Size | CL-OQS | QuTiP | QuantumOptics.jl | QuantumToolbox.jl |
| --- | ---: | ---: | ---: | ---: | ---: |
| `cavity` | 20 | 4.5 ms, 1e-8 | 11.8 ms, 6e-8 | 2.1 ms, 5e-9 | 2.2 ms, 5e-9 |
| `cavity` | 40 | 29.1 ms, 1e-8 | 70.9 ms, 1e-7 | 13.7 ms, 8e-9 | 15.0 ms, 8e-9 |
| `cavity` | 80 | 0.20 s, 3e-8 | 0.40 s, 3e-7 | 93.5 ms, 9e-9 | 0.11 s, 9e-9 |
| `cavity-in-time` | 20 | 29.1 ms, 8e-10 | 23.4 ms, 9e-8 | 28.9 ms, 6e-10 | 26.9 ms, 6e-10 |
| `cavity-in-time` | 40 | 0.11 s, 1e-9 | 0.12 s, 2e-7 | 81.9 ms, 7e-10 | 93.1 ms, 7e-10 |
| `jaynes-cummings` | 10 | 6.0 ms, 3e-7 | 8.6 ms, 2e-7 | 2.1 ms, 2e-7 | 1.9 ms, 2e-7 |
| `jaynes-cummings` | 20 | 34.0 ms, 6e-7 | 35.6 ms, 8e-7 | 11.0 ms, 4e-7 | 10.1 ms, 4e-7 |
| `jaynes-cummings` | 40 | 0.27 s, 5e-7 | 0.22 s, 9e-7 | 95.5 ms, 4e-7 | 0.13 s, 4e-7 |
| `jaynes-cummings-steady` | 5 | 0.34 ms | 0.71 ms | 8.5 ms | 0.18 ms |
| `jaynes-cummings-steady` | 10 | 1.5 ms | 1.2 ms | 0.19 s | 0.63 ms |
| `particle` | 20 | 48.8 ms, 4e-10 | 0.72 s, 9e-9 | 10.5 ms, 1e-9 | 0.11 s, 1e-9 |
| `particle` | 40 | 1.43 s, 2e-7 | 65 s, 3e-6 | 0.21 s, 2e-7 | 8.85 s, 2e-7 |
| `oscillator` | 20 | 8.3 ms, 1e-8 | 20.6 ms, 3e-10 | 3.6 ms, 1e-8 | 3.4 ms, 1e-8 |
| `oscillator` | 50 | 0.13 s, 8e-9 | 0.24 s, 9e-10 | 49.5 ms, 3e-9 | 41.9 ms, 3e-9 |
| `oscillator-steady` | 10 | 0.41 ms | 0.53 ms | 9.7 ms | 0.24 ms |
| `oscillator-steady` | 20 | 1.9 ms | 1.4 ms | 0.19 s | 1.0 ms |
| `oscillator-steady` | 100 | 0.14 s | 56.9 ms | none | 33.5 ms |
| `oscillator-trajectories` | 20 | 0.30 s, 2e-1 | 0.67 s, 2e-1 | 0.26 s, 2e-1 | 90.6 ms, 2e-1 |
| `oscillator-trajectories` | 50 | 0.50 s, 2e-1 | 0.81 s, 2e-1 | 0.19 s, 2e-1 | 0.13 s, 2e-1 |
| `gate` | 2 | 1.0 ms, 7e-9 | 2.0 ms, 8e-7 | none | none |
| `jaynes-cummings-pairs` | 4 | 2.6 ms, 1e-7 | 3.3 ms, 2e-7 | 0.75 ms, 1e-7 | 0.46 ms, 1e-7 |
| `jaynes-cummings-pairs` | 10 | 10.9 ms, 5e-7 | 9.9 ms, 3e-7 | 3.1 ms, 4e-7 | 2.7 ms, 4e-7 |
| `jaynes-cummings-pairs` | 20 | 61.0 ms, 1e-6 | 41.9 ms, 1e-6 | 14.2 ms, 7e-7 | 12.4 ms, 7e-7 |
| `jaynes-cummings-spectrum` | 3 | 0.64 ms | 1.7 ms | none | 0.58 ms |
| `jaynes-cummings-spectrum` | 8 | 6.2 ms | 60.4 ms | none | 56.4 ms |
| `source` | 2 | 0.43 s, 2e-9 | 1.34 s, 1e-6 | 50.5 ms, 2e-7 | 0.13 s, 6e-8 |
| `slices` | 3 | 1.4 ms, 2e-8 | 37.2 ms, 1e-6 | 1.7 ms, 3e-9 | 0.98 ms, 3e-9 |
| `slices` | 5 | 9.3 ms, 2e-9 | 39.3 ms, 1e-6 | 2.2 ms, 6e-10 | 1.9 ms, 6e-10 |
| `jaynes-cummings-iterated` | 5 | 0.44 ms | 1.1 ms, 6e-16 | 0.10 ms, 7e-13 | 0.09 ms, 3e-9 |
| `jaynes-cummings-iterated` | 10 | 1.8 ms | 1.6 ms, 3e-16 | 0.48 ms, 1e-6 | 0.30 ms, 1e-8 |
| `jaynes-cummings-iterated` | 25 | 10.7 ms, 4e-9 | 4.3 ms, 6e-7 | 6.8 ms, 3e-7 | 1.8 ms, 1e-9 |
| `jaynes-cummings-iterated` | 50 | 47.2 ms, 2e-10 | 15.6 ms, 5e-8 | 53.5 ms, 1e-5 | 8.3 ms, 2e-7 |
| `oscillator-iterated` | 20 | 2.2 ms, 1e-7 | 2.0 ms, 1e-9 | 2.1 ms, 8e-7 | 0.84 ms, 1e-7 |
| `oscillator-iterated` | 100 | 85.3 ms, 1e-6 | 53.4 ms, 7e-7 | 0.40 s, 3e-6 | 14.5 ms, 1e-6 |
| `chain-iterated` | 3 | 0.39 ms, 1e-8 | 1.6 ms, 3e-16 | 0.15 ms, 8e-7 | 0.21 ms, 2e-7 |
| `chain-iterated` | 6 | 0.23 s, 2e-7 | 1.60 s, 2e-8 | 26.5 ms, 6e-7 | 1.89 s, 1e-7 |
| `oscillator-by-actions` | 8 | 9.1 ms, 6e-9 | none | none | none |
| `oscillator-by-actions` | 20 | 37.3 ms, 4e-8 | 20.6 ms, 3e-10 | 3.6 ms, 1e-8 | 3.4 ms, 1e-8 |
| `oscillator-by-actions` | 50 | 0.47 s, 7e-9 | 0.24 s, 9e-10 | 49.5 ms, 3e-9 | 41.9 ms, 3e-9 |
| `oscillator-by-kraus` | 8 | 0.20 s, 3e-7 | none | none | none |
| `homodyne-trajectories` | 6 | 88.0 ms, 2e-2 | 0.14 s, 2e-2 | 20.0 ms, 2e-2 | 0.12 s, 2e-2 |
| `homodyne-trajectories` | 12 | 0.27 s, 2e-2 | 0.27 s, 2e-2 | 52.4 ms, 2e-2 | 0.22 s, 2e-2 |
| `weak-coupling` | 4 | 0.93 ms, 5e-9 | 1.7 ms, 2e-8 | 0.42 ms, 3e-9 | 0.19 ms, 3e-9 |
| `weak-coupling` | 8 | 3.5 ms, 8e-9 | 4.3 ms, 2e-9 | 2.6 ms, 6e-9 | 1.3 ms, 6e-9 |
| `weak-coupling` | 16 | 28.5 ms, 4e-9 | 66.5 ms, 8e-10 | 46.0 ms, 3e-9 | 14.4 ms, 4e-9 |

- CL-OQS and QuantumOptics.jl keep the state as a matrix and work with products of matrices. QuTiP and QuantumToolbox.jl make one
  matrix on states. For the particle, whose momentum is a full matrix, that one is large and has few zeros.
- For steady states CL-OQS, QuTiP and QuantumToolbox.jl factorise a sparse matrix. That of CL-OQS is real, and its factors also tell whether the steady state is
  the only one. In rationals CL-OQS eliminates a full matrix.
- For steady states by iteration, the same three use an incomplete factorisation. For the chain of 6 atoms that takes much memory, and CL-OQS undoes
  the losses with products of full matrices of the size of the state instead.
- `oscillator-by-actions` and `oscillator-by-kraus` are there for their results. The other libraries' times beside them are those of `oscillator`,
  which their usual solvers and that of CL-OQS do faster: it isn't stiff.
- Watched systems: QuantumOptics.jl spends the least time on a step by far. A step of CL-OQS is a completely positive map, so its states stay
  states at any step, as those of QuTiP's `rouchon` do.
- What changed in 0.9.0 and in 0.5.0 is below.

## Before and after 0.9.0

Version 0.9.0 factorises sparse matrices for steady states and spectra. Before, it eliminated full ones, or undid the losses at each step of an iteration. The times
of one version after the other for each problem, on SBCL and in one session, with the time to make the generator:

| Problem | Size | 0.8.0 | 0.9.0 | Times as fast |
| --- | ---: | ---: | ---: | ---: |
| `jaynes-cummings-steady` | 5 | 1.5 ms | 0.34 ms | 4.5 |
| `jaynes-cummings-steady` | 10 | 31.4 ms | 1.5 ms | 21 |
| `oscillator-steady` | 10 | 1.6 ms | 0.41 ms | 4.0 |
| `oscillator-steady` | 20 | 38.0 ms | 1.9 ms | 20 |
| `oscillator-steady` | 100 | left out | 0.14 s | |
| `jaynes-cummings-spectrum` | 3 | 1.4 ms | 0.64 ms | 2.2 |
| `jaynes-cummings-spectrum` | 8 | 92.0 ms | 6.2 ms | 15 |
| `jaynes-cummings-iterated` | 5 | 1.1 ms | 0.44 ms | 2.4 |
| `jaynes-cummings-iterated` | 10 | 6.5 ms | 1.8 ms | 3.6 |
| `jaynes-cummings-iterated` | 25 | 0.14 s | 10.7 ms | 13 |
| `jaynes-cummings-iterated` | 50 | 0.56 s | 47.2 ms | 12 |
| `oscillator-iterated` | 20 | 37.3 ms | 2.2 ms | 17 |
| `oscillator-iterated` | 100 | 13 s | 85.3 ms | 153 |
| `chain-iterated` | 3 | 4.2 ms | 0.39 ms | 11 |
| `chain-iterated` | 6 | 0.86 s | 0.23 s | 3.7 |

Each time is the least of three rounds. For the oscillator with 100 levels the full matrix of 0.8.0 would have 10⁸ complex numbers, so it was left out. The other
problems run the same code as before. Their least times are within 11 percent of those of 0.8.0 either way, but for `oscillator-trajectories`, where 20 levels took
12 percent longer. It allocates as much as before, and in two more runs of both versions each was the faster one once, so the place of the code in memory is the likely reason.

## Before and after 0.5.0

Version 0.5.0 changed how the solvers compute and nothing in what: the plain loops are still in [the tests](../tests/untuned.lisp), which hold
the tuned ones to the same bits. A profile of 0.4.0 had shown where the time went:

| Solver | Most of its time |
| --- | --- |
| Steady states, spectra | 55 to 65 percent in looking for the largest pivot, after each step of the elimination. The search now runs along with it, row by row, while the row is in the cache |
| Runge-Kutta steps, actions of exponentials | Products of a dense and a sparse matrix, and sums of states. Both now go through a few loops over rows whose types and bounds are settled before they start |
| Channels, pulses | Products of dense matrices, now in blocks that stay in the cache |
| Trajectories | Little matrices and the random numbers, where little is left to gain |

The times, one version after the other for each problem, and SBCL's over all problems:

| Problem | Size | SBCL | Clozure CL 1.14 | ECL 21.2.1 | CMUCL 21f |
| --- | ---: | ---: | ---: | ---: | ---: |
| `cavity` | 80 | 0.25 → 0.20 s | 1.42 → 0.94 s | 31.3 → 6.5 s | 1.76 → 1.46 s |
| `jaynes-cummings-steady` | 10 | 51 → 30 ms | 133 → 93 ms | 778 → 171 ms | 140 → 80 ms |
| `jaynes-cummings-spectrum` | 8 | 130 → 89 ms | 316 → 236 ms | 2.13 → 0.68 s | 390 → 250 ms |
| `particle` | 40 | 2.21 → 1.44 s | | | |
| `oscillator-by-actions` | 50 | 0.54 → 0.40 s | | | |
| All others of 20 levels or more | | 6 to 38 percent less | | | |

The smaller problems take from 30 percent less to 3 percent more. ABCL, CLISP and Clasp take too long for the benchmark.

**Threads.** [cl-oqs/parallel](../docs/parallel.md) on SBCL, on this machine with 4 virtual processors, the best of four runs:

| Loop | 1 thread | 2 threads | 4 threads |
| --- | ---: | ---: | ---: |
| 4096 trajectories of a driven oscillator with 20 levels | 0.39 s | 1.4 times as fast | 2.6 times |
| A spectrum at 16 frequencies, 16 levels | 0.18 s | 1.3 times | 1.9 times |
| The gradient of a pulse with 100 slices, 5 levels, with a jump | 0.35 s | 1.4 times | 1.8 times |
| The channel of a generator whose matrix is full, 16 levels | 0.25 s | 1.4 times | 1.9 times |
| The same with a matrix that is mostly zeros, 20 levels | 0.11 s | 1.1 times | 0.9 times |

A garbage collection stops all threads on SBCL, and only the products of a channel run on them, not the elimination between them.

## The search for a pulse

The best pulse isn't unique, so this compares how long a search takes, and whether each library agrees on what the other found.
[qutip-qtrl](https://github.com/qutip/qutip-qtrl) 0.2.0 is QuTiP's package for control. The problem: H = σ_z/2 + u(t) σ_x/2 is to act as the
Hadamard gate, up to a phase, after the time 5, without noise.

| Search | Goal for the infidelity | CL-OQS | qutip-qtrl |
| --- | --- | ---: | ---: |
| GRAPE, 10 slices, five random starts | 1e-10 | 4 to 12 ms, 7 to 10 steps | 6 to 13 ms, 6 to 8 steps |
| GRAPE, 50 slices, five random starts | 1e-10 | 8 to 12 ms, 8 to 12 steps | 30 to 34 ms, 7 steps |
| CRAB, 2 random harmonics | 1e-8 | 52 to 100 ms, 107 to 200 costs | 84 to 165 ms, 181 to 299 costs |

Every search reached its goal. Its GRAPE is `optimize_pulse_unitary` with `init_pulse_type='RND'` and `phase_option='PSU'`, and its CRAB is
`opt_pulse_crab_unitary` with `num_coeffs=2`. It measures 1 - |tr(W\*U)|/2 and CL-OQS 1 less the average fidelity, which is 4/3 of that
when it is small. A pulse for which it reports 7.684e-11 has 1.024e-10 in `pulse-cost` here, which is 4/3 of that to every digit
shown. The random starts and the harmonics aren't the same in the two libraries.

## About this page

Written by Claude (Anthropic), who also ran the comparison. The three libraries are the work of their own authors.
