:- module(vclb2_cards, [
    build_cards/4,
    card_syntax/2,
    cards_syntax/2,
    command_term/3,
    render_command/3,
    card_example/2
]).

/** <module> Cards

A card is one command of the generated language:

    card(Id, Words, ArgTypes, Purpose)

Id is the command term without its arguments (set_input(numbers), run,
chat(preview)); command_term/3 adds the parsed arguments to it, so
set_input(numbers) + [[8,2]] becomes set_input(numbers, [8,2]).

Cards come in a fixed order: one per input, then the action cards,
then the core cards, then (with chat(true)) the chat cards.  The
parser tries them in this order and the first full match wins.
*/

:- use_module(library(lists)).
:- use_module(library(apply)).
:- use_module(names).
:- use_module(values).

%!  build_cards(+Pred, +Inputs, +Options, -Cards) is det.
build_cards(Pred, Inputs, Options, Cards) :-
    maplist(input_card, Inputs, InputCards),
    action_cards(Pred, ActionCards),
    core_cards(CoreCards),
    (   memberchk(chat(true), Options)
    ->  chat_cards(ChatCards)
    ;   ChatCards = []
    ),
    append([InputCards, ActionCards, CoreCards, ChatCards], Cards).

input_card(Name, card(set_input(Name), [Verb|Words], [Type], Purpose)) :-
    arg_type(Name, Type),
    arg_verb(Type, Verb),
    name_words(Name, Words),
    format(atom(Purpose), 'Sets the ~w input (~w).', [Name, Type]).

action_cards(Pred, Cards) :-
    format(atom(Purpose), 'Runs ~w on the loaded inputs.', [Pred]),
    name_words(Pred, Words),
    (   Words == [run]
    ->  Cards = [card(run, [run], [], Purpose)]
    ;   Cards = [card(run, [run], [], Purpose), card(run, Words, [], Purpose)]
    ).

core_cards([
    card(show_result, [show, result], [], 'Shows the latest result.'),
    card(history, [history], [], 'Lists the commands run so far.'),
    card(commands, [commands], [], 'Lists every command.'),
    card(help, [help], [], 'Shows the documentation.'),
    card(reset, [reset], [], 'Clears inputs, result and history.'),
    card(quit, [quit], [], 'Leaves the REPL.')
]).

chat_cards([
    card(chat(preview), [chat, preview], [text], 'Shows the commands a sentence becomes.'),
    card(chat(explain), [chat, explain], [text], 'Explains the commands a sentence becomes.'),
    card(chat(run), [chat, run], [text], 'Runs the commands a sentence becomes.')
]).

%!  card_syntax(+Card, -Syntax) is det.
%
%   card(set_input(numbers), [load, numbers], [list], _) gives
%   'load numbers <list>'.
card_syntax(card(_, Words, Types, _), Syntax) :-
    maplist(type_slot, Types, Slots),
    append(Words, Slots, All),
    atomic_list_concat(All, ' ', Syntax).

type_slot(text, '"<text>"') :- !.
type_slot(Type, Slot) :- format(atom(Slot), '<~w>', [Type]).

%!  cards_syntax(+Cards, -Syntaxes) is det.
cards_syntax(Cards, Syntaxes) :-
    maplist(card_syntax, Cards, Syntaxes).

%!  command_term(+Id, +Values, -Command) is det.
command_term(Id, Values, Command) :-
    Id =.. List0,
    append(List0, Values, List),
    Command =.. List.

%!  render_command(+Cards, +Command, -Text) is semidet.
%
%   The inverse of parsing: the first card that builds Command writes
%   it.  parse(render(C)) = C for plain values (PROOFS.md, T3).
render_command(Cards, Command, Text) :-
    member(card(Id, Words, Types, _), Cards),
    length(Types, N),
    length(Values, N),
    command_term(Id, Values, Candidate),
    Candidate = Command,
    !,
    maplist(render_arg, Types, Values, Rendered),
    append(Words, Rendered, All),
    atomic_list_concat(All, ' ', Text).

render_arg(text, V, A) :- !, format(atom(A), '"~w"', [V]).
render_arg(_, V, A) :- render_value(V, A).

%!  card_example(+Card, -Text) is det.
%
%   An example line for a card, with sample values of its types:
%   'load numbers [8,2,5,1]', 'set minimum 3', 'chat run "sort 3 1 2 below 2"'.
card_example(card(_, Words, Types, _), Text) :-
    maplist(example_value, Types, Values),
    append(Words, Values, All),
    atomic_list_concat(All, ' ', Text).

example_value(list, '[8,2,5,1]').
example_value(number, '3').
example_value(value, hello).
example_value(text, '"sort 8 2 5 1 below 3"').
