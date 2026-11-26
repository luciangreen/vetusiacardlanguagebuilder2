:- module(vc_json, [
    json_atom/2
]).

/** <module> JSON for the web app

    json([key-Value, ...])  an object
    [X, ...]                an array
    lit(true|false|null)    a literal
    a number                a number
    an atom or string       a string
*/

:- use_module(library(lists)).
:- use_module(library(apply)).

%!  json_atom(+Term, -Atom) is det.
json_atom(Term, Atom) :-
    json_codes(Term, Codes, []),
    atom_codes(Atom, Codes).

json_codes(lit(X), C, T) :- !, atom_codes(X, XC), append(XC, T, C).
json_codes(json(Pairs), [0'{|C], T) :- !, pairs_codes(Pairs, C, [0'}|T]).
json_codes(L, [0'[|C], T) :- is_list(L), !, items_codes(L, C, [0']|T]).
json_codes(N, C, T) :- number(N), !, format(codes(NC), '~w', [N]), append(NC, T, C).
json_codes(X, [0'"|C], T) :- text_codes0(X, XC), escape(XC, C, [0'"|T]).

text_codes0(X, Cs) :- ( atom(X) ; string(X) ), !, atom_codes(X, Cs).
text_codes0(X, Cs) :- format(codes(Cs), '~q', [X]).

items_codes([], T, T).
items_codes([X], C, T) :- !, json_codes(X, C, T).
items_codes([X|Xs], C, T) :- json_codes(X, C, [0',|C1]), items_codes(Xs, C1, T).

pairs_codes([], T, T).
pairs_codes([K-V], C, T) :- !, pair_codes(K, V, C, T).
pairs_codes([K-V|Ps], C, T) :- pair_codes(K, V, C, [0',|C1]), pairs_codes(Ps, C1, T).

pair_codes(K, V, C, T) :- json_codes(K, C, [0':|C1]), json_codes(V, C1, T).

escape([], T, T).
escape([X|Xs], C, T) :- esc(X, C, C1), escape(Xs, C1, T).

esc(0'", [0'\\, 0'"|T], T) :- !.
esc(0'\\, [0'\\, 0'\\|T], T) :- !.
esc(10, [0'\\, 0'n|T], T) :- !.
esc(13, [0'\\, 0'r|T], T) :- !.
esc(9, [0'\\, 0't|T], T) :- !.
esc(X, C, T) :- X < 32, !, format(codes(H), '\\u~|~`0t~16r~4+', [X]), append(H, T, C).
esc(X, [X|T], T).
