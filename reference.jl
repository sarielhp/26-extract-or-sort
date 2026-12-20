using QuickEnv
using Random
include("Extraction.jl")
using .Extraction
include("cases.jl")

# This also runs the original check.jl tests. Its code lives in its own module.
module Paper
include("reference/check.jl")
include("reference/balanced.jl")
end

function verify(x,k)
    y = [(a,i) for (i,a) in enumerate(x)]
    n = length(x)
    for m in (:stacks,:tree,:packets,:tuned,:sequential,:balanced)
        g = Paper.Row[]
        r = if m in (:stacks,:tree)
            Paper.simple!(g,y,k)
        elseif m in (:packets,:tuned)
            p = m == :packets ? k*k : 2
            Paper.packets!(g,y,k,zeros(Int,3),zeros(Int,n),zeros(Int,n),p)
        elseif m == :sequential
            raw = Paper.maximal!(g,y,k,zeros(Int,3),zeros(Int,n))
            Paper.combine(reverse.(Paper.ranks(raw)))
        else
            Paper.balanced!(g,y,k,zeros(Int,5))
        end
        out = extract(x,k,m)
        # The paper's maximal implementations may skip short final rounds.
        # Reducing in another order may legitimately select different groups.
        if !maximal(m)
            @assert last.(r) == out.remainder
            @assert [a[2] for row in g for a in row] == out.groups
        end
        Paper.validate(y,k,[y[b] for b in Iterators.partition(out.groups,k)],
                       y[out.remainder]; maximal=maximal(m))
    end
end

function run_reference()
    total = 0
    for k in 2:5, n in (37,8k^4,5*8k^4+7), family in FAMILIES
        verify(instance(family,n,k,3897+n),k)
        total += 1
    end
    println("Paper cross-checks = ",total," cases × six extraction methods")
end
run_reference()
