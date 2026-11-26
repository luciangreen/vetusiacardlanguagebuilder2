:- module(vclb2_state, [
    initial_state/1,
    get_input/3,
    put_input/4,
    get_result/2,
    put_result/3,
    add_history/3,
    state_history/2
]).

/** <module> Session state

    state(Inputs, Result, History)

Inputs is a list of Name-Value pairs in the order they were first
loaded, Result is the latest output (none before the first run) and
History is the list of successful set/run commands, oldest first.
State is a plain term: nothing is asserted, so every step is a pure
StateIn -> StateOut function (PROOFS.md, T4 and T5).
*/

:- use_module(library(lists)).

initial_state(state([], none, [])).

get_input(state(Inputs, _, _), Name, Value) :-
    memberchk(Name-Value, Inputs).

put_input(state(I0, R, H), Name, Value, state(I, R, H)) :-
    upsert(I0, Name, Value, I).

get_result(state(_, R, _), R).

put_result(state(I, _, H), R, state(I, R, H)).

add_history(state(I, R, H0), Entry, state(I, R, H)) :-
    append(H0, [Entry], H).

state_history(state(_, _, H), H).

upsert([], K, V, [K-V]).
upsert([K-_|Rest], K, V, [K-V|Rest]) :- !.
upsert([Pair|Rest0], K, V, [Pair|Rest]) :- upsert(Rest0, K, V, Rest).
