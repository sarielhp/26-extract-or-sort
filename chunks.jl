# A block contains 2k² chunks of p entries each. The theorem uses p=k.
# Guard before forming the product, even when k is close to typemax(Int).
full_block(n,k,p) = n ÷ 2 ÷ k ÷ k >= p

function extend_chunks!(o,order,p,width,live,parent,stacks)
    foreach(empty!,stacks)
    scan!(o.counts,length(live))
    @inbounds for block in Iterators.partition(eachindex(live),width)
        h = length(stacks)-1
        for c in block
            live[c] || continue
            parent[c] = 0
            while h > 0
                if !isempty(stacks[h]) && o(order[last(stacks[h])*p],order[(c-1)*p+1])
                    parent[c] = pop!(stacks[h])
                    break
                end
                h -= 1
            end
            push!(stacks[h+1],c)
        end
    end
end

function report_chunks!(o,order,p,k,live,parent,c,groups)
    v = c
    @inbounds while parent[v] != 0
        a = parent[v]
        o(order[(a-1)*p+1],order[v*p]) || return
        v = a
    end
    base = length(groups)
    resize!(groups,base+k*p)
    @inbounds for h in k:-1:1
        for t in 1:p
            groups[base+(t-1)*k+h] = order[(c-1)*p+t]
        end
        live[c] = false
        c = parent[c]
    end
end

function chunk_phase!(o,active,k,p,groups,present)
    isnothing(o.counts) || (o.counts.levels += 1)
    b = 2k*k*p
    full = length(active) ÷ b * b
    order = active[1:full]
    for block in Iterators.partition(order,b)
        sort!(block; lt=o, rev=true, alg=MergeSort)
    end
    rows = Row[]
    if full < length(active)
        tail = sort!(active[full+1:end]; lt=o, alg=MergeSort)
        present[tail] .= false
        push!(rows,tail)
    end
    live = trues(full ÷ p)
    parent = Vector{Int}(undef,length(live))
    stacks = [Int[] for _ in 1:k]
    for _ in 1:k
        extend_chunks!(o,order,p,b÷p,live,parent,stacks)
        for c in stacks[k]
            report_chunks!(o,order,p,k,live,parent,c,groups)
        end
        @inbounds for h in 1:k-1
            isempty(stacks[h]) && continue
            row = sizehint!(Int[],p*length(stacks[h]))
            for c in Iterators.reverse(stacks[h])
                for j in c*p:-1:(c-1)*p+1
                    push!(row,order[j])
                end
                live[c] = false
            end
            push!(rows,row)
        end
        any(live) || break
    end
    s = count(live)
    @assert 4s <= 3length(live)
    isnothing(o.counts) || (o.counts.deferred += s*p)
    @inbounds for c in eachindex(live)
        for j in (c-1)*p+1:c*p
            present[order[j]] = live[c]
        end
    end
    filter!(i -> present[i],active)
    rows
end

function ordinary_chunks(o,k,p,::Val{restore}) where restore
    active = collect(eachindex(o.x))
    groups = sizehint!(Int[],length(active))
    present = trues(length(active))
    history = Vector{Row}[]
    saved = Row[]
    scratch = Int[]
    while full_block(length(active),k,p)
        rows = chunk_phase!(o,active,k,p,groups,present)
        restore && push!(history,rows)
        push!(saved,merge_runs!(rows,o,scratch))
    end
    rest = sort!(active; lt=o, alg=MergeSort)
    restore && !isempty(rest) && push!(history,[rest])
    for row in Iterators.reverse(saved)
        rest = combine!(Int[],row,rest,o)
    end
    groups,rest,history
end

function chunk_solution(o,k,p,::Val{method}) where method
    groups,rest,history = ordinary_chunks(o,k,p,Val(maximal(method)))
    if maximal(method) && length(rest) >= k
        restore_chunks!(groups,rest,history,k,length(o.x),o.counts,Val(method == :queues))
    end
    Output(groups,rest)
end
