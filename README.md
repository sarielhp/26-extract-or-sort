# Sequence extraction in Julia

Given n comparable keys, report disjoint nondecreasing subsequences of exactly k entries and sort all unused positions. We allow zero groups. Maximal extraction additionally requires that the unused positions in input order contain no further such subsequence. The Julia implementation and all tests are available under the [MIT license](LICENSE).

[Results by input](results/tables.md) · [Per-input medians and quartiles](results/summary.csv) · [Raw measurements](results/timings.csv) · [Correctness checks](results/checks.txt)

## Findings

**Try simple stacks first for small k on random permutations.** At 98,304 entries, they took 1.35 ms for k = 8 against 6.42 ms for a complete comparison sort. They grouped 99.91% of the entries using 4.37 key comparisons per entry. The two maximal methods both took about 2.96 ms. The timing advantage depends on the input and on the size relative to k.

These are warm elapsed times in milliseconds on random permutations of 98,304 integer keys. Each cell is the median of the seven-call medians for three permutations. The two rightmost algorithms give a maximal family. Sorting alone is a legal baseline for the ordinary problem.

| k | Sort | Stacks | Tree | Packets | Tuned | Sequential | Balanced |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 2 | 6.431 | 0.863 | 0.810 | 2.876 | 2.790 | 1.196 | 1.226 |
| 3 | 6.390 | 1.033 | 1.262 | 3.641 | 3.633 | 1.630 | 1.598 |
| 4 | 6.420 | 1.129 | 1.604 | 4.403 | 3.761 | 1.837 | 1.859 |
| 8 | 6.421 | 1.351 | 2.683 | 7.435 | 7.106 | 2.966 | 2.964 |
| 16 | 6.431 | 1.809 | 4.271 | 6.432 | 7.643 | 4.614 | 4.609 |
| 32 | 6.418 | 7.013 | 9.599 | 6.415 | 7.275 | 11.149 | 10.402 |

* **The input matters.** At k = 16 with perfectly groupable increasing runs in decreasing ranges, stacks took 0.87 ms. Shorten the runs by one, keeping n fixed, and stacks took 8.30 ms against 1.08 ms for sorting. In the second case no group exists. Stacks repeatedly rescan the interiors.
* **The crossover moves with n.** On the single larger random permutation of 589,824 entries at k = 32, stacks took 19.74 ms against 46.77 ms for sorting. On the smaller permutation of 12,288 entries the corresponding times were 3.89 and 0.63 ms. Do not extrapolate a universal best k from these samples.
* **The maximal variants are close on many inputs.** On the 98,304-entry short-run case at k = 32, balanced restoration took 24.33 ms against 29.89 ms sequentially. On the wrapped input at the same size the order reversed, at 6.14 and 4.88 ms. Restoring sets in different orders can also change which groups are found.
* **Data movement matters.** At k = 32 on the main random inputs, the tree used 26.63 key comparisons per entry against 40.06 for stacks, yet took longer. At k = 8, sort, stacks and balanced restoration allocated roughly 12, 33 and 49 bytes per entry respectively. These figures measure cumulative allocation during each call. Peak resident memory was not measured.

### The first possible packet group

The printed algorithm begins processing packets at **8k⁴** entries, but can only form a group at **8k⁵**. Each chain takes at most one packet from each full block. A partial block is set aside, and recursive calls only get smaller. Thus below k full blocks the algorithm must eventually sort every position. Increasing input achieves the threshold. With k complete increasing blocks every packet of the next block extends a distinct chain, and the last block completes all the groups. We checked both sides of that boundary up through k = 16 (8,388,608 entries).

At k = 8 and n = 98,304 the printed algorithm handles three full blocks and groups nothing. The tuned width of eight groups 49.15% on the main random inputs. At k = 16 and 32 the printed method invokes its sorting base case immediately at that n. Timing differences from sorting in those rows are noise. The tuned method also lacks k full blocks there. Across all 78 main-suite inputs the printed method used the base case immediately on 26 and returned no groups on 47, including inputs without a possible group.

## Running the code

Use Julia with QuickEnv available. All other imports are standard libraries. Run from this directory.

```sh
julia --threads=1 --check-bounds=yes test.jl
julia --threads=1 --check-bounds=yes reference.jl
julia --threads=1 benchmark.jl suite
julia --threads=1 summarize.jl
```

The suite uses the saved [widths](results/widths.csv). Running `julia --threads=1 benchmark.jl` without an argument retunes and then benchmarks. The `pilot` argument only retunes. These commands replace the corresponding CSV files. The summarizer checks sample counts, matched input sets, packet base cases and deterministic counters before producing the tables. The findings above describe the archived run.

