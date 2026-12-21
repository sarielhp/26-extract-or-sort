using QuickEnv
using Random
using Statistics
using Printf
include("summarize.jl")
include("cases.jl")
const V18 = joinpath(DIR,"v18")
const MAIN = Extraction.PAPER_METHODS

function validate_panel(rows)
    d = Dict((r.n,r.family,r.k,r.method,r.width) => r for r in rows)
    @assert length(d) == length(rows)
    expected = 0
    for e in 6:8
        n = 10^e
        fs = e == 6 ? FAMILIES : e == 7 ? (:random,:ties,:short_runs) : (:random,)
        for f in fs
            ks = f != :random ? (8,) : e == 8 ? (8,16) : (2,3,4,8,16,32)
            for k in ks
                methods = e == 8 ? MAIN : (MAIN...,:ranks)
                for m in methods
                    p = m in (:chunks,:queues,:ranks) ? k : 0
                    r = d[n,f,m == :sort ? 8 : k,m,p]
                    expected += m != :sort || k == 8
                    @assert r.seed == n+9100+findfirst(==(f),FAMILIES)
                    f == :short_runs && @assert r.grouped == 0
                    if m in (:queues,:ranks)
                        a = d[n,f,k,:chunks,k]
                        @assert r.grouped >= a.grouped && r.comparisons == a.comparisons
                        @assert (a.levels,a.visits,a.deferred) == (r.levels,r.visits,r.deferred)
                    elseif m == :tree
                        a = d[n,f,k,:stacks,0]
                        @assert (a.scans,a.visits,a.grouped) == (r.scans,r.visits,r.grouped)
                    end
                end
            end
        end
    end
    for k in (16,32,64,128), p in (1,2,4,8,k)
        r = d[10^7,:random,k,:narrow,p]
        @assert r.seed == 10^7+9101
        if p == k && k <= 32
            a = d[10^7,:random,k,:chunks,k]
            @assert (r.comparisons,r.grouped) == (a.comparisons,a.grouped)
        end
        expected += 1
    end
    @assert length(rows) == expected
    for r in rows
        r.method in (:chunks,:narrow) || continue
        @assert (r.levels > 0) == (r.n >= 2r.k^2*r.width)
        @assert r.n >= 2r.k^3*r.width || r.grouped == 0
        @assert r.deferred <= 3r.n
    end
    d
end

function read_restore(d)
    rows = split.(readlines(joinpath(V18,"restore.csv"))[2:end],',')
    result = NamedTuple[]
    for (f,k) in ((:random,8),(:random,16),(:random,32),(:perfect,8),(:short_runs,8),(:wrapped,8))
        for m in (:ranks,:queues)
            a = d[10^6,f,k,:chunks,k]
            b = d[10^6,f,k,m,k]
            sub = filter(v -> v[1] == string(f) && parse(Int,v[3]) == k && v[5] == string(m),rows)
            @assert sort(parse.(Int,getindex.(sub,6))) == 1:5
            for v in sub
                @assert parse(Int,v[2]) == a.n && parse(Int,v[4]) == a.seed
                @assert parse(Int,v[10]) == a.n-a.grouped && parse(Int,v[11]) == a.n-b.grouped
                @assert 0 <= parse(Float64,v[8]) <= parse(Float64,v[7])
            end
            t = parse.(Float64,getindex.(sub,7))
            push!(result,(; family=f,k,method=m,initial=a.n-a.grouped,remaining=a.n-b.grouped,
                          median_ms=median(t),minimum_ms=minimum(t),maximum_ms=maximum(t)))
        end
    end
    @assert 5length(result) == length(rows)
    result
end

function write_rows(name,rows)
    open(joinpath(V18,name),"w") do io
        println(io,join(keys(first(rows)),','))
        for row in rows
            println(io,join(values(row),','))
        end
    end
end

