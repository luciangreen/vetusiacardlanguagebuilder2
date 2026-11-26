:- module(vclb2_run, [
    execute/5,
    run_text/5,
    run_sequence/5
]).

%   The algorithm can be run somewhere else: define, in user,
%
%       vclb2_algorithm_hook(:Goal, -Res)
%
%   with Res = true (Goal's output bound), false or caught.  The
%   VetusiaCard web app runs it this way on pl2detlog's fastest route.
%   With no hook, the goal is called here.

/** <module> Runtime

execute(+Lang, +StateIn, +Command, -StateOut, -Result) is det and total:
every command gives exactly one Result, ok(Value) or error(Reason).

Laws (proved in PROOFS.md, checked in tests/properties.pl):

  T4  Result = error(_)  ->  StateOut == StateIn
  T5  history only grows, except on reset, which empties it
  T6  execute/5 succeeds exactly once for every command

Results:
    set_input(N, V)  ok(set(N, V))        error(type(N, Type))
    run              ok(Output)           error(missing(Names))
                                          error(failed(Pred/Arity))
                                          error(exception(Pred/Arity))
    show_result      ok(Result)           (none before the first run)
    history          ok(lines(Texts))
    commands         ok(lines(Syntaxes))
    help             ok(text(Markdown))
    reset            ok(reset)
    quit             ok(quit)
    chat(preview,T)  ok(lines(Texts))
    chat(explain,T)  ok(text(Explanation))
    chat(run,T)      ok(results(Results))  (from a fresh state)
*/

:- use_module(library(lists)).
:- use_module(library(apply)).
:- use_module(names).
:- use_module(values).
:- use_module(cards).
:- use_module(state).
:- use_module(parse).
:- use_module(chat).
:- use_module(lang).
:- use_module(docs).

%!  run_text(+Lang, +StateIn, +Text, -StateOut, -Result) is det.
run_text(Lang, S0, Text, S, Result) :-
    lang_cards(Lang, Cards),
    (   parse_command(Cards, Text, Command)
    ->  execute(Lang, S0, Command, S, Result)
    ;   usage_hint(Cards, Text, Syntax)
    ->  S = S0,
        Result = error(usage(Syntax))
    ;   S = S0,
        atom_codes(Text, Codes),
        atom_codes(Atom, Codes),
        Result = error(unknown(Atom))
    ).

%!  execute(+Lang, +StateIn, +Command, -StateOut, -Result) is det.
execute(Lang, S0, set_input(Name, Value), S, Result) :-
    !,
    lang_cards(Lang, Cards),
    (   memberchk(card(set_input(Name), _, [Type], _), Cards)
    ->  (   value_ok(Type, Value)
        ->  put_input(S0, Name, Value, S1),
            add_history(S1, set_input(Name, Value), S),
            Result = ok(set(Name, Value))
        ;   S = S0,
            Result = error(type(Name, Type))
        )
    ;   S = S0,
        Result = error(unknown_input(Name))
    ).
execute(Lang, S0, run, S, Result) :-
    !,
    lang_inputs(Lang, Inputs),
    exclude(has_input(S0), Inputs, Missing),
    (   Missing \== []
    ->  S = S0,
        Result = error(missing(Missing))
    ;   call_algorithm(Lang, S0, Outcome),
        (   Outcome = value(V)
        ->  put_result(S0, V, S1),
            add_history(S1, run, S),
            Result = ok(V)
        ;   S = S0,
            Result = error(Outcome)
        )
    ).
execute(_, S, show_result, S, ok(R)) :-
    !,
    get_result(S, R).
execute(Lang, S, history, S, ok(lines(Texts))) :-
    !,
    lang_cards(Lang, Cards),
    state_history(S, History),
    maplist(history_line(Cards), History, Texts).
execute(Lang, S, commands, S, ok(lines(Syntaxes))) :-
    !,
    lang_cards(Lang, Cards),
    cards_syntax(Cards, Syntaxes).
execute(Lang, S, help, S, ok(text(Doc))) :-
    !,
    language_docs(Lang, Doc).
execute(_, _, reset, S, ok(reset)) :-
    !,
    initial_state(S).
execute(_, S, quit, S, ok(quit)) :-
    !.
execute(Lang, S0, chat(Mode, Text), S, Result) :-
    !,
    chat_mode(Mode, Lang, S0, Text, S, Result).
execute(_, S, Command, S, error(unknown_command(Command))).

has_input(S, Name) :- get_input(S, Name, _).

%   A history entry no card of this language writes (a state from elsewhere) is shown as a term.
history_line(Cards, Command, Text) :-
    (   render_command(Cards, Command, Text0)
    ->  Text = Text0
    ;   format(atom(Text), '~q', [Command])
    ).

chat_mode(preview, Lang, S, Text, S, ok(lines(Texts))) :-
    !,
    chat_texts(Lang, Text, Texts).
chat_mode(explain, Lang, S, Text, S, ok(text(Explanation))) :-
    !,
    chat_texts(Lang, Text, Texts),
    atomic_list_concat(['Translated commands:'|Texts], '\n', Explanation).
chat_mode(run, Lang, _, Text, S, ok(results(Results))) :-
    !,
    lang_inputs(Lang, Inputs),
    translate(Inputs, Text, Commands),
    initial_state(S0),
    run_sequence(Lang, S0, Commands, S, Results).
chat_mode(Mode, _, S, _, S, error(unknown_chat_mode(Mode))).

chat_texts(Lang, Text, Texts) :-
    lang_inputs(Lang, Inputs),
    lang_cards(Lang, Cards),
    translate(Inputs, Text, Commands),
    maplist(render_command(Cards), Commands, Texts).

%!  run_sequence(+Lang, +StateIn, +Commands, -StateOut, -Results) is det.
run_sequence(_, S, [], S, []).
run_sequence(Lang, S0, [C|Cs], S, [R|Rs]) :-
    execute(Lang, S0, C, S1, R),
    run_sequence(Lang, S1, Cs, S, Rs).

%   call_algorithm(+Lang, +State, -Outcome)
%   Outcome is value(V), failed(PI) or exception(PI).
call_algorithm(Lang, S, Outcome) :-
    Lang = lang(_, Module, Pred, ArgNames, Inputs, Output, _, _),
    length(ArgNames, Arity),
    functor(Goal, Pred, Arity),
    bind_inputs(Inputs, ArgNames, Goal, S),
    run_goal(Module:Goal, Res),
    outcome(Res, Output, ArgNames, Goal, Pred/Arity, Outcome).

run_goal(Goal, Res) :-
    current_predicate(user:vclb2_algorithm_hook/2),
    user:vclb2_algorithm_hook(Goal, Res0),
    !,
    Res = Res0.
run_goal(Goal, Res) :-
    catch(( call(Goal) -> Res = true ; Res = false ),
          _Error,
          Res = caught).

bind_inputs([], _, _, _).
bind_inputs([Name|Names], ArgNames, Goal, S) :-
    once(nth1(Position, ArgNames, Name)),
    get_input(S, Name, Value),
    arg(Position, Goal, Value),
    bind_inputs(Names, ArgNames, Goal, S).

outcome(true, none, _, _, _, value(true)) :- !.
outcome(true, Output, ArgNames, Goal, _, value(V)) :-
    !,
    once(nth1(Position, ArgNames, Output)),
    arg(Position, Goal, V).
outcome(false, _, _, _, PI, failed(PI)) :- !.
outcome(caught, _, _, _, PI, exception(PI)).
