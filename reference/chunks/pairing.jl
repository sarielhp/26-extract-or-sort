using QuickEnv

# Return positions in the current input. Break ties by input position when merging.
function merge_positions(x, u, v)
    result = Int[]
    i = j = 1
    while i <= length(u) || j <= length(v)
        if j > length(v) || (i <= length(u) && isless((x[u[i]],u[i]), (x[v[j]],v[j])))
            push!(result, u[i])
            i += 1
        else
            push!(result, v[j])
            j += 1
        end
    end
    result
end

"""Return groups of k positions and all other positions in stable key order."""
function pairing(x::Vector, k::Int)
    k >= 1 || throw(ArgumentError("k must be positive"))
    isempty(x) && return (Vector{Int}[], Int[])
    k == 1 && return ([[i] for i in eachindex(x)], Int[])

    stack, right, mate = Int[], Int[], Int[]
    left = falses(length(x))
    for j in eachindex(x)
        if isempty(stack) || isless(x[j], x[last(stack)])
            push!(stack, j)
        else
            i = pop!(stack)
            push!(right, j)
            push!(mate, i)
            left[i] = true
        end
    end

    # The right endpoints arrive in input order. Their mates need not.
    shorter, r = pairing(x[right], k-1)
    groups = Vector{Int}[]
    for g in shorter
        i = mate[first(g)]
        left[i] = false
        push!(groups, [i; right[g]])
    end
    unused = findall(left)
    more, s = pairing(x[unused], k)
    for g in more
        push!(groups, unused[g])
    end
    rest = merge_positions(x, right[r], unused[s])
    groups, merge_positions(x, rest, reverse!(stack))
end
