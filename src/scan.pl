:- module(vclb2_scan, [
    scan_file/2,
    rank_clauses/2,
    clause_dependencies/2,
    head_arg_names/3,
    file_module/2
]).

/** <module> Choosing the algorithm in a file

Reads a Prolog file (without loading it), builds the call graph and
ranks the predicates, most central first:

    Score = 5 * callers + 2 * callees + clauses

Ties are broken by Name/Arity in standard order, so the ranking is a
function of the file (PROOFS.md, T8).

head_arg_names/3 names the arguments from the variables in the head
of the predicate's first clause: prepare_numbers(Input, Minimum, Output)
gives [input, minimum, output].  If an argument is not a named
variable, or two names clash, the default names are used.
*/

:- use_module(library(lists)).
:- use_module(library(apply)).
:- use_module(library(pairs)).
:- use_module(library(aggregate)).
:- use_module(names).

%!  scan_file(+File, -Ranked) is det.
scan_file(File, Ranked) :-
    read_clauses(File, Clauses),
    rank_clauses(Clauses, Ranked).

%!  rank_clauses(+Clauses, -Ranked) is det.
%
%   Clauses is a list of clause(Head, Body, VarNames) terms.
rank_clauses(Clauses, Ranked) :-
    maplist(clause_entry, Clauses, Entries),       % PI-Dependencies
    pairs_keys(Entries, PIs0),
    sort(PIs0, Defined),
    findall(NegScore-PI,
            ( member(PI, Defined),
              pi_score(PI, Entries, Score),
              NegScore is -Score ),
            Scored),
    msort(Scored, Sorted),
    pairs_values(Sorted, Ranked).

clause_entry(clause(Head, Body, _), PI-Deps) :-
    predicate_indicator(Head, PI),
    clause_dependencies(Body, Deps).

pi_score(PI, Entries, Score) :-
    findall(D, (member(PI-Ds, Entries), member(D, Ds)), Out0),
    sort(Out0, Out),
    findall(C, (member(C-Ds, Entries), memberchk(PI, Ds)), In0),
    sort(In0, In),
    aggregate_all(count, member(PI-_, Entries), ClauseCount),
    length(Out, NOut),
    length(In, NIn),
    Score is NIn * 5 + NOut * 2 + ClauseCount.

predicate_indicator(Goal, PI) :-
    nonvar(Goal), Goal = _:Plain, !,
    predicate_indicator(Plain, PI).
predicate_indicator(Goal, Name/Arity) :-
    functor(Goal, Name, Arity).

%!  clause_dependencies(+Body, -PIs) is det.
%
%   The predicates a body calls, without control constructs and
%   simple built-ins, sorted.
clause_dependencies(Body, PIs) :-
    findall(PI,
            ( body_goal(Body, Goal),
              predicate_indicator(Goal, PI),
              \+ ignored(PI) ),
            PIs0),
    sort(PIs0, PIs).

body_goal(Var, _) :- var(Var), !, fail.
body_goal((A, B), G) :- !, ( body_goal(A, G) ; body_goal(B, G) ).
body_goal((A ; B), G) :- !, ( body_goal(A, G) ; body_goal(B, G) ).
body_goal((A -> B), G) :- !, ( body_goal(A, G) ; body_goal(B, G) ).
body_goal((A *-> B), G) :- !, ( body_goal(A, G) ; body_goal(B, G) ).
body_goal(\+ A, G) :- !, body_goal(A, G).
body_goal(once(A), G) :- !, body_goal(A, G).
body_goal(call(A), G) :- callable(A), !, body_goal(A, G).
body_goal(findall(_, A, _), G) :- !, body_goal(A, G).
body_goal(forall(A, B), G) :- !, ( body_goal(A, G) ; body_goal(B, G) ).
body_goal(_:A, G) :- !, body_goal(A, G).
body_goal(G, G) :- callable(G).

ignored(PI) :-
    memberchk(PI, [true/0, fail/0, false/0, !/0, (=)/2, (\=)/2, (==)/2, (\==)/2,
                   (@<)/2, (@=<)/2, (@>)/2, (@>=)/2, (is)/2, (=:=)/2, (=\=)/2,
                   (<)/2, (=<)/2, (>)/2, (>=)/2, var/1, nonvar/1, atom/1,
                   integer/1, number/1, compound/1, callable/1]).

%!  head_arg_names(+Clauses, +PI, -Names) is det.
head_arg_names(Clauses, Name/Arity, Names) :-
    (   member(clause(Head, _, VarNames), Clauses),
        functor(Head, Name, Arity)
    ->  (   Head =.. [_|Args],
            maplist(variable_label(VarNames), Args, Names0),
            sort(Names0, Unique),
            length(Unique, Arity)
        ->  Names = Names0
        ;   default_arg_names(Arity, Names)
        )
    ;   default_arg_names(Arity, Names)
    ).

variable_label(VarNames, Arg, Label) :-
    var(Arg),
    member(VarName = V, VarNames),
    V == Arg,
    !,
    camel_to_snake(VarName, Label).

%!  file_module(+File, -Module) is det.
%
%   The module a file declares, or user.
file_module(File, Module) :-
    setup_call_cleanup(
        open(File, read, S),
        catch(read_term(S, T, []), _, T = none),
        close(S)),
    (   T = (:- module(M, _))
    ->  Module = M
    ;   Module = user
    ).

%   read_clauses(+File, -Clauses)
read_clauses(File, Clauses) :-
    setup_call_cleanup(
        open(File, read, S, [encoding(utf8)]),
        read_all(S, Clauses),
        close(S)).

read_all(S, Clauses) :-
    catch(read_term(S, T, [variable_names(VN)]), _, (T = '$error', VN = [])),
    (   T == end_of_file
    ->  Clauses = []
    ;   source_clause(T, VN, C)
    ->  Clauses = [C|Rest],
        read_all(S, Rest)
    ;   read_all(S, Clauses)
    ).

source_clause((:- _), _, _) :- !, fail.
source_clause('$error', _, _) :- !, fail.
source_clause((H --> _), _, _) :- !, callable(H), fail.     % DCG rules are not scanned
source_clause((H :- B), VN, clause(H, B, VN)) :- !, callable(H).
source_clause(H, VN, clause(H, true, VN)) :- callable(H).
