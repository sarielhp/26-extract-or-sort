using QuickEnv
include("blocks.jl")

module Balanced
using ..BlockScan
export extract_maximal

# Queues hold offsets into one position-sorted merge. Increasing offsets
# correspond to increasing positions, even for sparse original coordinates.
function initial_queues(y, label)
    queues = Vector{Int}[]
    for t in eachindex(y)
        i = length(queues)
        while i > 0 && label[y[last(queues[i])]] > label[y[t]]
            i -= 1
        end
        i == length(queues) && push!(queues, Int[])
        push!(queues[i+1], t)
    end
    queues
end

# Return one fewer queue. Failed tests send the earlier head directly
# to its final queue in this pass. Empty queues need no special compaction.
function reduce_queues!(groups, y, label, k, q, deleted)
    out = [Int[] for _ in 1:length(q)-1]
    cursor = ones(Int, length(q))
    exhausted(i) = cursor[i] > length(q[i])
    head(i) = q[i][cursor[i]]
    e = findfirst(exhausted, 1:k)
    j = 1
    while isnothing(e)
        a, b = head(j), head(j+1)
        if a < b && label[y[a]] < label[y[b]]
            j += 1
            j < k && continue
            chain = head.(1:k)
            push!(groups, y[chain])
            deleted[chain] .= true
            cursor[1:k] .+= 1
            e = findfirst(exhausted, 1:k)
            j = 1
        else
            i = a < b ? j : j+1
            push!(out[j], head(i))
            cursor[i] += 1
            exhausted(i) && (e = i)
            j = max(1, i-1)
        end
    end
    for i in eachindex(q)
        i == e && continue
        append!(out[i < e ? i : i-1], @view q[i][cursor[i]:end])
    end
    out
end

function restore!(groups, a, b, k, label; audit=nothing)
    y = BlockScan.merge_rows!(identity, [a,b])
    length(y) < k && return y
    deleted = falses(length(y))
    q = initial_queues(y, label)
    @assert length(q) <= 2k-2
    isnothing(audit) || audit(q, deleted, y, label)
    while length(q) >= k
        q = reduce_queues!(groups, y, label, k, q, deleted)
        isnothing(audit) || audit(q, deleted, y, label)
    end
    y[.!deleted]
end

# A saved row is in increasing key order and reverse block order.
# Positions at distance b in the row must lie in different blocks.
function leaves(rows,k)
    lists = Vector{Int}[]
    for row in rows
        n = length(row)
        width = BlockScan.has_full(n,k) ? 2*k^3 : n
        for i in 1:width
            push!(lists,row[n-i+1:-width:1])
        end
    end
    lists
end

"""Return a maximal family of groups and the remaining positions in stable key order."""
function extract_maximal(x,k::Integer; audit=nothing)
    history = Vector{Vector{Int}}[]
    groups,rest = extract_blocks(x,k;history)
    length(rest) < k && return groups,rest
    k = Int(k)
    label = zeros(Int,length(x))
    for (j,p) in enumerate(rest)
        label[p] = j
    end
    remaining = Int[]
    for rows in Iterators.reverse(history)
        lists = leaves(rows,k)
        push!(lists,remaining)
        while length(lists) > 1
            merged = Vector{Int}[]
            for i in 1:2:length(lists)-1
                push!(merged,restore!(groups,lists[i],lists[i+1],k,label;audit))
            end
            isodd(length(lists)) && push!(merged,last(lists))
            lists = merged
        end
        remaining = only(lists)
    end
    keep = falses(length(x))
    keep[remaining] .= true
    groups,filter!(p -> keep[p],rest)
end
end
