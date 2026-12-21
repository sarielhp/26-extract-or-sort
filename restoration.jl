using QuickEnv
using Random
using Statistics
include("paper.jl")

# Both algorithms receive exactly the same precomputed ordinary solution.
# Snapshot copies and the reference output stay outside the timed region.
function restore_trial(groups,rest,history,k,n,mode,expected)
    for _ in 1:4
        g = sizehint!(copy(groups),n)
        r = copy(rest)
        trial = @timed Extraction.restore_chunks!(g,r,history,k,n,nothing,mode)
        @assert Output(g,r) == expected
        if iszero(trial.compile_time) && iszero(trial.recompile_time)
            return trial.time*1000,trial.gctime*1000,trial.bytes
        end
    end
    error("persistent compilation in restoration")
end

function compare_restoration(io,f,k,n)
    seed = n+9100+findfirst(==(f),FAMILIES)
    x = instance(f,n,k,seed)
    g,r,h = Extraction.ordinary_chunks(Extraction.Order(x,nothing),k,k,Val(true))
    validate(x,k,Output(g,r))
    @assert length(r) >= k
    order = [:ranks,:queues]
    expected = Dict(m => extract(x,k,m) for m in order)
    for m in order
        validate(x,k,expected[m]; require_maximal=true)
        restore_trial(g,r,h,k,n,Val(m==:queues),expected[m])
    end
    rng = Xoshiro(seed+k)
    for rep in 1:5
        shuffle!(rng,order)
        for m in order
            GC.gc()
            ms,gc,bytes = restore_trial(g,r,h,k,n,Val(m==:queues),expected[m])
            left = length(expected[m].remainder)
            println(io,join((f,n,k,seed,m,rep,ms,gc,bytes,length(r),left),','))
        end
        flush(io)
    end
    println("restore ",f," k=",k," initial remainder=",length(r))
end

function restoration()
    Threads.nthreads() == 1 || error("run with --threads=1")
    mkpath(PAPER_DIR)
    open(joinpath(PAPER_DIR,"restore.csv"),"w") do io
        println(io,"family,n,k,seed,method,sample,ms,gc_ms,bytes,initial,remaining")
        for k in (8,16,32)
            compare_restoration(io,:random,k,10^6)
        end
        for f in (:perfect,:short_runs,:wrapped)
            compare_restoration(io,f,8,10^6)
        end
    end
end

abspath(PROGRAM_FILE) == (@__FILE__) && restoration()
