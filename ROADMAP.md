# CL-OQS roadmap

This page plans every release of CL-OQS, from the first to a stable 1.0.0, and six for
speed after it: what each adds, what it waits for, how it is checked, what could go wrong, and what
must be true before it counts as done. [PITCH.md](PITCH.md) is the approved
pitch, and stays as it was approved. [BUILD-PLAN.md](BUILD-PLAN.md) breaks the
same releases into milestones, features and tasks.

**Status: built, up to 1.0.0.** Colin approved the whole plan on 2026-12-27, and it was built in
one pass on one pull request, whose text holds the choices made on the way and the
commit of each release. The [changelog](CHANGELOG.md) says what each one has.

**Planned: six releases for speed,** [1.1.0 to 1.6.0](#110-to-160-speed-again). Colin settled their order and main choices on 2027-01-02.
Each starts with a plan of its own, and no code comes before he approves that. [The move to EigenLisp's linear
algebra](#linear-algebra-now-and-later) waits for its libraries.

- [The releases](#the-releases)
- [What this page corrects](#what-this-page-corrects)
- [Decisions](#decisions)
- [How results are checked](#how-results-are-checked)
- [Speed, and the comparison with other libraries](#speed-and-the-comparison-with-other-libraries)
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
| **0.5.0** | Speed: faster serial code first, then threads as an optional system | M13, M14 | 0.2.0, 0.3.0, 0.4.0 |
| **0.6.0** | Continuously measured systems and their records | M15, M16 | 0.2.0 |
| **0.7.0** | Baths in weak coupling, by Bloch–Redfield equations | M17 | 0.1.0 |
| **0.8.0** | One consistent interface, and no new feature | M18 | all of the above |
| **0.9.0** | A sparse solver for steady states and spectra | M20, M21 | 0.8.0 |
| **1.0.0** | The full code review, LispWorks, and a frozen interface | M19 | 0.9.0 |
| **1.1.0** | Speed: arrays that cross the interface, and the numbers that a steady state needs | M22 | 1.0.0 |
| **1.2.0** | Speed: faster loops, in vector code on SBCL, with fused multiply-add as an option | M23 | 1.0.0 |
| **1.3.0** | Speed: constant generators without small steps, and driven ones in a turning frame | M24 | 1.1.0, 1.2.0 |
| **1.4.0** | Speed: trajectories, photon sources, weak coupling, chains and short pulses | M25 | 1.3.0 |
| **1.5.0** | Speed: sparse factors made of dense blocks | M26 | 1.1.0, 1.2.0 |
| **1.6.0** | Speed: dense systems, and trajectories of larger ones | M27 | 1.4.0 |

What waits for what is a partial order. This is its Hasse diagram, with later
releases higher up:

```mermaid
graph BT
  r1["0.1.0 core"] --> r2["0.2.0 correlations"]
  r1 --> r3["0.3.0 control"]
  r1 --> r4["0.4.0 larger systems"]
  r1 --> r7["0.7.0 weak coupling"]
  r2 --> r5["0.5.0 speed and threads"]
  r3 --> r5
  r4 --> r5
  r2 --> r6["0.6.0 measured systems"]
  r5 --> r8["0.8.0 interface"]
  r6 --> r8
  r7 --> r8
  r8 --> r9["0.9.0 sparse solver"]
  r9 --> r10["1.0.0 review and freeze"]
  r10 --> r11["1.1.0 arrays, needed numbers"]
  r10 --> r12["1.2.0 vector loops"]
  r11 --> r13["1.3.0 series, turning frame"]
  r12 --> r13
  r13 --> r14["1.4.0 trajectories, sources"]
  r11 --> r15["1.5.0 dense blocks"]
  r12 --> r15
  r14 --> r16["1.6.0 dense systems"]
```

Two releases can change places, with their numbers, when no upward path leads from
one to the other, as with 0.3.0 and 0.6.0. The numbers give the order settled in
D5.

## What this page corrects

Four things in the pitch or the first build plan turned out wrong, incomplete
or out of date when they were checked for this page. The fifth is a decision that
Colin made after the pitch was approved, and the sixth a gap that he found in this plan.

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
   its benchmarks outdated. The paper on QuantumToolbox.jl of 2025 has newer ones for
   QuTiP and both Julia libraries, published as numbers with the scripts that made
   them. [The comparison](#speed-and-the-comparison-with-other-libraries) now
   measures the other libraries itself.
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

6. **Nothing in the plan made the code fast.** It measured speed and had no step for improving
   it. M6 now has a first profile, and M13 is a milestone for serial speed (D12).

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
a whole, but nothing guarantees that.

*What was built* keeps order 4 there. When a combined rate is negative, the library
tests the Choi matrix of that step's channel, and takes the midpoint only when it has
a negative eigenvalue. So every channel is still completely positive.

The first trial also had a case in which the rates and the detuning swung together
with a period of 1.3 ns. Up to 16 steps, longer than that period or close to it, no
method came nearer than 0.02. The errors at 16 steps were 1.1 for the midpoint, 0.2 for
two exponentials, 0.02 for three and 0.05 for Dormand–Prince.

## Decisions

Colin settled all of these on 2026-12-27, but for D15 of 2026-12-29 and D16 to D19 of 2027-01-02, and none is left open. D1 was open in the first
build plan, and the others came up in this one.

| | Decision | First needed in |
| --- | --- | --- |
| **D4** | Matrices cross the interface as ordinary arrays | M1 |
| **D2** | The class of generators leaves room for ones that aren't of Lindblad form | M2 |
| **D3** | Smooth pulses get commutator-free exponentials in 0.1.0 | M3 |
| **D1** | The caller says what happens to weight that leaks out of a qubit's two levels | M5 |
| **D5** | 0.2.0 to 0.7.0 come in the order of [the releases](#the-releases) | M7 |
| **D10** | Control is a package in the main system | M9 |
| **D6** | cl-grnm is not used | M10 |
| **D8** | Bloch–Redfield equations come before 1.0.0 | M17 |
| **D9** | LispWorks is tested at the end, and fixes for it wait until then | M19 |
| **D7** | The linear algebra is written here, and moves to EigenLisp later | M1, ME |
| **D11** | EigenLisp becomes the main Lisp once it can support that move | ME |
| **D12** | A first profile in 0.1.0, serial speed in 0.5.0 before threads, and the benchmark at every release | M6, M13 |
| **D13** | Every release is compared with QuTiP, QuantumOptics.jl and QuantumToolbox.jl | M6 |
| **D14** | Threads use lparallel wherever it loads | M14 |
| **D15** | A sparse solver comes before 1.0.0, chosen by the library, and `steady-state` returns rates in place of pivots | M20 |
| **D16** | Vector code may go into the library, in files that only SBCL loads | M23 |
| **D17** | Results have the same bits with and without vector code. Fused multiply-add, which changes them, is an option that is off by default | M23 |
| **D18** | `evolve` and `evolve-means` choose their method themselves by default | M24 |
| **D19** | The releases for speed come in the order of [the releases](#the-releases), the cheapest gains for every Lisp first | M22 |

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
two levels can do. *So* `exact-channel` has no default. When more than a stated
tolerance leaks, it signals an error that names the leaked weight, until the
caller says `:lost` or names the level.

**D2, room in the class of generators.** Trajectories, channels and `exact-channel`
need the Lindblad form. Evolution, steady states and correlations need only a
linear map that acts on states, and a Bloch–Redfield generator (0.7.0) is such a
map and nothing more. *So* there is a class `evolution-generator` that says how it acts, and under
it `lindblad-generator`, with a Hamiltonian and jumps. What needs the Lindblad form
specialises on the subclass. This costs one class now. Added after 0.1.0, it would
change the class hierarchy.

**D3, commutator-free exponentials.** The case is made [above](#what-this-page-corrects).
*So* 0.1.0 has the methods with two and with three exponentials, both of order 4. The
other choice was to cut a smooth pulse into constant pieces, which is of order 2.

**D4, ordinary arrays.** The library keeps matrices as two vectors of
double-floats, as cl-dmrg does. Its functions take and return ordinary
two-dimensional arrays, as open-blackfire's do, and the split storage stays
internal. Then the matrix package never becomes part of the promise of 1.0.0. The
cost is one copy at each crossing. The later move to EigenLisp makes the case
stronger: with internal storage the move breaks nobody's code whenever it comes, and
with the storage exported, a move after 1.0.0 would need 2.0.0.

**D5, the order.** Correlations come first, since cl-photonic can use them at
once, then control, then larger systems. Threads come after the loops that they are
to run. Weak coupling is last of the features because the library needs it least.

**D8, Bloch–Redfield.** It stays, since it is the one feature that tests whether D2 was
done right, and a fault there is cheap to mend before 1.0.0 and dear after it.

**D9, LispWorks.** CI has no LispWorks, so a run there is Colin's to make, with one command.
It comes at the end, in M19, together with every fix that LispWorks needs. No earlier release
stops for it, and each says that it is untested there. The cost is that faults on LispWorks
show late and all at once. One that changes the interface leads to another 0.x release before 1.0.0.
Colin ran it on 2026-12-30 with 0.9.0, and every test passed.

**D10, where control lives.** This page first gave control a system of its own, only to
keep cl-grnm out of the core. That reason is gone, so it is a package, `cl-oqs/control`,
in the main system, with its names also exported from `cl-oqs`, as cl-photonic does with
its layers. One system is simpler to load, test and freeze. Threads keep a system of their own,
because of lparallel.

**D6, no cl-grnm.** It is a direct search and not a linear algebra library, so EigenLisp's
linear algebra alone wouldn't replace it. CRAB's direct search is therefore written here too,
from the published method and not from cl-grnm's code.

**D7, no matrix library shared by the three.** This library builds the linear algebra it
needs, and moves it to EigenLisp's standard libraries later. What cl-dmrg and cl-photonic do
is for their own roadmaps.

**D11, EigenLisp as the main Lisp.** It joins CI and the benchmark once it can support the
move. Speed on other Lisps then doesn't hold the move back, and there is one code path.

**D12, when the code is made fast.** Correctness comes first in 0.1.0, so M6 profiles the benchmark
and mends only the worst spots. Serial speed waits for 0.5.0, when the loops of four releases exist, and
comes before threads, which would hide slow serial code.

**D13, the comparison.** Results and times are both compared, on the same problems and the same
machine. A difference in results is explained before a release is tagged. A slower time is reported and
blocks nothing. Python and Julia may be used to run the other libraries, but their source code stays
out of this repository, and so does C. Colin alone decides whether an exception is ever necessary.

**D14, lparallel.** It is preferred over any other way to use threads. Where it doesn't load, the same
code runs on one thread.

**D15, the sparse solver.** Steady states were the slowest part beside the other libraries, up to 26 times for the direct solver and
more for the iteration. A trial outside the repository found the same states 5 to 34 times as fast. It has four parts:

- *Before 1.0.0.* The second and third values of `steady-state` in floats are pivots of the old elimination. A sparse solver has none that
  mean the same, and 1.0.0 freezes what a function returns. So 0.9.0 comes first.
- *Rates in place of pivots.* The values become about the slowest rate that was kept, and the largest that counted as 0.
- *The library picks the way.* Generators in Lindblad form go the sparse way in floats. Rationals and all other generators keep the elimination.
  No argument is added.
- *The iteration too.* `steady-state-by-iteration` gets incomplete factors when they fit into the memory that it promises, and keeps its old way
  for systems whose factors fill up, such as chains of spins.

**D16, vector code.** SBCL comes with `sb-simd`, which reaches a processor's vector instructions from Lisp. Code that uses it is
Common Lisp, and no C or foreign library comes in. It stands in files that only SBCL loads. The portable loops stay,
run everywhere else, and are the reference for the tests. The cost is about 400 lines that one Lisp alone runs. Without them the
library would stay behind the Julia libraries on most problems where it follows a state.

**D17, the same bits, and an option.** A fused multiply-add rounds once where a product and a sum round twice, so its last bits differ. By default it isn't
used, and a result doesn't depend on which loops ran. In a trial that cost a quarter of the speed of a dense product. Colin asked for an
option that turns it on, with its effect on results documented. M23's plan settles how it is set. Whatever that is:

- It is off unless it is asked for.
- Where the processor or the Lisp has no such instruction, the plain loops run and the caller is told.
- One call uses one setting, in worker threads too.
- With the option on, the tests compare with the plain loops within a stated tolerance. With it off they compare bits.
- The manual gives the differences that were measured, beside the gain. The benchmark says which setting it used.

**D18, the default method.** The default of `:method` is `:runge-kutta` now. It becomes `:automatic`, which takes the series of 1.3.0 when
the generator is constant in time. Whoever names `:runge-kutta` keeps it. Results by default change within the tolerance, and the interface
changes by one new value and one default, so this is a minor version. The other choice was a new method by name alone, whose
gain nobody would get without asking.

**D19, the order.** The first release helps every Lisp and is the cheapest. The largest gains follow in 1.2.0 and 1.3.0. The two
hardest parts come last, and [each can be left out](#110-to-160-speed-again).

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

The results of other libraries come on top of these and replace none of them.

The tests use cl-falsify, with recorded seeds. Every exported symbol is tested,
branch coverage is measured on SBCL, and each test is shown able to fail by a
deliberate break. CI runs on SBCL, CCL, ECL, ABCL, Clasp, CLISP and CMUCL; SBCL
has to pass, and every result is listed. LispWorks was listed as untested until M19 (D9).
Tests read CR LF and LF alike.

Each release also states what it does *not* guarantee, next to what it does.

## Speed, and the comparison with other libraries

### Where the code is made fast

- **M6, a first profile.** The benchmark is profiled on SBCL for time and allocation. Only the worst
  spots are mended, and the times are published.
- **M13, serial speed.** Every solver there is by then is profiled, and its types, allocation and memory
  layout are tuned. The untuned code moves to the tests, and both have to agree: exactly in rationals, and
  within the stated tolerance in floats.
- **Every release after 0.1.0.** The benchmark runs again, with the release before it on the same machine
  in the same session. Any slowdown is explained before the tag. Solvers that come after M13 are
  profiled in their own milestones.

- **M22 to M27, after 1.0.0.** The aim is to be faster than both Julia libraries on as many problems of the benchmark as possible, on SBCL and with one thread
  on each side. [1.1.0 to 1.6.0](#110-to-160-speed-again) says what a trial reached.

The solvers come before the matrix code, since EigenLisp's linear algebra is to replace that. It still gets
some work, because its speed is the mark that EigenLisp's has to reach.

### What is compared at each release

The problems are the cavity, the atom in a cavity and the particle of QuantumOptics.jl's suite, and the
driven nonlinear oscillator of QuantumToolbox.jl's paper. Each release adds one for what is new in it. This
table comes from reading the three libraries' sources on 2026-12-27.

| Release | Compared with | In none of the three, and what checks it instead |
| --- | --- | --- |
| 0.1.0 | All three: evolution, means over trajectories, steady states. QuTiP: channels, as Choi matrices, and their fidelity | Exact mode and exact channels: exact arithmetic, and the stated bound |
| 0.2.0 | All three: two-time averages and spectra | The figures of a pulse, ready-made: closed forms, and the same integrals taken over the others' two-time averages |
| 0.3.0 | QuTiP's package qutip-qtrl: GRAPE and CRAB. All three: the fidelity that they find for our pulse, since the best pulse isn't unique | |
| 0.4.0 | All three: steady states by iteration | Steppers in Kraus form: only their final states are compared |
| 0.5.0 | All three: the same results as before, on one thread and on several | |
| 0.6.0 | All three: means over diffusive runs. QuTiP: one run from a given record | |
| 0.7.0 | All three: Bloch–Redfield equations | |
| 0.9.0 | All three: steady states of a driven oscillator with 100 levels and of a chain of spins | How many steady states there are: the elimination, and exact arithmetic |
| 0.8.0, 0.9.0, 1.0.0 | Everything above, again | |

**Results.** Each library runs at a tight tolerance, and the results must agree within the tolerances
stated. Means over trajectories must agree within a bound on their sampling error, since no two libraries draw
the same runs. When two disagree, a closed form or exact arithmetic decides where one exists. The release waits
until the difference is explained, whoever is at fault.

**Times.** All run on the same machine with the same number of threads, one first. The error that each run
reached stands beside its time, because the same tolerance doesn't give the same error in two libraries.
Julia's compilation on the first call is left out, as its own benchmarks do.

### How it is run

*By hand, once for each release, and not in CI.* Timings on shared runners are noisy, and CI would need
code in the other languages. The results that the other libraries gave are kept here as data, and the ordinary
tests compare against them on every Lisp. So loading and testing this library never needs Python or Julia.

*This repository holds* our benchmark in Common Lisp; every result and time, with the versions, the machine
and the date; links to the original sources; and a description in prose of each problem. The description
gives every parameter, the solver, its options and the calls to make, so that a reader can get the same numbers.

*Published scripts are used as they are where they fit.* The paper's scripts time the oscillator in all
three libraries. They compare no results, and the one for QuantumOptics.jl has 51 levels where the others have
50. The suite's scripts for QuTiP call an options class that version 5 no longer has. For the rest a short driver
is written for the run, from the description. It isn't part of this project, and nothing here depends on having
it. The next release's run starts from the description again, which shows whether that is enough.

*The published figures* now have one use: to show that the other libraries were run properly. For the
oscillator, the ratios between the three should come out close to the paper's. The figures of 2017 are linked
and not used.

*If a library can't be installed* one day, its last version that can be is used, and the record says so. No
release waits for someone else's project.

### What it needs

QuTiP comes from pypi.org and files.pythonhosted.org. Julia and its packages come from
julialang-s3.julialang.org, pkg.julialang.org with its regional subdomains, and storage.julialang.net. Nothing
is installed before M6.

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
- **Speed.** The published median times of 2025 for a driven oscillator of about 50 levels are
  0.21 s in QuTiP, 0.045 s in QuantumOptics.jl and 0.026 s in QuantumToolbox.jl. The pitch's
  trial code took 0.7 s for an atom and a cavity of dimension 40. The machine, problem and
  tolerance differ, so this is a warning and not a comparison.
- **Stiff problems.** An explicit Runge–Kutta method takes tiny steps when one rate
  is far larger than the rest. The exponentials don't, and the documentation says
  when to use which.

*Done when*

- decay, dephasing, the driven atom and the damped driven cavity agree with their
  exact solutions within the tolerance asked for;
- a channel of a smooth pulse has no negative Choi eigenvalue beyond rounding, and
  the error falls with order 4, also where a rate vanishes;
- exact channels add up to exactly 1, or to the stated weight under D1, stay within
  their reported bound, and run in open-blackfire unchanged;
- one trajectory repeated alone is the same, and the sums over trajectories are
  added in an order that doesn't depend on how they were run;
- no file outside the matrix package touches the storage of a matrix, and that package has a
  test suite of its own;
- the benchmark is profiled, and [the comparison](#speed-and-the-comparison-with-other-libraries)
  has been run, with every difference in results explained.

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

### 0.5.0, speed

*Adds.* First, faster serial code in every solver there is by then. After that the optional system
`cl-oqs/parallel`, on lparallel, for trajectories, the columns of a channel, the frequencies of a
spectrum and the slices of a pulse. The core starts no thread.

*Depends on.* 0.2.0 to 0.4.0, whose loops it tunes and runs, and lparallel. The pattern is the one
of cl-photonic 0.6.0, where the core hands out numbered tasks and lparallel only runs them.

*Where lparallel loads.* cl-photonic's tests pass with it on SBCL, CCL, ECL, ABCL and Clasp, in CI,
and on LispWorks by hand. So do this library's, whose run on LispWorks came in M19. CLISP and
CMUCL run the same code on one thread, with a warning:

- *CLISP,* as CI installs it, is built without threads.
- *CMUCL* can't compile bordeaux-threads 0.9.4, the version in Quicklisp, which lparallel needs. That
  version is of June 2024, and its later sources have changes for CMUCL from July 2024. Nobody here
  has tried them, so M14 does.

*Milestones.* M13 serial speed; M14 threads.

*Checked by.* The tuned code against the untuned. The same bits with one, two and four workers.

*Risks.* Tuning can break a result in a rare case, which is why the plain code stays in the tests. Declared
types and low safety can also turn a wrong argument into a crash, so arguments are checked at the
interface. cl-photonic met a crash on ECL, and a hang on Clasp with newer versions of lparallel. The same
workarounds are the starting point.

*Done when* the tuned code agrees with the untuned, results are the same bit for bit on every Lisp where
lparallel loads, and the times before and after each step are published, whatever they are.

### 0.6.0, measured systems

*Adds.*

- **Diffusive trajectories** for homodyne and heterodyne detection, also with detectors
  that miss some of the light.
- **Records.** A run returns what the detector showed, and a record can be fed back in to
  get the state that belongs to it. This holds for counted photons too.

*Depends on.* 0.1.0 for the solvers, and 0.2.0 for a test.

*Milestones.* M15 diffusive trajectories; M16 records.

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

*Milestone.* M17.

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

*Milestone.* M18.

*Risk.* This is the release that breaks code. Each change gets a line in the changelog with
the old name and the new one.

*Done when* Colin has approved the list of every exported symbol. That was on 2026-12-30, for the
167 symbols that 0.9.0 exports.

### 0.9.0, a sparse solver

*Adds* no exported name. `steady-state`, `emission-spectrum` and `steady-state-by-iteration` get faster by factors that keep the zeros of
a generator's matrix. `steady-state` still tells whether there is more than one steady state, and counts them.

*Depends on.* The generators in Lindblad form of M2, since the solver relies on what holds for them: states stay Hermitian, the trace
is kept, and the evolution never grows.

*Milestones.* M20 the sparse factors, for steady states and spectra; M21 the iteration, the benchmark and the release.

*Checked by.* The states and the number of steady states of the elimination, on drawn systems and on some that are hard on purpose. Exact
steady states. The other three libraries.

*Target.* At least 10 times as fast on SBCL for `jaynes-cummings-steady` 10, `oscillator-steady` 20 and `jaynes-cummings-iterated` 50, and no problem of the
benchmark more than 6 percent slower than in 0.8.0.

*Point to stop.* After M20: when it is less than 5 times as fast there, or counts steady states differently from the elimination away from the
edge of the tolerance, 0.8.0's solver stays.

*Risks.* The factors fill up when a system has many parts that all touch, as in a chain of spins. In floats no method can tell a very slow
relaxation from none, so a tolerance decides, as before.

### 1.0.0, review and freeze

*Adds nothing but LispWorks.* A full review of the code, the tests and the documentation, to find
what the milestones missed. Then the run on LispWorks and the fixes for it, and then the freeze.

*Milestone.* M19.

*Risk.* LispWorks may need changes in many places at once, since nothing will have run there before.
A fix inside the code goes in under the same interface, and all of CI runs again.

*The gate.* All of these have to hold:

1. The review is done, and each fault it found is fixed or listed.
2. The interface of 0.9.0, whose exported symbols are settled, came through the review and the fixes for
   LispWorks without a breaking change. If it didn't, there is a 0.10.0 first, and this point starts again.
3. Every exported symbol is documented and tested, and each branch that no test reaches is
   listed with its reason.
4. Every guarantee in the documentation has a test that has been shown able to fail.
5. SBCL passes in CI, and EigenLisp too if ME has come first. The result on each of the other
   Lisps is listed. The tests pass on LispWorks, in a run of this version with the fixes in it (D9).
   The comparison with the other libraries has been run on this version.
6. The optional tests pass with the versions of open-blackfire, hyperlattices and
   cl-photonic that are current then.

Nothing in the gate waits for anyone outside Colin's own projects. EigenLisp's libraries are
not in the gate either: 1.0.0 is complete with the linear algebra written here.

*How it was met,* on 2026-12-30:

1. The review of M19 read everything up to 0.8.0, and a second one the code and the tests of 0.9.0. Every fault that they found
   is fixed. Some runs of trajectories had taken 8 to 12 percent longer in 0.9.0 than in 0.8.0, with the same code. A
   [new measurement](docs/benchmarks.md#from-080-to-100) of both and of 1.0.0, in more rounds, doesn't show that: 0.9.0 and 1.0.0 take 3 to 8 percent less.
2. LispWorks needed no fix, so the interface is that of 0.9.0.
3. A [tool](tests/tools/reference.lisp) checks that each of the 167 symbols is documented. A search of the tests finds each
   of them used, but for nine names of classes. The test of the class diagrams reaches five of those. No test uses the names `control-problem`,
   `detector`, `measured-run` and `measurement-record`, only what makes and reads their objects. A check by hand found that these are of the class
   that the name says. The two branches are [listed](tests/README.md#branches-that-no-test-reaches).
4. 261 deliberate breaks are all noticed, and each of the 197 tests failed for at least one.
5. The [README](README.md#tested-on) lists the result on each Lisp. EigenLisp's ME hasn't come. The run on LispWorks was one of 0.9.0 and not of
   1.0.0 itself. It counts because the code and the tests are the same, and only the version number differs. The
   [comparison](docs/benchmarks.md#results-of-100) was run on this version, against the results of the other three that were kept from
   the versions named there. The [times](docs/benchmarks.md#times-of-100) of this version were measured only after its release, on the same day.
6. The optional tests pass with open-blackfire at c6dc835, hyperlattices at c5cd73b and cl-photonic at 43acae6.

### 1.1.0 to 1.6.0, speed again

*Why.* On one thread 1.0.0 is slower than the faster of the two Julia libraries in 41 of the 42 times on [the benchmark's page](docs/benchmarks.md#times-of-100)
that have one of theirs beside them. Both sides evaluate the generator about as often, so each evaluation here costs more. Small and sparse problems
lose most of their time before any solver starts.

*What a trial found,* outside this repository, on SBCL 2.7.0 and a processor with AVX-512. It compared the 40 times in which both sides do the same job.

| | Times | Which |
| --- | ---: | --- |
| Faster than both Julia libraries | 31 | 30 in the trial, and `jaynes-cummings-spectrum` 8 in 1.0.0 |
| Likely to be | 5 | `weak-coupling` 8 and 16, `jaynes-cummings-spectrum` 3, `chain-iterated` 3, `oscillator-steady` 100 |
| Doubtful | 4 | `particle` 20 and 40, `oscillator-trajectories` 50, `oscillator-iterated` 100 |

Trial code isn't a library. These releases have to show the figures again, and **none of them is promised**.
On other Lisps only the gains that need no vector code are to be expected. They haven't been measured there.

| Release | What changes | What the trial gained over 1.0.0 |
| --- | --- | --- |
| **1.1.0** | Checks and copies of arrays by typed loops. Iterated steady states from the numbers alone that they need | Building a problem: 2 to 7 times. Iterated steady states of the atom in a cavity: 2 to 7 times |
| **1.2.0** | Products in slices and blocks, portable and in vector code. The option of D17 | One evaluation: 4 to 7 times |
| **1.3.0** | A series of Faber polynomials for constant generators. A turning frame for driven ones. Only the numbers that the means need. The default of D18 | Following a state, with 1.2.0: 4 to 9 times |
| **1.4.0** | Jumps by maps made once. A photon source by steps of higher order. Chains by an iteration without factors. Small systems as one matrix | 2 to 100 times, by problem |
| **1.5.0** | Sparse factors made of dense blocks, in an order by nested dissection | `oscillator-steady` 100: 3 times |
| **1.6.0** | Dense products without waste, and several trajectories side by side | `particle` 40: 4 times, and not yet enough |

*Milestones.* M22 to M27, one for each release. Each has its own plan, which Colin approves before any code.

*Checked by.* The tests that there are, and the new code against the old: equal in rationals, and equal in floats bit by bit where the order of the operations
stays the same. Elsewhere they agree within the tolerance. Results and times against both Julia libraries and QuTiP, as for every release.

*Risks.*

- The series of 1.3.0 grows without bound when the region it is made for is too small. Its terms show that, so a check has to catch it and start again with a larger one.
- The dissection in the trial was made for a grid by hand. One for any system may be slower or cut less well.
- Vector code can be wrong on one processor only. The tests run it at each width that the machine has.

*Points to stop.* 1.5.0 and 1.6.0 stay out when their plans find no gain that is worth their code. The times that they aim at then stay behind the Julia
libraries, and the benchmark shows it.

*Done when* each release has published its times beside those of 1.0.0 and of the other libraries, whatever they are.

## Linear algebra, now and later

The library writes the linear algebra it needs, in portable Common Lisp. When EigenLisp, another
project of Colin's, has linear algebra in its standard libraries, this library moves to it and
drops its own. EigenLisp's libraries have no date, so **no release waits for the move**.

### What is kept apart now

- **One internal package,** `cl-oqs/matrices`, holds all of the linear algebra, from the storage and
  products of M1 to the iterative solvers of 0.4.0.
- **A written contract** gives the arguments, result, errors and guarantee of each function that the
  rest of the library may call. These are whole operations, such as a product or a solve. The rest
  never touches an entry of the stored form, and sees only this library's conditions.
- **The optimisers and the Runge–Kutta stepper** stay outside that package, since neither is linear
  algebra. EigenLisp's libraries are also to have solvers for ordinary differential equations, so the
  stepper may be able to move one day. That isn't part of ME.

### How the same tests check both

M1 writes a test suite for the contract. It runs against the code here, and later against EigenLisp's.
Products, unique solutions and exponentials are compared, exactly where they are rational. Factors and
eigenvectors aren't unique, so the tests check their properties. After the move the old code goes to the
tests as a reference. Apart from tests of the storage itself, the whole suite must pass unchanged.

### When it happens

The move is one pull request, ME in the build plan, between two releases. It starts when a released
version of EigenLisp's libraries passes the contract's tests on EigenLisp Core and on every other Lisp in
CI, and is at least as fast as the code here on Core. EigenLisp then joins CI as the main Lisp, and the
benchmark's reference figures are measured on it (D11). Times on the other Lisps are measured and
reported, and hold nothing up. A part that fails its tests stays here, and the rest can still move.

ME never runs during M18 or M19, so that the review reads code that isn't about to go. After 1.0.0 it goes
into a 1.x release: SemVer counts a new dependency behind an unchanged interface as compatible, if D4 kept
the storage internal. If the libraries never come, the code here stays.

### What isn't known

[EigenLisp's specification](https://github.com/EigenLisp/design-specification) plans portable libraries
under the MIT licence, with faster paths for EigenLisp Core and the same exact results on every Lisp. It
gives no dates, and no names or storage for linear algebra. That rationals are covered as well as floats is
Colin's plan, which it doesn't spell out.

## What 1.0.0 freezes

After 1.0.0, a change to any of these needs 2.0.0:

- the exported names of `cl-oqs` and `cl-oqs/control`, with their arguments, their values
  and the conditions they signal, and the three of the optional `cl-oqs/parallel`;
- the generic functions that a new kind of generator has to implement, and the relation of
  `evolution-generator` to `lindblad-generator`;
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
| Native linear algebra makes cl-grnm unnecessary | Claude's reading of his decision | **Disputed in part.** cl-grnm's source is a direct search with a little linear algebra to serve it, so a replacement for the search has to be written as well. |
| A new dependency behind the same interface needs no major version | Claude's | **Verified** in the questions and answers of SemVer 2.0.0. |
| The plan had no place for profiling and optimisation | implied by Colin's question | **Verified.** It had measurements only: in M3, M6, M11 to M13 as then numbered, and ME. |
| lparallel can be used here | Colin's condition on his choice | **Verified for five of the seven Lisps in CI,** by cl-photonic's tests. Not for CLISP or CMUCL. |
| QuTiP and the Julia libraries can check every release | implied by Colin's request | **Disputed in part.** None of the three has exact mode or exact channels, and only QuTiP has channels in Choi form or pulse shaping. |
| Steady states are slow because they work on full matrices | Claude's | **Disputed in part.** For the elimination that is 95 percent of the time. For the iteration it is 31 percent on the atom in a cavity with 100 levels, and most of the rest comes from taking 102 steps where 4 are enough. |
| A sparse solver can't tell whether a steady state is the only one | a question before D15 | **Disputed.** In the trial it counted as many as the elimination for 281 of 281 drawn systems. |
| The Julia libraries are faster than 1.0.0 | Colin's request to overtake them | **Verified.** 41 of 42 published times, and a new run of all of them on 2027-01-02. |
| The gap comes from more steps | a natural guess | **Disputed.** Counted on both sides, the evaluations differ by a fifth or less. |
| Fused multiply-add is worth an option | implied by Colin's request for one | **Verified in part.** A dense product is 1.3 times as fast with it, a whole run of the dense particle 1.1 times. |
| The later releases are independent enough to reorder | Claude's | **Partly verified.** It follows from what each milestone uses in this plan. No code exists to confirm it. |

Assumptions, for Colin to correct:

1. Six feature releases before 1.0.0 are wanted, and not a 1.0.0 straight after the core.
2. The Julia libraries to compare with are the two that the pitch names.
3. The features and tasks of M7 to M19 and of ME are a first cut. Each milestone's own plan may
   change them.
4. Ruling out cl-grnm means writing the direct search here, and not leaving out CRAB.
5. ME concerns this library only.
6. After ME the other Lisps stay in CI as they are now. Whether SBCL still has to pass beside
   EigenLisp is for ME's own plan.

## Not verified

- **1.1.0 to 1.6.0:** the trial ran on one machine and one Lisp. That LispWorks gains from the portable parts is inferred. LispWorks 8.1's manuals name no vector instructions, and
  nothing was run there. Three sources of the trial were checked for their titles only: Lawson (1967), George (1973), and Duff and Reid (1983).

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
- **The other libraries:** their sources were read and nothing was run. That a feature is in none of them
  rests on searches of those sources.
- **lparallel on CLISP and CMUCL:** taken from cl-photonic's documentation of 2026-12-26 and the sources of
  bordeaux-threads. Nothing was run again, and the later sources weren't tried on CMUCL.
- **The sites that Julia needs** come from its developers' forum and were not tested by an installation.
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
| Sparse factors | J. R. Gilbert and T. Peierls, *Sparse partial pivoting in time proportional to arithmetic operations*; P. R. Amestoy, T. A. Davis and I. S. Duff, *An approximate minimum degree ordering algorithm*; Y. Saad, *ILUT: a dual threshold incomplete LU factorization* | No preprint. SIAM J. Sci. Stat. Comput. 9, 862 (1988); SIAM J. Matrix Anal. Appl. 17, 886 (1996); Numer. Linear Algebra Appl. 1, 387 (1994). The journal details were checked on 2026-12-28; the papers weren't read again |
| A series for open systems in time | W. Huisinga, L. Pesce, R. Kosloff and P. Saalfrank, *Faber and Newton polynomial integrators for open-system density matrix propagation* | Also a report of the Zuse Institute Berlin, SC 98-29, not compared with print. [J. Chem. Phys. 110, 5538 (1999)](https://doi.org/10.1063/1.478451) |
| A turning frame for driven systems | J. D. Lawson, *Generalized Runge-Kutta processes for stable systems with large Lipschitz constants* | No preprint. [SIAM J. Numer. Anal. 4, 372 (1967)](https://epubs.siam.org/doi/10.1137/0704033). Not read |
| Sparse factors with dense blocks | A. George, *Nested dissection of a regular finite element mesh*; I. S. Duff and J. K. Reid, *The multifrontal solution of indefinite sparse symmetric linear equations* | No preprint. SIAM J. Numer. Anal. 10, 345 (1973); ACM Trans. Math. Softw. 9, 302 (1983). Not read |
| Diffusive trajectories with imperfect detectors | P. Rouchon and J. F. Ralph, *Efficient quantum filtering for quantum feedback control* | [arXiv:1410.5345v2](https://arxiv.org/abs/1410.5345v2), Phys. Rev. A 91, 012118 (2015). Passages read; match not determined |
| Bloch–Redfield equations and positivity | R. Hartmann and W. T. Strunz, *Accuracy assessment of perturbative master equations* | [arXiv:1906.02583v3](https://arxiv.org/abs/1906.02583v3), Phys. Rev. A 101, 012103 (2020). Abstract read; match not determined |
| Steppers in Kraus form | Y. Cao and J. Lu, as in the pitch | Table of methods read as well |
| Figures for the benchmark | [QuantumOptics.jl-benchmarks](https://github.com/qojulia/QuantumOptics.jl-benchmarks), branch `results-v0.4`; the source of its [site](https://github.com/qojulia/QuantumOptics.jl-website); [the scripts and results](https://github.com/albertomercurio/QuantumToolbox.jl-Paper-Figures) at 0b4057b of A. Mercurio and others, as in the pitch | |
| What the other libraries cover | The sources of [QuTiP](https://github.com/qutip/qutip) at 6c23714, [qutip-qtrl](https://github.com/qutip/qutip-qtrl), [QuantumOptics.jl](https://github.com/qojulia/QuantumOptics.jl) at 6e79115 and [QuantumToolbox.jl](https://github.com/qutip/QuantumToolbox.jl) at 5823126 | |
| Where lparallel loads | cl-photonic's CI and documentation; [bordeaux-threads](https://github.com/sionescu/bordeaux-threads) at f64f99d; Quicklisp's release index | |
| The sites that Julia needs | A post on [Julia's forum](https://discourse.julialang.org/t/changes-to-pkgservers-storage-backend/112378) about its package servers | |
| What is in Quicklisp | The release index of the dist of 2026-12-26 | |
| What EigenLisp's libraries are to be | [EigenLisp's design specification](https://github.com/EigenLisp/design-specification/blob/d7fe24d3573aa9847fd259d7c6abb245fb9be6cf2eb28149885ec44aab430ae5/plan/phases/4-libraries.md) at d7fe24d of 2026-12-27: phase 4, dependencies, decisions and the notes on numerical libraries | |
| What a new dependency means for a version | [Semantic Versioning 2.0.0](https://semver.org/), the question on updating one's own dependencies | |

Colin's own libraries were read on their main branches on the same day: open-blackfire 0.7.0,
cl-photonic 0.8.0, hyperlattices 2.4.0, and the plans of cl-dmrg and cl-fermion.

## About this roadmap

Written by Claude (Anthropic), who also ran the trials. "the Phoeron" Colin J.E. Lupton orchestrates and
maintains the project, and made the decisions listed here.
