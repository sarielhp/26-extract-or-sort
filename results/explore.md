# How large an input fits in a minute?

[Permutations](explore.csv) · [Other inputs](explore-inputs.csv) · [Timeouts](explore-limits.csv) · [Width pilot](explore-pilot.csv) · [Driver](../explore.jl) · [Earlier medians](large-summary.csv)

At **k = 64**, simple stacks processed a permutation of **one billion** keys in **42.14 seconds**. They formed 15,624,428 groups and sorted the remaining 36,608 keys. The call allocated 33.0 GB in total, in addition to the 8.0 GB input. This is why we stopped at a billion on this shared 62 GiB host. The allocation column in the CSV measures cumulative allocation. We did not measure peak memory.

## Largest completed inputs at k = 64

We used the earlier results to choose the first method, then sized the large trials using the observed seconds per entry. These are the largest sizes we tried successfully. The experiment does not locate exact cutoffs. Only rows with the same n use the same permutation.

| Method | Keys | Seconds | Keys left to sort |
| :--- | ---: | ---: | ---: |
| Stacks | 1,000,000,000 | 42.14 | 36,608 |
| Tree | 600,000,000 | 49.86 | 36,864 |
| Balanced | 500,000,000 | 47.02 | 3,648 |
| Sequential | 500,000,000 | 47.22 | 5,632 |
| Sort | 240,000,000 | 45.56 | 240,000,000 |
| Standard packets, width 4,096 | 240,000,000 | 54.04 | 240,000,000 |
| Tuned packets, width 2 | 40,000,000 | 37.43 | 21,245,952 |

At half a billion keys, both maximal methods finished within 0.2 seconds of each other. The order of restoration matters for coverage. Balanced left 1,984 fewer keys on this permutation.

## Comparing methods on the same permutations

Elapsed seconds at k = 64. Each new cell is one warm observation. The Sort column reuses the earlier three-call median on the identical permutation. Standard packets also invoke that exact sort at all three sizes. We skip those redundant calls.

| Keys | Sort | Stacks | Tree | Sequential | Balanced | Tuned packets |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1,000,000 | 0.088 | 0.196 | 0.167 | 0.198 | 0.184 | 0.260 |
| 10,000,000 | 1.323 | 0.633 | 0.935 | 1.083 | 1.045 | 10.890 |
| 100,000,000 | 18.058 | 4.920 | 8.972 | 9.748 | 9.878 | — |

Full sorting wins on a million keys. At ten million, simple stacks take less than half the sorting time. At a hundred million the ratio is 3.67 to 1. The number of survivors helps explain the change. Stacks and Tree leave 36,352, 36,352 and 36,224 keys respectively as n increases by a factor of 100. At a hundred million, Sequential and Balanced guarantee maximality and leave 5,568 and 3,520 keys.

For standard packets, one full block needs 8k⁴ = 134,217,728 entries. A group needs at least k blocks, or 8,589,934,592 entries. The separate k = 64 pilot chooses width 2 over width 1, the two widths that fit on the same 65,536-key pilot inputs as in the original protocol. This brings the minimum size for a group down to 4,194,304. At ten million keys the tuned method still groups only 214,272 entries. We skipped the hundred-million-key run because ten times the ten-million-key timing already exceeds a minute.

## Doubling k changes the ranking

Elapsed seconds at k = 128. Tree beats Stacks on all three inputs. Sorting the whole permutation is faster than either method at a million and ten million keys. On a hundred million, all four stack methods beat full sorting. The Tree time is about 70% of the earlier sort median.

| Keys | Sort | Stacks | Tree | Sequential | Balanced | Packets, width 2 |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1,000,000 | 0.088 | 4.586 | 1.747 | 2.178 | 1.814 | 0.178 |
| 10,000,000 | 1.323 | 7.163 | 3.174 | 3.692 | 3.206 | 6.517 |
| 100,000,000 | 18.058 | 14.303 | 12.620 | 13.972 | 13.531 | — |

At a hundred million keys Stacks and Tree leave 320,640 positions. Sequential leaves 25,216 and Balanced leaves 16,640. The width-2 experiment carries over the choice for k = 64. Even width 1 needs 131,072 keys for one full block at k = 128, so the previous pilot size no longer works. Width 2 needs at least 33,554,432 keys to extract a group. We skipped the hundred-million-key width-2 trial after the ten-million-key call took 6.52 seconds.

## At k = 256 and 512 the input matters

At **k = 256 on ten million distinct random keys**, Tree took 58.48 seconds, about 44 times the earlier sorting median. It returned 29,290 groups covering 7,498,240 positions and sorted the remaining 2,501,760. On ten million independent draws from 16 values, Tree took 1.16 seconds and left only 3,200 positions.

### Random permutations

Times are seconds. The entries marked “cutoff” are lower bounds. A dash means we skipped the call. The two 40-million rows share a single new sort. The smaller sizes reuse earlier sort medians, and the million-key Tree cutoff for k = 256 also comes from the preceding round.

