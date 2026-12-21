using QuickEnv
using Random
using Statistics
include("large.jl")

const PAPER_DIR = joinpath(DEST,"v18")
const PANELS = ("baseline","chunks","widths")

function jobs_for(panel,n,f)
    ks = f != :random ? (8,) : n == 10^8 ? (8,16) : KS
    if panel == "baseline"
        jobs = [(k,m,0) for k in ks for m in Extraction.PAPER_METHODS[2:4]]
        push!(jobs,(8,:sort,0))
    elseif panel == "chunks"
        jobs = [(k,m,k) for k in ks for m in (:chunks,:queues,:ranks) if m != :ranks || n < 10^8]
    else
        jobs = [(k,:narrow,p) for k in (16,32,64,128) for p in (1,2,4,8,k)]
    end
    jobs
end

function run_panel(io,panel,n)
    println(io,HEADER)
    fs = panel == "widths" || n == 10^8 ? (:random,) :
        n == 10^6 ? FAMILIES : (:random,:ties,:short_runs)
    for f in fs
        seed = n+9100+findfirst(==(f),FAMILIES)
        x = instance(f,n,8,seed)
        jobs = jobs_for(panel,n,f)
        shuffle!(Xoshiro(seed+246),jobs)
        for (k,m,p) in jobs
            block!(io,x,f,k,seed,m,p)
        end
    end
end

function paper(args)
    Threads.nthreads() == 1 || error("run with --threads=1")
    println("Julia ",VERSION,", ",Sys.cpu_info()[1].model,", threads=1")
    mkpath(PAPER_DIR)
    for panel in (isempty(args) ? PANELS : args)
        panel in PANELS || error("expected one of $PANELS")
        x = instance(:random,100000,8,9101)
        for (k,m,p) in jobs_for(panel,10^6,:perfect)
            expected,_ = measured(x,k,m; width=p)
            validate(x,k,expected; require_maximal=maximal(m))
            timed(x,k,m,p,expected)
        end
        for e in (panel == "widths" ? (7,) : (6,7,8))
            path = joinpath(PAPER_DIR,"$panel-$e.csv")
            open(io -> run_panel(io,panel,10^e),path,"w")
        end
    end
end

abspath(PROGRAM_FILE) == (@__FILE__) && paper(ARGS)
