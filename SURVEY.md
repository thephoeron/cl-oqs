# Novelty survey: CL-OQS

Date: 2026-12-27 · On-request survey for the pitch [PITCH.md](PITCH.md)
Author: Claude (written on request, not by the scheduled run) · Orchestrator: "the Phoeron" Colin J.E. Lupton

## Summary

This is a **metadata survey**: it searched names, descriptions, exported symbols with docstrings, the dists' system indexes and code-search hits, then read the closest candidates' source. Name and description matching can miss a feature buried inside a larger library.

**Verdict: novel in its core**, as far as a metadata survey can tell. No Common Lisp code was found that integrates a Lindblad master equation, runs quantum trajectories in continuous time, solves for the steady state of an open system, or shapes control pulses by GRAPE, CRAB or Krotov's method.

**The parts underneath have prior art.** Discrete noise as Kraus maps is in qvm and OPEN-BLACKFIRE. Runge–Kutta steppers are in at least six Common Lisp code bases. Hermitian eigensolvers, Nelder–Mead and BFGS exist too.

**Closest prior art:** qvm (Quicklisp, Apache 2.0). It holds density matrices, applies Kraus maps after gates or draws them at random on pure states, and makes such maps from T1, T2 and Tφ. It has no Hamiltonian, no rate equation and no time inside a gate.

## What was searched

- **Quickdocs** (`https://quickdocs.org/-/search?q=…`) and **Ultralisp**, one word at a time: quantum, lindblad, lindbladian, qutip, liouvillian, superoperator, kraus, decoherence, dissipative, trajectory, wavefunction, schrodinger, hamiltonian, qubit, pulse, krotov, crab, grape, rabi, optics, cavity, photon, fock, spin, physics, ode, integrator, integrators, runge-kutta, dormand, differential, stiff, bdf, expm, exponential, krylov, gmres, eigen, eigenvalue, sparse, csr, lapack, optimization, lbfgs, nelder-mead; also master-equation, which Ultralisp splits into two words.
  - "quantum" found rpcq, qvm and hyperlattices on Quickdocs, and qvm, cl-photonic, open-blackfire, protocol-phi and an unrelated graph library on Ultralisp.
  - "decoherence" found only hyperlattices, where it means a functional on events.
  - lindblad, lindbladian, qutip, liouvillian, superoperator, kraus, dissipative, trajectory, wavefunction, schrodinger, hamiltonian, krotov, crab, grape, optics, cavity, photon and fock found nothing on either. "rabi" matched a string-search library by Rabin and Karp.
  - "integrators", "ode", "expm", "nelder-mead" and "optimization" found the numerical libraries below.
- **Dist system indexes:** Quicklisp 2026-12-26 (6,463 lines) and Ultralisp 20261227100500 (7,593 lines), for quantum, qutip, lindblad, liouv, dissip, open-quantum, quantum-dyn, master-eq, oqs, krotov, ode, runge, integrat, sundial, krylov, eigen, physics and optic. No system for this idea.
- **GitHub code search, Common Lisp:** 38 phrases.

  | Phrase | Hits | What they were |
  | --- | ---: | --- |
  | lindblad | 125 | All fifteen shown are copies of CLX and its manual, where it is an author's name |
  | qutip, "collapse operator", "quantum trajectory", "monte carlo wavefunction", "jaynes-cummings", "bloch equation", "open quantum", "rabi oscillation", "time-dependent schr", "quantum jump", "annihilation operator", "bloch-redfield", "pulse shaping", "quantum dynamics" | 0 | |
  | "master equation" | 2 | ACL2 books on rectifiers |
  | "density matrix" | 50 | qvm and hyperlattices, as far as shown |
  | kraus | 285 | qvm and quilc, as far as shown |
  | superoperator | 20 | qvm; two unrelated |
  | liouvillian | 89 | Copies of Maxima and FriCAS, where the word is about solving differential equations in closed form |
  | "optimal control", krotov, "steady state" | 11, 1, 70 | Word lists, model-predictive control generated as C, transactions, a visual cortex model |
  | "schrodinger equation" | 4 | Text in an ontology, and experiment scripts |
  | decoherence | 57 | hyperlattices, quilc's chip data, and lisqp, read below |
  | "quantum harmonic oscillator" | 2 | AutoLISP calculator files |
  | "runge-kutta", dormand, "matrix exponential", "crank-nicolson", expokit | 183, 22, 11, 9, 15 | The numerical libraries below, among others |

  Only the first page of each result was looked at, up to fifteen files. "kossakowski", "quantum optics", "creation operator", "schroedinger", "fock state", "density operator" and "GRAPE" found word lists, CL-PHOTONIC, qvm or unrelated code.
- **GitHub repository search:** failed with HTTP 502 on all six queries, as on earlier runs. **This lowers confidence:** a repository named for this idea isn't ruled out.
- **Web:** two searches, one limited to github.com. They found libraries in Python, Julia, C++ and MATLAB, and none in Common Lisp.
- **Earlier pitches, surveys and library documents:** all searched for lindblad, "master equation", qutip, "optimal control" and GRAPE. Only the CL-MESHOPT pitch mentions them, as its runner-up. The CL-MESHOPT run had also read every earlier document in full against this idea.

## Closest candidates read

Archives were downloaded from their dist, checked against its MD5 sums (all matched), extracted into directories of their own, read in part, and never loaded or run. GitHub repositories were cloned and read in the same way.

