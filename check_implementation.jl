using QuickEnv
using Random
include("Extraction.jl")
using .Extraction
include("cases.jl")

module Previous
include("reference/chunks/ranks.jl")
end
module Current
include("reference/chunks/queues.jl")
include("reference/chunks/pairing.jl")
end

function check_result(x,k,method,(groups,rem))
    out = extract(x,k,method)
    validate(x,k,out; require_maximal=maximal(method))
    @assert out.remainder == rem && length(out.groups) == k*length(groups)
    for (i,g) in enumerate(groups)
        @assert view(out.groups,(i-1)*k+1:i*k) == g
    end
end

struct Traced
    value::Int
    index::Int
    calls::Vector{Tuple{Int,Int}}
end
function Base.isless(a::Traced,b::Traced)
    push!(a.calls,(a.index,b.index))
    a.value < b.value
end

function check_versions()
    total = additional = 0
    for k in (2,3,4,5,8,16), f in FAMILIES, n in unique((2k^3-1,2k^3,2k^3+1,4097,16385))
        x = instance(f,n,k,827+n)
        check_result(x,k,:pairing,Current.pairing(x,k))
        check_result(x,k,:chunks,Current.BlockScan.extract_blocks(x,k))
        check_result(x,k,:ranks,Previous.Balanced.extract_maximal(x,k))
        check_result(x,k,:queues,Current.Balanced.extract_maximal(x,k))
        calls = Tuple{Int,Int}[]
        y = [Traced(x[i],i,calls) for i in eachindex(x)]
        a = extract(y,k,:chunks)
        expected = copy(calls)
        for m in (:queues,:ranks)
            empty!(calls)
            b = extract(y,k,m)
            @assert calls == expected
            additional += m == :queues && length(b.groups) > length(a.groups)
        end
        total += 1
    end
    println(total," inputs, four exact output checks and two trace comparisons each. ",
            "Queues added groups in ",additional," cases.")
end

check_versions()
