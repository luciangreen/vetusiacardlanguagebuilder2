% VetusiaCard's driver: the web app (app.js) talks to VCLB2 through it.
%
% The app writes vc/request.pl and runs the constant goal vcweb_main, so pl2detlog keeps one
% plan for it.  The reply is one line on standard output:  VCJSON <json>
%
%   kind(analyse)   file(F)                         predicates ranked, argument names, VS or not
%   kind(language)  head(H) options(O)              cards, examples, docs
%   kind(step)      head(H) options(O) state(S) text(T) [external(true)] [known(Goal, Outcome) ...]
%   kind(vs)        file(F)                         a Visual Starlog file as a stack
%   kind(goal)      text(T)                         a Starlog or Prolog goal (a run button)
%
% With external(true), the algorithm itself is not run here: the reply asks for it
% ({"need": GoalText}) and the app runs that goal compiled to C by pl2detlog (native C, or its C route as JavaScript,
% Detlog MNN or Prolog, checked against Prolog), then sends the answer back as known/2.

:- use_module('../vclb2').
:- use_module('../src/scan').
:- use_module('../src/values').
:- use_module(json_out).
:- use_module(vs2stack).
:- op(400, yfx, &).                     % Starlog, for Visual Starlog files

:- dynamic req/1, known/2.

vcweb_main :-
    retractall(req(_)),
    retractall(known(_, _)),
    read_file_to_terms('vc/request.pl', Terms, []),
    forall(member(T, Terms),
           ( T = known(A, O) -> assertz(known(A, O)) ; assertz(req(T)) )),
    catch(handle(Json), E, error_json(E, Json)),
    json_atom(Json, Atom),
    format("VCJSON ~w~n", [Atom]).

handle(Json) :-
    req(kind(K)),
    !,
    handle(K, Json).
handle(json([error-'no kind in the request'])).

handle(analyse, json([visualstarlog-VS, predicates-Ps])) :-
    req(file(F)),
    vclb2_scan:read_clauses(F, Cs),
    (   is_visual_starlog(Cs) -> VS = lit(true) ; VS = lit(false) ),
    rank_clauses(Cs, Ranked),
    findall(json([name-N, arity-A, args-Args]),
            ( member(N/A, Ranked), head_arg_names(Cs, N/A, Args) ),
            Ps).
handle(language, json([commands-Cs, examples-Es, docs-Doc, inputs-Ins])) :-
    language_term(L),
    language_commands(L, Cs),
    language_examples(L, Es),
    language_documentation(L, Doc),
    L = lang(_, _, _, _, Ins, _, _, _).
handle(step, Json) :-
    language_term(L),
    (   req(state(S0)) -> true ; initial_state(S0) ),
    req(text(T)),
    catch(( run_language_command(L, S0, T, S, R), Need = none ),
          vc_need(G),
          Need = G),
    (   Need == none
    ->  display(R, Lines),
        format(atom(SA), '~q', [S]),
        format(atom(RA), '~q', [R]),
        result_kind(R, Kind),
        Json = json([kind-Kind, lines-Lines, state-SA, result-RA])
    ;   Json = json([need-Need])
    ).
handle(goal, json([lines-Lines])) :-
    req(text(T)),
    (   catch(term_string(G, T, [variable_names(VN)]), _, fail)
    ->  (   catch(vc_vs:run_body(G), E, true)
        ->  (   nonvar(E) -> format(atom(L), 'Error: ~q', [E]), Lines = [L]
            ;   VN == [] -> Lines = ['true.']
            ;   findall(L, ( member(N = V, VN), \+ sub_atom(N, 0, 1, _, '_'), format(atom(L), '~w = ~q', [N, V]) ), Lines)
            )
        ;   Lines = ['false.']
        )
    ;   format(atom(L), 'I can\'t read "~w" as a goal.', [T]), Lines = [L]
    ).
handle(vs, Json) :-
    req(file(F)),
    vs_stack(F, Json).

result_kind(ok(_), ok) :- !.
result_kind(_, error).

language_term(L) :-
    req(head(H)),
    (   req(options(O)) -> true ; O = [chat(true)] ),
    functor(H, Name, _),
    make_language(Name, user:H, O, L).

error_json(E, json([error-M])) :-
    (   catch(message_to_codes(E, Codes), _, fail) -> atom_codes(M, Codes)
    ;   format(atom(M), '~q', [E])
    ).

message_to_codes(E, Codes) :- format(codes(Codes), '~q', [E]).

%   The algorithm, run by the app (external(true)).
vclb2_algorithm_hook(M:G, Res) :-
    req(external(true)),
    term_variables(G, [V]),
    goal_text(M:G, V, Text),
    (   known(Text, O) -> outcome(O, V, Res) ; throw(vc_need(Text)) ).

goal_text(M:G, V, Text) :-
    copy_term(G-V, G2-V2),
    V2 = '$VCOUT',
    format(atom(T0), '~q', [G2]),
    atomic_list_concat(Parts, '\'$VCOUT\'', T0),
    atomic_list_concat(Parts, 'VcOut', T1),
    (   M == user -> Text = T1 ; format(atom(Text), '~q:~w', [M, T1]) ).

outcome(value(Text), V, true) :- !, term_string(V0, Text), V = V0.
outcome(true, _, true) :- !.
outcome(false, _, false) :- !.
outcome(_, _, caught).

%   What the chatbot says for a result
display(ok(lines(L)), L) :- !.
display(ok(text(T)), [T]) :- !.
display(ok(results(Rs)), Lines) :- !, maplist(display, Rs, Ls), append(Ls, Lines).
display(ok(set(N, V)), [Line]) :- !, render_value(V, VA), format(atom(Line), 'Set ~w to ~w.', [N, VA]).
display(ok(quit), ['Bye.']) :- !.
display(ok(reset), ['Cleared.']) :- !.
display(ok(none), ['No result yet.']) :- !.
display(ok(V), [Line]) :- !, render_value(V, Line).
display(error(usage(S)), [Line]) :- !, format(atom(Line), 'Usage: ~w', [S]).
display(error(unknown(T)), [Line]) :- !, format(atom(Line), 'I don\'t know "~w". Try a button or an example.', [T]).
display(error(missing(Ns)), [Line]) :- !, atomic_list_concat(Ns, ', ', A), format(atom(Line), 'Load these first: ~w.', [A]).
display(error(failed(P/A)), [Line]) :- !, format(atom(Line), '~w/~w found no answer.', [P, A]).
display(error(exception(P/A)), [Line]) :- !, format(atom(Line), '~w/~w raised an error.', [P, A]).
display(error(type(N, T)), [Line]) :- !, format(atom(Line), '~w needs a ~w.', [N, T]).
display(R, [Line]) :- format(atom(Line), '~q', [R]).
