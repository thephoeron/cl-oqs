# CL-OQS roadmap

This page plans every release of CL-OQS, from the first to a stable 1.0.0: what
each adds, what it waits for, how it is checked, what could go wrong, and what
must be true before it counts as done. [PITCH.md](PITCH.md) is the approved
pitch, and stays as it was approved. [BUILD-PLAN.md](BUILD-PLAN.md) breaks the
same releases into milestones, features and tasks.

**Status: a plan. No code exists yet.** Nothing here is a promise of a date.
Each milestone still starts with a draft pull request and a short plan of its
own, and no code is written before Colin approves that plan.

- [The releases](#the-releases)
- [What this page corrects](#what-this-page-corrects)
- [Decisions](#decisions)
- [How results are checked](#how-results-are-checked)
- [Release by release](#release-by-release)
- [Linear algebra, now and later](#linear-algebra-now-and-later)
- [What 1.0.0 freezes](#what-100-freezes)
- [Outside the plan](#outside-the-plan)
- [Premises and assumptions](#premises-and-assumptions)
- [Not verified](#not-verified)
- [Sources](#sources)

## The releases

| Release | What it adds | Milestones | Waits for |
| --- | --- | --- | --- |
| **0.1.0** | Master equations, trajectories, steady states, exact noise channels | M1 to M6 | nothing |
| **0.2.0** | Two-time correlations, spectra, and the figures of a photon source | M7, M8 | 0.1.0 |
| **0.3.0** | Pulse shaping by GRAPE and CRAB | M9, M10 | 0.1.0 |
| **0.4.0** | Larger systems: exponentials without the matrix, positive steppers, iterative steady states | M11, M12 | 0.1.0 |
| **0.5.0** | Threads, as an optional system | M13 | 0.2.0, 0.3.0, 0.4.0 |
| **0.6.0** | Continuously measured systems and their records | M14, M15 | 0.2.0 |
| **0.7.0** | Baths in weak coupling, by Bloch–Redfield equations | M16 | 0.1.0 |
| **0.8.0** | One consistent interface, and no new feature | M17 | all of the above |
| **1.0.0** | The full code review, and a frozen interface | M18 | 0.8.0 |

What waits for what is a partial order. This is its Hasse diagram, with later
releases higher up:

```mermaid
graph BT
  r1["0.1.0 core"] --> r2["0.2.0 correlations"]
  r1 --> r3["0.3.0 control"]
  r1 --> r4["0.4.0 larger systems"]
  r1 --> r7["0.7.0 weak coupling"]
  r2 --> r5["0.5.0 threads"]
  r3 --> r5
  r4 --> r5
  r2 --> r6["0.6.0 measured systems"]
  r5 --> r8["0.8.0 interface"]
  r6 --> r8
  r7 --> r8
  r8 --> r10["1.0.0 review and freeze"]
```

Two releases can change places, with their numbers, when no upward path leads from
one to the other, as with 0.3.0 and 0.6.0. The numbers give the order proposed in
D5.

## What this page corrects

Four things in the pitch or the first build plan turned out wrong, incomplete
or out of date when they were checked for this page. The fifth is a decision that
Colin made after the pitch was approved.

1. **Smooth pulses had no safe route to a channel in v0.1.** The pitch uses the
   matrix exponential wherever a channel is wanted, but only for generators that
   are constant in time or in pieces. A Gaussian pulse is neither. The Runge–Kutta
   route can return a map that is not completely positive, which has no Kraus
   form for `exact-channel` to round, and steppers that stay positive were left
   to v0.3. Commutator-free exponentials close the gap at small cost, so M3 now
   has them (D3). [The trial](#a-trial-of-smooth-pulses) is below.
2. **A photon source needs more than g²(0).** cl-photonic's
   `make-photon-source` describes *pulses*. Its g² is that of a whole pulse, a
   double integral over both detection times, and its overlap is corrected for
   extra photons. The value of g²(τ) at τ = 0 in the steady state is another
   number. M8 computes the pulse figures.
3. **The benchmark's published figures exist, but they are old.** They are not
   on the suite's main branch. Its branch `results-v0.4` holds them as JSON, from
   June 2017, with the machine they were measured on. The suite's own site calls
   its benchmarks outdated, so M6 adds the more recent figures of
   QuantumToolbox.jl's paper of 2025, which come as plots.
4. **Krylov subspaces may be the wrong choice for larger systems.** The pitch names
   them for v0.3. Alvermann, Fehske and Littlewood (2012) report that Chebyshev
   expansions were more efficient and more reliable than Krylov ones for the
   non-Hermitian matrices of dissipative systems. M11 now starts with a trial of
   both.
5. **No cl-grnm, and no matrix library shared with cl-dmrg and cl-photonic.** The
   pitch wanted Nelder–Mead from cl-grnm for CRAB, and left open whether the three
   libraries' matrix code would become one. On 2026-12-27 Colin ruled out both. The
   linear algebra is written here, and moves to EigenLisp's standard libraries once
   they provide it: see [Linear algebra, now and later](#linear-algebra-now-and-later).

The pitch also planned two releases after v0.1, and put six unrelated items into
the second. They are spread over 0.4.0 to 0.7.0 here, by what each needs. All six
are still in the plan.

### A trial of smooth pulses

A qubit is driven for 20 ns by a Gaussian π pulse with a derivative part out of
phase, 0.3 rad/ns off resonance, and decays while the pulse plays. Each method
took 4 to 128 equal steps. The error is the largest entry of the difference from
2,000 steps of the three-exponential method. A negative eigenvalue of the Choi
matrix means that the map is not completely positive.

| Method | Order seen | Error, 16 steps | Error, 64 steps | Least Choi eigenvalue, decay almost off, 4 and 8 steps |
| --- | ---: | ---: | ---: | ---: |
| One exponential, at the midpoint | 2.0 | 3 × 10⁻³ | 2 × 10⁻⁴ | 2.5 × 10⁻⁵, 2.6 × 10⁻⁵ |
| Two exponentials | 4.0 | 4 × 10⁻⁶ | 2 × 10⁻⁸ | 2.6 × 10⁻⁵, 2.6 × 10⁻⁵ |
| Three exponentials | 4.0 | 5 × 10⁻⁷ | 2 × 10⁻⁹ | 2.6 × 10⁻⁵, 2.6 × 10⁻⁵ |
| Dormand–Prince, fixed steps | 5.0 | 4 × 10⁻⁵ | 3 × 10⁻⁸ | **−7 × 10⁻²**, **−3 × 10⁻⁴** |

The errors are for T1 = 100 ns and T2 = 80 ns. In the last column the rates are a
thousand times lower, where a true channel lies close to the edge. It was a
throwaway script on SBCL 2.6.11 and is not in this repository. No other Lisp was
tried.

*Why the exponentials stay positive.* Each factor is the exponential of a sum
Σ aᵢ L(tᵢ) of the generator at a few times in the step. Such a sum has a
Hamiltonian, which is Hermitian whatever the signs of the aᵢ, and jumps with the
rates Σ aᵢ γ(tᵢ). When the rates don't change in time, these are γ Σ aᵢ, and
Σ aᵢ is 1/2 for each of the two factors, and 11/40, 9/20 and 11/40 for the
three. So every factor is the channel of a valid generator, and their product is
a channel. ∎

*When the rates do change,* a negative aᵢ can make a combined rate negative. That
can't happen while the rates at the times used in one step stay within a factor of
each other: 7 + 4√3, about 13.9, for two exponentials, and 92/11, about 8.4, for
three. The library checks the combined rates at each step, and takes the midpoint
exponential, which has no negative weight, for a step that fails.

*What that costs.* Near a time at which a rate vanishes, smaller steps don't help,
since the ratio of the rates depends on where the step lies and not on its length.
So a few steps can fail however short they are. Each has an error of the order of
its length cubed, and the whole evolution is then of order 3 and not 4. A second
trial showed this, on the same pulse:

| Rate of all jumps | Midpoint steps | Order seen with the check | Order seen without it |
| --- | ---: | ---: | ---: |
| Between 1 and 2 | none | 4.0 | 4.0 |
| sin²(0.4 *t*), with two zeros in the pulse | 0 to 2 in each run | about 3, uneven | 4.0 |
| The absolute value of sin(0.4 *t*), with two kinks | 0 or 1 in each run | uneven | uneven |

A kink or a jump in a rate spoils the order of every method, unless a step ends
there. Without the check the channels of this trial were still completely positive as
a whole, but nothing guarantees that. M3's own plan will weigh another way: keep
order 4, test the finished channel, and use the midpoint only when that fails.

The first trial also had a case in which the rates and the detuning swung together
with a period of 1.3 ns. Up to 16 steps, longer than that period or close to it, no
method came nearer than 0.02. The errors at 16 steps were 1.1 for the midpoint, 0.2 for
two exponentials, 0.02 for three and 0.05 for Dormand–Prince.

## Decisions

These are Colin's to make. Each has a pick, which stands for nothing until he
takes it. D1 was open in the first build plan, and the others are new. D6 and D7
are [settled](#settled), so their numbers are missing from the table.

| | Question | Needed before | Pick |
| --- | --- | --- | --- |
| **D4** | Do matrices cross the interface as ordinary arrays? | **M1** | Yes |
| **D2** | Does the class of generators leave room for ones that aren't of Lindblad form? | M2 | Yes |
| **D3** | Do smooth pulses get commutator-free exponentials in 0.1.0? | M3 | Yes |
| **D1** | What happens to weight that leaks out of a qubit's two levels? | M5 | The caller must say |
| **D9** | When does the library run on LispWorks? | M6 | At 0.1.0 and at 1.0.0 |
| **D5** | In which order do 0.2.0 to 0.7.0 come? | M7 | As in the table |
| **D10** | Is control a system of its own, or a package in the main one? | M9 | A package |
| **D8** | Do Bloch–Redfield equations belong before 1.0.0? | M16 | Yes |
| **D11** | How much speed may the move to EigenLisp cost on other Lisps? | ME | Up to twice the time on SBCL, with one code path |

Only D4 is needed to start. D5, D8, D10 and D11 can wait until their milestones come up.

**D1, leakage.** open-blackfire's operations act on qubits, so the third level of
a transmon has to go somewhere. With P the projection on the qubit, each Kraus
matrix K splits into P K P, which stays, and a part that leaves. There are two
ways to go on:

- *Lost.* Keep only P K P. The weights add up to less than 1, and open-blackfire
  counts the rest as runs that don't count.
- *Returned.* Add, for each level ℓ outside and each K, the matrix |r⟩⟨ℓ| K P
  with the weight of K, for a stated level r of the qubit. The sum is again
  exactly Σ w P K\*K P = P, so nothing is lost, and the entries stay rational.

The first is right only when a leak is noticed. open-blackfire's documentation
describes such runs as ones that are known to have failed, like a lost photon. A
transmon's leak usually goes unnoticed, so dropping it would make the noise look
better than it is. The second is right only for a readout that reports the outer
level as r. Neither follows a leaked qubit into the next gate, which no channel on
two levels can do. *Pick:* `exact-channel` has no default. When more than a stated
tolerance leaks, it signals an error that names the leaked weight, until the
caller says `:lost` or names the level.

**D2, room in the class of generators.** Trajectories, channels and `exact-channel`
need the Lindblad form. Evolution, steady states and correlations need only a
linear map that acts on states, and a Bloch–Redfield generator (0.7.0) is such a
map and nothing more. *Pick:* a class `generator` that says how it acts, and under
it `lindblad-generator`, with a Hamiltonian and jumps. What needs the Lindblad form
specialises on the subclass. This costs one class now. Added after 0.1.0, it would
change the class hierarchy.

**D3, commutator-free exponentials.** The case is made [above](#what-this-page-corrects).
*Pick:* the methods with two and with three exponentials, both of order 4. The
other choice is to cut a smooth pulse into constant pieces, which is of order 2.

**D4, ordinary arrays.** The library keeps matrices as two vectors of
double-floats, as cl-dmrg does. *Pick:* functions take and return ordinary
two-dimensional arrays, as open-blackfire's do, and the split storage stays
internal. Then the matrix package never becomes part of the promise of 1.0.0. The
cost is one copy at each crossing. The later move to EigenLisp makes the case
stronger: with internal storage the move breaks nobody's code whenever it comes, and
with the storage exported, a move after 1.0.0 would need 2.0.0.

**D5, the order.** *Pick:* correlations first, since cl-photonic can use them at
once, then control, then larger systems. Threads come after the loops that they are
to run. Weak coupling is last of the features because the library needs it least.

**D8, Bloch–Redfield.** *Pick:* keep it, since it is the one feature that tests
whether D2 was done right, and a fault there is cheap to mend before 1.0.0 and dear
after it. If it is left out, 0.7.0 falls away, and it could still come in 1.1.0.

**D9, LispWorks.** CI has no LispWorks, so a run there is Colin's to make, with one
command. *Pick:* once before 0.1.0 is tagged and once before 1.0.0, and at other
releases only if he wants to.

**D10, where control lives.** This page first gave control a system of its own, only to
keep cl-grnm out of the core. That reason is gone. *Pick:* a package, `cl-oqs/control`,
in the main system, with its names also exported from `cl-oqs`, as cl-photonic does with
its layers. One system is simpler to load, test and freeze. The other choice saves some
loading time for someone who never shapes a pulse. Threads keep a system of their own,
because of lparallel.

**D11, speed on other Lisps after the move.** EigenLisp's libraries put their heavy
optimisations into EigenLisp Core only. Elsewhere they give the same interface and results, and
promise no speed. How that compares with the code here on SBCL can't be known yet: that code
is portable Lisp as well. There are three ways to go:

- *Move, whatever it costs,* and report the times.
- *Keep both:* EigenLisp's code on Core, and the code here on other Lisps. That is fastest
  everywhere, but the code here never goes away, and every fix is needed twice.
- *Move when the cost is bearable,* and wait for a later version of EigenLisp's libraries when it
  isn't.

*Pick:* the third, with one code path, and a limit of twice the time on SBCL for any problem of
the benchmark. The factor is a judgement and not a measurement. Waiting costs nothing, since no
release depends on the move.

### Settled

Colin decided these on 2026-12-27.

- **D6: cl-grnm is not used.** It is a direct search and not a linear algebra library, so
  EigenLisp's linear algebra alone wouldn't replace it. CRAB's direct search is therefore
  written here too, from the published method and not from cl-grnm's code.
- **D7: no matrix library shared by the three.** This library builds the linear algebra it
  needs, and moves it to EigenLisp's standard libraries later. What cl-dmrg and cl-photonic do
  is for their own roadmaps.

## How results are checked

No formula is taken on trust. Each new result is checked against at least one of
these, whichever is the strongest that exists:

- **An exact solution in closed form,** where a published one exists.
- **Exact arithmetic.** With rational input the generator, its steady state and,
  from 0.2.0, its spectra come out in rationals, with no rounding to argue about.
- **Another route to the same number inside the library,** such as trajectories
  against the master equation, by bounds on the sampling error.
- **The order of the method.** Halving the step must shrink the error by the
  factor that theory gives.

The tests use cl-falsify, with recorded seeds. Every exported symbol is tested,
branch coverage is measured on SBCL, and each test is shown able to fail by a
deliberate break. CI runs on SBCL, CCL, ECL, ABCL, Clasp, CLISP and CMUCL; SBCL
has to pass, and every result is listed. Tests read CR LF and LF alike.

Each release also states what it does *not* guarantee, next to what it does.

## Release by release

### 0.1.0, the core

*Adds.* Everything in the pitch's v0.1, and evolution under smooth pulses by
commutator-free exponentials (D3).

*Depends on.* CL-ISAAC, and nothing else. The linear algebra is its own, behind one internal
package. The tests need cl-falsify, and an optional test system needs
open-blackfire and hyperlattices. cl-falsify, CL-ISAAC and hyperlattices are in the
Quicklisp dist of 2026-12-26, and open-blackfire is not.

*Milestones.* M1 matrices and spaces; M2 generators and exact mode; M3 evolution and
steady states; M4 trajectories; M5 channels; M6 benchmark, documentation and
release.

*Risks.*

- **Counting steady states in floating point.** Whether a small pivot is zero is a
  judgement, and a system that relaxes very slowly looks almost like one with two
  steady states. The solve pivots over rows and columns, and reports the smallest
  pivot it kept and the largest it dropped. With rational input the answer is exact.
- **Speed.** The published times of 2017 for a damped cavity of dimension 40 are
  0.05 s in QuantumOptics.jl and 0.19 s in QuTiP. The pitch's trial code took 0.7 s for
  an atom and a cavity of that size. The machine, problem and tolerance differ, so
  this is a warning and not a comparison.
- **Stiff problems.** An explicit Runge–Kutta method takes tiny steps when one rate
  is far larger than the rest. The exponentials don't, and the documentation says
  when to use which.

*Done when*

- decay, dephasing, the driven atom and the damped driven cavity agree with their
  exact solutions within the tolerance asked for;
- a channel of a smooth pulse has no negative Choi eigenvalue beyond rounding, and
  the error falls with order 4 when no step needs the midpoint exponential, and
  with order 3 when some do;
- exact channels add up to exactly 1, or to the stated weight under D1, stay within
  their reported bound, and run in open-blackfire unchanged;
- one trajectory repeated alone is the same, and the sums over trajectories are
  added in an order that doesn't depend on how they were run;
- no file outside the matrix package touches the storage of a matrix, and that package has a
  test suite of its own;
- the benchmark's problems run, with our times beside the published ones.

The README then names a **stable surface**: the generator's constructor,
`exact-channel` and the form of its result. SemVer promises nothing below 1.0.0, so
the README does: a change that breaks these gets a new minor version and a line in
the changelog.

### 0.2.0, correlations and photon sources

*Adds.*

- **Two-time averages** ⟨A(t) B(t + τ) C(t)⟩ by the quantum regression theorem, also
  under a drive that changes in time.
- **Spectra** of the steady state. A linear solve at each frequency replaces the
  Fourier transform, so a rational generator and frequency give a rational value. The
  part that the laser scatters elastically is a sharp line, and is returned apart.
- **Pulsed sources:** the mean photon number of a pulse, its g², and the overlap of
  photons from two pulses, as the arguments that `make-photon-source` takes.

*Depends on.* 0.1.0. Nothing from cl-photonic, except in an optional test.

*Milestones.* M7 two-time averages and spectra; M8 pulsed sources.

*Checked by.* The driven atom's g²(τ) and the Mollow triplet, in closed form. The
overlap of an emitter that decays at Γ and dephases at γ\*, which is Γ/(Γ + 2γ\*).
Spectra by the solve against the transform of the correlation. An optional test
builds a cl-photonic source from the figures and compares its Hong–Ou–Mandel
visibility with the one computed here from the emitter.

*Risks.* The word "overlap" hides several definitions. cl-photonic wants the one
corrected for extra photons, and an emitter excited twice in one pulse gives extra
photons whose likeness to the first is a matter of the model. M8 starts by writing
that derivation down. An emitter can also have a g² above 1/2, which cl-photonic
refuses; the library then says so and doesn't clip it.

*Done when* the three figures of a dephasing emitter agree with their closed forms, and
the two visibilities agree within the tolerance.

### 0.3.0, control

*Adds.* The package `cl-oqs/control`:

- **GRAPE** for closed and open systems, with the exact derivative of each slice and a
  quasi-Newton step, bounds on the amplitudes, and a penalty on leakage.
- **CRAB,** a few smooth functions with a direct search over their coefficients.

*Depends on.* 0.1.0, and nothing outside it. The quasi-Newton step and the direct search are
both written here, in an internal package apart from the matrices.

*Milestones.* M9 GRAPE; M10 CRAB.

*Checked by.* The gradient against finite differences, and on small rational cases the
derivative of the generator exactly. A transmon's X gate of 10 ns, from the pitch's
trial. The direct search on published test functions whose minima are known. Every optimised
pulse is run again through 0.1.0's solvers, and the fidelity
reported is the one found there.

*Risks.* Both methods stop at a local optimum. The documentation says that a result is
the best found and not the best there is, and gives the seed of every start. The original
Nelder–Mead method can also stop where there is no optimum at all, and variants that are
proved to converge exist. M10's plan chooses one. Slices and a smooth pulse are different
things, so a pulse can lose fidelity when it is smoothed.

*Done when* the trial's gate reaches an infidelity below 10⁻⁹ without decay, and with
decay the reported fidelity agrees with a separate evolution.

### 0.4.0, larger systems

*Adds.*

- **The action of an exponential** on a state, without the matrix, which for a system of
  dimension *d* has *d*⁴ entries.
- **Steppers in Kraus form** (Cao and Lu), which keep a state positive and its trace 1 at
  a cost of products of *d* × *d* matrices.
- **Iterative steady states** with a preconditioner.

*Depends on.* 0.1.0.

*Milestones.* M11 exponentials without the matrix; M12 positive steppers and iterative
steady states.

*Checked by.* The dense methods of 0.1.0 wherever both fit in memory; the positivity of
drawn states after many steps; the residual of every steady state, which is always
reported.

*Risks.* This is the least certain release. Iterative solvers for these matrices often
fail without a good preconditioner. Nation (2015) had the best results with incomplete LU
factors after a reordering. That preconditioner would have to be written here as well. An
iterative solver also can't tell that a steady state is the only one, so it says that it
didn't check. Each part starts with a trial, and is dropped with a note if it doesn't
beat the dense method at any size that matters.

*Done when* a steady state of dimension 100 is found within a stated residual. The dense
solve would need 1.6 GB for that matrix alone. This is a target, and M12's own plan may
change it after its trial.

### 0.5.0, threads

*Adds.* The optional system `cl-oqs/parallel`, on lparallel, for trajectories, the columns
of a channel, the frequencies of a spectrum and the slices of a pulse. The core starts no
thread.

*Depends on.* 0.2.0 to 0.4.0, whose loops it runs, and lparallel. The pattern is the one
of cl-photonic 0.6.0, where lparallel loads on five of the seven Lisps; CLISP and CMUCL
run the same code on one thread.

*Milestone.* M13.

*Checked by.* The same bits with one, two and four workers.

*Risks.* cl-photonic met a crash on ECL and a hang on Clasp with newer versions of
lparallel. The same workarounds are the starting point.

*Done when* results are the same bit for bit on every Lisp where lparallel loads, and the
gain is measured and published, whatever it is.

### 0.6.0, measured systems

*Adds.*

- **Diffusive trajectories** for homodyne and heterodyne detection, also with detectors
  that miss some of the light.
- **Records.** A run returns what the detector showed, and a record can be fed back in to
  get the state that belongs to it. This holds for counted photons too.

*Depends on.* 0.1.0 for the solvers, and 0.2.0 for a test.

*Milestones.* M14 diffusive trajectories; M15 records.

*Checked by.* The mean over runs against the master equation. The spectrum of a homodyne
record against the one that 0.2.0 computes. A record fed back in gives the state of the run
that made it. The error against the step, with the same noise at every step size.

*Risks.* The plain Euler scheme can leave the set of states. The scheme of Rouchon and
Ralph (2015) stays inside it with imperfect detectors, and is the first candidate. Such
methods converge slowly, so runs need small steps.

*Done when* all four checks hold for a decaying qubit and for a driven cavity.

### 0.7.0, weak coupling

*Adds.* Generators from a system's Hamiltonian, the operator through which it touches its
bath, and the bath's spectrum. The secular approximation turns them into Lindblad form.

*Depends on.* The eigenvalues and eigenvectors of Hermitian matrices from M1, since
the equation is written in the eigenbasis of the Hamiltonian, and D2.

*Milestone.* M16.

*Checked by.* The secular generator passes the Lindblad check, and its steady state is the
thermal one when the bath is in equilibrium. The full equation agrees with it when the
frequencies are far apart. Pure dephasing against its exact solution.

*Risks.* A Bloch–Redfield equation can make a state negative. That is a property of the
approximation and not a fault of the solver. The library reports it when asked, and
refuses trajectories and exact channels for such a generator. Only Hamiltonians that are
constant in time are covered.

*Done when* those checks hold, and the refusals are tested.

### 0.8.0, one interface

*Adds nothing.* Seven releases will have named things at different times. This one reads
every exported name, argument and condition together, renames what doesn't fit, and takes out
what nobody needs. It also checks that no exported name shows how a matrix is stored.

*Milestone.* M17.

*Risk.* This is the release that breaks code. Each change gets a line in the changelog with
the old name and the new one.

*Done when* Colin has approved the list of every exported symbol.

### 1.0.0, review and freeze

*Adds nothing.* A full review of the code, the tests and the documentation, to find what the
milestones missed, and then the freeze.

*Milestone.* M18.

*The gate.* All of these have to hold:

1. The review is done, and each fault it found is fixed or listed.
2. The interface of 0.8.0 came through the review without a breaking change. If it didn't,
   there is a 0.9.0 first, and this point starts again.
3. Every exported symbol is documented and tested, and each branch that no test reaches is
   listed with its reason.
4. Every guarantee in the documentation has a test that has been shown able to fail.
5. SBCL passes in CI, the result on each of the other six Lisps is listed, and the LispWorks
   run under D9 is on record.
6. The optional tests pass with the versions of open-blackfire, hyperlattices and
   cl-photonic that are current then.

Nothing in the gate depends on anyone outside Colin's own projects. EigenLisp's libraries are
not in the gate either: 1.0.0 is complete with the linear algebra written here.

## Linear algebra, now and later

The library writes the linear algebra it needs, in portable Common Lisp. When EigenLisp, another
project of Colin's, has linear algebra in its standard libraries, this library moves to it and
drops its own. EigenLisp's libraries have no date, so **no release waits for the move**. This
library is a prospective user of them, and asks nothing of them here.

### What is kept apart now

- **One internal package,** `cl-oqs/matrices`, holds all of it: storage, products, the linear solve,
  LDL\*, the exponential and the Hermitian eigensolver from M1, and later the actions of
  exponentials, the iterative solvers and their preconditioners from 0.4.0.
- **A written contract.** Each function of that package that the rest may call has its arguments, its
  result, its errors and its guarantee written down. The rest of the library calls these and nothing
  else, and never reads or writes an entry of the stored form.
- **Whole operations.** The contract speaks of a product, a solve or a step's update into a given
  target, not of entries. If EigenLisp stores matrices differently, the cost is then a conversion for
  each operation and not for each entry.
- **Conditions of its own.** Errors reach the user as this library's conditions, whatever signalled
  them inside.
- **The optimisers in another package.** The quasi-Newton step and the direct search are no linear
  algebra, and the specification of EigenLisp's libraries doesn't list optimisation, so they stay.
- **The Runge–Kutta stepper on its own.** It knows vectors and a function, and no physics.
  EigenLisp's libraries are to have solvers for ordinary differential equations, so the stepper may
  be able to move as well. That is a possibility and not part of ME: it would need steps that don't
  allocate, and values between steps to find the time of a jump.

### How the same tests check both

The contract has a test suite of its own, which M1 writes and which takes the package under test as
given. It runs against the code here, and later against EigenLisp's behind a thin adapter.

- *Where the answer is unique,* results are compared: products, unique solutions and
  exponentials, to a tolerance in floats, and all but the exponentials exactly in rationals.
- *Where it isn't,* properties are tested: that the factors of LDL\* rebuild the matrix, that
  eigenvectors are orthonormal and rebuild it. Pivots can come in another order and eigenvectors with
  another phase, so comparing them would fail a correct library.
- *After the move* the old code goes to the tests, as the reference that the new one is compared with.
  cl-photonic keeps its replaced kernels in the same way.

Tests of the storage itself go with the old code. All others must pass unchanged. The last digits of a float may change, and so may
which exact channel is returned, both of which [1.0.0 leaves free](#what-100-freezes).

### When it happens

The move is one pull request, ME in the build plan, between two releases. It starts when a released
version of EigenLisp's libraries

1. loads on every Lisp on which CI passes then, without EigenLisp Core;
2. passes the contract's tests on each of them, and on EigenLisp Core;
3. is at least as fast as the code here on EigenLisp Core, on this library's benchmark;
4. stays within the limit of D11 on SBCL, with the times on every other Lisp measured and reported;
5. starts no threads that it wasn't asked for.

The first two matter because EigenLisp plans to check portability mostly by reading the code against
a profile of each Lisp, and to run its tests on one or two besides Core. On the others, this library's
tests may be the first that run.

A part that fails, say sparse matrices, stays here, and the rest can still move. Exact rationals are
planned for EigenLisp too, so exact mode is expected to move with the rest. ME tests that like
everything else.

| EigenLisp's linear algebra arrives | What follows |
| --- | --- |
| Before M17 | ME runs between two releases, and the review in M18 reads the new code |
| During M17 or M18 | ME waits until after 1.0.0, so that the review reads code that isn't about to go |
| After 1.0.0 | ME goes into a 1.x release. SemVer counts a new dependency behind an unchanged interface as compatible, so it needs no 2.0.0, if D4 kept the storage internal |
| Not at all | Nothing changes. The code here stays and is maintained |

### What isn't known

[EigenLisp's specification](https://github.com/EigenLisp/design-specification) is public. It plans the
libraries as conforming code with faster paths for EigenLisp Core, under the MIT licence, with exact
results the same on every Lisp and a stated error bound for each composite algorithm. That
linear algebra covers exact rationals as well as floats is Colin's plan, which the specification doesn't
spell out.

The specification gives no dates, and nothing in detail about linear algebra. Unknown are its names, how
it stores matrices, whether it can write into a given matrix, whether it has sparse matrices, and how
fast it is on other Lisps. Whether it follows MAGICL's interface or has its own is noted there as still
to be decided.

## What 1.0.0 freezes

After 1.0.0, a change to any of these needs 2.0.0:

- the exported names of `cl-oqs` and `cl-oqs/control`, with their arguments, their values
  and the conditions they signal;
- the generic functions that a new kind of generator has to implement, and the relation of
  `generator` to `lindblad-generator`;
- the conventions: ħ = 1, rates apart from operators, the order of factors in a tensor
  product, and the order in which the matrix of a channel lists a state's entries;
- the form of an exact channel, a list of `(weight . matrix)` whose sum is exactly 1, or the
  stated weight when some is lost;
- the documented guarantees, such as complete positivity where it is claimed.

These stay free to change:

- the matrix package and everything else that isn't exported, and with it whose linear algebra runs
  inside;
- speed, the number of steps, and the last digits of a floating-point result;
- which exact channel is returned among the many that describe the same map;
- which trajectory belongs to a seed. Within one version on one Lisp it is always the same.

## Outside the plan

**Not planned,** as in the pitch: chains too long to keep whole (cl-dmrg), baths with
memory, continuous-variable computing, circuits of gates, GPUs, plotting, foreign libraries,
and C sources of any kind. Floquet methods for periodic drives are left out too. A periodic
drive can be run like any other.

**Welcome when it is possible.** None of these holds up a release.

- *Hamiltonians from cl-fermion.* A sum of Pauli strings as input, once cl-fermion has code.
- *Noise by name in open-blackfire.* A method there could turn a gate's pulse into its noise.
  That belongs in open-blackfire, as its photonic back end does, so that this library depends
  on neither. Here there is only an example.

## Premises and assumptions

| Premise | Whose | Verdict |
| --- | --- | --- |
| The plan stops short of a stable release | stated by asking for the full roadmap | **Verified.** The first build plan covers v0.1, with two lines on what follows and nothing on 1.0.0. |
| The whole roadmap means every release up to 1.0.0 | Claude's reading | **Unverified.** |
| The exponential gives v0.1 every channel it needs | the pitch | **Disputed.** Not for smooth pulses; see [above](#what-this-page-corrects). |
| g²(0) from the regression theorem is what cl-photonic asks for | the pitch | **Disputed in part.** It asks for the g² of a pulse. Read in cl-photonic 0.8.0's source and in Fischer and others, equation 34. |
| The benchmark has published figures | the pitch | **Verified,** in the suite's branch `results-v0.4` of June 2017. Its site calls them outdated. |
| open-blackfire takes operations that add up to less than 1 | the pitch | **Verified** in the source of 0.7.0. Its documentation treats the rest as runs known to have failed. |
| With the identity among the operators, the positivity test on a coefficient matrix refuses valid generators | the pitch | **Verified by hand.** The coefficients [[0, a], [a\*, 1]] on 1 and a jump F have a negative determinant, yet the terms with a only add a Hamiltonian. |
| Krylov exponentials are the method for larger systems | the pitch | **Unverified,** and one published comparison speaks against it. |
| EigenLisp's linear algebra will be portable, run on every Lisp, and cover exact rationals as well as floats | Colin's | **Verified as a plan, unverified as a fact.** EigenLisp's specification plans portable libraries with the same exact results on every Lisp. It doesn't mention rational linear algebra. No such code was found, so ME tests all of it. |
| The move costs no speed | an earlier version of this page, as a condition | **Disputed.** The specification promises speed on EigenLisp Core only. See D11. |
| Native linear algebra makes cl-grnm unnecessary | Claude's reading of his decision | **Disputed in part.** cl-grnm's source is a direct search with a little linear algebra to serve it, so a replacement for the search has to be written as well. |
| A new dependency behind the same interface needs no major version | Claude's | **Verified** in the questions and answers of SemVer 2.0.0. |
| The later releases are independent enough to reorder | Claude's | **Partly verified.** It follows from what each milestone uses in this plan. No code exists to confirm it. |

Assumptions, for Colin to correct:

1. Six feature releases before 1.0.0 are wanted, and not a 1.0.0 straight after the core.
2. The order of the later releases follows what his other libraries can use first.
3. Threads use lparallel, as in cl-photonic.
4. The features and tasks of M7 to M18 and of ME are a first cut. Each milestone's own plan may
   change them.
5. Ruling out cl-grnm means writing the direct search here, and not leaving out CRAB.
6. ME concerns this library only.

## Not verified

- **Gorini, Kossakowski and Sudarshan (1976):** still unread. The publisher's check for bots
  stops an automated browser. M2 needs the theorem, and rests for now on a later account of it.
- **Dormand and Prince (1980):** still unread. The publisher's page came back empty. In the trial
  above the coefficients gave order 5, on a problem that changes in time and doesn't commute with
  itself. The fourth-order weights that control the step were not part of that trial.
- **arXiv against print:** no published text was compared with its arXiv version, except where the
  table below says that arXiv itself calls it the published one.
- **EigenLisp's linear algebra:** see [what isn't known](#what-isnt-known).
- **Nelder–Mead's failures and the variants that converge:** from the README of cl-grnm, read on
  2026-12-27. The papers behind it were not read. M10's plan starts with them.
- **Order 3 with midpoint steps:** seen in one trial and argued from the error of a
  single step, not proved.
- **Other Lisps:** no trial has run on anything but SBCL.
- **Speed:** no figure for the library exists, and none is promised.
- **0.4.0's target** of dimension 100 comes from the memory a dense solve would need and not from a
  trial.
- **The closed forms** for the driven atom's g²(τ) and spectrum are to be taken from a source in M7's
  plan. None was read for this page.
- **Whether anyone else** has combined commutator-free exponentials with exact rational channels wasn't
  searched for, and nothing here claims that it is new.

## Sources

Read for this page on 2026-12-27. Papers that the pitch already cites are listed there. One entry there has
changed: arXiv now names a journal for the paper on large open systems by A. Sander and others
(arXiv:2501.17913v2), *Nature Communications* 16, 11074 (2025).

| Used for | Source | arXiv version, and the published paper |
| --- | --- | --- |
| Commutator-free exponentials for master equations; Chebyshev against Krylov | A. Alvermann, H. Fehske and P. B. Littlewood, *Numerical time propagation of quantum systems in radiation fields* | [arXiv:1205.1379v2](https://arxiv.org/abs/1205.1379v2), New J. Phys. 14, 105008 (2012). Sections 4 and 5 read; match not determined |
| The two-exponential and optimised methods, for closed systems | A. Alvermann and H. Fehske, *High-order commutator-free exponential time-propagation of driven quantum systems* | [arXiv:1102.5071v2](https://arxiv.org/abs/1102.5071v2), J. Comput. Phys. 230, 5930 (2011). arXiv calls v2 the final version as published. Searched, not read whole |
| That truncating the Magnus series itself breaks complete positivity in open systems | T. M. Ture, C. Hyeon and S. J. Jang, *A simple fourth order propagator based on the Magnus expansion in the Liouville space* | [arXiv:2407.03576v4](https://arxiv.org/abs/2407.03576v4). No journal named on arXiv. Passages read |
| Pulse figures of a photon source | K. A. Fischer and others, *Dynamical modeling of pulsed two-photon interference* | [arXiv:1608.07626v5](https://arxiv.org/abs/1608.07626v5), New J. Phys. 18, 113053 (2016). Passages read; match not determined |
| The overlap of a dephasing emitter | R. C. Schofield and others, *Photon indistinguishability measurements under pulsed and continuous excitation* | [arXiv:2107.09434](https://arxiv.org/abs/2107.09434), Phys. Rev. Research 4, 013037 (2022). Equations S4 to S9 read; match not determined |
| Leakage | C. J. Wood and J. M. Gambetta, *Quantification and characterization of leakage errors* | [arXiv:1704.03081v1](https://arxiv.org/abs/1704.03081v1), Phys. Rev. A 97, 032306 (2018). One version, posted before publication, so changes in review wouldn't show. Abstract and passages read |
| Iterative steady states | P. D. Nation, *Steady-state solution methods for open quantum optical systems* | [arXiv:1504.06768v1](https://arxiv.org/abs/1504.06768v1). No journal named on arXiv. Abstract read |
| Diffusive trajectories with imperfect detectors | P. Rouchon and J. F. Ralph, *Efficient quantum filtering for quantum feedback control* | [arXiv:1410.5345v2](https://arxiv.org/abs/1410.5345v2), Phys. Rev. A 91, 012118 (2015). Passages read; match not determined |
| Bloch–Redfield equations and positivity | R. Hartmann and W. T. Strunz, *Accuracy assessment of perturbative master equations* | [arXiv:1906.02583v3](https://arxiv.org/abs/1906.02583v3), Phys. Rev. A 101, 012103 (2020). Abstract read; match not determined |
| Steppers in Kraus form | Y. Cao and J. Lu, as in the pitch | Table of methods read as well |
| Figures for the benchmark | [QuantumOptics.jl-benchmarks](https://github.com/qojulia/QuantumOptics.jl-benchmarks), branch `results-v0.4`; the source of its [site](https://github.com/qojulia/QuantumOptics.jl-website); A. Mercurio and others, as in the pitch, figure 8 | |
| What is in Quicklisp | The release index of the dist of 2026-12-26 | |
| What EigenLisp's libraries are to be | [EigenLisp's design specification](https://github.com/EigenLisp/design-specification/blob/d7fe24d3573aa9847fd259d7c6abb245fb9be6cf2eb28149885ec44aab430ae5/plan/phases/4-libraries.md) at d7fe24d of 2026-12-27: phase 4, dependencies, decisions and the notes on numerical libraries | |
| What a new dependency means for a version | [Semantic Versioning 2.0.0](https://semver.org/), the question on updating one's own dependencies | |

Colin's own libraries were read on their main branches on the same day: open-blackfire 0.7.0,
cl-photonic 0.8.0, hyperlattices 2.4.0, and the plans of cl-dmrg and cl-fermion.

## About this roadmap

Written by Claude (Anthropic), who also ran the trials. "the Phoeron" Colin J.E. Lupton orchestrates and
maintains the project, and makes the decisions listed here.
