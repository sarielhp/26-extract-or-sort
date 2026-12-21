using QuickEnv
using Random
using Statistics
include("benchmark.jl")

# Keep one full-sized oracle at a time. Each result, including a timing
# sample, is compared outside the timed region. No samples are pooled across n.
function block!(io,x,family,k,seed,m,p)
    GC.gc()
    out,c = measured(x,k,m; width=p)
    validate(x,k,out; require_maximal=maximal(m))
    n = length(x)
    if m in (:packets,:tuned)
        @assert (c.levels == 0) == (n < 8k*k*p)
        @assert n >= 8k^3*p || isempty(out.groups)
    end
    if family == :short_runs
        @assert isempty(out.groups)
        if m in (:stacks,:tree,:sequential,:balanced)
            q,r = divrem(n,k-1)
            @assert c.visits == (q*k*(k-1)+r*(r+1))÷2
        end
    end
    GC.gc()
    times = Float64[]
    for rep in 1:3
        ms,gc_ms,bytes = timed(x,k,m,p,out)
        push!(times,ms)
        println(io,join((family,n,k,seed,m,p,rep,ms,gc_ms,bytes,c.comparisons,
                         length(out.groups),c.scans,c.visits,c.levels,c.deferred,c.reductions),','))
        flush(io)
    end
    println(family," ",n," k=",k," ",m," median ms=",round(median(times); digits=2),
            " grouped=",length(out.groups))
    flush(stdout)
end

function warmup(widths)
    x = instance(:random,589824,8,10001)
    for (m,p) in specs(8,widths[8])
        expected,_ = measured(x,8,m; width=p)
        validate(x,8,expected; require_maximal=maximal(m))
        @assert expected == extract(x,8,m; width=p)
        timed(x,8,m,p,expected)
    end
end

function runsize(io,n,widths)
    println(io,HEADER)
    families = n == 10^6 ? FAMILIES : n == 10^7 ? (:random,:ties,:short_runs) : (:random,)
    for (j,f) in enumerate(families)
        seed = n+9100+j
        x = instance(f,n,8,seed)
        # The random input and full comparison sort are independent of k.
        ks = f != :random ? (8,) : n == 10^8 ? (8,16) : KS
        jobs = [(k,m,p) for k in ks for (m,p) in specs(k,widths[k]) if m != :sort]
        push!(jobs,(8,:sort,0))
        shuffle!(Xoshiro(seed+246),jobs)
        for (k,m,p) in jobs
            block!(io,x,f,k,seed,m,p)
        end
    end
end

function large(args)
    println("Julia ",VERSION,", ",Sys.cpu_info()[1].model,", threads=",Threads.nthreads())
    Threads.nthreads() == 1 || error("run with --threads=1")
    scales = isempty(args) ? [6,7] : parse.(Int,args)
    all(in(6:8),scales) || error("use 6, 7 or 8 as the exponent")
    widths = Dict(parse(Int,a) => parse(Int,b) for (a,b) in
                  split.(readlines(joinpath(DEST,"widths.csv"))[2:end],','))
    warmup(widths)
    for e in scales
        path = joinpath(DEST,"large-$e.csv")
        open(io -> runsize(io,10^e,widths),path,"w")
    end
end

abspath(PROGRAM_FILE) == (@__FILE__) && large(ARGS)
