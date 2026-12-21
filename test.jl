using QuickEnv
using Random
using Test
include("Extraction.jl")
using .Extraction
include("cases.jl")

function check(x,k; instrument=true)
    before = copy(x)
    stack = extract(x,k,:stacks)
    for m in METHODS
        out = extract(x,k,m)
        validate(x,k,out; require_maximal=maximal(m))
        @assert m != :tree || out == stack
        if instrument
            counted,c = measured(x,k,m)
            @assert counted == out
            m in (:packets,:tuned) && @assert c.deferred <= 3length(x)
        end
        @assert isequal(x,before)
    end
end

function exhaustive()
    total = 0
    for n in 0:9, v in Iterators.product(ntuple(_ -> 0:2,n)...), k in 2:max(2,n)
        check(Int[v...],k; instrument=false)
        total += 1
    end
    println("Exhaustive ternary (input,k) cases × ",length(METHODS)," methods = ",total)
end

function structured()
    total = 0
    for k in (2,3,4,5,8,16,32), family in FAMILIES, n in (2k,513,4096)
        check(instance(family,n,k,827+n),k)
        total += 1
    end
    for k in 2:6, p in (1,2,k,k*k), family in FAMILIES
        b = 8k*k*p
        for n in (b-1,b,b+1,4b+3)
            x = instance(family,n,k,171+n)
            out,c = measured(x,k,:tuned; width=p)
            validate(x,k,out)
            @assert out == extract(x,k,:tuned; width=p)
            @assert (c.levels > 0) == (n >= b)
            @assert c.deferred <= 3n
            if p == k*k
                @assert out == extract(x,k,:packets)
            end
            total += 1
        end
    end
    println("Structured and packet boundary cases = ",total)
end

function checks()
    exhaustive()
    structured()
    for k in 2:5
        n = 8k^4 * 8k^2
        x = instance(:perfect,n,k,0)
        out,c = measured(x,k,:packets)
        @test isempty(out.groups) && c.levels >= 2
        validate(x,k,out)
        runs = instance(:short_runs,128*(k-1),k,0)
        @test measured(runs,k,:stacks)[2].visits == length(runs)*k÷2
    end
    for k in 2:8, tree in (true,false), mode in 0:2
        x = instance(:ties,1024,k,278)
        supply = b -> sort!(reverse(collect(b)[1:(mode+1):end]); by=i -> x[i],alg=MergeSort)
        out,all = batch_merge(supply,x,k; tree)
        @test out == extract(x,k,tree ? :tree : :stacks)
        @test issorted(x[all]) && allunique(all) && issubset(out.remainder,all)
        mode == 0 && @test length(all) == length(x)
    end
    for k in (2,3,11,typemax(Int))
        check(["d","c","a","b","b"],k)
        check([NaN,0.0,-0.0,Inf,-Inf,NaN],k)
    end
    @test_throws ArgumentError extract([1,2],1)
    @test_throws ArgumentError extract([1,2],2,:unknown)
    @test_throws ArgumentError extract([1,2],2,:tuned; width=0)
    @test_throws ArgumentError extract([1,2],2,:narrow; width=0)
    @test_throws ArgumentError extract([1,2],2,:narrow; width=3)
    @test measured(instance(:wrapped,5120,3,0),3,:balanced)[2].reductions > 0
end

@testset "Chunk widths, phases and restoration" begin
    for k in (2,3,4,8,16), p in unique((1,2,k))
        b = 2k*k*p
        for n in (b-1,b,b+1,k*b-1,k*b)
            x = collect(1:n)
            out,c = measured(x,k,:narrow; width=p)
            validate(x,k,out)
            @test (c.levels > 0) == (n >= b)
            @test length(out.groups) == (n == k*b ? n : 0)
            @test c.deferred <= 3n
        end
        for f in FAMILIES
            x = instance(f,4k*b+3,k,87)
            out,c = measured(x,k,:narrow; width=p)
            validate(x,k,out)
            @test out == extract(x,k,:narrow; width=p)
            @test c.deferred <= 3length(x)
            p == k || continue
            @test out == extract(x,k,:chunks)
            for m in (:queues,:ranks)
                restored,t = measured(x,k,m)
                validate(x,k,restored; require_maximal=true)
                @test c.comparisons == t.comparisons
                @test view(restored.groups,eachindex(out.groups)) == out.groups
            end
        end
    end
end

@testset "Extraction" checks()
# Check that the reported comparisons equal the number of primitive key calls.
struct KeyProbe
    key::Int
    count::Base.RefValue{Int}
end
function Base.isless(a::KeyProbe,b::KeyProbe)
    a.count[] += 1
    a.key < b.key
end

@testset "Comparison accounting" begin
    for m in METHODS, k in (2,3,4,8), f in (:random,:ties,:wrapped)
        x = instance(f,12000,k,231+k)
        calls = Ref(0)
        probed = [KeyProbe(v,calls) for v in x]
        plain = extract(probed,k,m)
        out,c = measured(x,k,m)
        @test plain == out && calls[] == c.comparisons
    end
end

@testset "First possible packet group" begin
    for k in (2,3,4,8,16), p in (2,k*k)
        threshold = 8k^3*p
        for n in (threshold-1,threshold)
            x = collect(1:n)
            method = p == k*k ? :packets : :tuned
            out,c = measured(x,k,method; width=p)
            validate(x,k,out)
            @test c.levels > 0
            @test length(out.groups) == (n == threshold ? n : 0)
        end
    end
end
