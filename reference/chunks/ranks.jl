using QuickEnv
include("blocks.jl")

module Balanced
using ..BlockScan
export extract_maximal

# At a new merge old[p] bounds the rank. Later it is the last actual rank.
# Zero marks positions that left in a group.
function rank_lists(y,old,label)
    rows = Vector{Int}[]
    for p in y
        j = min(old[p]-1,length(rows))
        while j > 0 && label[last(rows[j])] > label[p]
            j -= 1
        end
        j == length(rows) && push!(rows,Int[])
        push!(rows[j+1],p)
        old[p] = j+1
    end
    rows
end

# The first j heads are compatible. Skipping one head loses at most one edge.
function reduce_height!(groups,y,rows,k,old,label)
    next = ones(Int,k)
    head(i) = rows[i][next[i]]
    j = 1
    while true
        if j == k
            path = head.(1:k)
            push!(groups,path)
            old[path] .= 0
            next .+= 1
            any(i -> next[i] > length(rows[i]),1:k) && break
            j = 1
        else
            u,v = head(j),head(j+1)
            if u < v && label[u] < label[v]
                j += 1
                continue
            end
            skip = u > v ? j+1 : j
            next[skip] += 1
            next[skip] > length(rows[skip]) && break
            j = max(1,skip-1)
        end
    end
    filter!(p -> old[p] > 0,y)
end

function restore!(groups,a,b,k,old,label,audit)
    y = BlockScan.merge_rows!(identity,[a,b])
    length(y) < k && return y
    old[y] .= 2k-2
    bound = 2k-2
    while true
        rows = rank_lists(y,old,label)
        @assert length(rows) <= bound
        isnothing(audit) || audit(y,rows,label)
        length(rows) < k && return y
        bound = length(rows)-1
        reduce_height!(groups,y,rows,k,old,label)
    end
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
    old = zeros(Int,length(x))
    remaining = Int[]
    for rows in Iterators.reverse(history)
        lists = leaves(rows,k)
        push!(lists,remaining)
        while length(lists) > 1
            merged = Vector{Int}[]
            for i in 1:2:length(lists)-1
                push!(merged,restore!(groups,lists[i],lists[i+1],k,old,label,audit))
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
