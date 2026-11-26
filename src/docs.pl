:- module(vclb2_docs, [
    language_docs/2,
    explain_command/3
]).

/** <module> Documentation

Every card documents itself: its syntax is its heading and its purpose
is its text, so the docs can never drift from the parser.
*/

:- use_module(library(lists)).
:- use_module(library(apply)).
:- use_module(lang).
:- use_module(cards).

%!  language_docs(+Lang, -Markdown) is det.
language_docs(Lang, Doc) :-
    lang_name(Lang, Name),
    lang_description(Lang, Description),
    lang_cards(Lang, Cards),
    maplist(card_block, Cards, Blocks),
    format(atom(Header), '# ~w~n~n~w~n~n', [Name, Description]),
    atomic_list_concat([Header|Blocks], Doc).

card_block(Card, Block) :-
    Card = card(_, _, _, Purpose),
    card_syntax(Card, Syntax),
    format(atom(Block), '## `~w`~n~n~w~n~n', [Syntax, Purpose]).

%!  explain_command(+Lang, +Text, -Explanation) is det.
%
%   'set' gives 'set minimum <number>: Sets the minimum input (number).'
explain_command(Lang, Text, Explanation) :-
    lang_cards(Lang, Cards),
    downcase_atom(Text, Lower),
    member(Card, Cards),
    card_syntax(Card, Syntax),
    sub_atom(Syntax, 0, _, _, Lower),
    !,
    Card = card(_, _, _, Purpose),
    format(atom(Explanation), '~w: ~w', [Syntax, Purpose]).
explain_command(_, Text, Explanation) :-
    format(atom(Explanation), 'No card starts with "~w".', [Text]).
