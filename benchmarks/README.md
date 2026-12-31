# Local performance checks

With Crystal 1.22 or newer, from the repository root, build once and pass any subset of the tab-separated cases on standard input.

```sh
crystal build --release benchmarks/run.cr -o /tmp/measure
/tmp/measure < benchmarks/cases.tsv
head -n 10 benchmarks/cases.tsv | /tmp/measure
```

Columns are operation, fixture, scale and expected CRC32 of the result summary.
Omit the checksum when exploring a new input. The runner appends median nanoseconds
and GC-allocated bytes per operation over five warmed batches. Fixture generation
and checksumming are outside the timed region. Allocation counts are approximate
and exclude native allocations. They do not measure peak resident memory.

For comparisons build the same runner against both revisions with the same compiler
and dependencies, run on an idle machine and repeat noisy cases. Checksums flag
changes in the measured result and supplement the full spec suite.

Scale counts results for a driver with 128 rules. Queries return grouped counts or match totals over repeated, varied, missing, indexed and explicitly leveled results.

Rule lookup cases vary the descriptor count and the relationship of a reference to its candidate parent. They check match totals, resolved IDs and effective severity.

Use `--fixed` to run exactly 100 operations per case in a single batch.
This mode reports the mean per operation and is intended for whole-process measurements.
Without that flag the runner uses warmed batches as described above.

Nested reference cases check resolved IDs, levels, counts and filters for explicit and inherited reference fields. Scale counts results in one run.
