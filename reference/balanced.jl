using QuickEnv
# Included by trace.jl. Values have the form (key, input position).
# A tree leaf records the position of the minimum endpoint on one stack.
function endpoint_round!(groups, active, k)
    base = nextpow(2, k-1)
    tree = zeros(Int, 2base)
    stacks = [Int[] for _ in 1:k-1]
    parent = zeros(Int, length(active))
    live = trues(length(active))
    key(i) = active[i]
    function update(h)
        j = base+h-1
        tree[j] = isempty(stacks[h]) ? 0 : last(stacks[h])
        while j > 1
            j = j ÷ 2
            a,b = tree[2j],tree[2j+1]
            tree[j] = b==0 || (a!=0 && key(a)<key(b)) ? a : b
        end
    end
    function choose(a)
        fits(j) = tree[j]!=0 && key(tree[j])<a
        fits(1) || return 0
        j = 1
        while j < base
            j = fits(2j+1) ? 2j+1 : 2j
        end
        j-base+1
    end
    for i in eachindex(active)
        h = choose(active[i])
        if h>0
            parent[i] = pop!(stacks[h])
            update(h)
        end
        if h+1==k
            path = E[]
            j = i
            while j!=0
                @assert live[j]
                live[j] = false
                push!(path,active[j])
                j = parent[j]
            end
            push!(groups,reverse!(path))
        else
            push!(stacks[h+1],i)
            update(h+1)
        end
    end
    endpoint = falses(length(active))
    for stack in stacks, i in stack
        endpoint[i] = true
        live[i] = false
    end
    tails = active[endpoint]
    rest = active[live]
    @assert k*length(rest) <= (k-1)*length(active)
    @assert length(ranks(tails)) < k
    rest,tails
end

# Rebuild against the fresh prefix, using the last rank only as an upper bound.
function downward(y, old, stats)
    new = Row[]
    for a in y
        h = old[a[2]]
        j = h-1
        while j>0 && (j>length(new) || last(new[j])>a)
            j -= 1
        end
        stats[4] += h-j-1
        j==length(new) && push!(new,Row())
        push!(new[j+1],a)
        old[a[2]] = j+1
    end
    @assert new == ranks(y)
    new
end

function restore_pair!(groups, a, b, k, old, marks, stats)
    y = combine([a,b]; by=last)
    s = length(y)
    s < k && return y
    lists = ranks(y)
    @assert length(lists) <= 2k-2
    for (h,row) in enumerate(lists), z in row
        old[z[2]] = h
        marks[z[2]] = 1
    end
    prior = stats[4]
    passes = 0
    while length(lists)>=k
        reduce_height!(groups,y,lists,k,marks)
        lists = downward(y,old,stats)
        passes += 1
    end
    @assert passes < k && stats[4]-prior <= (2k-2)*s
    stats[3] += passes
    stats[5] = max(stats[5],passes)
    y
end

function balanced!(groups, x, k, stats)
    n = length(x)
    old,marks = zeros(Int,n),zeros(Int,n)
    blocks = Vector{Vector{Row}}()
    active = x
    while length(active)>=k
        leaves = Row[]
        m = length(active)
        for _ in 1:k
            length(active)<k && break
            active,tails = endpoint_round!(groups,active,k)
            isempty(tails) || push!(leaves,tails)
        end
        @assert length(active)<k || 2length(active)<=m
        push!(blocks,leaves)
    end
    stats[1] += 1
    stats[2] = max(stats[2],length(blocks))
    while !isempty(blocks)
        leaves = pop!(blocks)
        push!(leaves,active)
        while length(leaves)>1
            out = Row[]
            for i=1:2:length(leaves)-1
                push!(out,restore_pair!(groups,leaves[i],leaves[i+1],k,old,marks,stats))
            end
            isodd(length(leaves)) && push!(out,last(leaves))
            leaves = out
        end
        active = only(leaves)
    end
    @assert length(ranks(active))<k
    combine(reverse.(ranks(active)))
end

function balanced_tests()
    stats = zeros(Int,5)
    function test(v,k)
        x = [(a,i) for (i,a) in enumerate(v)]
        groups = Row[]
        rem = balanced!(groups,x,k,stats)
        validate(x,k,groups,rem; maximal=true)
    end
    for n=0:9, v in Iterators.product(ntuple(_ -> 0:2,n)...), k=2:max(n,2)
        test(collect(v),k)
    end
    rng = Xoshiro(704)
    for k=2:16, n in (2k,8k,512,2048), _=1:4
        test(rand(rng,-k:k,n),k)
        test(randperm(rng,n),k)
    end
    v = [1,9,2,8,3]
    for _ in 1:10
        n = length(v)
        top = maximum(v)
        v = collect(Iterators.flatten((v[i],top+n-i+1) for i=1:n))
        test(v,3)
    end
    @assert stats[2]>=3 && stats[5]>=2
    println("balanced (cases, max blocks, passes, total rank drop, max passes per merge) = ",stats)
end
