:- module(vclb2_loader, [
    folder_repl/0,
    load_folder/1,
    set_base_paths/1,
    popular_order/3
]).

/** <module> Folder loader

The redone load.pl: pick a repository folder, pick a .pl file, pick a
predicate (ranked by scan_file/2), then talk to it in its own card
language.  The choice is remembered in <folder>/config.vclb, so the
next "load <folder>" goes straight to the language.

    vclb> tab luc            % folders starting with "luc", most used first
    vclb> load luciancicd
    vclb> exit

Base folders default to ~/Dropbox/GitHub/ and ~/Dropbox/GitHub-private/;
change them with set_base_paths/1.
*/

:- use_module(library(lists)).
:- use_module(library(apply)).
:- use_module(library(pairs)).
:- use_module(library(filesex)).
:- use_module(library(readutil)).
:- use_module('../vclb2').
:- use_module(scan).

:- dynamic base_path/1, used/2.

base_path(Path) :-
    expand_file_name('~/Dropbox/GitHub/', [Path]).
base_path(Path) :-
    expand_file_name('~/Dropbox/GitHub-private/', [Path]).

%!  set_base_paths(+Paths) is det.
set_base_paths(Paths) :-
    retractall(base_path(_)),
    forall(member(P0, Paths),
           ( ( sub_atom(P0, _, 1, 0, '/') -> P = P0 ; atom_concat(P0, '/', P) ),
             assertz(base_path(P)) )).

folder_repl :-
    format('vclb: "load <folder>", "tab [prefix]", "exit".~n'),
    folder_loop.

folder_loop :-
    format('vclb> '),
    flush_output,
    read_line_to_string(user_input, Line),
    (   Line == end_of_file
    ->  nl
    ;   normalize_space(atom(Text), Line),
        (   Text == exit
        ->  true
        ;   catch(folder_command(Text), E, (print_message(error, E))),
            folder_loop
        )
    ).

folder_command(Text) :-
    atomic_list_concat([load|Words], ' ', Text),
    Words \== [],
    !,
    atomic_list_concat(Words, ' ', Folder),
    load_folder(Folder).
folder_command(Text) :-
    atomic_list_concat([tab|Words], ' ', Text),
    !,
    atomic_list_concat(Words, ' ', Prefix),
    all_folders(Folders),
    include(has_prefix(Prefix), Folders, Matching),
    findall(F-N, (member(F, Matching), ( used(F, N) -> true ; N = 0 )), Counts),
    popular_order(Matching, Counts, Ordered),
    (   Ordered == []
    ->  format('No matching folders.~n')
    ;   forall(member(F, Ordered), format('  ~w~n', [F]))
    ).
folder_command('') :- !.
folder_command(_) :-
    format('Use "load <folder>", "tab [prefix]" or "exit".~n').

%!  popular_order(+Folders, +Counts, -Ordered) is det.
%
%   Most used first, then alphabetical.  Counts is Folder-Count pairs.
popular_order(Folders, Counts, Ordered) :-
    findall(Neg-F,
            ( member(F, Folders),
              ( memberchk(F-N, Counts) -> true ; N = 0 ),
              Neg is -N ),
            Keyed),
    msort(Keyed, Sorted),
    pairs_values(Sorted, Ordered0),
    list_to_set(Ordered0, Ordered).

has_prefix(Prefix, Atom) :- sub_atom(Atom, 0, _, _, Prefix).

all_folders(Folders) :-
    findall(F,
            ( base_path(B),
              atom_concat(B, '*', Pattern),
              expand_file_name(Pattern, Paths),
              member(P, Paths),
              exists_directory(P),
              file_base_name(P, F) ),
            Fs),
    sort(Fs, Folders).

%!  load_folder(+Folder) is det.
load_folder(Folder) :-
    (   base_path(B),
        atom_concat(B, Folder, Path),
        exists_directory(Path)
    ->  count_use(Folder),
        directory_file_path(Path, 'config.vclb', Config),
        (   remembered(Config, Path, File, PI)
        ->  format('Reloading ~w with ~q~n', [File, PI])
        ;   choose_file(Path, File),
            choose_predicate(File, PI),
            remember(Config, File, PI)
        ),
        file_language(File, PI, [chat(true)], Lang),
        language_repl(Lang)
    ;   format('Folder "~w" not found.~n', [Folder])
    ).

count_use(F) :-
    (   retract(used(F, N0)) -> N is N0 + 1 ; N = 1 ),
    assertz(used(F, N)).

choose_file(Path, File) :-
    atom_concat(Path, '/*.pl', P1),
    atom_concat(Path, '/*/*.pl', P2),
    expand_file_name(P1, F1),
    expand_file_name(P2, F2),
    append(F1, F2, Files),
    Files \== [],
    choose('File', Files, File).

choose_predicate(File, PI) :-
    scan_file(File, Ranked),
    Ranked \== [],
    choose('Predicate (most central first)', Ranked, PI).

choose(Title, Items, Item) :-
    format('~w:~n', [Title]),
    forall(nth1(I, Items, X), format('  ~w. ~q~n', [I, X])),
    format('Number: '),
    flush_output,
    read_line_to_string(user_input, Line),
    (   catch(number_string(N, Line), _, fail),
        nth1(N, Items, Item0)
    ->  Item = Item0
    ;   format('Please enter a number from the list.~n'),
        choose(Title, Items, Item)
    ).

remembered(Config, Path, File, PI) :-
    exists_file(Config),
    read_file_to_terms(Config, Terms, []),
    memberchk(source_file(File), Terms),
    memberchk(source_predicate(PI), Terms),
    sub_atom(File, 0, _, _, Path),
    exists_file(File).

remember(Config, File, PI) :-
    setup_call_cleanup(
        open(Config, write, S),
        ( format(S, '% vetusiacardlanguagebuilder2 selection~n', []),
          portray_clause(S, source_file(File)),
          portray_clause(S, source_predicate(PI)) ),
        close(S)).
