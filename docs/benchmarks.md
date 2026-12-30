# Benchmarks

How long CL-OQS takes for twenty problems, and how far its results are from those of [QuTiP](https://github.com/qutip/qutip),
[QuantumOptics.jl](https://github.com/qojulia/QuantumOptics.jl) and
[QuantumToolbox.jl](https://github.com/qutip/QuantumToolbox.jl). A difference in results is explained before a release is tagged. Times
are reported and decide nothing.

The folder [benchmarks](https://github.com/thephoeron/cl-oqs/tree/main/benchmarks#readme) has the benchmark in Common Lisp, the
[exact terms of every problem](https://github.com/thephoeron/cl-oqs/tree/main/benchmarks#the-problems),
[how to run the other libraries](https://github.com/thephoeron/cl-oqs/tree/main/benchmarks#how-to-run-the-other-libraries), and the numbers as data. The
charts here and the tables under them are drawn from that data by
[charts.lisp](https://github.com/thephoeron/cl-oqs/blob/main/benchmarks/charts.lisp).

Times stand on a scale on which equal steps are equal factors. The size of a problem is the number of levels of an oscillator, of points of a line
or of atoms in a row, and stands beside its name.

## Results of 1.0.0

The largest difference between a number of CL-OQS and the same one of the other library, over all sizes, with relative
tolerances of 1e-10 on both sides:

<!-- charts.lisp: agreement -->

![Largest differences between the results of CL-OQS 1.0.0 and those of three libraries, by problem](assets/images/benchmarks/agreement.svg)

<details markdown="1"><summary>The numbers</summary>

| Problem | QuTiP | Quantum&#8203;Optics.jl | Quantum&#8203;Toolbox.jl |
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

</details>

<!-- end of agreement -->

For the two problems with trajectories the table has the difference in units of its standard error, over 10 or 5 numbers for each size
that aren't independent of each other. `none` means that there is nothing to compare: QuantumOptics.jl and QuantumToolbox.jl have no
channels in the form of `gate`, and QuantumOptics.jl gets a spectrum from a Fourier transform. That one was run as well, with a step of
π/1000 over a time of 80π, and differs by 0.00145 and 0.00215 at the two sizes. The step times ⟨a†a⟩, which is what its sum has too much from giving the
first value its whole weight, is 0.00145 and 0.00215 too.

The largest differences have a reason:

- **`oscillator-iterated`:** an iteration stops when the rate that is left is the tolerance times the size of the generator. For the oscillator with 100
  levels that size is large, and the 8e-9 comes from there: at a tolerance of 1e-12 the difference is 2e-12 or less.
- **`source`:** the other libraries' delays run on beyond the end of the pulse, and `photon-pulse-figures` stops there. The light that is left then,
  about e<sup>-18</sup>, makes the 4e-9.

### One run from a given record

For the first size of `homodyne-trajectories`, take K steps from 0 to 1 and let the detector show 0.3/K ± √(1/K) in
each, with + where the next x is 2³⁰ or more, for x ← 1103515245 x + 12345 modulo 2³¹ from x = 1. At the end `states-of-record` has ⟨n⟩ = 0.41983 for
K = 1000 and 0.65856 for K = 2000. QuTiP's `SMESolver.run_from_experiment` with `method='milstein'` and `measurement=True`, given the numbers
times K, has 0.41961 and 0.65874: the difference is a fifth of a step or less.

Its `method='rouchon'` has 0.42492 and 0.51995. That method doesn't give
back a run of its own in QuTiP 5.4.0: fed with what it measured in 1000 steps, it ends at ⟨n⟩ = 0.2525 and not at the 0.3054 that it had, while
`milstein`, `euler` and `platen` end where they did.

## Times of 1.0.0

Every time on this page was measured on 2026-12-30, on one machine and in one session, that of an older version too. The machine is a virtual one, an Intel Xeon at
2.3 GHz with nothing else running on it: CL-OQS on SBCL 2.6.11, QuTiP 5.4.0 on Python 3.13.18, QuantumOptics.jl 1.2.10 and QuantumToolbox.jl 0.52.0 on Julia
1.13.6, on one thread where nothing else is said.

The host's other guests make the same call take up to twice as long from one moment to the next. So all versions and libraries took turns, over and over, and each time is the
least of many means over calls that fill 0.2 seconds. What takes longer than that has fewer means, and its time is less certain.

The charts have the time at a relative tolerance of 1e-6. Each cell of the tables has that time and then the largest error that came out, against the
same library at 1e-11. No error stands beside a steady state that was found directly, which has no tolerance, or where it is 0. For trajectories it is the largest standard error of 100 runs, whose steps don't follow the tolerance.

### Following a state

A driven cavity, an atom in a cavity (`jaynes-cummings`), a particle on a line, a driven oscillator with a Kerr term, and a system that is weakly coupled to a bath:

<!-- charts.lisp: times-evolution -->

![Times to follow a state with CL-OQS 1.0.0 and three other libraries, by problem and size](assets/images/benchmarks/times-evolution.svg)

<details markdown="1"><summary>The numbers</summary>

| Problem | Size | CL-OQS 1.0.0 | QuTiP | Quantum&#8203;Optics.jl | Quantum&#8203;Toolbox.jl |
| --- | ---: | ---: | ---: | ---: | ---: |
| `cavity` | 20 | 4.7&nbsp;ms, 1e-8 | 12.1&nbsp;ms, 6e-8 | 2.1&nbsp;ms, 5e-9 | 2.3&nbsp;ms, 5e-9 |
| `cavity` | 40 | 28.9&nbsp;ms, 1e-8 | 71.6&nbsp;ms, 1e-7 | 13.4&nbsp;ms, 8e-9 | 14.2&nbsp;ms, 8e-9 |
| `cavity` | 80 | 0.20&nbsp;s, 3e-8 | 0.42&nbsp;s, 3e-7 | 93.7&nbsp;ms, 9e-9 | 0.10&nbsp;s, 9e-9 |
| `cavity-in-time` | 20 | 30.1&nbsp;ms, 8e-10 | 24.1&nbsp;ms, 9e-8 | 26.9&nbsp;ms, 6e-10 | 25.1&nbsp;ms, 6e-10 |
| `cavity-in-time` | 40 | 0.11&nbsp;s, 1e-9 | 0.12&nbsp;s, 2e-7 | 77.7&nbsp;ms, 7e-10 | 89.6&nbsp;ms, 7e-10 |
| `jaynes-cummings` | 10 | 6.0&nbsp;ms, 4e-7 | 8.8&nbsp;ms, 2e-7 | 2.1&nbsp;ms, 2e-7 | 1.9&nbsp;ms, 2e-7 |
| `jaynes-cummings` | 20 | 34.0&nbsp;ms, 6e-7 | 36.8&nbsp;ms, 8e-7 | 10.8&nbsp;ms, 4e-7 | 9.1&nbsp;ms, 4e-7 |
| `jaynes-cummings` | 40 | 0.27&nbsp;s, 5e-7 | 0.24&nbsp;s, 9e-7 | 93.4&nbsp;ms, 4e-7 | 74.6&nbsp;ms, 4e-7 |
| `particle` | 20 | 51.4&nbsp;ms, 4e-10 | 0.74&nbsp;s, 9e-9 | 10.2&nbsp;ms, 1e-9 | 0.12&nbsp;s, 1e-9 |
| `particle` | 40 | 1.43&nbsp;s, 2e-7 | 72&nbsp;s, 3e-6 | 0.22&nbsp;s, 2e-7 | 7.82&nbsp;s, 2e-7 |
| `oscillator` | 20 | 8.4&nbsp;ms, 1e-8 | 20.2&nbsp;ms, 3e-10 | 3.5&nbsp;ms, 1e-8 | 3.4&nbsp;ms, 1e-8 |
| `oscillator` | 50 | 0.13&nbsp;s, 8e-9 | 0.24&nbsp;s, 9e-10 | 43.4&nbsp;ms, 3e-9 | 42.4&nbsp;ms, 3e-9 |
| `oscillator-by-actions` | 8 | 9.2&nbsp;ms, 6e-9 | none | none | none |
| `oscillator-by-actions` | 20 | 39.5&nbsp;ms, 4e-8 | 20.2&nbsp;ms, 3e-10 | 3.5&nbsp;ms, 1e-8 | 3.4&nbsp;ms, 1e-8 |
| `oscillator-by-actions` | 50 | 0.45&nbsp;s, 7e-9 | 0.24&nbsp;s, 9e-10 | 43.4&nbsp;ms, 3e-9 | 42.4&nbsp;ms, 3e-9 |
| `oscillator-by-kraus` | 8 | 0.20&nbsp;s, 3e-7 | none | none | none |
| `weak-coupling` | 4 | 0.90&nbsp;ms, 5e-9 | 1.5&nbsp;ms, 2e-8 | 0.21&nbsp;ms, 3e-9 | 0.19&nbsp;ms, 3e-9 |
| `weak-coupling` | 8 | 3.5&nbsp;ms, 8e-9 | 4.5&nbsp;ms, 2e-9 | 2.6&nbsp;ms, 6e-9 | 1.4&nbsp;ms, 6e-9 |
| `weak-coupling` | 16 | 28.7&nbsp;ms, 4e-9 | 60.2&nbsp;ms, 8e-10 | 52.6&nbsp;ms, 3e-9 | 14.5&nbsp;ms, 4e-9 |

</details>

<!-- end of times-evolution -->

- CL-OQS and QuantumOptics.jl keep the state as a matrix and work with products of matrices. QuTiP and QuantumToolbox.jl make one
  matrix on states. For the particle, whose momentum is a full matrix, that one is large and has few zeros.
- `oscillator-by-actions` and `oscillator-by-kraus` are there for their results. The other libraries' times beside them are those of `oscillator`,
  which their usual solvers and that of CL-OQS do faster: it isn't stiff.

### Steady states

Found directly, and by iteration (`-iterated`):

<!-- charts.lisp: times-steady-states -->

![Times to find a steady state with CL-OQS 1.0.0 and three other libraries, by problem and size](assets/images/benchmarks/times-steady-states.svg)

<details markdown="1"><summary>The numbers</summary>

| Problem | Size | CL-OQS 1.0.0 | QuTiP | Quantum&#8203;Optics.jl | Quantum&#8203;Toolbox.jl |
| --- | ---: | ---: | ---: | ---: | ---: |
| `jaynes-cummings-steady` | 5 | 0.33&nbsp;ms | 0.72&nbsp;ms | 8.9&nbsp;ms | 0.22&nbsp;ms |
| `jaynes-cummings-steady` | 10 | 1.3&nbsp;ms | 1.1&nbsp;ms | 0.20&nbsp;s | 0.75&nbsp;ms |
| `oscillator-steady` | 10 | 0.40&nbsp;ms | 0.51&nbsp;ms | 9.7&nbsp;ms | 0.31&nbsp;ms |
| `oscillator-steady` | 20 | 2.1&nbsp;ms | 1.3&nbsp;ms | 0.19&nbsp;s | 1.1&nbsp;ms |
| `oscillator-steady` | 100 | 0.13&nbsp;s | 49.3&nbsp;ms | none | 32.7&nbsp;ms |
| `jaynes-cummings-iterated` | 5 | 0.43&nbsp;ms | 1.1&nbsp;ms, 6e-16 | 0.10&nbsp;ms, 1e-10 | 0.11&nbsp;ms, 3e-9 |
| `jaynes-cummings-iterated` | 10 | 1.6&nbsp;ms | 1.5&nbsp;ms, 3e-16 | 0.56&nbsp;ms, 6e-7 | 0.46&nbsp;ms, 1e-8 |
| `jaynes-cummings-iterated` | 25 | 11.5&nbsp;ms, 4e-9 | 3.9&nbsp;ms, 6e-7 | 8.0&nbsp;ms, 5e-6 | 2.4&nbsp;ms, 1e-9 |
| `jaynes-cummings-iterated` | 50 | 52.7&nbsp;ms, 2e-10 | 14.3&nbsp;ms, 5e-8 | 55.0&nbsp;ms, 1e-6 | 8.4&nbsp;ms, 2e-7 |
| `oscillator-iterated` | 20 | 2.3&nbsp;ms, 1e-7 | 1.9&nbsp;ms, 1e-9 | 2.1&nbsp;ms, 5e-6 | 1.0&nbsp;ms, 1e-7 |
| `oscillator-iterated` | 100 | 94.2&nbsp;ms, 1e-6 | 49.3&nbsp;ms, 7e-7 | 0.37&nbsp;s, 2e-6 | 15.5&nbsp;ms, 1e-6 |
| `chain-iterated` | 3 | 0.38&nbsp;ms, 1e-8 | 1.7&nbsp;ms, 3e-16 | 0.14&nbsp;ms, 4e-7 | 0.29&nbsp;ms, 1e-7 |
| `chain-iterated` | 6 | 0.25&nbsp;s, 2e-7 | 1.62&nbsp;s, 2e-8 | 25.5&nbsp;ms, 3e-6 | 0.40&nbsp;s, 1e-6 |

</details>

<!-- end of times-steady-states -->

- To find them directly CL-OQS, QuTiP and QuantumToolbox.jl factorise a sparse matrix. That of CL-OQS is real, and its factors also tell whether the steady state is
  the only one. In rationals CL-OQS eliminates a full matrix.
- By iteration, the same three use an incomplete factorisation. For the chain of 6 atoms that takes much memory, and CL-OQS undoes
  the losses with products of full matrices of the size of the state instead.

### Trajectories

A hundred runs with quantum jumps, and a hundred that a homodyne detector watches:

<!-- charts.lisp: times-trajectories -->

![Times of 100 runs with CL-OQS 1.0.0 and three other libraries, by problem and size](assets/images/benchmarks/times-trajectories.svg)

<details markdown="1"><summary>The numbers</summary>

| Problem | Size | CL-OQS 1.0.0 | QuTiP | Quantum&#8203;Optics.jl | Quantum&#8203;Toolbox.jl |
| --- | ---: | ---: | ---: | ---: | ---: |
| `oscillator-trajectories` | 20 | 0.30&nbsp;s, 2e-1 | 0.69&nbsp;s, 2e-1 | 0.22&nbsp;s, 2e-1 | 92.2&nbsp;ms, 2e-1 |
| `oscillator-trajectories` | 50 | 0.51&nbsp;s, 2e-1 | 0.82&nbsp;s, 2e-1 | 0.18&nbsp;s, 2e-1 | 0.14&nbsp;s, 2e-1 |
| `homodyne-trajectories` | 6 | 90.8&nbsp;ms, 2e-2 | 0.13&nbsp;s, 2e-2 | 18.8&nbsp;ms, 2e-2 | 0.12&nbsp;s, 2e-2 |
| `homodyne-trajectories` | 12 | 0.24&nbsp;s, 2e-2 | 0.17&nbsp;s, 2e-2 | 44.8&nbsp;ms, 2e-2 | 0.23&nbsp;s, 2e-2 |

</details>

<!-- end of times-trajectories -->

For watched systems QuantumOptics.jl spends the least time on a step by far. A step of CL-OQS is a completely positive map, so its states stay
states at any step, as those of QuTiP's `rouchon` do.

### Light, gates and pulses

Averages at two times (`jaynes-cummings-pairs`), a spectrum, the photons of a pulse (`source`), the channel of a gate, and a pulse in slices:

<!-- charts.lisp: times-light-and-gates -->

![Times for averages at two times, spectra, a photon source, a gate and a pulse, with CL-OQS 1.0.0 and three other libraries](assets/images/benchmarks/times-light-and-gates.svg)

<details markdown="1"><summary>The numbers</summary>

| Problem | Size | CL-OQS 1.0.0 | QuTiP | Quantum&#8203;Optics.jl | Quantum&#8203;Toolbox.jl |
| --- | ---: | ---: | ---: | ---: | ---: |
| `gate` | 2 | 1.1&nbsp;ms, 7e-9 | 1.9&nbsp;ms, 8e-7 | none | none |
| `jaynes-cummings-pairs` | 4 | 2.5&nbsp;ms, 2e-7 | 3.4&nbsp;ms, 2e-7 | 0.77&nbsp;ms, 1e-7 | 0.47&nbsp;ms, 1e-7 |
| `jaynes-cummings-pairs` | 10 | 11.0&nbsp;ms, 5e-7 | 9.9&nbsp;ms, 3e-7 | 3.2&nbsp;ms, 4e-7 | 2.6&nbsp;ms, 4e-7 |
| `jaynes-cummings-pairs` | 20 | 61.5&nbsp;ms, 1e-6 | 42.2&nbsp;ms, 1e-6 | 14.0&nbsp;ms, 7e-7 | 11.9&nbsp;ms, 7e-7 |
| `jaynes-cummings-spectrum` | 3 | 0.64&nbsp;ms | 1.7&nbsp;ms | none | 0.60&nbsp;ms |
| `jaynes-cummings-spectrum` | 8 | 6.3&nbsp;ms | 60.6&nbsp;ms | none | 57.7&nbsp;ms |
| `source` | 2 | 0.41&nbsp;s, 2e-9 | 1.34&nbsp;s, 1e-6 | 49.7&nbsp;ms, 2e-7 | 0.13&nbsp;s, 6e-8 |
| `slices` | 3 | 1.5&nbsp;ms, 2e-8 | 37.9&nbsp;ms, 1e-6 | 1.6&nbsp;ms, 3e-9 | 1.1&nbsp;ms, 3e-9 |
| `slices` | 5 | 9.5&nbsp;ms, 2e-9 | 40.2&nbsp;ms, 1e-6 | 2.3&nbsp;ms, 6e-10 | 1.8&nbsp;ms, 6e-10 |

</details>

<!-- end of times-light-and-gates -->

## 1.0.0 beside 0.9.0

Version 1.0.0 has the code of 0.9.0, and only the version number differs. So what this shows is how well times can be told apart on this machine:

<!-- charts.lisp: beside-0.9.0 -->

![How much longer version 1.0.0 takes than 0.9.0, by problem and size](assets/images/benchmarks/beside-0.9.0.svg)

<details markdown="1"><summary>The numbers</summary>

| Problem | Size | 0.9.0 | 1.0.0 | Change |
| --- | ---: | ---: | ---: | ---: |
| `cavity` | 20 | 4.7&nbsp;ms | 4.7&nbsp;ms | none |
| `cavity` | 40 | 27.6&nbsp;ms | 28.9&nbsp;ms | +5&nbsp;% |
| `cavity` | 80 | 0.20&nbsp;s | 0.20&nbsp;s | +1&nbsp;% |
| `cavity-in-time` | 20 | 30.2&nbsp;ms | 30.1&nbsp;ms | none |
| `cavity-in-time` | 40 | 0.11&nbsp;s | 0.11&nbsp;s | none |
| `jaynes-cummings` | 10 | 6.0&nbsp;ms | 6.0&nbsp;ms | +1&nbsp;% |
| `jaynes-cummings` | 20 | 34.3&nbsp;ms | 34.0&nbsp;ms | -1&nbsp;% |
| `jaynes-cummings` | 40 | 0.28&nbsp;s | 0.27&nbsp;s | -1&nbsp;% |
| `jaynes-cummings-steady` | 5 | 0.35&nbsp;ms | 0.33&nbsp;ms | -5&nbsp;% |
| `jaynes-cummings-steady` | 10 | 1.5&nbsp;ms | 1.3&nbsp;ms | -13&nbsp;% |
| `particle` | 20 | 51.4&nbsp;ms | 51.4&nbsp;ms | none |
| `particle` | 40 | 1.42&nbsp;s | 1.43&nbsp;s | +1&nbsp;% |
| `oscillator` | 20 | 8.4&nbsp;ms | 8.4&nbsp;ms | none |
| `oscillator` | 50 | 0.12&nbsp;s | 0.13&nbsp;s | +1&nbsp;% |
| `oscillator-steady` | 10 | 0.40&nbsp;ms | 0.40&nbsp;ms | none |
| `oscillator-steady` | 20 | 2.0&nbsp;ms | 2.1&nbsp;ms | +7&nbsp;% |
| `oscillator-steady` | 100 | 0.14&nbsp;s | 0.13&nbsp;s | -9&nbsp;% |
| `oscillator-trajectories` | 20 | 0.30&nbsp;s | 0.30&nbsp;s | +1&nbsp;% |
| `oscillator-trajectories` | 50 | 0.49&nbsp;s | 0.51&nbsp;s | +3&nbsp;% |
| `gate` | 2 | 0.94&nbsp;ms | 1.1&nbsp;ms | +18&nbsp;% |
| `jaynes-cummings-pairs` | 4 | 2.5&nbsp;ms | 2.5&nbsp;ms | none |
| `jaynes-cummings-pairs` | 10 | 11.1&nbsp;ms | 11.0&nbsp;ms | -1&nbsp;% |
| `jaynes-cummings-pairs` | 20 | 62.4&nbsp;ms | 61.5&nbsp;ms | -1&nbsp;% |
| `jaynes-cummings-spectrum` | 3 | 0.64&nbsp;ms | 0.64&nbsp;ms | +1&nbsp;% |
| `jaynes-cummings-spectrum` | 8 | 6.3&nbsp;ms | 6.3&nbsp;ms | none |
| `source` | 2 | 0.42&nbsp;s | 0.41&nbsp;s | -2&nbsp;% |
| `slices` | 3 | 1.2&nbsp;ms | 1.5&nbsp;ms | +18&nbsp;% |
| `slices` | 5 | 8.1&nbsp;ms | 9.5&nbsp;ms | +17&nbsp;% |
| `jaynes-cummings-iterated` | 5 | 0.42&nbsp;ms | 0.43&nbsp;ms | +2&nbsp;% |
| `jaynes-cummings-iterated` | 10 | 1.4&nbsp;ms | 1.6&nbsp;ms | +12&nbsp;% |
| `jaynes-cummings-iterated` | 25 | 10.2&nbsp;ms | 11.5&nbsp;ms | +12&nbsp;% |
| `jaynes-cummings-iterated` | 50 | 43.1&nbsp;ms | 52.7&nbsp;ms | +22&nbsp;% |
| `oscillator-iterated` | 20 | 2.1&nbsp;ms | 2.3&nbsp;ms | +13&nbsp;% |
| `oscillator-iterated` | 100 | 90.3&nbsp;ms | 94.2&nbsp;ms | +4&nbsp;% |
| `chain-iterated` | 3 | 0.41&nbsp;ms | 0.38&nbsp;ms | -7&nbsp;% |
| `chain-iterated` | 6 | 0.24&nbsp;s | 0.25&nbsp;s | +1&nbsp;% |
| `oscillator-by-actions` | 8 | 8.6&nbsp;ms | 9.2&nbsp;ms | +7&nbsp;% |
| `oscillator-by-actions` | 20 | 35.6&nbsp;ms | 39.5&nbsp;ms | +11&nbsp;% |
| `oscillator-by-actions` | 50 | 0.48&nbsp;s | 0.45&nbsp;s | -7&nbsp;% |
| `oscillator-by-kraus` | 8 | 0.21&nbsp;s | 0.20&nbsp;s | -6&nbsp;% |
| `homodyne-trajectories` | 6 | 96.2&nbsp;ms | 90.8&nbsp;ms | -6&nbsp;% |
| `homodyne-trajectories` | 12 | 0.25&nbsp;s | 0.24&nbsp;s | -4&nbsp;% |
| `weak-coupling` | 4 | 0.90&nbsp;ms | 0.90&nbsp;ms | none |
| `weak-coupling` | 8 | 3.6&nbsp;ms | 3.5&nbsp;ms | -5&nbsp;% |
| `weak-coupling` | 16 | 27.8&nbsp;ms | 28.7&nbsp;ms | +3&nbsp;% |

</details>

<!-- end of beside-0.9.0 -->

Half of the 45 times agree to 2 percent. Nine are more than 10 percent apart, and 1.0.0 is the slower one in eight of those, by up to 22 percent. These nine were measured
again, in eight more turns of the two versions and nothing else. The middle ones of those times are from 13 percent less to 10 percent more with 1.0.0, and for the one with 22
percent, the least time of 1.0.0 was then 12 percent less. So a difference of a tenth or two between two versions says little here.

## From 0.8.0 to 1.0.0

Version 0.9.0 factorises sparse matrices for steady states and spectra, and so does 1.0.0. Before, CL-OQS eliminated full ones, or undid the losses at each step of an
iteration. The times on SBCL, with the time to make the generator:

<!-- charts.lisp: since-0.8.0 -->

![Times of versions 0.8.0, 0.9.0 and 1.0.0, by problem and size](assets/images/benchmarks/since-0.8.0.svg)

<details markdown="1"><summary>The numbers</summary>

| Problem | Size | 0.8.0 | 0.9.0 | 1.0.0 | Times as fast |
| --- | ---: | ---: | ---: | ---: | ---: |
| `jaynes-cummings-steady` | 5 | 1.6&nbsp;ms | 0.35&nbsp;ms | 0.33&nbsp;ms | 4.9 |
| `jaynes-cummings-steady` | 10 | 34.9&nbsp;ms | 1.5&nbsp;ms | 1.3&nbsp;ms | 26 |
| `oscillator-steady` | 10 | 1.6&nbsp;ms | 0.40&nbsp;ms | 0.40&nbsp;ms | 4.0 |
| `oscillator-steady` | 20 | 38.8&nbsp;ms | 2.0&nbsp;ms | 2.1&nbsp;ms | 18 |
| `oscillator-steady` | 100 | left out | 0.14&nbsp;s | 0.13&nbsp;s |  |
| `jaynes-cummings-spectrum` | 3 | 1.5&nbsp;ms | 0.64&nbsp;ms | 0.64&nbsp;ms | 2.4 |
| `jaynes-cummings-spectrum` | 8 | 0.10&nbsp;s | 6.3&nbsp;ms | 6.3&nbsp;ms | 16 |
| `jaynes-cummings-iterated` | 5 | 1.1&nbsp;ms | 0.42&nbsp;ms | 0.43&nbsp;ms | 2.7 |
| `jaynes-cummings-iterated` | 10 | 7.2&nbsp;ms | 1.4&nbsp;ms | 1.6&nbsp;ms | 4.4 |
| `jaynes-cummings-iterated` | 25 | 0.15&nbsp;s | 10.2&nbsp;ms | 11.5&nbsp;ms | 13 |
| `jaynes-cummings-iterated` | 50 | 0.63&nbsp;s | 43.1&nbsp;ms | 52.7&nbsp;ms | 12 |
| `oscillator-iterated` | 20 | 39.3&nbsp;ms | 2.1&nbsp;ms | 2.3&nbsp;ms | 17 |
| `oscillator-iterated` | 100 | 15&nbsp;s | 90.3&nbsp;ms | 94.2&nbsp;ms | 156 |
| `chain-iterated` | 3 | 4.5&nbsp;ms | 0.41&nbsp;ms | 0.38&nbsp;ms | 12 |
| `chain-iterated` | 6 | 0.92&nbsp;s | 0.24&nbsp;s | 0.25&nbsp;s | 3.7 |

</details>

<!-- end of since-0.8.0 -->

For the oscillator with 100 levels the full matrix of 0.8.0 would have 10⁸ complex numbers, so it was left out. The other
problems run the same code as in 0.8.0. The least times of 1.0.0 for them are from 8 percent less to 14 percent more, which is as far apart as those of 1.0.0 and
0.9.0 are. This page used to say that 0.9.0 takes 8 to 12 percent longer than 0.8.0 for `oscillator-trajectories`. In these rounds 1.0.0 took 7 and 3 percent less than 0.8.0 there,
and 0.9.0 took 8 and 6 percent less, so the machine is the likely reason and not the library.

## From 0.4.0 to 1.0.0

Version 0.5.0 changed how the solvers compute and nothing in what: the plain loops are still in
[the tests](https://github.com/thephoeron/cl-oqs/blob/main/tests/untuned.lisp), which hold
the tuned ones to the same bits. A profile of 0.4.0 had shown where the time went:

| Solver | Most of its time |
| --- | --- |
| Steady states, spectra | 55 to 65 percent in looking for the largest pivot, after each step of the elimination. The search now runs along with it, row by row, while the row is in the cache |
| Runge-Kutta steps, actions of exponentials | Products of a dense and a sparse matrix, and sums of states. Both now go through a few loops over rows whose types and bounds are settled before they start |
| Channels, pulses | Products of dense matrices, now in blocks that stay in the cache |
| Trajectories | Little matrices and the random numbers, where little is left to gain |

The times on four Lisps, with version 1.0.0 beside those two. Its steady states and spectra are faster still, since they are [sparse](#from-080-to-100) now:

<!-- charts.lisp: since-0.4.0 -->

![Times of versions 0.4.0, 0.5.0 and 1.0.0, by problem and Lisp](assets/images/benchmarks/since-0.4.0.svg)

<details markdown="1"><summary>The numbers</summary>

| Problem | Lisp | 0.4.0 | 0.5.0 | 1.0.0 | Times as fast |
| --- | --- | ---: | ---: | ---: | ---: |
| `cavity` 80 | SBCL 2.6.11 | 0.26&nbsp;s | 0.20&nbsp;s | 0.20&nbsp;s | 1.3 |
| `cavity` 80 | Clozure CL 1.14 | 1.47&nbsp;s | 0.99&nbsp;s | 1.11&nbsp;s | 1.3 |
| `cavity` 80 | ECL 21.2.1 | 47&nbsp;s | 6.84&nbsp;s | 6.96&nbsp;s | 6.7 |
| `cavity` 80 | CMUCL 21f | 1.71&nbsp;s | 1.55&nbsp;s | 1.43&nbsp;s | 1.2 |
| `jaynes-cummings-steady` 10 | SBCL 2.6.11 | 56.7&nbsp;ms | 35.8&nbsp;ms | 1.3&nbsp;ms | 43 |
| `jaynes-cummings-steady` 10 | Clozure CL 1.14 | 0.14&nbsp;s | 0.10&nbsp;s | 7.6&nbsp;ms | 18 |
| `jaynes-cummings-steady` 10 | ECL 21.2.1 | 0.86&nbsp;s | 0.18&nbsp;s | 22.3&nbsp;ms | 39 |
| `jaynes-cummings-steady` 10 | CMUCL 21f | 0.16&nbsp;s | 93.3&nbsp;ms | 16.2&nbsp;ms | 9.9 |
| `jaynes-cummings-spectrum` 8 | SBCL 2.6.11 | 0.14&nbsp;s | 98.7&nbsp;ms | 6.3&nbsp;ms | 22 |
| `jaynes-cummings-spectrum` 8 | Clozure CL 1.14 | 0.32&nbsp;s | 0.25&nbsp;s | 24.2&nbsp;ms | 13 |
| `jaynes-cummings-spectrum` 8 | ECL 21.2.1 | 2.69&nbsp;s | 0.75&nbsp;s | 53.5&nbsp;ms | 50 |
| `jaynes-cummings-spectrum` 8 | CMUCL 21f | 0.44&nbsp;s | 0.29&nbsp;s | 46.0&nbsp;ms | 9.6 |
| `particle` 40 | SBCL 2.6.11 | 2.36&nbsp;s | 1.46&nbsp;s | 1.43&nbsp;s | 1.7 |
| `oscillator-by-actions` 50 | SBCL 2.6.11 | 0.58&nbsp;s | 0.44&nbsp;s | 0.45&nbsp;s | 1.3 |

</details>

<!-- end of since-0.4.0 -->

On SBCL version 0.5.0 took from 14 to 38 percent less than 0.4.0 for most problems of 20 levels or more. The runs with quantum jumps, which don't gain, took 1 and 3 percent more.
ABCL, CLISP and Clasp take too long for the benchmark.

## Threads

[cl-oqs/parallel](parallel.md) on SBCL, on this machine with 4 virtual processors, with version 1.0.0 and with 0.5.0, the first that had it:

<!-- charts.lisp: threads -->

![How many times as fast six loops are on two and four threads, with versions 0.5.0 and 1.0.0](assets/images/benchmarks/threads.svg)

<details markdown="1"><summary>The numbers</summary>

| Loop | Version | 1 thread | 2 threads | 4 threads |
| --- | --- | ---: | ---: | ---: |
| 4096 trajectories of a driven oscillator with 20 levels | 0.5.0 | 0.16&nbsp;s | 1.9 times as fast | 2.9 times as fast |
| 4096 trajectories of a driven oscillator with 20 levels | 1.0.0 | 0.15&nbsp;s | 1.8 times as fast | 3.1 times as fast |
| A spectrum at 16 frequencies, 16 levels | 0.5.0 | 0.20&nbsp;s | 1.4 times as fast | 1.8 times as fast |
| A spectrum at 16 frequencies, 16 levels | 1.0.0 | 11.5&nbsp;ms | 1.6 times as fast | 2.2 times as fast |
| The same with 50 levels | 1.0.0 | 0.13&nbsp;s | 1.6 times as fast | 2.4 times as fast |
| Ten steps of a search for a pulse with 100 slices, 5 levels, with a jump | 0.5.0 | 1.12&nbsp;s | 1.4 times as fast | 2.0 times as fast |
| Ten steps of a search for a pulse with 100 slices, 5 levels, with a jump | 1.0.0 | 1.12&nbsp;s | 1.5 times as fast | 2.1 times as fast |
| The channel of a generator whose matrix is full, 16 levels | 0.5.0 | 0.28&nbsp;s | 1.6 times as fast | 1.9 times as fast |
| The channel of a generator whose matrix is full, 16 levels | 1.0.0 | 0.28&nbsp;s | 1.6 times as fast | 2.1 times as fast |
| The same with a matrix that is mostly zeros, 20 levels | 0.5.0 | 0.38&nbsp;s | 1.3 times as fast | 1.6 times as fast |
| The same with a matrix that is mostly zeros, 20 levels | 1.0.0 | 0.38&nbsp;s | 1.3 times as fast | 1.5 times as fast |

</details>

<!-- end of threads -->

A garbage collection stops all threads on SBCL, and only the products of a channel run on them, not the elimination between them. The spectrum with 50 levels was left out
for 0.5.0, which eliminates a full matrix for it.

## The search for a pulse

The best pulse isn't unique, so this compares how long a search takes, and whether each library agrees on what the other found.
[qutip-qtrl](https://github.com/qutip/qutip-qtrl) 0.2.0 is QuTiP's package for control. The problem: H = σ_z/2 + u(t) σ_x/2 is to act as the
Hadamard gate, up to a phase, after the time 5, without noise.

| Search, and its goal for the infidelity | CL-OQS 0.3.0 | CL-OQS 1.0.0 | qutip-qtrl |
| --- | ---: | ---: | ---: |
| GRAPE, 10 slices, five random starts, 1e-10 | 2.0 to 2.7 ms | 2.1 to 2.5 ms | 5.3 to 6.3 ms |
| GRAPE, 50 slices, five random starts, 1e-10 | 9.4 to 11 ms | 10 to 11 ms | 24 to 29 ms |
| CRAB, 2 random harmonics, ten draws, 1e-8 | 53 to 110 ms | 61 to 120 ms | 62 to 110 ms |

Version 0.3.0 was the first with these searches, and 1.0.0 takes the same steps to the same pulses. GRAPE takes 7 to 11 steps here and 6 to 8 there. CRAB asks for the cost
121 to 235 times here and 157 to 299 times there.

Every search of CL-OQS reached its goal. In qutip-qtrl every GRAPE did, and 7 of the 10 CRAB searches: the other three stopped at infidelities of 0.003, 0.01 and 0.1, and
their times are left out. The GRAPE of qutip-qtrl is `optimize_pulse_unitary` with `init_pulse_type='RND'` and `phase_option='PSU'`, and its CRAB is
`opt_pulse_crab_unitary` with `num_coeffs=2`. It measures 1 - |tr(W\*U)|/2 and CL-OQS 1 less the average fidelity, which is 4/3 of that
when it is small. A pulse for which it reports 7.684e-11 has 1.024e-10 in `pulse-cost` here, which is 4/3 of that to every digit
shown. The random starts and the harmonics aren't the same in the two libraries.

## About this page

Written by Claude (Anthropic), who also ran the comparison. The three libraries are the work of their own authors.