| Keys | k | Sort | Tree | Packets, width 2 |
| ---: | ---: | ---: | ---: | ---: |
| 1,000,000 | 256 | 0.088 | 8.815 cutoff | same as Sort |
| 1,000,000 | 512 | 0.088 | 8.815 cutoff | same as Sort |
| 10,000,000 | 256 | 1.323 | 58.477 | 4.917 |
| 10,000,000 | 512 | 1.323 | — | 3.618 |
| 40,000,000 | 256 | 6.373 | — | 36.836 |
| 40,000,000 | 512 | 6.373 | — | 22.410 |

Both million-key Tree runs reached the 100× sorting limit. With only 1.52 seconds to spare at ten million and k = 256, we skipped the larger Tree trials, including k = 512 at ten million. The maximal variants share the tree scan, and direct scanning was already slower at k = 128. These skips are estimates of cost. We did not time out those methods.

Standard packets use full sorting at all the sizes above. Width 2 needs 16k³ positions to have enough blocks for one group. This is 268,435,456 positions at k = 256 and 2,147,483,648 at k = 512. **All four timed packet calls formed zero groups.** At forty million positions the larger k gives just nine full blocks, versus 38 for the smaller k.

### Ties and nearly sorted keys

The implementation breaks ties by position. The tied input uses independent uniform draws from 1 through 16. The nearly sorted input starts in increasing order and undergoes n/100 random swaps. The sort times in this table are earlier medians on the identical inputs. The new calls are single observations in seconds.

| Input | Keys | k | Sort | Stacks | Tree | Sequential | Balanced | Tree survivors |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Ties | 1,000,000 | 256 | 0.038 | 0.128 | 0.136 | 0.140 | 0.144 | 3,648 |
| Ties | 1,000,000 | 512 | 0.038 | 0.316 | 0.238 | 0.250 | 0.242 | 7,232 |
| Ties | 10,000,000 | 256 | 0.591 | 1.241 | 1.161 | 1.255 | 1.253 | 3,200 |
| Ties | 10,000,000 | 512 | 0.591 | 2.126 | 1.341 | 1.489 | 1.469 | 7,296 |
| Nearly sorted | 1,000,000 | 256 | 0.019 | 0.090 | 0.052 | 0.055 | 0.056 | 64 |
| Nearly sorted | 1,000,000 | 512 | 0.019 | 0.188 | 0.073 | 0.084 | 0.084 | 576 |

At k = 512 on ten million tied keys, Sequential and Balanced guarantee maximality and leave 4,736 and 3,712 positions respectively. On the nearly sorted input all four methods leave 576 at k = 512 and 64 at k = 256.

**Largest input for both k values.** We ran Tree on a shared input of 400 million draws from 16 values. At k = 256 it finished in 46.87 seconds and left 3,840 keys. At k = 512 it finished in 49.42 seconds and left 7,168 keys. A single warm full sort took 36.63 seconds. Tree grouped more than 99.998% of the positions in both trials, yet sorting alone was faster.

## Protocol and reproduction

We used Julia 1.13.4 on a shared AMD Ryzen 7 5700G with one computation thread. The default input is a permutation of 64-bit integers generated by Xoshiro with seed n + 9101, matching the earlier [large tests](large.md). Ties and nearly sorted keys use n + 9102 and n + 9105. We ran only new combinations. The driver warms each method on a separate input, requests a full garbage collection, then times one call including workspace allocation and any garbage collection during extraction. It rejects compiler activity. Outside the timer it checks coverage, order inside each group and the sorted remainder. It also checks maximality for Sequential and Balanced. The pilot separately follows the original five-call protocol.

The target limit for a timed extraction is 60 seconds or 100 times the fastest known time on that input and k, whichever is smaller. At one million distinct random keys the earlier sort median gives 8.815015 seconds. At ten million the permutation limit is 60 seconds and the tied-input limit is 59.1255081 seconds. We skip cases likely to exceed the budget. A Linux wall-clock alarm terminates the driver if a call reaches the limit. Each completed row is flushed after validation. Input generation, warm-up and checks take additional time.

Run from the implementation directory on 64-bit Linux. Each job has the form `n:k:method:width:limit_seconds`. The last field is optional and can carry a tighter bound from another process. The driver also tracks the fastest call for each pair within the current process. A width of zero indicates a method without packets. These commands reproduce the width selection and four observations.

```sh
julia --threads=1 explore.jl pilot64
julia --threads=1 explore.jl 1000000:64:stacks:0:8.815015 10000000:64:stacks:0
julia --threads=1 explore.jl --family=ties 10000000:512:tree:0:59.1255081
julia --threads=1 explore.jl --family=nearly 1000000:256:tree:0:1.9306229
```

The [permutation CSV](explore.csv) and [other-input CSV](explore-inputs.csv) give the arguments for every successful observation. The driver writes data rows to standard output and progress to standard error. When combining families, prefix each row with the family name as in the other-input CSV. Use a separate file for any new measurements. The largest calls require tens of GB of free RAM.
