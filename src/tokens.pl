:- module(vclb2_tokens, [
    tokenize/2
]).

/** <module> Tokens

A command line is split on white space, except inside brackets
( [ { and quotes ' " `, so a term such as box(2, 3), [1, 2, 3] or
'Bob Smith' is one token, however it is spaced.  A token that is
"double quoted" from its start is text: its quotes are removed.  Every
token is an atom.

Codes: 34 '"', 39 ', 96 `, 92 \, 40 ( 91 [ 123 {, 41 ) 93 ] 125 },
white space 32 9 10 13.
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
token(Cs, Token, After) :-
    chunk(Cs, 0, none, Token, After).

%   chunk(+Codes, +Depth, +Quote, -Token, -After)
%   Up to white space outside brackets and quotes (or the end).
chunk([], _, _, [], []).
chunk([C|Cs], D, Q, Token, After) :-
    (   Q \== none
    ->  (   C =:= 92, Cs = [C2|Cs2]
        ->  Token = [C, C2|T], chunk(Cs2, D, Q, T, After)
        ;   C =:= Q
        ->  Token = [C|T], chunk(Cs, D, none, T, After)
        ;   Token = [C|T], chunk(Cs, D, Q, T, After)
        )
    ;   white(C), D =:= 0
    ->  Token = [], After = [C|Cs]
    ;   memberchk(C, [34, 39, 96])
    ->  Token = [C|T], chunk(Cs, D, C, T, After)
    ;   memberchk(C, [40, 91, 123])
    ->  D1 is D + 1, Token = [C|T], chunk(Cs, D1, none, T, After)
    ;   memberchk(C, [41, 93, 125])
    ->  D1 is max(0, D - 1), Token = [C|T], chunk(Cs, D1, none, T, After)
    ;   Token = [C|T], chunk(Cs, D, none, T, After)
    ).
