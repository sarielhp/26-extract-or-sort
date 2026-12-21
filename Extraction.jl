module Extraction

export extract, measured, batch_merge, METHODS, maximal, Output

const LEGACY_METHODS = (:sort, :stacks, :tree, :packets, :tuned, :sequential, :balanced)
const PAPER_METHODS = (:sort, :pairing, :stacks, :tree, :chunks, :queues)
const METHODS = (LEGACY_METHODS..., :pairing, :chunks, :queues, :ranks, :narrow)
maximal(m) = m in (:sequential, :balanced, :queues, :ranks)
const Row = Vector{Int}

struct Output
    groups::Row       # consecutive chunks of k positions in input order
    remainder::Row    # positions in stable key order
end
Base.:(==)(a::Output,b::Output) = a.groups == b.groups && a.remainder == b.remainder

Base.@kwdef mutable struct Counts
    comparisons::Int = 0
    scans::Int = 0
    visits::Int = 0     # position, chunk or packet slots scanned
    levels::Int = 0     # full-block phases
    deferred::Int = 0   # entries, counted anew if deferred again
    reductions::Int = 0
end

struct Order{T,C}
    x::Vector{T}
    counts::C
end

# One strict key test, including ties. Earlier indices win equality.
@inline function (o::Order)(i::Int, j::Int)
    isnothing(o.counts) || (o.counts.comparisons += 1)
    @inbounds return i < j ? !isless(o.x[j],o.x[i]) : isless(o.x[i],o.x[j])
end

function scan!(c, n)
    isnothing(c) && return
    c.scans += 1
    c.visits += n
end

function combine!(out, a, b, lt::F) where F
    resize!(out, length(a) + length(b))
    i = j = 1
    @inbounds for t in eachindex(out)
        if j > length(b) || (i <= length(a) && lt(a[i], b[j]))
            out[t] = a[i]
            i += 1
        else
            out[t] = b[j]
            j += 1
        end
    end
    out
end

# Concatenate runs once. Merge adjacent pairs using one reusable buffer.
function merge_runs!(rows, lt::F, scratch) where F
    isempty(rows) && return Int[]
    length(rows) == 1 && return only(rows)
    ends = cumsum(length.(rows))
    out = sizehint!(Int[], last(ends))
    for row in rows
        append!(out, row)
    end
    w = 1
    while w < length(rows)
        for i in 1:2w:length(rows)-w
            l = i == 1 ? 1 : ends[i-1]+1
            m = ends[i+w-1]
            r = ends[min(i+2w-1, length(rows))]
            combine!(scratch, view(out,l:m), view(out,m+1:r), lt)
            copyto!(out,l,scratch,1,r-l+1)
        end
        w *= 2
    end
    out
end

function sorted_positions(o)
    sort!(collect(eachindex(o.x)); alg=MergeSort, lt=o)
end

include("stacks.jl")
include("restore.jl")
include("packets.jl")
include("pairing.jl")
include("chunks.jl")
include("queues.jl")

function solve(x::Vector, k::Int, method::Symbol, counts, width::Int)
    k >= 2 || throw(ArgumentError("k must be at least two"))
    method in METHODS || throw(ArgumentError("unknown method $method"))
    o = Order(x, counts)
    if method == :sort || k > length(x)
        return Output(Int[], sorted_positions(o))
    end
    method == :pairing && return pair_solution(o,k)
    if method in (:chunks,:queues,:ranks,:narrow)
        p = method == :narrow ? width : k
        1 <= p <= k || throw(ArgumentError("chunk width must lie in 1:k"))
        return chunk_solution(o,k,p,Val(method))
    end
    if method in (:packets, :tuned)
        # A width above n can only trigger the sorting base case.
        p = method == :packets ? (k > length(x) ÷ k ? length(x) : k*k) : width
        p >= 1 || throw(ArgumentError("packet width must be positive"))
        return packet_solution(o,k,p)
    end
    tree = method != :stacks
    groups, saved, batches = forward(o,k,Val(tree),Val(maximal(method)))
    rem = if maximal(method)
        restore!(o, k, groups, saved, Val(method == :balanced))
    else
        reverse_merge!(saved, o, tree)
    end
    Output(groups,rem)
end

"""Return disjoint groups of k indices (flat) and the sorted unused indices."""
extract(x,k,method=:stacks; width=2) = solve(x,k,method,nothing,width)
function measured(x,k,method=:stacks; width=2)
    counts = Counts()
    solve(x,k,method,counts,width), counts
end

end
