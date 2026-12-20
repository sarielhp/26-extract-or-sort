using QuickEnv
# Included by check.jl. The pairwise merge there uses two sorted rows.
function simple!(groups,x,k)
    n = length(x)
    k > n && return sort(x)
    # Extra sentinel n+1 follows the last live entry and precedes the first.
    root = n+1
    prev = [root; collect(1:n)]
    nxt = [collect(2:root); 1]
    parent = zeros(Int,n)
    function unlink(i)
        nxt[prev[i]] = nxt[i]
        prev[nxt[i]] = prev[i]
    end
    saved = Row[]
    while nxt[root] != root
        s = [Int[] for _ in 1:k-1]
        i = nxt[root]
        visits = removed = 0
        while i != root
            visits += 1
            after = nxt[i]
            h = k-1
            while h > 0 && (isempty(s[h]) || x[last(s[h])] > x[i])
                h -= 1
            end
            parent[i] = h == 0 ? 0 : pop!(s[h])
            if h+1 == k
                path = Row()
                j = i
                while j != 0
                    push!(path,x[j])
                    unlink(j)
                    removed += 1
                    j = parent[j]
                end
                push!(groups,reverse!(path))
            else
                push!(s[h+1],i)
            end
            i = after
        end
        for stack in s
            isempty(stack) && continue
            row = x[reverse(stack)]
            @assert issorted(row)
            push!(saved,row)
            for j in stack
                unlink(j)
                removed += 1
            end
        end
        @assert visits <= k * removed
    end
    answer = E[]
    for row in Iterators.reverse(saved)
        answer = combine([answer,row])
    end
    answer
end
