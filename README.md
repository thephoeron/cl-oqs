# CL-OQS

**Read It as "CLOQS", and Pronounce It "Clocks"**

*or, Lindenblatt: The Leaf That Left One Spot Open to the World*

*or, rho-dot: The Left-Hand Side of the Master Equation*

*and Never, under Any Reading, a Binding to Open Quantum Safe's Cryptography Library*

A planned portable library of open quantum systems for Common Lisp: small
quantum systems that lose energy and coherence to their surroundings while
they evolve. It puts a clock inside the gate. Where a circuit simulator
applies noise between ideal gates, this library is to work out what the
noise does while the pulse is still playing.

**Status: planned. No code yet.**

- [PITCH.md](PITCH.md): the approved pitch, with the design, scope,
  feasibility trials, portability approach, assumptions and the sources
  checked so far.
- [ROADMAP.md](ROADMAP.md): every release up to a stable 1.0.0, with what each
  adds, risks and has to show, and the decisions still open.
- [BUILD-PLAN.md](BUILD-PLAN.md): the implementation plan as milestones,
  features and tasks.
- [SURVEY.md](SURVEY.md): the novelty survey (metadata only) of prior art
  in Common Lisp and other languages.

## What v0.1 is to do

- **Master equations** of the Lindblad form, with Hamiltonians that can
  change in time.
- **Quantum trajectories**, where pure states evolve and jump at random, and
  any one run can be repeated from its seed.
- **Steady states**, exactly in rationals when the input is rational.
- **Noise channels** of a driven gate, also as exact rational weights and
  matrices, the form that
  [open-blackfire](https://github.com/thephoeron/open-blackfire) takes.

Two-time correlations, pulse shaping, larger systems, threads, measured systems
and weakly coupled baths are planned for the releases after it. Long chains that
are too large to keep whole belong in
[cl-dmrg](https://github.com/thephoeron/cl-dmrg).

## About this library

The pitch, survey, roadmap and build plan were written by Claude (Anthropic).
"the Phoeron" Colin J.E. Lupton <thephoeron@protonmail.com> chose the idea,
named the library and approved the pitch, and orchestrates and maintains the
project.

## License

MIT. See [LICENSE](LICENSE).
