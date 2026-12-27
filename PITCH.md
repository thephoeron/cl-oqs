# Pitch: CL-OQS

**Read It as "CLOQS", and Pronounce It "Clocks"**

*or, Lindenblatt: The Leaf That Left One Spot Open to the World*

*or, rho-dot: The Left-Hand Side of the Master Equation*

*and Never, under Any Reading, a Binding to Open Quantum Safe's Cryptography Library*

Open quantum systems in continuous time for Common Lisp: master equations, quantum trajectories, steady states, and the exact noise channel of a driven gate.

Date: 2026-12-27 · Status: **approved by Colin 2026-12-27 as CL-OQS (repository thephoeron/cl-oqs), with every pick below; pitch only, written on request; novelty survey done: novel in its core, as far as a metadata-only survey can tell. No Common Lisp code that integrates a Lindblad master equation, runs quantum trajectories in continuous time, solves for a steady state or shapes control pulses was found in the Quicklisp dist (2026-12-26), Ultralisp (20261227100500), GitHub code search or the web. What does exist is discrete: qvm (Quicklisp) and OPEN-BLACKFIRE (the maintainer's) apply noise between gates, as Kraus matrices, and neither has a Hamiltonian, a rate equation or a clock inside a gate. See "Prior art" and [SURVEY.md](SURVEY.md). Verdicts: its own library, with no dependency on the maintainer's other quantum libraries in either direction; its best single feature feeds OPEN-BLACKFIRE directly. The advice was to approve it if noise in OPEN-BLACKFIRE should come from a device's physics, and to set it aside if not, since the audience beyond that is small.**
Author: Claude (written on request, not by the scheduled run) · Orchestrator: "the Phoeron" Colin J.E. Lupton <thephoeron@protonmail.com>
Revised: 2026-12-27, after two original papers were read (Lindblad; Khaneja and others), and again after the library got its name

## Three things to know first

1. **It overlaps with none of the maintainer's other libraries, but it touches four.** OPEN-BLACKFIRE has noise without time. CL-DMRG has time without noise. This library has both, for systems small enough to keep whole. "Where the boundaries sit" goes through each one.
2. **Its output can be exact where OPEN-BLACKFIRE needs it to be.** A pulse with decay running during it gives a noise channel in floating point. A trial in this run rounded such channels to rationals and repaired them so that they conserve probability exactly. OPEN-BLACKFIRE accepted them as they were, with no change to its code.
3. **The Lisp part is not a wrapper around the idea.** With rational rates and couplings, the same equations can be solved in rationals. The trial's driven atom has the steady state 9/19 exactly, and HYPERLATTICES took an exact two-qubit steady state as one of its own states.

## The name

The maintainer chose it. CL-OQS keeps the prefix of the other libraries, and OQS stands for open quantum systems. Three things go with it:

- **The reading.** CLOQS, said "clocks", because this library puts a clock inside the gate. It is also CLOS with a Q in it.
- **The alternate titles.** They follow the old custom of giving one work several unrelated names, and using it here was the maintainer's idea. Lindblad is Swedish for linden leaf, and Lindenblatt is the German. In the Nibelungenlied a linden leaf stuck between Siegfried's shoulders while he bathed in the dragon's blood, and that one spot stayed open to harm. Rho-dot is ρ̇, the left side of the equation below.
- **A name it can be confused with.** OQS is also the short name of Open Quantum Safe, a project for quantum-resistant cryptography. Its C library is liboqs, with wrappers for other languages, and its Rust package is called `oqs`. Someone could take CL-OQS for the Lisp wrapper, and the last title is there to stop that.

## How this idea was chosen

The maintainer chose it: CL-MESHOPT was set aside on 2026-12-27, and that run's runner-up was asked for. So this run made no new candidates and applied no variety rule.

Against `method/criteria.md`, for the record:

- **Novelty:** high for the solvers and the control methods, partial for the parts underneath them (Runge–Kutta steppers, density matrices, Kraus maps).
- **Gap filled:** large for quantum optics and device modelling, where Python and Julia have standard libraries. Nothing for anyone else.
- **Usefulness:** low by head count. Few Common Lisp programmers do this work. The surest user is OPEN-BLACKFIRE, and then qvm's users, whose noisy machine takes the same kind of input.
- **Fit:** its own library. See "Fold-in verdict".

## Premises checked

| Premise | Whose | Verdict |
| --- | --- | --- |
| Nothing in Common Lisp does this | the earlier quick check | **Verified within a metadata survey**, for the solvers. The steppers and the Kraus maps exist separately. |
| qvm and CL-DMRG might already cover part of it | the earlier run | **Checked in their source and plan.** qvm turns T1 and Tφ into Kraus matrices for one average gate time and applies them after each gate. CL-DMRG's plan covers closed systems; its v0.3 item, finite temperature by purification, concerns states in equilibrium and not decay in time. |
| CL-DMRG's linear algebra is a Jacobi singular value decomposition in pure Lisp | the earlier run | **Verified**, on its milestone 1 branch (pull request 2, not merged when read). |
| "Like QuTiP" means its whole scope | possible reading | **Disputed as a goal.** QuTiP 5's paper runs to 82 pages, with Bloch–Redfield, hierarchical, Floquet and stochastic solvers and GPU back ends. This pitch takes the Lindblad core and leaves most of the rest out. |
| Double-float is enough, plus exact rationals where the input is rational | mine | **Supported by the trials** below; no arbitrary-precision floats are planned. |

## The gap

A gate on real hardware is a pulse a few tens of nanoseconds long, and the qubit decays while it plays. A single-photon source is an excited emitter whose dephasing decides how alike its photons are. Both are described by a master equation of Gorini, Kossakowski, Lindblad and Sudarshan:

    dρ/dt = −i[H(t), ρ] + Σₖ γₖ (Lₖ ρ Lₖ† − ½{Lₖ†Lₖ, ρ})

Lindblad proved that form for generators that don't change in time. Under a drive that does change, this library assumes that the form holds at each instant, with jumps that the drive leaves alone unless the caller says otherwise.

Python has QuTiP for it and Julia has QuantumOptics.jl and QuantumToolbox.jl. A Common Lisp programmer can write the matrices down and then has nothing to run them with. The noise in qvm and OPEN-BLACKFIRE starts one step later: somebody has to supply the channel. Today that is a textbook formula for idle decay, applied after an ideal gate, which leaves out how the drive and the decay act on each other.

## The idea

A portable library, in pure Common Lisp, for quantum systems whose full state fits in memory.

### 1. Systems

- Finite-dimensional factors: qubits, qutrits and higher levels, spins, and oscillators cut off at a stated level, with tensor products and partial traces.
- A **generator**: a Hamiltonian, constant or with coefficients that depend on time, and a list of jumps, each a rate and an operator. The rate stands apart from the operator, as OPEN-BLACKFIRE keeps weights apart from matrices, because √γ is rarely rational.
- Checks at construction: H is Hermitian and no rate is negative. A generator can also be given by a coefficient matrix over linearly independent traceless operators, and that matrix must have no negative eigenvalue. The operators have to be traceless: with the identity among them, the test would reject some valid generators.
- The split between Hamiltonian and jumps isn't unique, as Lindblad's paper points out. So two generators count as equal when they act alike on every state, whatever their parts. Fixing a traceless orthonormal basis and a traceless Hamiltonian makes the parts unique, which gives a standard form to compare.

### 2. Solvers

- **Master equation** by Dormand and Prince's adaptive 5(4) pair, or by the exponential of the generator when it is constant or piecewise constant.
- **Quantum trajectories** (Monte Carlo wave functions): pure states that evolve under the effective Hamiltonian and jump at random, so memory grows with the dimension and not with its square. Each run has a seed and a number, so any one of them can be repeated alone.
- **Steady states** by one linear solve with the trace condition. When the rank shows more than one steady state, it says so and picks none.
- **Exact mode.** When every entry and rate is rational, the generator, its action and its steady state are computed in complex rationals. Exponentials are irrational, so evolution in time stays in floating point.

### 3. Channels

- The channel of any evolution over any time, as a matrix on states, as a Choi matrix, and as Kraus matrices. The Kraus matrices come from an LDL\* factorisation with pivots, so no eigensolver is needed.
- **`exact-channel`**: the same channel in rationals, as a list of `(weight . matrix)`. Rounding breaks the condition Σ w K†K = 1 slightly. The library shrinks the weights by a known amount and factors what is missing exactly, which always gives a few more weights and matrices that bring the sum to 1. It reports how much weight the repair added, so the distance from the real channel is bounded and visible.
- That list is what OPEN-BLACKFIRE's `make-quantum-operation` takes now. Converted to floats, it is also the kind of Kraus list that qvm's `channel-qvm` takes.

### 4. Correlations and control (v0.2)

- Two-time correlations by the quantum regression theorem: g²(0), emission spectra, and the overlap of successive photons. Those are the numbers CL-PHOTONIC's `make-photon-source` asks for (`:mean-photons`, `:g2`, `:overlap`).
- Pulse shaping by GRAPE, with the exact derivative of each slice and a quasi-Newton step, for closed and open systems, and by CRAB with a direct search. The GRAPE paper promises a stationary point and not the best possible pulse, so the documentation will say so too.

### Out of scope

- **Many-body systems too large to keep whole.** Density operators and trajectories on matrix product states belong in CL-DMRG.
- **Baths with memory:** hierarchical equations of motion and other non-Markovian methods.
- **Continuous-variable quantum computing.** An oscillator here is a truncated ladder of levels, for cavities and transmons. Continuous-variable machines are left to a library of their own, as CL-PHOTONIC's roadmap has it.
- Gate-model circuits, GPUs, plotting, and foreign libraries in the core.

### Roadmap after v0.1

- **v0.2:** correlations and control, as above.
- **v0.3:** steppers in Kraus form that keep states positive at every step; exponentials by Krylov subspaces; Bloch–Redfield equations; diffusive trajectories for homodyne detection; iterative steady states for larger dimensions; optional threads as a separate system, as in CL-PHOTONIC.

## Where the boundaries sit

Read in this run: the main branches of all six repositories, and CL-DMRG's milestone 1 branch.

| Library | What it holds | What this one would hold | What crosses, and how |
| --- | --- | --- | --- |
| OPEN-BLACKFIRE (0.7.0 read) | Exact qubit registers; gates, measurement and noise as discrete steps, in rationals | Continuous time, pulses, decay during a gate | Exact channels, as plain lists that `make-quantum-operation` accepts today |
| CL-DMRG (plan, and milestone 1) | Long chains, approximated with a controlled truncation; closed systems | Small systems, kept whole; open and closed | Nothing in v0.1. Each can test the other on short closed chains |
| HYPERLATTICES (2.4.0) | Exact algebra of events and states | None of that | Exact steady states, as a list of weights and vectors |
| CL-PHOTONIC (0.8.0) | Linear optics after the source | The emitter inside the source | Three numbers: mean photons, g²(0), overlap |
| CL-FERMION (plan only) | Hamiltonians as sums of Pauli strings | Evolution under them, for a few qubits | A Pauli sum as input, once there is code |
| PROTOCOL-PHI (2.0.0) | Names of gates and measurements | No gate interface | Nothing directly |

Two points need more than a table row.

**CL-DMRG is where open many-body systems should go.** Its planned TEBD extends to density operators (Zwolak and Vidal, 2004; Verstraete, García-Ripoll and Cirac, 2004). A recent method runs trajectories on matrix product states with TDVP and reports chains of up to a thousand spins (arXiv:2501.17913). Both need its truncation, and neither needs anything from here but the list of jumps. So open chains are an item for CL-DMRG's roadmap after TDVP, and not for this library.

**Dense complex arithmetic now exists twice, and this would be the third time.** CL-PHOTONIC has complex products, adjoints and QR in `src/matrices.lisp`, and CL-DMRG's milestone 1 has products, QR and a singular value decomposition on separate vectors of real and imaginary parts. What this library needs most, a linear solve and an exponential, is in neither. Decision 3 below says what happens about it.

## The linear algebra and the integrator

**No eigensolver is needed for v0.1.** Exponentials need products and one linear solve, steady states need one linear solve, and Kraus matrices need LDL\*. Entropies and distances between states do need eigenvalues of Hermitian matrices, and a Jacobi method covers those sizes. The full spectrum of a generator, which is not Hermitian, would need a much larger solver, so it is left out.

**No existing integrator fits.** All of these were read in this run and none was run:

| Library | What it has | Why not |
| --- | --- | --- |
| bld-ode (GitHub, MIT) | Dormand–Prince with step control, over any state with generic arithmetic | In neither dist; needs two more libraries of its author's; fresh state at every stage |
| mjrcalc `use-ode.lisp` (GitHub, BSD) | Fifteen explicit methods, Dormand–Prince among them | One file of a personal collection, in neither dist |
| integrators (Ultralisp) | Euler, Heun and classical Runge–Kutta, fixed step, on Petalisp | No error control; no licence stated |
| cl-ana (Quicklisp, GPL 3) | Classical Runge–Kutta, fixed step | No error control; GPL |
| A DOP853 port in kdolum/cosmic-string-simulation (GitHub, GPL 3) | An 8th-order adaptive method | Inside an application; GPL |
| ODEPACK in f2cl (Quicklisp) | The Fortran sources and what is needed to translate them | Built for real vectors |
| GSLL (Quicklisp, GPL 3) | The GNU library's solvers | Foreign library; GPL |

MAGICL has a pure-Lisp Hermitian eigensolver, but its `expm` calls Expokit, a Fortran library. For control, cl-grnm (Quicklisp, MIT) has Nelder–Mead in pure Lisp, which suits CRAB. cl-optim (Ultralisp, BSD) has BFGS, on top of a LAPACK wrapper.

So the library would have its own stepper, of about 100 lines, on two unboxed vectors with no allocation per step. A general library of ODE solvers is a separate idea already in the project's pool ("Adaptive ODE solvers, like SciPy's solve_ivp"). If that one is ever built, this library should use it.

**One caution about Runge–Kutta methods.** They conserve the trace, but they can make a state slightly negative. Riesch and Jirauschek (2019) show that of the three methods they compare, only the matrix exponential gives a map that keeps states positive. So v0.1 uses the exponential wherever a channel is wanted, checks positivity on request, and leaves steppers in Kraus form (Cao and Lu, 2025) to v0.3.

## Feasibility trials

Throwaway scripts of about 500 lines in all, on SBCL 2.6.11, one thread. No other Lisp was tried.

| Trial | Result |
| --- | --- |
| Decay and dephasing of a two-level system, against the exact solution | Runge–Kutta within 4 × 10⁻¹¹ at a tolerance of 10⁻¹⁰; exponential within 2 × 10⁻¹⁶ |
| Dormand and Prince's tableau, order conditions for pure quadrature, in rationals | Hold exactly, to order 5 and order 4 |
| Steady state of a driven atom, Rabi frequency 3Γ | Excited population 0.4736842105263158, where Ω²/(Γ² + 2Ω²) is 9/19 |
| The same in rationals | 9/19 |
| Two coupled, driven qubits, steady state in rationals | L ρ = 0 exactly, and HYPERLATTICES returns the same matrix from its state |
| 4,000 trajectories of the driven atom | Within 0.010 of the master equation at eight times; the expected sampling error is about 0.006 |
| X pulse of 20 ns with T1 = 100 and T2 = 80, as an exact channel | 6 weighted matrices whose sum is exactly 1. OPEN-BLACKFIRE's register ends within 6 × 10⁻⁹ of the floating-point channel with 30 bits, and 6 × 10⁻¹² with 40 |
| A 40 ns exchange gate on two qubits, with decay on both | 15 matrices, sum exactly 1; within 7 × 10⁻⁹ with 30 bits |
| GHZ on 6 qubits in OPEN-BLACKFIRE with 10 such idle channels of 40 bits | 0.05 s for the mean |
| Overlap of photons from an emitter with dephasing | 0.66670, where γ/(γ + 2γ\*) is 0.66667 |
| GRAPE for an X gate on a three-level transmon, 10 ns, 20 slices | From an infidelity of 0.019 to about 10⁻¹² in 9 steps, closed system; gradient within 6 × 10⁻¹¹ of finite differences |

**What it costs**, with the trial's plain code:

| Task | Dimension | Unknowns | Time |
| --- | ---: | ---: | ---: |
| Steady state, dense solve | 24 | 576 | 0.4 s |
| | 32 | 1,024 | 1.7 s |
| | 48 | 2,304 | 15 s |
| Atom and cavity over 10 lifetimes | 20 | 400 | 0.1 s |
| | 40 | 1,600 | 0.7 s |
| | 80 | 6,400 | 5.2 s |

So a dense steady state is comfortable up to a dimension of about 50. Evolution should reach a few hundred, by extrapolation; that wasn't tried.

**Limits the trials showed.** OPEN-BLACKFIRE's operations act on qubits, so a transmon's third level has to be folded into them first. Its operations may add up to less than 1, so leakage could count as a failed run; that needs a decision when it is built. An exact channel is exactly a channel, and only close to the physical one: the rounding is where the 6 × 10⁻⁹ comes from.

## Who benefits

- OPEN-BLACKFIRE, with noise taken from a pulse and a pair of lifetimes instead of a guessed error rate.
- qvm's users, who can feed the same channels to its noisy machine.
- CL-PHOTONIC's users, who can work out a source's quality from an emitter's rates.
- Anyone teaching or doing quantum optics in Common Lisp, a small group.

## Portability approach

- ANSI Common Lisp, with double-floats kept in separate vectors of real and imaginary parts. That is the choice CL-DMRG's milestone 1 reached after measuring: Clasp, CLISP and ABCL have no specialised arrays of complex doubles.
- Random numbers from CL-ISAAC, one generator for each trajectory, as OPEN-BLACKFIRE does for each register.
- No custom definer macros: systems, generators and methods are CLOS classes with constructors, behind one package of generic functions.
- MIT licence, strict SemVer, tests in cl-falsify, CI on the seven Lisps of the maintainer's other libraries with SBCL required.
- No C sources. No UTF-8, base64 or JSON is involved.

## Assumptions (please correct any)

1. The physics of small systems should be done well before any breadth of solvers.
2. Sparse operators matter, sparse states don't: operators are kept sparse, density matrices dense.
3. Units are ħ = 1 and rates in the reciprocal of whatever time unit the caller uses.

## Implementation plan

The implementation plan is in [BUILD-PLAN.md](BUILD-PLAN.md), as milestones, the features in each and the tasks in each feature. Each milestone waits for the maintainer's approval.

**Benchmark.** The problems of QuantumOptics.jl's public benchmark suite (cavity, Jaynes–Cummings and particle, for master equations, trajectories and Schrödinger evolution) are defined in scripts that anyone can read and repeat. Ours would be written in Lisp from the same parameters, with those projects' published figures beside ours, links to the originals, and prose on how to measure them. I found no licence in that repository, so nothing would be copied from it. I haven't collected the published figures yet.

## Decisions

The approval on 2026-12-27 took my pick on each of these. Any of them can still change.

1. **Its own library.** The alternative was a small `exact-channel` module inside OPEN-BLACKFIRE, with one-qubit and two-qubit pulses only and none of the rest.
2. **Scope of v0.1.** Solvers, trajectories, steady states and channels, with correlations and control in v0.2. Control is the more eye-catching half, but channels are what the maintainer's other libraries can use at once.
3. **Shared matrix code.** It stays in a package of its own here, with CL-DMRG's storage, and depends on neither library. Once this and CL-DMRG are both past their first releases, the maintainer decides whether the three sets of code should become one library. Doing that now would mean restructuring two libraries that are already in progress.
4. **Exact mode in v0.1.** It is cheap, it gives the tests an answer with no rounding in it, and I know of no reason to add it later instead.
5. **Open chains.** CL-DMRG's roadmap gets a line for open many-body systems after TDVP, and nothing more for now.

## Alternatives considered

None were generated for this pitch, since the maintainer chose the idea. The day's 21 ideas, with their ranking and reasons, are in the CL-MESHOPT pitch of the same date, among the set-aside pitches of [random-lisp-libraries](https://github.com/thephoeron/random-lisp-libraries).

## Prior art

From the survey ([SURVEY.md](SURVEY.md)):

| Library | Where | Overlap |
| --- | --- | --- |
| qvm (Rigetti and contributors, Apache 2.0, 1.18.0) | Quicklisp | Pure and mixed states of qubits; Kraus maps drawn at random or applied as superoperators; noise from T1, T2 and Tφ for one average gate time. No Hamiltonian, rate equation, continuous time, steady state or control. |
| OPEN-BLACKFIRE (the maintainer's, MIT, 0.7.0) | Ultralisp | Exact gates, measurement and noise with weights apart from matrices, and samples of noisy runs. No continuous time. |
| lisqp (Huang Xuxing, MIT, 2015) | GitHub, in neither dist | Random phase kicks as a model of decoherence, in an emulator whose README says it doesn't run yet. |
| CL-DMRG (the maintainer's, plan) | GitHub | Real-time evolution of closed chains by TEBD, planned. |
| The integrators in the table above | various | Steppers only. |

## Fold-in verdict

**Its own library.** Among the seven tools `method` asks about (cl-falsify, cl-residue, cl-assay, cl-interleave, cl-failpoints, cl-feature-matrix, cl-api-ledger), none is close: all are for testing and development, and none has numerical code. cl-falsify is the closest only because the tests would use it.

**Among the maintainer's quantum libraries, OPEN-BLACKFIRE is the closest, and it still doesn't fit there.** Three reasons:

- Its register is exact by design. Nearly everything here is approximate, with exactness at the edge.
- It works on qubits. This library needs cavities and third levels.
- It would gain a second numerical core, for the sake of one function that it can already receive as a list.

Folding it into CL-DMRG fits worse. The two would share a page of loops over floats, and no algorithm. My confidence in "own library" is about 80%. Wanting only the channels would have changed my mind: then a small module inside OPEN-BLACKFIRE would have been the better answer.

## Uncertainties

- The survey is a metadata survey, and GitHub's repository search failed on every query. A small repository for this idea isn't ruled out.
- What QuantumOptics.jl and QuantumToolbox.jl cover comes from their abstracts, and QuTiP's scope from its paper.
- One original paper of the two behind the master equation, by Gorini, Kossakowski and Sudarshan, is still unread, since its publisher's site turns automated browsers away. So the theorem behind the coefficient-matrix input is known only as a later paper states it. Most published versions weren't compared with their preprints.
- The trials ran on SBCL only. Speed on the other Lisps is unknown.
- Evolution in dimensions of several hundred is an extrapolation.
- That few people would use this outside the maintainer's own libraries is my judgement, not a measurement.

## Sources checked

Lindblad's paper and the GRAPE paper were read whole. For the others the relevant passages were read, and the last column says where even that wasn't done. "Not determined" means that the published text wasn't available to compare.

| Claim | Source | arXiv version, and the published paper |
| --- | --- | --- |
| The master equation's general form | G. Lindblad, Commun. Math. Phys. 48, 119 (1976); V. Gorini, A. Kossakowski and E. C. G. Sudarshan, J. Math. Phys. 17, 821 (1976) | **Lindblad: read in the journal's own scan** (Project Euclid). His Theorem 2 and equation 4.3 give the form above, with √γ inside the operators. It is proved for bounded generators constant in time; every system here is finite-dimensional, so the bound always holds. **Gorini, Kossakowski and Sudarshan: not read**, not even the abstract, since the publisher's site turns automated browsers away. Lindblad's closing note says they reach a similar result in finite dimensions by other methods, and D. Chruściński and S. Pascazio's history describes it, arXiv:1710.05993v2 (OSID 24, 1740001, 2017); match with print not determined. The coefficient-matrix input rests on that history, which gives the theorem (their 2.2) for N levels, traceless orthonormal operators and a positive matrix, and says that the Hamiltonian is then unique if traceless. That the test goes wrong with the identity among the operators is my own short calculation, not run as a trial. |
| Monte Carlo wave functions, and that their mean solves the master equation | Y. Castin, J. Dalibard and K. Mølmer, arXiv:0805.4002v1, a 2008 posting of a paper in AIP Conf. Proc. 275 | One version; match with print not determined. The letter it builds on is J. Dalibard, Y. Castin and K. Mølmer, Phys. Rev. Lett. 68, 580 (1992), not read. |
| Jumping when the norm falls to a drawn number | M. Abdelhafez, D. I. Schuster and J. Koch, arXiv:1901.05541v1, Phys. Rev. A 99, 052327 (2019) | One version, posted before publication, so changes in review wouldn't show. |
| Runge–Kutta methods can lose positivity | M. Riesch and C. Jirauschek, arXiv:1808.00416v2, J. Comput. Phys. 390, 290 (2019) | Abstract read. v2 is from April 2019, the year it was published; match not determined. |
| Steppers in Kraus form, of any order | Y. Cao and J. Lu, arXiv:2103.01194v3, J. Sci. Comput. 102, 27 (2025) | v3 is from August 2025, after publication; match not determined. |
| GRAPE | N. Khaneja and others, J. Magn. Reson. 172, 296 (2005) | **Read in the authors' preprint** from their own site, which carries no date or version; match with print not determined. It covers closed systems and systems with relaxation, takes the gradient to first order in the slice length, suggests conjugate gradients, and promises only a stationary point. The exact slice derivative used here also appears in it, before that approximation. The quasi-Newton step is from P. de Fouquieres and others, arXiv:1102.4096v2, J. Magn. Reson. 212, 412 (2011); match not determined. |
| CRAB, and direct search for it | P. Doria, T. Calarco and S. Montangero, arXiv:1003.3750v2, Phys. Rev. Lett. 106, 190501 (2011); T. Caneva, T. Calarco and S. Montangero, arXiv:1103.0855v2, Phys. Rev. A 84, 022326 (2011) | The first is marked "published version" on arXiv. For the second, not determined. |
| Density operators and trajectories on matrix product states | M. Zwolak and G. Vidal, arXiv:cond-mat/0406440v2, Phys. Rev. Lett. 93, 207205 (2004); F. Verstraete, J. J. García-Ripoll and J. I. Cirac, arXiv:cond-mat/0406426v2, Phys. Rev. Lett. 93, 207204 (2004); A. Sander and others, arXiv:2501.17913v2 | The first two known by title and record only. The third by its abstract; no journal is named on arXiv. |
| QuTiP's scope, its default integrator (Adams) and steady-state method | N. Lambert and others, arXiv:2412.04705v2, Phys. Rep. 1153, 1 (2026) | v2 is from October 2025 and says it updates tables; match not determined. |
| The Julia libraries | S. Krämer and others, arXiv:1707.01060v2, Comput. Phys. Commun. (2018), doi:10.1016/j.cpc.2018.02.004; A. Mercurio and others, arXiv:2504.21440v2, Quantum 9, 1866 (2025) | By abstract and record. |
| Dormand and Prince's 5(4) pair | J. R. Dormand and P. J. Prince, J. Comput. Appl. Math. 6, 19 (1980) | Not read, and the reference and the coefficients are from memory. The coefficients passed the exact checks in the trials. |

Derived for this pitch and checked only by the trials: the repair that makes a rounded channel exact, and the closed form for photon overlap. The repair rests on a short argument. If S = Σ w K†K has S ≤ 1 with rational entries, then 1 − S has an LDL\* factorisation in rationals with no negative pivot, 1 − S = Σ d ℓℓ†, and the matrices |0⟩ℓ† with weights d add exactly 1 − S.

## Sources consulted

- The maintainer's repositories, main branches on 2026-12-27: open-blackfire, hyperlattices, protocol-phi, cl-photonic, cl-dmrg (with its branch m1-tensors-and-decompositions), cl-fermion.
- Quicklisp 2026-12-26 archives of qvm, magicl, gsll, f2cl, femlisp, cl-ana, antik and cl-grnm; Ultralisp archives of integrators, cl-optim, entzauberte-matrices and lisp-matrix.
- GitHub: bld/bld-ode, richmit/mjrcalc, kdolum/cosmic-string-simulation, AugustusHuang/lisqp, qojulia/QuantumOptics.jl-benchmarks.
- The papers above. Searches are listed in the survey.
