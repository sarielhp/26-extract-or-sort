using QuickEnv
using Random

# Proof checks, entries (key, position). Use direct arrays on global positions
# for the test harness. Each recursive call gets only the active subsequence.
const E = Tuple{Int,Int}
const Row = Vector{E}
const Path = Vector{Row}
const Pile = Vector{Path}

function combine(rows; by=identity)
    isempty(rows) && return E[]
    while length(rows) > 1
        result = Row[]
        for h in 1:2:length(rows)
            a = rows[h]
            b = h == length(rows) ? E[] : rows[h+1]
            r = E[]
            i = j = 1
            while i <= length(a) || j <= length(b)
                if j > length(b) || (i <= length(a) && by(a[i]) < by(b[j]))
                    push!(r, a[i])
                    i += 1
                else
                    push!(r, b[j])
                    j += 1
                end
            end
            push!(result,r)
        end
        rows = result
    end
    only(rows)
end

# A packet is a sorted Row. For the ordinary scan each packet is a singleton.
function scan!(groups,rows,todo,k,block,marks,stats; ordinary=false)
    piles = [Pile() for _ in 1:k-1]
    lost = fill(-1,k-1)
    for p in todo
        h = k-1
        while h > 0 && (isempty(piles[h]) || piles[h][end][end][end] > last(p))
            h -= 1
        end
        if h > 0 && piles[h][end][end][end] > first(p)
            @assert !ordinary && lost[h] != block(p)
            lost[h] = block(p)
            stats[2] += 1
            for a in p
                marks[a[2]] = 1
            end
            continue
        end
        path = h == 0 ? Path() : pop!(piles[h])
        @assert isempty(path) || (last(path[end]) < first(p) && block(path[end]) < block(p))
        push!(path, p)
        if h+1 == k
            for j in eachindex(p)
                push!(groups, [q[j] for q in path])
            end
        else
            s = piles[h+1]
            @assert isempty(s) || last(s[end][end]) > last(p)
            push!(s, path)
        end
    end
    for s in piles
        row = E[]
        for (i, path) in enumerate(s)
            for j in 1:length(path)-1
                marks[path[j][1][2]] = 2
            end
            p = last(path)
            if !ordinary && (i == length(s) || block(p) != block(s[i+1][end]))
                for a in p
                    marks[a[2]] = 1
                end
            else
                append!(row, Iterators.reverse(p))
            end
        end
        @assert issorted(row, rev=true)
        isempty(row) || push!(rows, reverse!(row))
    end
    filter!(p -> marks[p[1][2]] == 2, todo)
    for p in todo
        marks[p[1][2]] = 0
    end
end

function packets!(groups,x,k,stats,pos,marks,p)
    m = length(x)
    b = p
    for factor in (8,k,k)
        b > m ÷ factor && return sort(x)
        b *= factor
    end
    stats[1] += 1
    full = m - m % b
    rows = [sort(x[full+1:end])]
    for (i,a) in enumerate(x)
        pos[a[2]] = i
        marks[a[2]] = 0
    end
    block(q) = (pos[first(q)[2]] - 1) ÷ b
    todo = Row[]
    for i in 1:b:full
        v = sort(x[i:i+b-1])
        for j in b:-p:p
            push!(todo, v[j-p+1:j])
        end
    end
    for _ in 1:k
        isempty(todo) && break
        before = length(todo)
        scan!(groups,rows,todo,k,block,marks,stats)
        @assert k * length(todo) <= (k-1) * before
    end
    for q in todo, a in q
        marks[a[2]] = 1
    end
    pending = filter(a -> marks[a[2]] == 1, x)
    @assert 4length(pending) <= 3full
    push!(rows, packets!(groups,pending,k,stats,pos,marks,p))
    combine(rows)
end

function ranks(x)
    rows = Row[]
    tops = E[]
    for a in x
        h = searchsortedfirst(tops,a)
        if h > length(tops)
            push!(tops,a)
            push!(rows,Row())
        end
        tops[h] = a
        push!(rows[h],a)
    end
    rows
end

