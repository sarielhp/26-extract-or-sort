using QuickEnv
using Random
using Statistics

include("Extraction.jl")
using .Extraction
include("cases.jl")

const KS = (2,3,4,8,16,32)
const DEST = joinpath(@__DIR__,"results")
const HEADER = "family,n,k,seed,method,width,sample,ms,gc_ms,bytes,comparisons,grouped,scans,visits,levels,deferred,reductions"
const Spec = Tuple{Symbol,Int}

function timed(x,k,m,p,expected)
    # Reject compilation even if a previously unseen branch has triggered it.
    for _ in 1:4
        sample = @timed extract(x,k,m; width=p)
        @assert sample.value == expected
        if iszero(sample.compile_time) && iszero(sample.recompile_time)
            return (sample.time*1000, sample.gctime*1000, sample.bytes)
        end
    end
    error("compiler activity persisted after warm-up for $m")
end

function bench!(io,x,k,family,seed,methods,reps)
    expected = Dict{Spec,Output}()
    metrics = Dict{Spec,Extraction.Counts}()
    samples = Dict(spec => Float64[] for spec in methods)
    # Exercise both code paths on the exact input before collecting any samples.
    for spec in methods
        m,p = spec
        out,c = measured(x,k,m; width=p)
        validate(x,k,out; require_maximal=maximal(m))
        expected[spec],metrics[spec] = out,c
        @assert out == extract(x,k,m; width=p)
        timed(x,k,m,p,out)   # discard one call through the timing harness too
    end
    order = copy(methods)
    rng = Xoshiro(seed+703)
    GC.gc(false)
    for rep in 1:reps
        shuffle!(rng,order)
        for spec in order
            m,p = spec
            out,c = expected[spec],metrics[spec]
            ms,gc_ms,bytes = timed(x,k,m,p,out)
            push!(samples[spec],ms)
            row = (family,length(x),k,seed,m,p,rep,ms,gc_ms,bytes,c.comparisons,
                   length(out.groups),c.scans,c.visits,c.levels,c.deferred,c.reductions)
            println(io,join(row,','))
        end
    end
    flush(io)
    Dict(s => median(ts) for (s,ts) in samples)
end

function pilot(io)
    println(io,HEADER)
    widths = Dict{Int,Int}()
    for k in KS
        # All candidates activate at least one full block on each pilot input.
        choices = [(:tuned,p) for p in (1,2,4,8,16) if 8k*k*p <= 65536]
        loss = Dict(s => 0.0 for s in choices)
        for (j,f) in enumerate((:random,:ties,:nearly,:short_runs))
            seed = 71800+100k+j
            x = instance(f,65536,k,seed)
            med = bench!(io,x,k,f,seed,choices,5)
            for s in choices
                loss[s] += log(med[s])
            end
        end
        widths[k] = last(argmin(s -> loss[s],choices))
        println("pilot k=",k," width=",widths[k])
        flush(stdout)
    end
    widths
end

function specs(k,width)
    [(m,m == :packets ? k*k : m == :tuned ? width : 0) for m in Extraction.LEGACY_METHODS]
end

function suite(io,widths)
    println(io,HEADER)
    for k in KS
        for (j,f) in enumerate(FAMILIES)
            # Divisible by every k. Include a fresh random permutation at
            # two additional sizes and three independent seeds at the main size.
            sizes = f == :random ? (12288,98304,98304,98304,589824) : (98304,)
            for (i,n) in enumerate(sizes)
                seed = 300000+1000k+10j+i
                x = instance(f,n,k,seed)
                bench!(io,x,k,f,seed,specs(k,widths[k]),7)
            end
        end
        println("finished k=",k)
        flush(stdout)
    end
end

function main()
    mkpath(DEST)
    mode = isempty(ARGS) ? "all" : only(ARGS)
    mode in ("all","pilot","suite") || error("use pilot, suite or all")
    println("Julia ",VERSION,", ",Sys.cpu_info()[1].model,", threads=",Threads.nthreads())
    widthsfile = joinpath(DEST,"widths.csv")
    if mode != "suite"
        selected = open(pilot,joinpath(DEST,"pilot.csv"),"w")
        open(widthsfile,"w") do io
            println(io,"k,width")
            for k in KS
                println(io,k,",",selected[k])
            end
        end
    end
    if mode != "pilot"
        widths = Dict(parse(Int,a) => parse(Int,b)
                      for (a,b) in split.(readlines(widthsfile)[2:end],','))
        open(io -> suite(io,widths),joinpath(DEST,"timings.csv"),"w")
    end
end

abspath(PROGRAM_FILE) == (@__FILE__) && main()