| Library | Source | What it has | Overlap |
| --- | --- | --- | --- |
| qvm 1.18.0 (Apache 2.0; its web app AGPL 3) | Quicklisp 2026-12-26 | Simulators for pure states, mixed states, stabilizers, unitaries and paths. `channel-qvm` applies Kraus maps by rules; `basic-noise-qvm` makes them from T1, T2, Tφ and one average gate time. | Kraus maps and mixed states of qubits. Nothing continuous. |
| lisqp (MIT, 2015) | GitHub only | Registers, gates, and `decohere.lisp`, which gives each basis state random phases. Its README says it doesn't run yet. | A crude model of dephasing. |
| MAGICL 0.11.0 (BSD-style) | Quicklisp | Hermitian eigensolver, LU, QR and SVD in Lisp; `expm` and `eig` only through Fortran and LAPACK. | A possible building block. |
| integrators 0.0.1 (no licence stated) | Ultralisp | Euler, Heun, Runge–Kutta 4, fixed step, on Petalisp. | Steppers. |
| bld-ode (MIT) | GitHub only | Adaptive Dormand–Prince and a 2(3) pair over generic states. | The same stepper, for objects with generic arithmetic. |
| mjrcalc `use-ode.lisp` (BSD) | GitHub only | Fifteen explicit methods, adaptive ones among them. | Steppers. |
| cl-ana (GPL 3) | Quicklisp | Runge–Kutta 4, fixed step. | A stepper. |
| GSLL (GPL 3), f2cl's ODEPACK, femlisp | Quicklisp | GSL's solvers through CFFI; Fortran sources of ODEPACK; time steps for partial differential equations. | Steppers, foreign or of another shape. |
| cl-optim 0.5.1 (BSD) and entzauberte-matrices 0.3 | Ultralisp | BFGS, gradient descents, Nelder–Mead, on a LAPACK wrapper. | The optimiser for control, not in portable Lisp. |
| cl-grnm (MIT) | Quicklisp, release of 2018 | Nelder–Mead, plain and restrained to a grid, in pure Lisp. | Usable for CRAB. |

## The maintainer's own libraries

Read on their main branches, and CL-DMRG also on its milestone 1 branch.

- **OPEN-BLACKFIRE 0.7.0:** exact noise as weights and matrices, on qubits. No Hamiltonian or time. Pull request 12 (0.8.0) adds √2 and was not merged.
- **HYPERLATTICES 2.4.0:** the algebra under it. No dynamics.
- **PROTOCOL-PHI 2.0.0:** names for gates and measurements.
- **CL-PHOTONIC 0.8.0:** linear optics with Gaussian states and a model of photon sources that takes brightness, g²(0) and overlap as given numbers. Complex matrices and QR in pure Lisp.
- **CL-DMRG:** a plan and, unmerged, tensors, QR and a Jacobi singular value decomposition. TEBD is planned for closed chains, TDVP for v0.2, finite temperature for v0.3. "Open" and "dissipative" systems are not mentioned in its pitch or plan.
- **CL-FERMION:** a plan. It makes Hamiltonians and evolves nothing, apart from writing Trotter circuits as Quil.

## Other-language prior art

QuTiP (Python), QuantumOptics.jl and QuantumToolbox.jl (Julia) are the established libraries, by their papers. QuTiP 5's paper also lists Bloch–Redfield, Floquet, hierarchical and stochastic solvers, GRAPE and CRAB, and names Dynamiqs as a related solver on JAX. QuantumOptics.jl's group keeps a public benchmark suite across QuTiP, its own library and a MATLAB toolbox, last changed in November 2020; I found no licence in it. The pitch cites the papers with their arXiv versions.

## Feasibility checks

Six throwaway SBCL scripts, about 500 lines. Results are in the pitch. Those that bear on novelty:

- The solvers agree with exact solutions, so the method as described works in plain Common Lisp.
- The step from a floating-point channel to an exact one in rationals works with OPEN-BLACKFIRE as it stands. I found no other library, in any language, that describes this step, but I didn't search for it closely, so I make no claim that it is new.

## Demand

From judgement, unchecked: small. No request for such a library in Common Lisp was searched for.

## Naming check

The name is CL-OQS, read as CLOQS. No system or project has oqs, cloqs, lindenblatt or rho-dot in its name in Quicklisp (2026-12-26) or Ultralisp (20261227112000). GitHub code search over all languages found "cl-oqs" in six files, none of them about a library, and "cloqs" in no Common Lisp file. Repository search failed again with HTTP 502, so a repository called cl-oqs isn't ruled out. Other languages' package indexes weren't checked.

OQS is also the short name of Open Quantum Safe (`https://openquantumsafe.org/`), a project for quantum-resistant cryptography, checked at its own site. It has wrappers named liboqs-python, liboqs-go and so on, and Rust packages named `oqs` and `oqs-sys`. No Common Lisp wrapper turned up in this check.

## Sources not read, and failed searches

- **Not read:** the 1976 paper of Gorini, Kossakowski and Sudarshan, neither abstract nor text, since its publisher's site (`pubs.aip.org`) turns automated browsers away.
- **Failed:** GitHub repository search, HTTP 502.

## What this changes in the pitch

- The integrator table and the decision to write one small stepper come from this survey.
- The status line says that the core is novel and that the parts are not.
- Its first real user is taken to be OPEN-BLACKFIRE, with qvm second, since both consume Kraus matrices and neither can produce them from a Hamiltonian.
