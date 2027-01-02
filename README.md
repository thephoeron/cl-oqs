# CL-OQS

**Read It as "CLOQS", and Pronounce It "Clocks"**

*or, Lindenblatt: The Leaf That Left One Spot Open to the World*

*or, rho-dot: The Left-Hand Side of the Master Equation*

*and Never, under Any Reading, a Binding to Open Quantum Safe's Cryptography Library*

A portable library of open quantum systems for Common Lisp: small quantum systems
that lose energy and coherence to their surroundings while they evolve. It puts a
clock inside the gate. Where a circuit simulator applies noise between ideal gates,
this library works out what the noise does while the pulse is still playing.

**Status: version 1.0.0,** with a [stable interface](#stable-surface). See the [changelog](CHANGELOG.md), and the [roadmap](ROADMAP.md) for how it got here.

## What it does

- **[Master equations](docs/evolution.md)** of the Lindblad form, with Hamiltonians and rates that can change
  in time, by adaptive Runge-Kutta steps or by [methods that keep every state positive](docs/evolution.md#larger-systems).
- **[Quantum trajectories](docs/trajectories.md)**, where pure states evolve and jump at random, and any one
  run can be made again from its seed.
- **[Measurements](docs/measurements.md)**: the state of a system while homodyne detectors or photon counters watch it, and the state that
  belongs to a given record.
- **[Steady states](docs/evolution.md#steady-states)**, exactly in rationals when the input is rational. In floats sparse matrices take a system of a hundred
  levels in a fraction of a second, and an iteration goes beyond that. It tells you when there is more than one.
- **[Light](docs/correlations.md)** that a system sends out: averages at two times, spectra, and the
  [figures of a photon source](docs/sources.md), for [cl-photonic](https://github.com/thephoeron/cl-photonic).
- **[Pulses](docs/control.md)** that make a system reach a state, a gate or a channel, by the gradient (GRAPE) or by a direct search (CRAB).
- **[Weak coupling](docs/weak-coupling.md)** to baths, from their spectra (Bloch–Redfield).
- **[Noise channels](docs/channels.md)** of a driven gate, also as exact rational weights and matrices, the form
  that [open-blackfire](https://github.com/thephoeron/open-blackfire) takes.
- **[Threads](docs/parallel.md)**, if you want them, for the long loops, with the same results to the last bit.

It is for systems of up to about a hundred levels. Long chains that are too large to keep whole belong in
[cl-dmrg](https://github.com/thephoeron/cl-dmrg).

## An example

An atom with two levels decays at the rate 1/100 while a pulse of light turns it over. How good is the gate?

```lisp
(defparameter *atom*
  (make-lindblad-generator
   (cons (lambda (time)              ; half of the Rabi frequency, a Gaussian around the time 10
           (/ (* pi (exp (* -1/2 (expt (/ (- time 10) 4) 2)))) (* 8 (sqrt (* 2 pi)))))
         (pauli-operator :x))
   (list (cons 1/100 (lowering-operator (qubit))))))

(defparameter *gate* (evolution-channel *atom* 0 20))
(format nil "~,4F" (average-fidelity *gate* (pauli-operator :x)))    ; => "0.9376"

;; the same noise in rationals, whose sum of W K* K is exactly 1
(defparameter *exact* (exact-channel *gate* :bits 20))
(length *exact*)                                                     ; => 6
```

The list `*exact*` goes into open-blackfire's `make-quantum-operation` as it is. The
[documentation](docs/index.md) has more examples, and a [reference](docs/reference.md) of every symbol.

## Installing

CL-OQS is in [Ultralisp](https://ultralisp.org/), which follows this repository, and not in Quicklisp's own dist yet. Add Ultralisp to
[Quicklisp](https://www.quicklisp.org/beta/), once:

```text
(ql-dist:install-dist "http://dist.ultralisp.org/" :prompt nil)
```

In a new session, load the library:

```text
(ql:quickload "cl-oqs")
```

Quicklisp then takes any other library that Ultralisp has from there too. If you would rather not, clone this repository into
`~/quicklisp/local-projects/` instead, and the same `ql:quickload` loads your copy:

```sh
git clone https://github.com/thephoeron/cl-oqs.git ~/quicklisp/local-projects/cl-oqs
```

The library needs [CL-ISAAC](https://github.com/thephoeron/cl-isaac) 2.0.0 or later, which Quicklisp loads with it, and nothing else.

The package `cl-oqs` exports everything. `(asdf:test-system "cl-oqs")` runs the tests, which need
[cl-falsify](https://github.com/thephoeron/cl-falsify), from Ultralisp or from the Quicklisp dist of 2026-12-26 or later. The optional system
`cl-oqs/parallel` needs [lparallel](https://lparallel.org/), which is in both dists too, and has tests of its own.

## Stable surface

From 1.0.0 on, [Semantic Versioning](https://semver.org/) holds for everything that `cl-oqs` exports, and for the three symbols of
[`cl-oqs/parallel`](docs/parallel.md): a change that breaks code which uses them as the [reference](docs/reference.md) says needs a new major version. The roadmap lists
[what is frozen and what stays free to change](ROADMAP.md#what-100-freezes). Symbols of the other packages are internal.

Two results are meant for other libraries, so their form is part of the promise:

| Symbol | What is stable |
| --- | --- |
| `make-lindblad-generator` *hamiltonian* *jumps* | The forms of a Hamiltonian and of the jumps, and that rationals stay rational |
| `exact-channel` *channel* | Its first value: a list of conses of a positive rational weight and a square array of rationals, whose sum of W K\*K is exactly 1, or less by what is `:lost` |

## Tested on

| Lisp | Version | Result |
| --- | --- | --- |
| [SBCL](http://www.sbcl.org/) | 2.6.11 | passes, and has to in CI |
| [CCL](https://ccl.clozure.com/) | 1.14 | passes |
| [ECL](https://ecl.common-lisp.dev/) | 21.2.1 | passes |
| [ABCL](https://abcl.org/) | 1.10.0 | passes |
| [Clasp](https://github.com/clasp-developers/clasp) | 3.0.1 | passes |
| [CLISP](https://clisp.sourceforge.io/) | 2.49.93+ | passes |
| [CMUCL](https://cmucl.org/) | 21f | passes |
| [LispWorks](https://www.lispworks.com/) | 8.1.2, 64-bit, on Windows | passes, with threads |

CI runs the first seven. LispWorks isn't in CI: Colin ran both suites there on 2026-12-30, by [one command](tests/README.md#on-lispworks). That was
version 0.9.0, and 1.0.0 has the same code and the same tests.

Every result is checked against a closed form, exact arithmetic or a second way to the same number, and against
[three other libraries](docs/benchmarks.md): QuTiP, QuantumOptics.jl and QuantumToolbox.jl. Each test has been shown able to
fail, by [breaking the library on purpose](tests/tools/deliberate-breaks.lisp). [How to run the tests](tests/README.md) has the one command
for LispWorks too.

## Documents

- [docs/](docs/index.md): the documentation.
- [tests/](tests/README.md): what is tested, how to run it, and the tools.
- [benchmarks/](benchmarks/README.md): the problems, and how to repeat the comparison. The results and times are [in the manual](docs/benchmarks.md).
- [CHANGELOG.md](CHANGELOG.md): what changed in each release.
- [ROADMAP.md](ROADMAP.md) and [BUILD-PLAN.md](BUILD-PLAN.md): every release up to 1.0.0, the six planned after it, and the work in them.
- [PITCH.md](PITCH.md) and [SURVEY.md](SURVEY.md): the first design, and the prior art.

## About this library

Written by Claude (Anthropic): the pitch, survey, roadmap and build plan, the code, the tests and the documentation.
"the Phoeron" Colin J.E. Lupton <thephoeron@me.com> chose the idea, named the library, made the decisions listed in
the roadmap, and orchestrates and maintains the project.

## License

MIT. See [LICENSE](LICENSE).
