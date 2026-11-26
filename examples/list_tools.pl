% The README example.
%
%   swipl examples/list_tools.pl
%   ?- run_example.         % prints ok([5,8])
%   ?- repl.                % talk to the language yourself

:- use_module('../vclb2').

prepare_numbers(Input, Minimum, Output) :-
    include(at_least(Minimum), Input, Filtered),
    sort(Filtered, Output).

at_least(Minimum, Value) :- Value >= Minimum.

make_list_tools :-
    algorithm_language(list_tools,
                       prepare_numbers(numbers, minimum, output),
                       [chat(true), description('Filter a list by a minimum and sort it.')]).

run_example :-
    make_list_tools,
    session(list_tools, ['load numbers [8,2,5,1]', 'set minimum 3', 'prepare numbers'], Result),
    writeln(Result),
    chat_to_commands(list_tools, preview, 'Sort 8,2,5,1 but remove numbers below 3.', Preview),
    writeln(Preview).

repl :-
    make_list_tools,
    language_repl(list_tools).
