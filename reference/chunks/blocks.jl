using QuickEnv

module BlockScan

export extract_blocks

mutable struct Counts
    rounds::Int
    phases::Int
    rejected::Int
end
Counts() = Counts(0,0,0)

# Chunk c occupies positions (c-1)k+1 through ck of the block-sorted array.
# The chunks of a block are consecutive, including those marked in earlier rounds.
firstslot(c,k) = (c-1)*k+1
has_full(n,k) = n ÷ 2 ÷ k ÷ k >= k

function extend!(key,order,k,width,live,parent,stacks)
    for block in Iterators.partition(eachindex(live),width)
        h = k-1
        for c in block
            live[c] || continue
            parent[c] = 0
            while h > 0
                if !isempty(stacks[h])
                    a = last(stacks[h])
                    if isless(key(order[a*k]),key(order[firstslot(c,k)]))
                        parent[c] = pop!(stacks[h])
                        break
                    end
                end
                h -= 1
            end
            push!(stacks[h+1],c)
        end
    end
    nothing
end

function increasing(key,order,k,parent,c)
    while parent[c] != 0
        a = parent[c]
        isless(key(order[firstslot(a,k)]),key(order[c*k])) || return false
        c = a
    end
    true
end

function report!(groups,order,k,parent,c,live)
    columns = [Vector{Int}(undef,k) for _ in 1:k]
    for h in k:-1:1
        for j in 1:k
            columns[j][h] = order[(c-1)*k+j]
        end
        live[c] = false
        c = parent[c]
    end
    append!(groups,columns)
end

function scan!(key,order,k,width,live,groups,rows,counts)
    counts.rounds += 1
    stacks = [Int[] for _ in 1:k]
    parent = zeros(Int,length(live))
    extend!(key,order,k,width,live,parent,stacks)
    rejected = 0
    for c in stacks[k]
        if increasing(key,order,k,parent,c)
            report!(groups,order,k,parent,c,live)
        else
            rejected += 1
        end
    end
    @assert rejected <= (length(live) ÷ width)*(k-1)
    counts.rejected += rejected
    for h in 1:k-1
        isempty(stacks[h]) && continue
        row = Int[]
        for c in Iterators.reverse(stacks[h])
            append!(row,@view order[c*k:-1:firstslot(c,k)])
            live[c] = false
        end
        push!(rows,row)
    end
end

function merge_rows!(key,rows)
    isempty(rows) && return Int[]
    while length(rows) > 1
        merged = Vector{Int}[]
        for i in 1:2:length(rows)
            a = rows[i]
            if i == length(rows)
                push!(merged,a)
                break
            end
            b = rows[i+1]
            r = Int[]
            j = l = 1
            while j <= length(a) || l <= length(b)
                if l > length(b) || (j <= length(a) && isless(key(a[j]),key(b[l])))
                    push!(r,a[j])
                    j += 1
                else
                    push!(r,b[l])
                    l += 1
                end
            end
            push!(merged,r)
        end
        rows = merged
    end
    only(rows)
end

function phase!(key,active,k,groups,present,counts)
    counts.phases += 1
    b = 2*k^3
    full = length(active) ÷ b * b
    order = active[1:full]
    for block in Iterators.partition(order,b)
        sort!(block;by=key,rev=true,alg=MergeSort)
    end
    rows = Vector{Int}[]
    if full < length(active)
        tail = sort!(active[full+1:end];by=key,alg=MergeSort)
        push!(rows,tail)
        present[tail] .= false
    end
    live = trues(full ÷ k)
    for _ in 1:k
        scan!(key,order,k,b ÷ k,live,groups,rows,counts)
        any(live) || break
    end
    @assert 4count(live) <= 3length(live)
    for j in eachindex(order)
        present[order[j]] = live[cld(j,k)]
    end
    filter!(p -> present[p],active)
    rows
end

"""Return groups of original positions and a stable sorted remainder."""
function extract_blocks(x,k::Integer; counts=Counts(),history=nothing)
    k >= 2 || throw(ArgumentError("k must be at least two"))
    active = collect(1:length(x))
    key(i) = (x[i],i)
    groups = Vector{Int}[]
    present = trues(length(x))
    saved = Vector{Int}[]
    while has_full(length(active),k)
        # The guard ensures 2k³ fits an array index even if k has a narrow type.
        rows = phase!(key,active,Int(k),groups,present,counts)
        isnothing(history) || push!(history,rows)
        push!(saved,merge_rows!(key,rows))
    end
    rest = sort!(active;by=key,alg=MergeSort)
    isnothing(history) || isempty(rest) || push!(history,[rest])
    for row in Iterators.reverse(saved)
        rest = merge_rows!(key,[row,rest])
    end
    groups,rest
end
end
