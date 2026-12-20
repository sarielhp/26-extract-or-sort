# Packet id q identifies sorted positions (q-1)p+1:qp in the block array.
# State 0 = still active, 1 = deferred, 2 = output or saved for merging.
function packet_scan!(o, k, p, perblock, sorted, todo, state, parent, below,
                      tops, groups, rows)
    scan!(o.counts,length(todo))
    fill!(tops,0)
    @inbounds for q in todo
        h = k-1
        while h > 0 && (tops[h] == 0 || o(sorted[q*p],sorted[tops[h]*p]))
            h -= 1
        end
        if h > 0
            t = tops[h]
            if o(sorted[(q-1)*p+1],sorted[t*p])
                state[q] = 1
                continue
            end
            parent[q] = t
            tops[h] = below[t]
        else
            parent[q] = 0
        end
        if h+1 < k
            below[q] = tops[h+1]
            tops[h+1] = q
        else
            start = length(groups)
            resize!(groups,start+k*p)
            t = q
            for col in k:-1:1
                state[t] = 2
                for j in 1:p
                    groups[start+(j-1)*k+col] = sorted[(t-1)*p+j]
                end
                t = parent[t]
            end
        end
    end
    # Reading top first encounters the last push of each block first.
    for t in tops
        t == 0 && continue
        lastblock = -1
        row = Int[]
        while t != 0
            block = (t-1) ÷ perblock
            if block == lastblock
                state[t] = 2
                append!(row,view(sorted,(t-1)*p+1:t*p))
            else
                lastblock = block
                state[t] = 1
            end
            t = below[t]
        end
        isempty(row) || push!(rows,row)
    end
    filter!(q -> iszero(state[q]),todo)
end

function packet_call!(o,k,p,active,pending,groups,scratch)
    n = length(active)
    # Division tests guard against overflow, including a very large k.
    if n ÷ p ÷ k ÷ k < 8
        return sort!(active; alg=MergeSort,lt=o,scratch)
    end
    isnothing(o.counts) || (o.counts.levels += 1)
    perblock = 8k*k
    b = perblock*p
    full = n - n%b
    np = full ÷ p
    sorted = copy(active)
    todo = sizehint!(Int[],np)
    rows = Row[]
    for i in 1:b:full
        sort!(view(sorted,i:i+b-1); alg=MergeSort,lt=o,scratch)
        last = (i+b-1) ÷ p
        append!(todo,last:-1:last-perblock+1)
    end
    if full < n
        push!(rows,sort!(sorted[full+1:end]; alg=MergeSort,lt=o,scratch))
    end
    state = zeros(UInt8,np)
    parent,below,tops = similar(todo),similar(todo),zeros(Int,k-1)
    for _ in 1:k
        isempty(todo) && break
        packet_scan!(o,k,p,perblock,sorted,todo,state,parent,below,tops,groups,rows)
    end
    for q in 1:np
        if state[q] != 2
            for j in (q-1)*p+1:q*p
                pending[sorted[j]] = true
            end
        end
    end
    filter!(i -> pending[i],active)
    for i in active
        pending[i] = false
    end
    isnothing(o.counts) || (o.counts.deferred += length(active))
    if !isempty(active)
        push!(rows, packet_call!(o,k,p,active,pending,groups,scratch))
    end
    merge_runs!(rows,o,scratch)
end

function packet_solution(o,k,p)
    n = length(o.x)
    n ÷ p ÷ k ÷ k < 8 && return Output(Int[],sorted_positions(o))
    groups = sizehint!(Int[],n)
    rem = packet_call!(o,k,p,collect(1:n),zeros(Bool,n),groups,Int[])
    Output(groups,rem)
end
