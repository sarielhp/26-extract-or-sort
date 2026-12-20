using QuickEnv
using Random
using Statistics
include("benchmark.jl")

# Same pilot as benchmark.jl restricted to k=64. Only widths 1 and 2 fit.
function pilot64()
    loss = zeros(2)
    println(HEADER)
    for (j, f) in enumerate((:random, :ties, :nearly, :short_runs))
        seed = 71800 + 6400 + j
        x = instance(f, 65536, 64, seed)
        med = bench!(stdout, x, 64, f, seed, [(:tuned, 1), (:tuned, 2)], 5)
        for p in 1:2
            loss[p] += log(med[:tuned,p])
        end
    end
    println(stderr, "pilot k=64 width=", argmin(loss))
end

# One exploratory observation per new case. Linux's real-time alarm can
# interrupt a tight loop even if it does not yield to the Julia scheduler.
function alarm(seconds)
    sec, us = divrem(ceil(Int, seconds * 1_000_000), 1_000_000)
    spec = Ref((0, 0, sec, us))
    status = ccall(:setitimer, Cint, (Cint, Ref{NTuple{4,Int}}, Ptr{Cvoid}),
                   0, spec, C_NULL)
    iszero(status) || error("cannot set wall-clock limit")
end

function sample(x, k, method, width, limit)
    GC.gc()
    alarm(limit)
    try
        return @timed extract(x, k, method; width)
    finally
        alarm(0.0)
    end
end

function warm(method)
    x = instance(:random, 333333, 64, 7109)
    # Compile the recursive packet code even when the target uses its base case.
    if method in (:packets, :tuned)
        sample(x, 64, :tuned, 8, 60.0)
    end
    width = method == :packets ? 4096 : method == :tuned ? 8 : 0
    sample(x, 64, method, width, 60.0)
    trial = sample(x, 64, method, width, 60.0)
    @assert iszero(trial.compile_time) && iszero(trial.recompile_time)
    validate(x, 64, trial.value; require_maximal=maximal(method))
end

function runone(x, k, m, p, limit, seed)
    n = length(x)
    println(stderr, "start n=$n k=$k $m width=$p limit=$limit s")
    flush(stderr)
    t = sample(x, k, m, p, limit)
    @assert iszero(t.compile_time) && iszero(t.recompile_time)
    println(stderr, "elapsed $(t.time) s, checking output")
    validate(x, k, t.value; require_maximal=maximal(m))
    left = length(t.value.remainder)
    println(join((n, k, seed, m, p, t.time, t.gctime, t.bytes, left, limit), ','))
    flush(stdout)
    t.time
end

function main(args)
    Sys.islinux() && Sys.WORD_SIZE == 64 || error("requires 64-bit Linux")
    Threads.nthreads() == 1 || error("use --threads=1")
    args == ["pilot64"] && return pilot64()
    family = :random
    if !isempty(args) && startswith(first(args), "--family=")
        family = Symbol(split(first(args), '=')[2])
        args = args[2:end]
    end
    # As in large.jl, the same input can be reused across k for these families.
    family in (:random, :ties, :nearly) || error("expected random, ties or nearly")
    offset = 9100 + findfirst(==(family), FAMILIES)
    jobs = [split(arg, ':') for arg in args]
    isempty(jobs) && error("usage: julia --threads=1 explore.jl [--family=ties|nearly] n:k:method:width[:limit_seconds] ...")
    println(stderr, "Julia $VERSION, ", Sys.cpu_info()[1].model, ", threads=1")
    warmed = Set{Symbol}()
    best = Dict{Tuple{Int,Int},Float64}()
    x = Int[]
    for job in jobs
        n, k = parse.(Int, job[1:2])
        m, p = Symbol(job[3]), parse(Int, job[4])
        @assert 64 <= k <= n && m in METHODS
        @assert m == :packets ? p == k*k : m == :tuned ? p > 0 : p == 0
        cap = length(job) == 5 ? parse(Float64, job[5]) : 60.0
        limit = min(60.0, cap, 100 * get(best, (n,k), Inf))
        @assert limit > 0
        if !(m in warmed)
            warm(m)
            push!(warmed, m)
        end
        if length(x) != n
            x = Int[]
            GC.gc()
            println(stderr, "preparing $family n=$n seed=$(n+offset)")
            x = instance(family, n, k, n+offset)
        end
        elapsed = runone(x, k, m, p, limit, n+offset)
        best[n,k] = min(get(best, (n,k), Inf), elapsed)
    end
end

main(ARGS)
