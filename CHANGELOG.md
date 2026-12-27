# Changelog

Versions follow [Semantic Versioning 2.0.0](https://semver.org/). Below 1.0.0 any release may change the interface, except as
the [stable surface](README.md#stable-surface) promises.

## 0.1.0

The first release.

- Spaces and their operators: ladders of levels, oscillators, spins, products of them, and partial traces.
- Generators in Lindblad form, with coefficients and rates that can change in time, or from a Hermitian matrix of
  coefficients. In rationals when the input is rational. Other kinds of generator by one method.
- Evolution by adaptive Runge-Kutta steps of order 5, and by exponentials of order 4 without a commutator, which keep every
  state positive.
- Steady states by one elimination, exact for exact generators, which says so when there is more than one.
- Quantum trajectories, each of which can be made again alone, and their means with standard errors.
- Channels as matrices, Choi matrices and weighted Kraus matrices, their fidelities, and exact rational channels with a bound on
  what the rounding changed.
- Entropy, trace distance and fidelity of states.
- A benchmark, and a comparison with QuTiP, QuantumOptics.jl and QuantumToolbox.jl.
