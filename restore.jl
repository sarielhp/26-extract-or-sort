# Rank lists are linked by input position. Reuse all storage between nodes.
struct Ranks
    rank::Row       # zero marks a deletion
    next::Row
    head::Row
    tail::Row
    bad::Row
end
Ranks(n,k) = Ranks(zeros(Int,n),zeros(Int,n),zeros(Int,2k),zeros(Int,2k),Int[])

function rank!(r, y, o, down)
    height = 0
    @inbounds for i in y
        if down
            # Only a deletion within this merge gives an upper bound.
            h = min(r.rank[i],height+1)
            while h > 1 && !o(r.tail[h-1],i)
                h -= 1
            end
        else
            h = 1
            hi = height+1
            while h < hi
                mid = (h+hi) >> 1
                if o(r.tail[mid],i)
                    h = mid+1
                else
                    hi = mid
                end
            end
        end
        if h > height
            height = h
            r.head[h] = i
        else
            r.next[r.tail[h]] = i
        end
        r.tail[h] = i
        r.rank[i] = h
        r.next[i] = 0
    end
    height
end

@inline function skip_index(r,j,o)
    a,b = r.head[j],r.head[j+1]
    a > b ? j+1 : (o(a,b) ? 0 : j)
end

function failures!(r,lo,hi,o)
    for j in lo:hi
        skip_index(r,j,o) == 0 || push!(r.bad,j)
    end
end

function block_paths!(r,k,o,groups)
    empty!(r.bad)
    failures!(r,1,k-1,o)
    while true
        if isempty(r.bad)
            exhausted = false
            for h in 1:k
                i = r.head[h]
                push!(groups,i)
                r.rank[i] = 0
                r.head[h] = r.next[i]
                exhausted |= r.head[h] == 0
            end
            exhausted && break
            failures!(r,1,k-1,o)
        else
            h = skip_index(r,pop!(r.bad),o)
            h == 0 && continue
            r.head[h] = r.next[r.head[h]]
            r.head[h] == 0 && break
            failures!(r,max(1,h-1),min(k-1,h),o)
        end
    end
end

function node!(a,b,r,k,o,groups,down)
    isempty(a) && return b
    isempty(b) && return a
    y = combine!(Int[],a,b,isless)
    length(y) < k && return y
    height = rank!(r,y,o,false)
    while height >= k
        isnothing(o.counts) || (o.counts.reductions += 1)
        block_paths!(r,k,o,groups)
        filter!(i -> r.rank[i] != 0,y)
        height = rank!(r,y,o,down)
    end
    y
end

function restore!(o,k,groups,saved,::Val{balanced}) where balanced
    r = Ranks(length(o.x),k)
    rem = Int[]
    if balanced
        # Align blocks at the first forward round, even if the last is short.
        while !isempty(saved)
            start = 1 + ((length(saved)-1) ÷ k)*k
            rows = saved[start:end]
            resize!(saved,start-1)
            push!(rows,rem)
            while length(rows) > 1
                m = length(rows)
                for i in 1:2:m-1
                    rows[(i+1)÷2] = node!(rows[i],rows[i+1],r,k,o,groups,true)
                end
                isodd(m) && (rows[(m+1)÷2] = rows[m])
                resize!(rows,cld(m,2))
            end
            rem = only(rows)
        end
    else
        while !isempty(saved)
            rem = node!(pop!(saved),rem,r,k,o,groups,false)
        end
    end
    height = rank!(r,rem,o,false)
    rows = [Int[] for _ in 1:height]
    for i in Iterators.reverse(rem)
        push!(rows[r.rank[i]],i)
    end
    merge_runs!(rows,o,Int[])
end
