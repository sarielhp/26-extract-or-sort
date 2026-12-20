using QuickEnv
# Functions called from check.jl. Exercise a single packet scan independently
# of the block threshold and the recursive base case.
function isolated(v, k, b, stats)
    x = [(a,i) for (i,a) in enumerate(v)]
    todo = Row[]
    for j in 1:b:length(x)
        block = sort(x[j:j+b-1])
        for t in b:-2:2
            push!(todo,block[t-1:t])
        end
    end
    marks = zeros(Int,length(x))
    groups = Row[]
    rows = Row[]
    scan!(groups,rows,todo,k,q -> (q[1][2]-1) ÷ b,marks,stats)
    @assert 2k*length(todo) <= length(v)*(k-1)
    for q in todo, a in q
        @assert marks[a[2]] == 0
        marks[a[2]] = 2
    end
    # No algorithmic fallback. Account for each as-yet unresolved position
    # as a distinct singleton row only in the partition oracle.
    for a in x
        marks[a[2]] == 0 || push!(rows, [a])
    end
    validate(x,k,groups,combine(rows))
    stats[1] += 1
    stats[3] += length(groups)
end

function permutations!(x,i,stats)
    if i == length(x)
        for k in 2:4, b in (2,4)
            isolated(x,k,b,stats)
        end
        return
    end
    for j in i:length(x)
        x[i],x[j] = x[j],x[i]
        permutations!(x,i+1,stats)
        x[i],x[j] = x[j],x[i]
    end
end

function isolation_checks()
    stats = zeros(Int,3)
    permutations!(collect(1:8),1,stats)
    println("isolated scans = ",stats[1],", deferrals at inspection = ",stats[2],
            ", emitted groups = ",stats[3])
    # Every full block on a decreasing input contributes a dropped run-end
    # packet. With 8k² such blocks the recursive input fills a real block.
    for k in 2:5
        n = (8k^2)^2 * k^2
        x = [(n-i,i) for i in 1:n]
        groups = Row[]
        stats .= 0
        rem = packets!(groups,x,k,stats,zeros(Int,n),zeros(Int,n),k^2)
        @assert stats[1] == 2 && isempty(groups)
        validate(x,k,groups,rem)
    end
    println("forced full-size recursive packet calls passed for k=2:5")
end
