using QuickEnv
using Statistics
using Printf
include("Extraction.jl")
using .Extraction

const DIR = joinpath(@__DIR__,"results")

function read_samples(name,reps)
    groups = Dict{Tuple{Symbol,Int,Int,Int,Symbol,Int},Vector{NamedTuple}}()
    for line in eachline(joinpath(DIR,name))
        startswith(line,"family,") && continue
        a = split(line,',')
        f,n,k,seed,m,p = Symbol(a[1]),parse.(Int,a[2:4])...,Symbol(a[5]),parse(Int,a[6])
        rep = parse(Int,a[7])
        ms,gc = parse.(Float64,a[8:9])
        bytes,cmp,g,scans,visits,levels,deferred,red = parse.(Int,a[10:end])
        @assert ms > 0 && 0 <= gc <= ms && 0 <= g <= n && g%k == 0
        @assert m ∉ (:packets,:tuned) || (levels == 0) == (8k*k*p > n)
        row = (; rep, ms, gc, bytes, cmp, g, scans, visits, levels, deferred, red)
        push!(get!(groups,(f,n,k,seed,m,p),NamedTuple[]),row)
    end
    output = NamedTuple[]
    for ((f,n,k,seed,m,p),rows) in sort(collect(groups); by=first)
        @assert sort([a.rep for a in rows]) == 1:reps
        a = first(rows)
        @assert all(r -> values(r)[5:end] == values(a)[5:end], rows)
        times = [r.ms for r in rows]
        push!(output,(; family=f, n, k, seed, method=m, width=p,
              median_ms=median(times), q1_ms=quantile(times,0.25), q3_ms=quantile(times,0.75),
              gc_samples=count(r -> r.gc > 0,rows), allocated_B=median([r.bytes for r in rows]),
              comparisons=a.cmp, grouped=a.g, scans=a.scans, visits=a.visits, levels=a.levels,
              deferred=a.deferred, reductions=a.red))
    end
    output
end

function print_table(io,rows,keys,metric,digits)
    println(io,"| k | ",join(string.(Extraction.LEGACY_METHODS)," | ")," |")
    println(io,"|",repeat(" ---: |",length(Extraction.LEGACY_METHODS)+1))
    fmt = Printf.Format("%."*string(digits)*"f")
    for k in keys
        vals = [median([metric(r) for r in rows if r.k == k && r.method == m]) for m in Extraction.LEGACY_METHODS]
        println(io,"| ",k," | ",join([Printf.format(fmt,v) for v in vals]," | ")," |")
    end
    println(io)
end

function main()
    pilot = read_samples("pilot.csv",5)
    results = read_samples("timings.csv",7)
    @assert length(pilot) == 116 && length(results) == 78*length(Extraction.LEGACY_METHODS)
    for r in results
        others = filter(t -> (t.family,t.n,t.k,t.seed) == (r.family,r.n,r.k,r.seed),results)
        @assert Set(t.method for t in others) == Set(Extraction.LEGACY_METHODS) && length(others) == length(Extraction.LEGACY_METHODS)
        if r.method in (:packets,:tuned) && r.levels == 0
            @assert r.grouped == 0 && r.comparisons == only(t.comparisons for t in others if t.method == :sort)
        end
    end
    open(joinpath(DIR,"summary.csv"),"w") do io
        println(io,join(keys(first(results)),','))
        for row in results
            println(io,join(values(row),','))
        end
    end
    ks = sort(unique(r.k for r in results))
    open(joinpath(DIR,"tables.md"),"w") do io
        println(io,"# Warm single-thread Julia measurements\n")
        println(io,"Each timing is the median of seven calls. At 98,304 entries the random rows use the median across three permutation seeds after summarizing each seed separately. Other rows use one input per cell. See the [method and limitations](../README.md) and [individual runs](summary.csv).\n")
        println(io,"The two rightmost methods guarantee maximality. Packet rows with fewer than 8k⁴ entries use sorting alone for the printed algorithm. The tuned threshold is 8k² times its selected width.\n")
        for family in (:random,:ties,:increasing,:decreasing,:nearly,:perfect,:short_runs,:layers,:wrapped)
            println(io,"## ",family,"\n")
            for n in (family == :random ? (12288,98304,589824) : (98304,))
                sub = [r for r in results if r.family == family && r.n == n]
                println(io,"### ",n," entries\n")
                for (label,metric,digits) in (("Elapsed milliseconds",r -> r.median_ms,3),
                    ("Percentage of entries grouped",r -> 100*r.grouped/r.n,2),
                    ("Key comparisons per entry",r -> r.comparisons/r.n,2),
                    ("Allocated bytes per entry",r -> r.allocated_B/r.n,1),
                    ("Forward scans",r -> r.scans,0))
                    println(io,label,"\n")
                    print_table(io,sub,ks,metric,digits)
                end
            end
        end
    end
    path = joinpath(DIR,"tables.md")
    write(path, rstrip(read(path,String))*"\n")
    println(length(results)," matched measurements from ",length(results)*7," timed calls")
end

abspath(PROGRAM_FILE) == (@__FILE__) && main()
