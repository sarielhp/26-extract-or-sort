
const FAMILIES = (:random, :ties, :increasing, :decreasing, :nearly,
                  :perfect, :short_runs, :layers, :wrapped)

function instance(family,n,k,seed)
    rng = Xoshiro(seed)
    family == :random && return randperm(rng,n)
    family == :ties && return rand(rng,1:16,n)
    family == :increasing && return collect(1:n)
    family == :decreasing && return collect(n:-1:1)
    if family == :nearly
        x = collect(1:n)
        for _ in 1:n÷100
            i,j = rand(rng,1:n),rand(rng,1:n)
            x[i],x[j] = x[j],x[i]
        end
        return x
    elseif family in (:perfect,:short_runs)
        width = family == :perfect ? k : k-1
        return [n - (i÷width)*width + i%width for i in 0:n-1]
    elseif family == :layers
        # Decreasing runs with increasing ranges and sparse bottlenecks (§9).
        x = Int[]
        while length(x) < n
            for h in 1:k
                m = length(x)
                w = min(n-m,h == k ? 1 : 2k)
                append!(x,m+w:-1:m+1)
            end
        end
        return x
    elseif family == :wrapped
        x = [1,9,2,8,3]
        while length(x) < n
            top,m = maximum(x),length(x)
            y = Vector{Int}(undef,2m)
            for i in 1:m
                y[2i-1],y[2i] = x[i],top+m-i+1
            end
            x = y
        end
        return x[1:n]
    end
    error("unknown family $family")
end

# Independent check on the raw input, with quadratic DP on small remainders.
function validate(x,k,out; require_maximal=false)
    g,r = out.groups,out.remainder
    @assert length(g)%k == 0 && length(g)+length(r) == length(x)
    seen = falses(length(x))
    for i in Iterators.flatten((g,r))
        @assert 1 <= i <= length(x) && !seen[i]
        seen[i] = true
    end
    for j in 2:length(g)
        (j-1)%k == 0 && continue
        @assert g[j-1] < g[j] && !isless(x[g[j]],x[g[j-1]])
    end
    for j in 2:length(r)
        a,b = r[j-1],r[j]
        @assert isless((x[a],a),(x[b],b))
    end
    require_maximal && length(r) >= k || return
    alive = falses(length(x))
    alive[r] .= true
    v = x[alive]
    if length(v) <= 128
        d = ones(Int,length(v))
        for j in eachindex(v), i in 1:j-1
            if !isless(v[j],v[i])
                d[j] = max(d[j],d[i]+1)
            end
        end
        @assert maximum(d) < k
    else
        tails = eltype(v)[]
        for a in v
            j = searchsortedlast(tails,a)+1
            j <= length(tails) ? (tails[j]=a) : push!(tails,a)
            @assert length(tails) < k
        end
    end
end
