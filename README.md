# Sequence extraction in Julia

Given n comparable keys, report disjoint nondecreasing subsequences of exactly k entries and sort all unused positions. We allow zero groups. Maximal extraction additionally requires that the unused positions in input order contain no further such subsequence. The Julia implementation and all tests are available under the [MIT license](LICENSE).

## Extracting Subsequences and Sorting the Remainder

[Paper](https://sarielhp.github.io/ai_zone/26/sequence_extract/) · [PDF](https://sarielhp.github.io/ai_zone/26/sequence_extract/v1/paper.pdf) · [DOI](https://doi.org/10.5281/zenodo.25479439)

The paper's first public release uses the measurements in `results/v18/`. The directory name records the manuscript version used for the experiments.

[Results by input](results/v18/tables.md) · [Per-case medians and quartiles](results/v18/summary.csv) · [Restoration alone](results/v18/restore-summary.csv) · [Checks](results/v18/checks.txt)

On the 100-million-key permutation at k = 8, Stacks took 2.92 seconds, Chunks 7.60, Queues 7.64 and Sort 17.97. Queues reduced the Chunks remainder from 39,616 entries to 176 with exactly the same key comparisons. Stacks left 112 entries on this input. Of these four methods only Queues guarantees maximality.

The six main columns compare `:sort`, `:pairing`, `:stacks`, `:tree`, `:chunks` and `:queues`. The extra `:ranks` column uses the previous maximal algorithm. All methods use the same stable order on input positions. Both maximal methods start with exactly the same ordinary solution and use only integer labels during restoration. The queues reuse links as heads leave, and adjacent lists share flat storage throughout a balanced merge.

```julia
using QuickEnv
include("Extraction.jl")
using .Extraction

x = [1,9,2,8,3]
ordinary, a = measured(x,3,:chunks)
maximal_output, b = measured(x,3,:queues)
@assert a.comparisons == b.comparisons
groups = collect(Iterators.partition(maximal_output.groups,3))
left = x[maximal_output.remainder]
```

The core API accepts a one-based vector, an integer group size of type `Int` and a method symbol. It returns flat groups of positions followed by a separate vector of unused positions in stable key order. See [Extraction.jl](Extraction.jl), [pairing.jl](pairing.jl), [chunks.jl](chunks.jl) and [queues.jl](queues.jl).

| Method | Operation |
|---|---|
| `:pairing` | Recurse on right endpoints and then on unused left endpoints. Fill each group from right to left. |
| `:chunks` | Sort blocks of 2k³ entries, scan chunks of k entries and merge saved rows. |
| `:queues` | Keep the ordinary groups and compute ranks once per balanced merge. Move skipped heads directly to the next queues. |
| `:ranks` | Use the same balanced merges and rebuild exact ranks after each deletion pass. |
| `:narrow` | Run ordinary chunks with `width=p` entries per chunk and 2k² chunks per block, for 1 ≤ p ≤ k. |

In the width experiment the minimum size for a group is 2pk³. Having k full blocks is necessary and can still yield zero groups. At width p the bound for ordinary extraction is O(n log k + nk/p). The default paper method uses p = k. The width experiment retimes that case separately for comparison. We use the name `:narrow` only for this experiment. The historical `:tuned` method uses packets.

### Reproducing the measurements

From this directory with QuickEnv and Julia 1.13.4, run the following commands. Timing commands replace the matching CSVs under `results/v18/`. To check the saved data and regenerate just the summary and tables, run only the last command.

```bash
julia --threads=1 --check-bounds=yes test.jl
julia --threads=1 --check-bounds=yes check_implementation.jl
julia --threads=1 paper.jl baseline chunks widths
julia --threads=1 restoration.jl
head -1 results/explore.csv > results/v18/explore.csv
julia --threads=1 explore.jl {1000000,10000000,100000000}:{64,128}:{stacks,tree}:0 >> results/v18/explore.csv
julia --threads=1 paper_report.jl
```

The first two commands check correctness without running any benchmarks. [test.jl](test.jl) exercises all 12 methods on 221,440 ternary input and group-size combinations. [check_implementation.jl](check_implementation.jl) compares the exact outputs of Pairing, Chunks, Ranks and Queues against [reference implementations](reference/chunks/) on 270 additional inputs. It also checks that both maximal methods preserve the entire sequence of input-key comparisons made by Chunks.

The three panels run separately. Baseline includes Sort, Pairing, Stacks and Tree. Chunks includes ordinary and maximal extraction with the rank rebuild comparison through ten million keys. Widths uses the ten-million-key permutation for p = 1, 2, 4, 8 and k. Within each panel and input, a seeded shuffle determines the method and k order. We use one Julia computation thread on an AMD Ryzen 7 5700G and 64-bit integer keys. The system is shared. No core pinning or frequency control was used.

Each input uses Xoshiro with seed n + 9100 + the one-based family index in [cases.jl](cases.jl). The random permutation is shared across k. The script validates a counted full-size call, requests garbage collection and times three consecutive uninstrumented calls. Samples reporting compilation activity are discarded. Each returned output must exactly match the validated result. The timed region includes workspace, output and any garbage collection inside the call. Allocated bytes measure cumulative allocation, not peak memory. The calls estimate timing noise on one input. They do not sample multiple permutations.

The restoration experiment reuses one set of ordinary groups, sorted remainder and saved rows. It randomizes the order of the two methods in each of five repetitions, checking every result against full extraction. Copies of the input state are outside the timer. Assigning labels, building leaves, merging and filtering are inside. The large-group exploration records one checked warm call per case. The 60-second exploratory cap applies only to that driver.

The raw measurements are in [results/v18](results/v18). The counters record primitive key tests, slots scanned (including dead chunk slots), full-block phases, entries surviving each phase and deletion passes. The report checks the case grid, sample counts, seeds, thresholds, ordinary and maximal comparison counts and restoration remainders.

## Historical packet and stack experiments

The sections below describe the earlier benchmark suite and its separate data files. Section numbers refer to the earlier paper.

[Results by input](results/tables.md) · [Per-input medians and quartiles](results/summary.csv) · [Raw measurements](results/timings.csv) · [Correctness checks](results/checks.txt)

## Large inputs

**Simple stacks had the lowest median time on the random permutation of ten million keys for each k tested from 2 through 32.** For k = 8 they left 88 positions to sort and took 276 ms. The complete comparison sort took 1,323 ms. On increasing runs of seven in decreasing key ranges, sorting took 262 ms and stacks took 806 ms. The second input has no legal group.

The [larger-k experiments](results/explore.md) extend the tests to **one billion keys**. At k = 64 simple stacks handled that permutation in **42.14 seconds**, leaving 36,608 positions to sort. This exploratory series uses one warm call per case and a 60-second limit. The original median tables below are unchanged.

### Larger groups

On the **same 100-million-key permutation**, doubling k from 64 to 128 reverses the order of Stacks and Tree. At k = 256, changing ten million distinct keys to ten million draws from 16 values reduces the Tree time from 58.48 to 1.16 seconds.

Times below are **seconds**. Each new case uses one warm call. Sort reuses the median of three calls on the same input except at 400 million, where we timed it once. A dash marks a skipped call.

| Input | Keys | k | Sort | Stacks | Tree | Sequential | Balanced |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Permutation | 100,000,000 | 64 | 18.058 | 4.920 | 8.972 | 9.748 | 9.878 |
| Permutation | 100,000,000 | 128 | 18.058 | 14.303 | 12.620 | 13.972 | 13.531 |
| Permutation | 10,000,000 | 256 | 1.323 | — | 58.477 | — | — |
| Ties | 10,000,000 | 256 | 0.591 | 1.241 | 1.161 | 1.255 | 1.253 |
| Ties | 10,000,000 | 512 | 0.591 | 2.126 | 1.341 | 1.489 | 1.469 |
| Ties | 400,000,000 | 256 | 36.625 | — | 46.866 | — | — |
| Ties | 400,000,000 | 512 | 36.625 | — | 49.416 | — | — |

The [full report](results/explore.md) covers 68 completed calls, the packet widths and two [timeouts](results/explore-limits.csv). On a million distinct random keys, Tree reaches the 100× sorting limit at both k = 256 and k = 512. The [driver](explore.jl) and raw measurements for [permutations](results/explore.csv) and [other inputs](results/explore-inputs.csv) are included.

[Large-input tables](results/large.md) · [Per-case data](results/large-summary.csv) · Raw calls for [one million](results/large-6.csv), [ten million](results/large-7.csv), and [one hundred million](results/large-8.csv)

### Times on random permutations for k up to 32

Median milliseconds for complete calls. Each size uses the same permutation across all k and one shared sort measurement. Stacks and Tree choose the same groups. Packets uses width k². Tuned uses the pilot width, which also equals k² at k = 2. Sequential and Balanced guarantee maximality. Sorting alone solves the ordinary task on every input. It gives a maximal result only when no group exists.

| n | Input | k | sort | stacks | tree | packets | tuned | sequential | balanced |
| ---: | :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1,000,000 | random | 2 | 88.15 | 14.65 | 14.76 | 30.68 | 33.10 | 19.32 | 15.76 |
| 1,000,000 | random | 3 | 88.15 | 15.04 | 22.91 | 39.56 | 39.88 | 22.99 | 22.96 |
| 1,000,000 | random | 4 | 88.15 | 14.88 | 19.90 | 47.90 | 41.09 | 26.41 | 27.55 |
| 1,000,000 | random | 8 | 88.15 | 19.36 | 32.13 | 93.69 | 56.79 | 37.91 | 38.42 |
| 1,000,000 | random | 16 | 88.15 | 20.14 | 48.19 | 109.59 | 155.37 | 52.09 | 52.06 |
| 1,000,000 | random | 32 | 88.15 | 31.01 | 61.78 | 89.91 | 162.06 | 68.24 | 66.12 |
| 10,000,000 | random | 2 | 1323.17 | 229.37 | 231.37 | 428.97 | 432.05 | 357.25 | 337.86 |
| 10,000,000 | random | 3 | 1323.17 | 249.94 | 274.99 | 531.38 | 528.07 | 390.56 | 389.94 |
| 10,000,000 | random | 4 | 1323.17 | 255.52 | 301.97 | 591.75 | 536.47 | 415.62 | 417.00 |
| 10,000,000 | random | 8 | 1323.17 | 275.96 | 423.07 | 792.82 | 665.74 | 531.95 | 563.87 |
| 10,000,000 | random | 16 | 1323.17 | 319.80 | 564.25 | 2539.06 | 1016.54 | 659.89 | 665.21 |
| 10,000,000 | random | 32 | 1323.17 | 356.32 | 711.19 | 1764.43 | 3371.11 | 831.98 | 828.85 |
| 100,000,000 | random | 8 | 18057.94 | 2940.42 | 4351.69 | 7295.15 | 6508.14 | 5330.71 | 5329.28 |
| 100,000,000 | random | 16 | 18057.94 | 3195.89 | 5778.06 | 14258.12 | 7944.32 | 6675.99 | 6716.56 |

At **100 million** entries and k = 8, stacks took **2.94 seconds** against **18.06 seconds** for sorting, a factor of 6.14. The remainder sizes were 112 for stacks, 747,264 for packets, 95,232 for tuned packets, 56 for sequential restoration and 40 for balanced restoration. The two maximal times differed by less than 0.03%. At k = 16 the printed packet method grouped 76,595,200 entries, up from zero on the ten-million-entry permutation. The tuned method grouped 98,275,072.

### Changing the input at k = 8

The following medians use the same units and timing protocol. Ties are independent uniform integers from 1 through 16. The perfect and short cases consist of increasing runs in decreasing key ranges, of length eight and seven respectively. The short case may end in a partial run.

| n | Input | k | sort | stacks | tree | packets | tuned | sequential | balanced |
| ---: | :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1,000,000 | decreasing | 8 | 18.56 | 17.95 | 20.91 | 34.34 | 30.52 | 23.05 | 31.61 |
| 1,000,000 | increasing | 8 | 9.60 | 10.17 | 11.71 | 14.20 | 9.49 | 15.32 | 15.58 |
| 1,000,000 | layers | 8 | 13.13 | 7.50 | 11.99 | 15.54 | 13.42 | 15.10 | 14.97 |
| 1,000,000 | nearly | 8 | 19.31 | 10.70 | 19.26 | 18.34 | 17.17 | 18.32 | 20.93 |
| 1,000,000 | perfect | 8 | 16.71 | 9.48 | 15.36 | 25.89 | 31.37 | 17.84 | 17.76 |
| 1,000,000 | short_runs | 8 | 16.65 | 43.36 | 61.93 | 27.14 | 27.21 | 89.82 | 76.37 |
| 1,000,000 | ties | 8 | 38.23 | 20.23 | 35.16 | 41.22 | 38.73 | 39.02 | 40.18 |
| 1,000,000 | wrapped | 8 | 21.66 | 25.84 | 38.66 | 36.07 | 36.41 | 93.85 | 138.35 |
| 10,000,000 | short_runs | 8 | 262.47 | 806.39 | 992.91 | 501.30 | 518.57 | 1296.55 | 1271.34 |
| 10,000,000 | ties | 8 | 591.26 | 281.05 | 430.25 | 467.02 | 482.82 | 558.61 | 526.69 |

### Why the ranking changes

* **Repeated scans can be cheap.** At ten million random keys and k = 8, stacks made nine scans but visited just 10,000,228 positions in total. All scans after the first together cost 228 visits. The short-run input needed 39,999,994 visits. The sorting baseline benefited from the structured input too.
* **Time and coverage answer different questions.** For k = 16 on the ten-million-key permutation the paper's packet method found no group, even with 19 full blocks. The tuned width of 16 grouped 8,632,832 entries and lowered the time from 2,539 to 1,017 ms. At k = 32, tuning instead raised the time from 1,764 to 3,371 ms while increasing coverage from zero to 2,947,584 entries. A sufficient number of full blocks does not ensure that the packet intervals are separated.
* **Maximality has a visible effect.** At ten million keys and k = 32, stacks left 4,480 entries. Sequential and balanced restoration left 1,184 and 832 respectively. On the wrapped million-entry input at k = 8 both ordinary stacks and both packet algorithms found zero groups, while the maximal variants grouped 31,368 and 46,944 entries respectively.
* **Comparisons and allocations.** At ten million random keys and k = 8 the direct stack search used 4.37 comparisons per key, the tree 8.50, packets 16.06, and sorting 24.23. On short runs stacks used 10.86 comparisons per entry against 16.92 for sorting, yet allocated about 127 bytes per entry against 12. The [full tables](results/large.md) also report counts of scans, reductions and survivors.

### Protocol for large inputs

The large driver uses the same single-thread Julia 1.13.4 implementation and pilot widths as the smaller study below. We used one seed per size and family, including one shared permutation across k. This gives paired comparisons on identical inputs. Repeated calls measure timing variation on that input. They do not establish an average across permutations. The host was shared. Small differences, such as 229 ms versus 231 ms at k = 2 and ten million keys, may reflect timing noise.

Each process warms all seven paths on 589,824 entries and discards those calls. We shuffle the method/k combinations within an input, then process one combination at a time to bound live memory. For each combination we first run a separate instrumented call on the full input and validate its output. We request full garbage collection before the instrumented call and before the three timing calls. We leave collection enabled throughout timing. We take the median of three uninstrumented calls and reject any sample reporting compilation or recompilation. Each result must match the checked output exactly. Generation, validation and explicit garbage collection are outside the timer. The returned positions, all workspace allocation and any collection within a call are included.

We checked all seven methods at k = 2, 3, 4, 8, 16 and 32 on the million- and ten-million-entry permutations and at k = 8 and 16 on one hundred million entries. At k = 8 we also ran eight other families at one million and two at ten million. With shared sorting this gives 157 measured combinations and 471 timed calls. The largest size needs a 64-bit process and several GiB of available memory. Peak memory was not measured.

## Smaller-input study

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
* **Fewer comparisons can take longer.** At k = 32 on the main random inputs, the tree used 26.63 key comparisons per entry against 40.06 for stacks, yet took longer. At k = 8, sort, stacks and balanced restoration allocated roughly 12, 33 and 49 bytes per entry respectively. These figures measure cumulative allocation during each call. Peak resident memory was not measured.

### The first possible packet group

The printed algorithm begins processing packets at **8k⁴** entries, but can only form a group at **8k⁵**. Each chain takes at most one packet from each full block. A partial block is set aside, and recursive calls only get smaller. Thus below k full blocks the algorithm must eventually sort every position. Increasing input achieves the threshold. With k complete increasing blocks every packet of the next block extends a distinct chain, and the last block completes all the groups. We checked both sides of that boundary up through k = 16 (8,388,608 entries).

At k = 8 and n = 98,304 the printed algorithm handles three full blocks and groups nothing. With width eight, the tuned method groups 49.15% on the main random inputs. At k = 16 and 32 the printed method invokes its sorting base case immediately at that n. Timing differences from sorting in those rows are noise. The tuned method also lacks k full blocks there. Across all 78 main-suite inputs the printed method used the base case immediately on 26 and returned no groups on 47, including inputs without a possible group.

## Running the code

The core module uses Julia Base. The driver scripts use [QuickEnv.jl](https://github.com/sarielhp/QuickEnv.jl) and Julia standard libraries. The experiments used 64-bit Julia 1.13.4. The timing harness checks compilation fields provided by that version. From a checkout with QuickEnv available, run

```sh
# Correctness, including the bundled reference implementations
julia --threads=1 --check-bounds=yes test.jl
julia --threads=1 --check-bounds=yes reference.jl
julia --threads=1 --check-bounds=yes reference/trace.jl

# Rebuild the smaller benchmark tables using the frozen packet widths
julia --threads=1 benchmark.jl suite
julia --threads=1 summarize.jl

# One million and ten million, followed by an optional high-memory run
julia --threads=1 large.jl 6 7
julia --threads=1 report.jl 6 7
julia --threads=1 large.jl 8
julia --threads=1 report.jl
```

The arguments of `large.jl` are decimal exponents. Run just `large.jl 6` followed by `report.jl 6` for a quicker trial. The report uses the listed sizes, defaulting to all three. It verifies sample counts, the method grid, the comparison-sort fallback and the matching stack outputs' counts. It writes the per-case summary and the tables in `results/`. Running a benchmark **overwrites the corresponding CSVs**. To rebuild tables from the published data without running any timings, run only `summarize.jl` and `report.jl`.

Both drivers use the saved [widths](results/widths.csv). Running `julia --threads=1 benchmark.jl` without an argument retunes and then benchmarks. The `pilot` argument only retunes. Any retuning changes the inputs to both benchmarking scripts. The findings above describe the archived run.

### Using the algorithms

The historical drivers select `Extraction.LEGACY_METHODS` from [Extraction.jl](Extraction.jl), [stacks.jl](stacks.jl), [packets.jl](packets.jl) and [restore.jl](restore.jl). This preserves the original six extraction methods, the comparison-sort baseline, counters and the optional batch merge.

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

## Smaller-input timing protocol

Julia 1.13.4 on an AMD Ryzen 7 5700G with one Julia computation thread. See [run record](results/environment.txt). The operating system was shared. No core pinning or frequency control was used.

1. Generate data outside the timer using seeded Xoshiro. Each method sees the identical input. The main suite uses k in {2,3,4,8,16,32}, nine families, three random seeds at the middle size and one permutation at each additional size. Family names are defined in [cases.jl](cases.jl). Ties use 16 values. Nearly sorted inputs receive ⌊n/100⌋ random swaps. Perfect and short runs have lengths k and k−1 in decreasing key ranges, with a possible short final run for the latter. Layers use decreasing runs with increasing key ranges and recurring singletons. Wrapped inputs interleave successively larger descending keys into the §8 example.
2. Collect comparison counts, forward scans, visits, packet levels, deferrals and rank reductions in a separate execution. Validate the result. Run the uninstrumented specialization on the same input, check equality and discard a call through the timing harness. Julia specializes the uninstrumented path on `nothing`.
3. Shuffle the order of the methods in each repetition. Use Julia's `@timed` for a complete fresh call including output and workspace allocation. Reject samples reporting compilation or recompilation. Verify each returned result after stopping the timer. Leave GC enabled and include its cost. Of 3,822 main-suite samples, 1,041 recorded some GC time. Repeat counts describe measurement noise on the same inputs, not 3,822 independent permutations.
4. The [pilot](results/pilot.csv) used separate seeds and 65,536 entries. Candidate widths were powers of two from 1 through 16 that let at least one block fit. For each k we minimized geometric mean elapsed time across random, tied, nearly sorted and short-run inputs, using five samples per case. This optimizes time alone. The pilot permits widths giving fewer than k full blocks.

The raw CSV records time and GC in milliseconds, allocated bytes, primitive key comparisons and the number of grouped entries. Scans count forward rounds or packet scans over all recursive levels. Visits count individual positions for stacks and packet records for packets. Levels count non-base packet calls. Deferred entries count again each time they recurse. Reductions count height-lowering passes. The summary adds time quartiles and counts samples with GC.

## Correctness

[Tests](test.jl) check exact coverage, disjointness, both orders in each group, stable remainder order, input preservation and maximality. Small residuals use quadratic dynamic programming on raw keys. Larger ones use a separate longest-subsequence test. Every ternary word through length nine is tested for k = 2 through max(2,n), totaling 221,440 input/k pairs for each method. The additional checks include 909 structured and boundary cases, 84 independent comparator-count checks, packet recursion, the literal stack visit identity, batch merges, large k, strings and floating-point special values. The floating-point tests follow Julia's total order.

[Cross-checks](reference.jl) run the original checks and use the paper's validator for all six extraction methods on 108 further cases. Both ordinary stacks and both packet methods also match the reference outputs position for position. The maximal reference programs stop the forward phase early below k entries. Different legal maximal families are possible, so we check their specification independently. The performance experiments are evidence for these implementations on these inputs, without implications for the worst-case proofs.