function check_exploration()
    rows = split.(readlines(joinpath(V18,"explore.csv"))[2:end],',')
    @assert length(rows) == 12
    for n in (10^6,10^7,10^8), k in (64,128)
        pair = filter(v -> parse(Int,v[1]) == n && parse(Int,v[2]) == k,rows)
        @assert sort(getindex.(pair,4)) == ["stacks","tree"]
        @assert pair[1][9] == pair[2][9]
        for v in pair
            @assert parse(Int,v[3]) == n+9101 && v[5] == "0"
            @assert 0 < parse(Float64,v[6]) <= parse(Float64,v[10])
            left = parse(Int,v[9])
            @assert 0 <= left <= n && (n-left)%k == 0
        end
    end
end

function matrix(io,rows,metric,digits)
    fmt = Printf.Format("%."*string(digits)*"f")
    methods = (MAIN...,:ranks)
    println(io,"| n | Input | k | ",join(string.(methods)," | ")," |")
    println(io,"| ---: | :--- | ---: |",repeat(" ---: |",length(methods)))
    cases = unique((r.n,r.family,r.k) for r in rows if r.method != :narrow)
    for (n,f,k) in sort(cases; by=z -> (z[1],z[2] != :random,z[2],z[3]))
        cells = String[]
        for m in methods
            sub = [r for r in rows if r.n == n && r.family == f && r.method == m &&
                   (r.k == k || m == :sort)]
            push!(cells,isempty(sub) ? "—" : Printf.format(fmt,metric(only(sub))))
        end
        println(io,"| ",n," | ",f," | ",k," | ",join(cells," | ")," |")
    end
end

function paper_report()
    rows = NamedTuple[]
    for name in ("baseline-6","baseline-7","baseline-8","chunks-6","chunks-7","chunks-8","widths-7")
        append!(rows,read_samples("v18/$name.csv",3))
    end
    d = validate_panel(rows)
    restore = read_restore(d)
    check_exploration()
    write_rows("summary.csv",rows)
    write_rows("restore-summary.csv",restore)
    open(joinpath(V18,"tables.md"),"w") do io
        println(io,"# Version 18 measurements\n\n[Protocol](../../README.md) · [Summary](summary.csv) · [Restoration](restore-summary.csv) · [Large groups](explore.csv)")
        println(io,"\nMedians of three full calls on one input per size and family. Sort repeats across k. Queues and Ranks both give maximal families. A dash marks an unmeasured case.")
        for (title,metric,digits) in (("Elapsed milliseconds",r -> r.median_ms,2),
              ("Ungrouped entries",r -> r.n-r.grouped,0),
              ("Key comparisons per entry",r -> r.comparisons/r.n,3),
              ("Allocated bytes per entry",r -> r.allocated_B/r.n,1))
            println(io,"\n## ",title,"\n")
            matrix(io,rows,metric,digits)
        end
        println(io,"\n## Restoration alone on one million entries\n\nMedians of five calls from identical saved rows.\n")
        println(io,"| Input | k | Method | Initial | Remaining | Median ms |\n| :--- | ---: | :--- | ---: | ---: | ---: |")
        for r in restore
            @printf(io,"| %s | %d | %s | %d | %d | %.3f |\n",r.family,r.k,r.method,r.initial,r.remaining,r.median_ms)
        end
        println(io,"\n## Chunk widths on ten million random keys\n\n| k | Width | Block size | Grouped | Median ms | Comparisons per key |\n| ---: | ---: | ---: | ---: | ---: | ---: |")
        for r in rows
            r.method == :narrow || continue
            @printf(io,"| %d | %d | %d | %d | %.2f | %.3f |\n",r.k,r.width,2r.k^2*r.width,r.grouped,r.median_ms,r.comparisons/r.n)
        end
    end
    println(length(rows)," configurations, ",3length(rows)," full calls, ",5length(restore),
            " restoration calls and 12 exploratory calls verified.")
end

abspath(PROGRAM_FILE) == (@__FILE__) && paper_report()
