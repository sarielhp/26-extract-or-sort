# Zero denotes an empty stack or a missing link. The tree stores indices
# of minimum tops. Its leaves, padded to a power of two, are the stacks.
@inline function settop!(tops, base, h, v, o, ::Val{tree}) where tree
    j = base+h-1
    @inbounds tops[j] = v
    tree || return
    @inbounds while j > 1
        j >>= 1
        a,b = tops[2j],tops[2j+1]
        tops[j] = b == 0 || (a != 0 && o(a,b)) ? a : b
    end
end

@inline function eligible(tops, base, k, v, o, ::Val{false})
    @inbounds for h in k-1:-1:1
        j = tops[h]
        j != 0 && o(j,v) && return h
    end
    0
end

@inline function eligible(tops, base, k, v, o, ::Val{true})
    @inbounds (tops[1] != 0 && o(tops[1],v)) || return 0
    j = 1
    @inbounds while j < base
        r = tops[2j+1]
        j = r != 0 && o(r,v) ? 2j+1 : 2j
    end
    j-base+1
end

# An entry popped for extension is an interior until its chain completes.
# Compact the active vector after each round, preserving input order.
function forward(o, k, tree::Val{T}, ::Val{M}) where {T,M}
    active = collect(eachindex(o.x))
    parent, below = similar(active), similar(active)
    inside = zeros(Bool,length(active))
    groups = sizehint!(Int[],length(active))
    saved = M ? Row[] : Vector{Row}[]
    batches = UnitRange{Int}[]
    base = T ? nextpow(2,k-1) : 1
    tops = zeros(Int,T ? 2base : k-1)
    while !isempty(active)
        scan!(o.counts,length(active))
        start = length(groups)+1
        fill!(tops,0)
        @inbounds for i in active
            h = eligible(tops,base,k,i,o,tree)
            inside[i] = false
            if h > 0
                j = tops[base+h-1]
                parent[i] = j
                inside[j] = true
                settop!(tops,base,h,below[j],o,tree)
            else
                parent[i] = 0
            end
            if h+1 < k
                below[i] = tops[base+h]
                settop!(tops,base,h+1,i,o,tree)
            else
                last = length(groups)+k
                resize!(groups,last)
                j = i
                for t in last:-1:last-k+1
                    groups[t] = j
                    inside[j] = false
                    j = parent[j]
                end
            end
        end
        if M
            # Mark completed positions separately from unextended tops.
            for t in start:length(groups)
                parent[groups[t]] = -1
            end
            push!(saved, [i for i in active if !inside[i] && parent[i] != -1])
        else
            rows = Row[]
            for h in 1:k-1
                i = tops[base+h-1]
                i == 0 && continue
                row = Int[]
                while i != 0
                    push!(row,i)
                    i = below[i]
                end
                push!(rows,row)
            end
            push!(saved,rows)
            push!(batches,start:length(groups))
        end
        filter!(i -> inside[i], active)
    end
    groups, saved, batches
end

function reverse_merge!(saved, lt::F, tree) where F
    rem, scratch = Int[], Int[]
    for rows in Iterators.reverse(saved)
        if tree
            isempty(rem) || push!(rows,rem)
            rem = merge_runs!(rows,lt,scratch)
        else
            for row in Iterators.reverse(rows)
                combine!(scratch,rem,row,lt)
                rem,scratch = scratch,rem
            end
        end
    end
    rem
end

"""
Run ordinary stacks and the optional §6 merge. For each round, supply(batch)
returns a key-sorted subset of its grouped indices. Equal keys may be permuted.
Returns both the original output and the augmented sorted list.
"""
function batch_merge(supply, x::Vector, k::Int; tree=true)
    k >= 2 || throw(ArgumentError("k must be at least two"))
    if k > length(x)
        out = extract(x,k)
        return out,copy(out.remainder)
    end
    o = Order(x,nothing)
    groups,saved,batches = forward(o,k,Val(tree),Val(false))
    rem = reverse_merge!(copy.(saved),o,tree)
    for (rows,r) in zip(saved,batches)
        extra = collect(Int,supply(view(groups,r)))
        isempty(extra) || push!(rows,extra)
    end
    augmented = reverse_merge!(saved,(i,j) -> isless(x[i],x[j]),tree)
    Output(groups,rem), augmented
end
