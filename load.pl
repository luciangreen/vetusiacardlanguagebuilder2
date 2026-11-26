% Folder loader: pick a repo, a .pl file and a predicate, then use its card language.
%
%   ./load.sh                      (or)   swipl load.pl   then   ?- folder_repl.
%
% Change where repositories are looked for with
%   ?- set_base_paths(['/Users/me/Dropbox/GitHub']).

:- use_module(src/loader).