function reduce_height!(groups,x,rows,k,marks)
    i = ones(Int,k)
    head(j) = rows[j][i[j]]
    fail(j) = head(j)[2] > head(j+1)[2] || head(j) > head(j+1)
    bad = filter(fail, collect(1:k-1))
    while true
        if isempty(bad)
            path = head.(1:k)
            push!(groups,path)
            for a in path
                marks[a[2]] = 0
            end
            i .+= 1
            any(j -> i[j] > length(rows[j]), 1:k) && break
            append!(bad, filter(fail, collect(1:k-1)))
        else
            j = pop!(bad)
            fail(j) || continue
            a = head(j)[2] > head(j+1)[2] ? j+1 : j
            i[a] += 1
            i[a] > length(rows[a]) && break
            for t in max(1,a-1):min(a,k-1)
                fail(t) && push!(bad,t)
            end
        end
    end
    filter!(a -> marks[a[2]] == 1, x)
    @assert length(ranks(x)) < length(rows)
end

function split_scan!(groups,x,k,stats,marks)
    rows = Row[]
    todo = [[a] for a in x]
    scan!(groups,rows,todo,k,p -> p[1][2],marks,stats;ordinary=true)
    for row in rows, a in row
        marks[a[2]] = 1
    end
    first.(todo), filter(a -> marks[a[2]] == 1, x)
end

function reduce_all!(groups,y,k,stats,marks)
    lists = ranks(y)
    @assert length(lists) <= 2k-2
    while length(lists) >= k
        stats[3] += 1
        reduce_height!(groups,y,lists,k,marks)
        lists = ranks(y)
    end
    y
end

function maximal!(groups,x,k,stats,marks)
    saved = Row[]
    while length(x) >= k
        x, tails = split_scan!(groups,x,k,stats,marks)
        push!(saved,tails)
    end
    for a in x
        marks[a[2]] = 1
    end
    while !isempty(saved)
        y = combine([pop!(saved),x]; by=last)
        x = reduce_all!(groups,y,k,stats,marks)
    end
    x
end

# Independent oracle on raw keys. Use quadratic DP for small instances.
function validate(x,k,groups,rem; maximal=false)
    seen = falses(length(x))
    for g in groups
        @assert length(g) == k
        for j in 2:k
            @assert g[j-1][1] <= g[j][1] && g[j-1][2] < g[j][2]
        end
    end
    @assert issorted(first.(rem))
    for row in Iterators.flatten((groups,(rem,))), a in row
        @assert !seen[a[2]] && x[a[2]] == a
        seen[a[2]] = true
    end
    @assert all(seen)
    maximal || return
    v = first.(sort(rem, by=last))
    if length(v) <= 256
        d = ones(Int, length(v))
        for j in eachindex(v), i in 1:j-1
            v[i] <= v[j] && (d[j] = max(d[j],d[i]+1))
        end
        @assert all(<(k),d)
    else
        minima = Int[]
        for val in v
            j = findfirst(>(val), minima)
            isnothing(j) ? push!(minima,val) : (minima[j] = val)
            @assert length(minima) < k
        end
    end
end

include("simple.jl")
include("isolate.jl")

function check(v,k,stats; packet=true)
    x = [(a,i) for (i,a) in enumerate(v)]
    groups = Row[]
    sorted = simple!(groups,x,k)
    validate(x,k,groups,sorted)
    empty!(groups)
    rem = maximal!(groups,x,k,stats,zeros(Int,length(x)))
    validate(x,k,groups,combine(reverse.(ranks(rem))); maximal=true)
    if packet
        for p in (k^2,2)
            empty!(groups)
            rem = packets!(groups,x,k,stats,zeros(Int,length(x)),zeros(Int,length(x)),p)
            validate(x,k,groups,rem)
        end
    end
end

function main()
    stats = zeros(Int,3)
    small = 0
    for n in 0:9, v in Iterators.product(ntuple(_ -> 0:2,n)...), k in 2:max(2,n)
        check(collect(v),k,stats; packet=false)
        small += 1
    end
    println("ternary cases = ", small, ", height passes = ", stats[3])
    rng = Xoshiro(837)
    large = 0
    for k in 2:8
        b = 8k^4
        for n in (b-1,b,b+1,3b+7,9b), t in 1:6
            v = if t == 1
                collect(1:n)
            elseif t == 2
                collect(n:-1:1)
            elseif t == 3
                fill(3,n)
            elseif t == 4
                rand(rng,-k:k,n)
            elseif t == 5
                randperm(rng,n)
            else
                [isodd(i) ? rand(rng,1:n) : 2n-i for i in 1:n]
            end
            check(v,k,stats)
            large += 1
        end
    end
    println("structured/random cases = ",large,", packet calls with full blocks = ", stats[1],
            ", overlap deferrals = ", stats[2], ", total height passes = ", stats[3])
end

main()
isolation_checks()