```julia
using QuickEnv
include("Extraction.jl")
using .Extraction

x = [1,9,2,8,3]
out = extract(x,3,:balanced)
groups = collect(Iterators.partition(out.groups,3))
left = x[out.remainder]
same, counts = measured(x,3,:balanced)
@assert same == out
```

Use a one-based Julia `Vector` of keys ordered by `isless` and an `Int` k ≥ 2. The input is unchanged. Groups are consecutive chunks of k one-based positions in a flat vector. The remainder lists unused positions in stable key order. A comparison uses one key test, reversing the operands and negating the result when the earlier position wins ties. When k exceeds n all methods sort directly.

| Method | Implementation |
|---|---|
| `:sort` | Julia comparison MergeSort on positions with the same tie rule as every other method |
| `:stacks` | §5 linear search and successive reverse merges |
| `:tree` | §6 tree of minimum tops and pairwise merges |
| `:packets` | §§2–4 with k² entries per packet and 8k² packets per block |
| `:tuned` | Same deferrals and recursion with adjustable entries per packet, e.g. `extract(x,k,:tuned; width=4)` |
| `:sequential` | §8 tree-based forward rounds, reverse chronological restoration, fresh binary search after each deletion pass |
| `:balanced` | §8.1 same forward rounds, blocks of k rounds, balanced restoration and downward rank searches |

The adjustable width defaults to two in the API. The benchmark passes its chosen width explicitly. The proof of constant scan work per entry uses width k². We make no uniform optimal-time claim for the tuned variant.

The optional §6 operation is available as `batch_merge(supply,x,k; tree=true)`. The callback receives a read-only-by-convention view of one batch of grouped positions and returns any subset in key order. Equal keys may appear in either order. The function returns the ordinary output and the augmented list separately. It is tested separately and excluded from the main timings because its extra input is application-dependent.

## How the measurements work

Julia 1.13.4 on an AMD Ryzen 7 5700G with one Julia computation thread. See [run record](results/environment.txt). The operating system was shared. No core pinning or frequency control was used.

1. Generate data outside the timer using seeded Xoshiro. Each method sees the identical input. The main suite uses k in {2,3,4,8,16,32}, nine families, three random seeds at the middle size and one permutation at each additional size. Family names are defined in [cases.jl](cases.jl). Ties use 16 values. Nearly sorted inputs receive ⌊n/100⌋ random swaps. Perfect and short runs have lengths k and k−1 in decreasing key ranges, with a possible short final run for the latter. Layers use decreasing runs with increasing key ranges and recurring singletons. Wrapped inputs interleave successively larger descending keys into the §8 example.
2. Collect comparison counts, forward scans, visits, packet levels, deferrals and rank reductions in a separate execution. Validate the result. Run the uninstrumented specialization on the same input, check equality and discard a call through the timing harness. Julia specializes the uninstrumented path on `nothing`.
3. Shuffle the order of the methods in each repetition. Use Julia's `@timed` for a complete fresh call including output and workspace allocation. Reject samples reporting compilation or recompilation. Verify each returned result after stopping the timer. Leave GC enabled and include its cost. Of 3,822 main-suite samples, 1,041 recorded some GC time. Repeat counts describe measurement noise on the same inputs, not 3,822 independent permutations.
4. The [pilot](results/pilot.csv) used separate seeds and 65,536 entries. Candidate widths were powers of two from 1 through 16 that let at least one block fit. For each k we minimized geometric mean elapsed time across random, tied, nearly sorted and short-run inputs, using five samples per case. This optimizes time alone. The pilot permits widths giving fewer than k full blocks.

The raw CSV records time and GC in milliseconds, allocated bytes, primitive key comparisons and the number of grouped entries. Scans count forward rounds or packet scans over all recursive levels. Visits count individual positions for stacks and packet records for packets. Levels count non-base packet calls. Deferred entries count again each time they recurse. Reductions count height-lowering passes. The summary adds time quartiles and counts samples with GC.

## Correctness

[Tests](test.jl) check exact coverage, disjointness, both orders in each group, stable remainder order, input preservation and maximality. Small residuals use quadratic dynamic programming on raw keys. Larger ones use a separate longest-subsequence test. Every ternary word through length nine is tested for k = 2 through max(2,n), totaling 221,440 input/k pairs for each method. The additional checks include 909 structured and boundary cases, 84 independent comparator-count checks, packet recursion, the literal stack visit identity, batch merges, large k, strings and floating-point special values. The floating-point tests follow Julia's total order.

[Cross-checks](reference.jl) run the original checks and use the paper's validator for all six extraction methods on 108 further cases. Both ordinary stacks and both packet methods also match the reference outputs position for position. The maximal reference programs stop the forward phase early below k entries. Different legal maximal families are possible, so we check their specification independently. The performance experiments are evidence for these implementations on these inputs, without implications for the worst-case proofs.
