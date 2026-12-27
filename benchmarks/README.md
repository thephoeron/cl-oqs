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
  what the propagator makes of each matrix with a single 1.
- **QuantumOptics.jl.** `timeevolution.master` with `reltol` and `abstol`, and `fout` to take the means;
  `timeevolution.master_dynamic` for the cavity in time; `steadystate.eigenvector` with *dense* operators, scaled to the trace
  1, since with sparse ones it stops with an error of Arpack at these sizes; and `timeevolution.mcwf` once for each run with
  the seeds 1, 2 and so on, normalising the state in `fout`. Its first factor counts fastest.
- **QuantumToolbox.jl.** `mesolve`, with a tuple of operators and functions for the cavity in time, `steadystate` with its
  default solver, and `mcsolve` with `EnsembleSerial()` and `keep_runs_results`.

@TABLES@

## About this page

Written by Claude (Anthropic), who also ran the comparison. The three libraries are the work of their own authors.
