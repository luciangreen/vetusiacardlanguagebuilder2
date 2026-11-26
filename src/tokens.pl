:- module(vclb2_tokens, [
    tokenize/2
]).

/** <module> Tokens

A command line is split on white space, except that
"double quoted text" and [bracketed, lists] are single tokens.
Every token is an atom; quotes are removed.

Codes: 34 '"', 91 '[', 93 ']', white space 32 9 10 13.
*/

:- use_module(library(lists)).

%!  tokenize(+Text, -Tokens) is det.
tokenize(Text, Tokens) :-
    atom_codes(Text, Codes),
    tokens(Codes, Tokens).

tokens(Codes, Tokens) :-
    skip_white(Codes, Rest),
    (   Rest == []
    ->  Tokens = []
    ;   token(Rest, TokenCodes, After),
        atom_codes(Token, TokenCodes),
        Tokens = [Token|More],
        tokens(After, More)
    ).

skip_white([C|Cs], Rest) :- white(C), !, skip_white(Cs, Rest).
skip_white(Rest, Rest).

white(32).
white(9).
white(10).
white(13).

token([34|Cs], Token, After) :-
    !,
    (   append(Token, [34|After], Cs)
    ->  true
    ;   Token = Cs,                     % unterminated quote: rest of line
        After = []
    ).
token([91|Cs], [91|Token], After) :-
    !,
    bracket(Cs, 1, Token, After).
token(Cs, Token, After) :-
    word(Cs, Token, After).

%   bracket(+Codes, +Depth, -Token, -After): read to the matching ].
bracket([], _, [], []).
bracket([93|Cs], 1, [93], Cs) :- !.
bracket([93|Cs], D, [93|T], A) :- !, D1 is D - 1, bracket(Cs, D1, T, A).
bracket([91|Cs], D, [91|T], A) :- !, D1 is D + 1, bracket(Cs, D1, T, A).
bracket([C|Cs], D, [C|T], A) :- bracket(Cs, D, T, A).

word([], [], []).
word([C|Cs], [], [C|Cs]) :- white(C), !.
word([C|Cs], [C|T], A) :- word(Cs, T, A).
