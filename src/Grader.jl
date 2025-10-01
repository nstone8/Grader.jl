module Grader
import REPL
using DataFrames, CSVFiles, FileIO, REPL.TerminalMenus

export grade, AbstractPrompt, TextPrompt, colname, prompt, responsetype
export TextPrompt, SelectPrompt

"""
`AbstractPrompt`
Supertype for various prompts. Subtypes are expected to implement `prompt` and
`colname` and can optionally implement `responsetype`
"""
abstract type AbstractPrompt end

"""
```julia
colname(prompt)
```
Get the column selector where the response to `prompt` should be stored
"""
function colname end #get the column name corresponding to a prompt

"""
```julia
prompt(prompt)
```
prompt the user and return their response
"""
function prompt end #ask the user for input and return their response

"""
```julia
responsetype(prompt)
```
Give the type of data that the user will provide when answering this prompt
"""
function responsetype end #what type of data will the user give?
responsetype(::AbstractPrompt) = Any

"""
```julia
grade(dataset,groupcols,casefunction,savepath,prompts...)
```
Take a dataset and group it into cases based on `groupcols`. For each case, use
`casefunction` to display the case to the user. `casefunction should be provided as a `[inputcols] => function(inputs...)` `Pair`.
"""
function grade(dataset::DataFrame,groupcols::Vector{String},casefunction::Pair{Vector{String}},savepath::String,prompts::Vararg{<:AbstractPrompt})
    #load in our data if it exists or create the dataframe
    responses = if isfile(savepath)
        load(savepath) |> DataFrame
    else
        coldict = Dict{String,Vector}(
            g => Vector{eltype(dataset[:,g])}(undef,0) for g in groupcols
        )
        for p in prompts
            coldict[colname(p)] = Vector{responsetype(p)}(undef,0)
        end
        DataFrame(coldict)
    end
    #group our dataset into cases
    cases = groupby(dataset,groupcols)
    #remove any cases we have responses for already
    #have to do this cases = filter nonsense because filter! doesn't exist for groupeddataframes
    cases = filter(cases) do c
        caseresp = copy(responses)
        for g in groupcols
            #sanity check, all group cols should have the same value
            @assert all(c[1,g] .== c[:,g])
            caseresp = filter(caseresp) do row
                row[g] == c[1,g]
            end
        end
        #if caseresp is not empty, we have a response for this case
        isempty(caseresp)
    end
    #start grading
    for c in cases
        #run the case function
        args = map(casefunction[1]) do colname
            c[:,colname]
        end
        casefunction[2](args...)
        #now run our prompts, collecting the responses into a dict, we will
        #also need entries for all of our grouping cols
        respdict = Dict{String,Any}(g => c[1,g] for g in groupcols)
        for p in prompts
            respdict[colname(p)] = prompt(p)
        end
        #push this response onto our responses
        push!(responses,respdict)
        #save our responses so we can exit if we want
        save(savepath,responses)
    end
end

"""
```julia
TextPrompt(prompttext,colname,quitstr = "quit")
```
Generic text prompt.
"""
struct TextPrompt <: AbstractPrompt
    text
    colname
    quitstr
end

TextPrompt(text,colname) = TextPrompt(text,colname,"quit")

function prompt(tp::TextPrompt)
    println("$(tp.text) type $(tp.quitstr) to exit")
    resp = readline()
    if resp == tp.quitstr
        exit()
    end
    return resp
end

colname(tp::TextPrompt) = tp.colname
responsetype(::TextPrompt) = String

"""
```julia
SelectPrompt(prompttext,colname,options,quittext = "quit")
```
Request that the user select from a set of options
"""
struct SelectPrompt <: AbstractPrompt
    prompttext
    options
    colname
    menu
    function SelectPrompt(prompttext,colname,options::Vector,quittext="quit")
        menu = RadioMenu(vcat(options,quittext))
        new(prompttext,options,colname,menu)
    end
end

function prompt(sp::SelectPrompt)
    respindex = request(sp.prompttext,sp.menu)
    if respindex>length(sp.options)
        exit()
    end
    sp.options[respindex]
end

colname(sp::SelectPrompt) = sp.colname
responsetype(sp::SelectPrompt) = eltype(sp.options)

end # module Grader
