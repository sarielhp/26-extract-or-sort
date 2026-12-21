using QuickEnv
using Statistics
using Printf
include("summarize.jl")

function check_grid(rows,e)
    n = 10^e
    ks = e == 8 ? (8,16) : (2,3,4,8,16,32)
    families = e == 6 ? (:random,:ties,:increasing,:decreasing,:nearly,
                          :perfect,:short_runs,:layers,:wrapped) :
               e == 7 ? (:random,:ties,:short_runs) : (:random,)
    expected = Set((f,k,m) for f in families for k in ks for m in Extraction.LEGACY_METHODS
                   if (f == :random && m != :sort) || k == 8)
    @assert Set((r.family,r.k,r.method) for r in rows) == expected
    @assert length(rows) == length(expected) && all(r -> r.n == n,rows)
    for f in families
        sub = filter(r -> r.family == f,rows)
        @assert length(unique(r.seed for r in sub)) == 1
        baseline = only(r for r in sub if r.method == :sort)
        for r in sub
            if r.method in (:packets,:tuned)
                @assert r.n >= 8*r.k^3*r.width || r.grouped == 0
                @assert r.levels > 0 || r.comparisons == baseline.comparisons
            end
            if r.method == :stacks
                t = only(t for t in sub if t.k == r.k && t.method == :tree)
                @assert (t.grouped,t.scans,t.visits) == (r.grouped,r.scans,r.visits)
            end
        end
    end
end

function matrix(io,rows,metric,digits)
    fmt = Printf.Format("%."*string(digits)*"f")
    println(io,"| n | Input | k | ",join(string.(Extraction.LEGACY_METHODS)," | ")," |")
    println(io,"| ---: | :--- | ---: |",repeat(" ---: |",length(Extraction.LEGACY_METHODS)))
    cases = unique((r.n,r.family,r.k) for r in rows)
    for (n,f,k) in sort(cases; by=z -> (z[1],z[2] != :random,z[2],z[3]))
        sub = [r for r in rows if r.n == n && r.family == f &&
               (r.k == k || r.method == :sort)]
        values = [metric(only(r for r in sub if r.method == m)) for m in Extraction.LEGACY_METHODS]
        println(io,"| ",n," | ",f," | ",k," | ",
                join([Printf.format(fmt,v) for v in values]," | ")," |")
    end
end

function report(scales)
    allrows = NamedTuple[]
    for e in scales
        rows = read_samples("large-$e.csv",3)
        check_grid(rows,e)
        append!(allrows,rows)
    end
    open(joinpath(DIR,"large-summary.csv"),"w") do io
        println(io,join(keys(first(allrows)),','))
        for row in allrows
            println(io,join(values(row),','))
        end
    end
    open(joinpath(DIR,"large.md"),"w") do io
        println(io,"# Measurements on large inputs")
        println(io,"\nOne input per size and family. Shared sort values repeat across k. ",
                "Elapsed times are medians of three warm calls. The last two columns give maximal families. ",
                "See [method](../README.md) and [per-case data](large-summary.csv).")
        for (title,metric,digits) in (("Elapsed milliseconds",r -> r.median_ms,2),
              ("Ungrouped entries",r -> r.n-r.grouped,0),
              ("Key comparisons per entry",r -> r.comparisons/r.n,3),
              ("Allocated bytes per entry",r -> r.allocated_B/r.n,1),
              ("Forward scans",r -> r.scans,0),
              ("Height reductions",r -> r.reductions,0))
            println(io,"\n## ",title,"\n")
            matrix(io,allrows,metric,digits)
        end
    end
    println("Verified ",length(allrows)," method/input combinations and ",
            3length(allrows)," measured calls.")
end

report(isempty(ARGS) ? (6:8) : parse.(Int,ARGS))
