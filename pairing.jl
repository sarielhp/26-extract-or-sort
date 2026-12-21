# Fill groups from the right. At depth k each group still has k-1 slots
# reserved on the left for the callers that supplied its right endpoints.
function pair_node!(o, input, k, stride, groups, mate, left)
    n = length(input)
    n == 0 && return Int[]
    start = length(groups)
    if k == 1
        resize!(groups,start+n*stride)
        @inbounds for t in eachindex(input)
            groups[start+t*stride] = input[t]
        end
        return Int[]
    end
    scan!(o.counts,n)
    stack = Int[]
    right = sizehint!(Int[],n÷2)
    partners = sizehint!(Int[],n÷2)
    @inbounds for j in input
        if isempty(stack) || o(j,last(stack))
            push!(stack,j)
        else
            push!(partners,pop!(stack))
            push!(right,j)
        end
    end
    reverse!(stack)
    isempty(right) && return stack
    r = pair_node!(o,right,k-1,stride,groups,mate,left)
    # Rebuild the map after the recursive call, which shares its storage.
    @inbounds for t in eachindex(right)
        mate[right[t]] = partners[t]
        left[partners[t]] = true
    end
    @inbounds for t in start+stride-k+1:stride:length(groups)
        i = mate[groups[t+1]]
        groups[t] = i
        left[i] = false
    end
    unused = sizehint!(Int[],length(right)-(length(groups)-start)÷stride)
    @inbounds for i in input
        if left[i]
            push!(unused,i)
            left[i] = false
        end
    end
    s = pair_node!(o,unused,k,stride,groups,mate,left)
    rest = combine!(Int[],r,s,o)
    isempty(stack) ? rest : combine!(Int[],rest,stack,o)
end

function pair_solution(o,k)
    input = collect(eachindex(o.x))
    groups = sizehint!(Int[],length(input))
    rest = pair_node!(o,input,k,k,groups,similar(input),zeros(Bool,length(input)))
    Output(groups,rest)
end
