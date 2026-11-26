:- module(vclb2, [
    algorithm_language/3,
    make_language/4,
    language/2,
    language_commands/2,
    language_examples/2,
    language_documentation/2,
    explain_language_command/3,
    run_language_command/5,
    session/3,
    session/4,
    chat_to_commands/4,
    language_repl/1,
    save_language/2,
    load_language/2,
    build_language/2,
    file_language/4
]).

/** <module> Vetusia Card Language Builder 2

Turns a Prolog predicate into a small command language ("cards") with
docs, a chat translator and a REPL.

    ?- algorithm_language(list_tools,
                          prepare_numbers(numbers, minimum, output),
                          [chat(true)]),
       language_repl(list_tools).

Every public predicate takes a language term or the name it was stored
under.  See README.md and PROOFS.md.
*/

:- use_module(library(lists)).
:- use_module(library(apply)).
:- use_module(library(filesex)).
:- use_module(src/names).
:- use_module(src/cards).
:- reexport(src/state, [initial_state/1]).
:- use_module(src/lang, [lang_name/2, lang_cards/2, lang_inputs/2, lang_description/2]).
:- use_module(src/run).
:- use_module(src/docs).
:- use_module(src/chat).
:- use_module(src/repl, [language_repl/1 as repl_start]).
:- use_module(src/scan).

:- dynamic stored_language/2.

:- meta_predicate
    algorithm_language(+, :, +),
    make_language(+, :, +, -).

%!  algorithm_language(+Name, :Algorithm, +Options) is det.
%
%   Builds the language and stores it under Name.
%   Options: chat(Bool), description(Text), arg_names(Names).
algorithm_language(Name, Algorithm, Options) :-
    vclb2_lang:make_language(Name, Algorithm, Options, Lang),
    retractall(stored_language(Name, _)),
    assertz(stored_language(Name, Lang)).

%!  make_language(+Name, :Algorithm, +Options, -Lang) is det.
make_language(Name, Algorithm, Options, Lang) :-
    vclb2_lang:make_language(Name, Algorithm, Options, Lang).

%!  language(+LangOrName, -Lang) is det.
language(Lang, Lang) :-
    compound(Lang),
    functor(Lang, lang, 8),
    !.
language(Name, Lang) :-
    atom(Name),
    stored_language(Name, Lang),
    !.
language(Name, _) :-
    throw(error(existence_error(language, Name), _)).

language_commands(L0, Syntaxes) :-
    language(L0, L),
    lang_cards(L, Cards),
    cards_syntax(Cards, Syntaxes).

%!  language_examples(+LangOrName, -Examples) is det.
%
%   One example line per card (the two run cards give one each).
language_examples(L0, Examples) :-
    language(L0, L),
    lang_cards(L, Cards),
    maplist(card_example, Cards, Examples0),
    list_to_set(Examples0, Examples).

language_documentation(L0, Doc) :-
    language(L0, L),
    language_docs(L, Doc).

explain_language_command(L0, Text, Explanation) :-
    language(L0, L),
    explain_command(L, Text, Explanation).

%!  run_language_command(+LangOrName, +StateIn, +Text, -StateOut, -Result) is det.
run_language_command(L0, S0, Text, S, Result) :-
    language(L0, L),
    run_text(L, S0, Text, S, Result).

%!  session(+LangOrName, +Texts, -LastResult) is det.
%!  session(+LangOrName, +Texts, -State, -LastResult) is det.
%
%   Runs Texts from a fresh state.  LastResult is none for [].
session(L0, Texts, Result) :-
    session(L0, Texts, _, Result).
session(L0, Texts, S, Result) :-
    language(L0, L),
    initial_state(S0),
    run_texts(Texts, L, S0, S, none, Result).

run_texts([], _, S, S, R, R).
run_texts([T|Ts], L, S0, S, _, R) :-
    run_text(L, S0, T, S1, R1),
    run_texts(Ts, L, S1, S, R1, R).

%!  chat_to_commands(+LangOrName, +Mode, +Text, -Result) is det.
%
%   Mode is preview, explain or run; Result is what the chat card gives.
chat_to_commands(L0, Mode, Text, Result) :-
    language(L0, L),
    initial_state(S0),
    execute(L, S0, chat(Mode, Text), _, Result).

language_repl(L0) :-
    language(L0, L),
    repl_start(L).

%!  save_language(+LangOrName, +File) is det.
save_language(L0, File) :-
    language(L0, L),
    setup_call_cleanup(
        open(File, write, S),
        ( write_canonical(S, L), write(S, '.'), nl(S) ),
        close(S)).

%!  load_language(+File, -Lang) is det.
%
%   Reads a saved language and stores it under its name.
load_language(File, Lang) :-
    setup_call_cleanup(open(File, read, S), read_term(S, Lang, []), close(S)),
    lang_name(Lang, Name),
    retractall(stored_language(Name, _)),
    assertz(stored_language(Name, Lang)).

%!  build_language(+LangOrName, +Dir) is det.
%
%   Writes docs.md, commands.pl and language.pl into Dir.
build_language(L0, Dir) :-
    language(L0, L),
    make_directory_path(Dir),
    language_docs(L, Doc),
    directory_file_path(Dir, 'docs.md', DocsFile),
    write_file(DocsFile, Doc),
    lang_cards(L, Cards),
    directory_file_path(Dir, 'commands.pl', CommandsFile),
    setup_call_cleanup(
        open(CommandsFile, write, S1),
        forall(member(Card, Cards),
               ( card_syntax(Card, Syntax),
                 Card = card(Id, _, _, Purpose),
                 portray_clause(S1, command(Id, Syntax, Purpose)) )),
        close(S1)),
    directory_file_path(Dir, 'language.pl', LanguageFile),
    save_language(L, LanguageFile).

write_file(File, Atom) :-
    setup_call_cleanup(open(File, write, S), write(S, Atom), close(S)).

%!  file_language(+File, +Name/Arity, +Options, -Lang) is det.
%
%   Loads File and builds a language for Name/Arity, naming the
%   arguments from the variables in its first clause's head.
file_language(File, Name/Arity, Options, Lang) :-
    vclb2_scan:read_clauses(File, Clauses),
    head_arg_names(Clauses, Name/Arity, ArgNames),
    file_module(File, Module),
    load_files(user:File, [if(not_loaded)]),
    Head =.. [Name|ArgNames],
    program_name_from_file(File, LangName),
    vclb2_lang:make_language(LangName, Module:Head, Options, Lang).
