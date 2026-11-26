:- module(vc_vs, [
    vs_stack/2,
    is_visual_starlog/1,
    starlog_eval/2
]).

/** <module> Visual Starlog presentation -> VetusiaCard stack

A Visual Starlog file (title/1 and slide(N, Title, Items) facts or rules
in Starlog syntax) becomes a stack: one card per slide, its text from
the slide's text, headings, quotes and bullets, what the character says
from character(T), and buttons for Next, Back, each run(Goal) and each
open(App).  The slides' Starlog goals are worked out here:

    "a" : "b"    joins text      [1] & [2]    joins lists
    L >> length  chains (length(L, R))

So the presentation runs as a chatbot plug-in for the LucianOS chatbot,
with no Visual Starlog and no VCLB needed.
*/

:- use_module(library(lists)).
:- use_module(library(apply)).
:- use_module('../src/scan').

%!  is_visual_starlog(+Clauses) is semidet.
is_visual_starlog(Clauses) :-
    memberchk(clause(slide(_, _, _), _, _), Clauses).

%!  vs_stack(+File, -Json) is det.
vs_stack(File, json([title-Title, origin-visualstarlog, cards-Cards])) :-
    vclb2_scan:read_clauses(File, Clauses),
    (   member(clause(title(T0), true, _), Clauses) -> text_of(T0, Title) ; Title = 'Presentation' ),
    findall(N-Title1-Items,
            ( member(clause(slide(N, T1, I), Body, _), Clauses),
              slide_items(Body, I, Items),
              text_of(T1, Title1) ),
            Slides0),
    msort(Slides0, Slides),
    findall(T, member(_-T-_, Slides), Titles),
    length(Slides, Count),
    numlist_(1, Count, Ns),
    maplist(slide_card(Titles), Ns, Slides, Cards).

numlist_(L, H, []) :- L > H, !.
numlist_(L, H, [L|T]) :- L1 is L + 1, numlist_(L1, H, T).

slide_items(Body, I, Items) :-
    (   catch(run_body(Body), _, fail), is_list(I)
    ->  Items = I
    ;   Items = [text("This slide's goals did not work out here.")]
    ).

run_body(true) :- !.
run_body((A, B)) :- !, run_body(A), run_body(B).
run_body(V is E) :- starlog(E), !, starlog_eval(E, V0), V = V0.
run_body(G) :- call(user:G).

%   starlog(+Expr): uses text or a Starlog operator
starlog(E) :- string(E), !.
starlog(E) :- compound(E), functor(E, F, 2), memberchk(F, [:, &, >>]), !.
starlog(E) :- compound(E), E =.. [_|As], member(A, As), starlog(A), !.

%!  starlog_eval(+Expr, -Value) is semidet.
starlog_eval(A:B, V) :- !,
    starlog_eval(A, VA), starlog_eval(B, VB),
    format(string(V), '~w~w', [VA, VB]).
starlog_eval(A&B, V) :- !,
    starlog_eval(A, VA), starlog_eval(B, VB),
    append(VA, VB, V).
starlog_eval(A>>F, V) :- !,
    starlog_eval(A, VA),
    (   atom(F) -> call(F, VA, V)
    ;   F =.. [Name|Args], append([Name, VA|Args], [V], L), G =.. L, call(G)
    ).
starlog_eval(X, X) :- ( string(X) ; number(X) ; atom(X) ; is_list(X) ), !.
starlog_eval(E, V) :- V is E.

slide_card(Titles, N, _-Title-Items, json([name-Title, text-Text, say-Say, buttons-Buttons, x-X, y-Y])) :-
    foldl(item_lines, Items, []-[], Lines0-Says0),
    reverse(Lines0, Lines), reverse(Says0, Says),
    atomic_list_concat(Lines, '\n', Text),
    atomic_list_concat(Says, ' ', Say),
    findall(B, ( member(I, Items), item_button(I, B) ), Own),
    length(Titles, Count),
    (   N > 1 -> P is N - 1, nth1(P, Titles, PT), Back = [json([label-'‹ Back', go-PT])] ; Back = [] ),
    (   N < Count -> Nx is N + 1, nth1(Nx, Titles, NT), Next = [json([label-'Next ›', go-NT])] ; Next = [] ),
    append([Own, Back, Next], Buttons),
    X is 40 + ((N - 1) mod 4) * 220,
    Y is 40 + ((N - 1) // 4) * 160.

item_lines(I, L0-S0, L-S) :-
    (   I = character(T) -> text_of(T, TT), L = L0, S = [TT|S0]
    ;   item_text(I, Ts) -> reverse(Ts, R), append(R, L0, L), S = S0
    ;   L = L0, S = S0
    ).

item_text(heading(T), [X]) :- text_of(T, X).
item_text(text(T), [X]) :- text_of(T, X).
item_text(quote(T), [X]) :- text_of(T, Y), format(atom(X), '"~w"', [Y]).
item_text(bullets(L), Xs) :- maplist(bullet_line, L, Xs).

bullet_line(E, X) :- text_of(E, Y), format(atom(X), '• ~w', [Y]).
item_text(doc(P), [X]) :- format(atom(X), '[document: ~w]', [P]).
item_text(csv(P), [X]) :- format(atom(X), '[table: ~w]', [P]).
item_text(svg(P), [X]) :- format(atom(X), '[drawing: ~w]', [P]).
item_text(image(P), [X]) :- format(atom(X), '[picture: ~w]', [P]).
item_text(prologscript(P), [X]) :- format(atom(X), '[PrologScript: ~w]', [P]).

item_button(run(G), json([label-L, run-GT])) :- text_of(G, GT), format(atom(L), 'Run: ~w', [GT]).
item_button(open(App), json([label-L, app-A])) :- text_of(App, A), format(atom(L), 'Open ~w', [A]).

text_of(X, A) :- ( atom(X) -> A = X ; string(X) -> atom_string(A, X) ; format(atom(A), '~w', [X]) ).
