using QuickEnv
using Random
include("check.jl")
function trace()
    v = [70,78,50,58,30,38,10,18,90,98,33,41,23,31,11,19,110,118,8,9,5,7,1,4]
    x = [(a,i) for (i,a) in enumerate(v)]
    todo = [x[i:i+1] for i in 1:2:24]
    groups = Row[]
    rows = Row[]
    marks = zeros(Int,24)
    scan!(groups,rows,todo,3,p->cld(p[1][2],8),marks,zeros(Int,3))
    @assert isempty(todo)
    @assert first.(only(rows)) == [5,7,8,9,23,31,50,58,70,78]
    @assert [first.(g) for g in groups] == [[10,90,110],[18,98,118]]
    @assert v[marks .== 1] == [30,38,33,41,11,19,1,4]
    validate(x,3,groups,combine([only(rows),sort(x[marks .== 1])]))
    println("packet example OK")
end
function slowrank(v)
    d = ones(Int, length(v))
    for j in eachindex(v), i in 1:j-1
        v[i] <= v[j] && (d[j]=max(d[j],1+d[i]))
    end
    d
end
function single_deletions()
    count = 0
    for n in 1:8, tup in Iterators.product(ntuple(_ -> 0:2,n)...)
        v = collect(tup)
        d = slowrank(v)
        for i in 1:n
            before = deleteat!(copy(d),i)
            after = slowrank(deleteat!(copy(v),i))
            drops = before .- after
            @assert all(t -> t in 0:1,drops)
            for h in 1:maximum(d)
                delta = drops[before .== h]
                ones_ix = findall(==(1),delta)
                @assert isempty(ones_ix) || length(ones_ix) == last(ones_ix)-first(ones_ix)+1
            end
            count += 1
        end
    end
    println("deletions checked: ",count)
end
trace()
single_deletions()

include("balanced.jl")
balanced_tests()
