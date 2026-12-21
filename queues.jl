# Each node in the merge tree uses offsets into one position-sorted list y.
# Queue links can be reused as soon as a head is consumed. A zero label
# means that the original position has already left in a group.
struct Fronts
    head::Row
    tail::Row
end
Fronts(k) = Fronts(zeros(Int,2k),zeros(Int,2k))

function splice_chain!(q,next,i,a,b)
    if q.head[i] == 0
        q.head[i] = a
    else
        next[q.tail[i]] = a
    end
    q.tail[i] = b
    next[b] = 0
end

function make_queues!(q,next,old,y,label,initial,::Val{direct}) where direct
    height = 0
    @inbounds for t in eachindex(y)
        z = label[y[t]]
        z == 0 && continue
        j = initial ? height : min(height,old[t]-1)
        while j > 0 && label[y[q.tail[j]]] > z
            j -= 1
        end
        j += 1
        if j > height
            q.head[j] = 0
            height = j
        end
        splice_chain!(q,next,j,t,t)
        direct || (old[t] = j)
    end
    height
end

function empty_front(q,k)
    for i in 1:k
        q.head[i] == 0 && return i
    end
    0
end

function reduce_fronts!(groups,y,k,label,q,out,next,h,::Val{direct}) where direct
    direct && fill!(view(out.head,1:h-1),0)
    e = empty_front(q,k)
    j = 1
    @inbounds while e == 0
        a,b = q.head[j],q.head[j+1]
        if a < b && label[y[a]] < label[y[b]]
            j += 1
            j < k && continue
            for i in 1:k
                t = q.head[i]
                push!(groups,y[t])
                label[y[t]] = 0
                q.head[i] = next[t]
            end
            e = empty_front(q,k)
            j = 1
        else
            i = a < b ? j : j+1
            t = q.head[i]
            q.head[i] = next[t]
            direct && splice_chain!(out,next,j,t,t)
            q.head[i] == 0 && (e = i)
            j = max(1,i-1)
        end
    end
    direct || return
    for i in 1:h
        q.head[i] == 0 && continue
        splice_chain!(out,next,i < e ? i : i-1,q.head[i],q.tail[i])
    end
end

function prune!(groups,y,k,label,workspace,counts,mode::Val{direct}) where direct
    length(y) < k && return
    q,out,next,old = workspace
    resize!(next,length(y))
    direct || resize!(old,length(y))
    h = make_queues!(q,next,old,y,label,true,mode)
    @assert h <= 2k-2
    h < k && return
    while h >= k
        isnothing(counts) || (counts.reductions += 1)
        reduce_fronts!(groups,y,k,label,q,out,next,h,mode)
        if direct
            q,out = out,q
            h -= 1
        else
            newh = make_queues!(q,next,old,y,label,false,mode)
            @assert newh < h
            h = newh
        end
    end
    filter!(i -> label[i] != 0,y)
end

# Concatenate the leaves, storing end offsets even for empty runs. One
# balanced merge level can compact both arrays in place from left to right.
function pack_phase(rows,k,remaining)
    data = sizehint!(Int[],length(remaining)+sum(length,rows; init=0))
    ends = Int[]
    for row in rows
        n = length(row)
        b = full_block(n,k,k) ? 2k*k*k : n
        for i in 1:b
            for j in n-i+1:-b:1
                push!(data,row[j])
            end
            push!(ends,length(data))
        end
    end
    append!(data,remaining)
    push!(ends,length(data))
    data,ends
end

function restore_chunks!(groups,rest,history,k,n,counts,mode)
    label = Vector{Int}(undef,n)
    for (j,i) in enumerate(rest)
        label[i] = j
    end
    workspace = (Fronts(k),Fronts(k),Int[],Int[])
    remaining,y = Int[],Int[]
    for rows in Iterators.reverse(history)
        data,ends = pack_phase(rows,k,remaining)
        while length(ends) > 1
            left = used = 0
            for i in 1:2:length(ends)
                mid = ends[i]
                right = ends[min(i+1,length(ends))]
                combine!(y,view(data,left+1:mid),view(data,mid+1:right),isless)
                i < length(ends) && prune!(groups,y,k,label,workspace,counts,mode)
                copyto!(data,used+1,y,1,length(y))
                used += length(y)
                ends[(i+1)÷2] = used
                left = right
            end
            resize!(data,used)
            resize!(ends,cld(length(ends),2))
        end
        remaining = data
    end
    filter!(i -> label[i] != 0,rest)
    @assert length(rest) == length(remaining)
end
