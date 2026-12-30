# CL-OQS documentation

**Read It as "CLOQS", and Pronounce It "Clocks"**

*or, Lindenblatt: The Leaf That Left One Spot Open to the World*

*or, rho-dot: The Left-Hand Side of the Master Equation*

*and Never, under Any Reading, a Binding to Open Quantum Safe's Cryptography Library*

CL-OQS follows small quantum systems that lose energy and coherence to their
surroundings. A **generator** says how a state changes in time. The solvers turn it into
states, means, single runs, steady states, or a **channel**, which is what a whole
evolution does to any state.

| Page | What it covers |
| --- | --- |
| [States and operators](states-and-operators.md) | Spaces, their operators, products of spaces, distances between states |
| [Generators](generators.md) | Hamiltonians and jumps, coefficients that change in time, exact arithmetic, generators of your own |
| [Weak coupling](weak-coupling.md) | Generators from the spectrum of a bath that touches a system weakly |
| [Evolution and steady states](evolution.md) | The solvers, which one to take, and what each guarantees |
| [Trajectories](trajectories.md) | Single runs with quantum jumps, and means over many |
| [Measurements](measurements.md) | Runs that detectors watch, what these show, and the states that belong to a record |
| [Averages at two times, and spectra](correlations.md) | How light at one moment goes with that at another, and the spectrum of what a system sends out |
| [Photon sources](sources.md) | The mean number, g2 and overlap of the photons of a pulse, and sources for cl-photonic |
| [Channels](channels.md) | The noise of a whole gate, fidelities, and exact rational channels for open-blackfire |
| [Control](control.md) | Pulses that reach a state, a gate or a channel, by the gradient or by a few functions |
| [Threads](parallel.md) | The optional system `cl-oqs/parallel` |
| [Conditions](conditions.md) | What is signalled, and when |
| [Reference](reference.md) | Every exported symbol, made from the docstrings |
| [The matrix package](matrices.md) | Internal: the contract of the linear algebra |
| [Benchmarks](benchmarks.md) | Results and times beside those of three other libraries, before and after the larger changes, and on several threads, with charts |

Every example on these pages is run by [examples.lisp](https://github.com/thephoeron/cl-oqs/blob/main/tests/tools/examples.lisp), which compares what
it returns with what the page says.

## Loading

CL-OQS is in [Ultralisp](https://ultralisp.org/). Add that to [Quicklisp](https://www.quicklisp.org/beta/), once:

```text
(ql-dist:install-dist "http://dist.ultralisp.org/"
                      :prompt nil)
```

In a new session, load the library:

```text
(ql:quickload "cl-oqs")
```

Quicklisp then takes any other library that Ultralisp has from there too. If you would rather not, clone the
[repository](https://github.com/thephoeron/cl-oqs) into `~/quicklisp/local-projects/` instead, and the same `ql:quickload` loads
your copy.

The package `cl-oqs` exports everything. [Threads](parallel.md) are a system of their own, and the README lists
[the Lisps](https://github.com/thephoeron/cl-oqs#tested-on) that the library is tested on.

## Conventions

- **Units.** ħ is 1. Rates and Hamiltonians are in the inverse of your unit of time.
- **Matrices** are ordinary two-dimensional arrays, and vectors ordinary vectors. What a function returns
  is fresh, so you may change it.
- **Rationals stay rational** as far as the mathematics allows: an operator with rational entries is kept in
  exact arithmetic until a solver that needs floats takes it. Floats are double-floats.
- **Levels** are numbered from 0. On a ladder of levels, a qubit included, 0 is the lowest one, so
  `(basis-vector (qubit) 0)` is the ground state. The Pauli matrix Z is 1 there and -1 above.
- **Products of spaces** count the last factor fastest, as the qubits of an open-blackfire register do.
- **A state** is a density matrix, or a vector V, which stands for V V\*.
- **A matrix on states** acts on the entries of a state in row-major order.

---

Copyright &copy; 2026 the cl-oqs authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer.
Released under the MIT License. See [`LICENSE`](https://github.com/thephoeron/cl-oqs/blob/main/LICENSE).

Back to [//thephoeron.github.io](https://thephoeron.github.io)
