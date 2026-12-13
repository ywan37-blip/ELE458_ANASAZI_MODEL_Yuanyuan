function [seedDir, runDir, seed] = findRunFolder(resultsDir, runName, seed)
%FINDRUNFOLDER  Pick one seed's output folder from a batch in results/.
%
%   [seedDir, runDir, seed] = findRunFolder(resultsDir)           newest batch, its first seed
%   ... = findRunFolder(resultsDir, "2026-12-06_14-30-05_soil_seeds1-10")   that batch
%   ... = findRunFolder(resultsDir, "soil")                        newest batch with "soil" in its name
%   ... = findRunFolder(resultsDir, "", 3)                         newest batch, seed 3

if nargin < 2 || isempty(runName), runName = ""; end
if nargin < 3, seed = []; end
runName = string(runName);

% a batch folder is any folder in results/ with a run_info.txt in it
d = dir(resultsDir);
d = d([d.isdir] & ~startsWith({d.name}, '.') & ~strcmp({d.name}, 'latest'));
names = string({d.name});
hasInfo = arrayfun(@(n) isfile(fullfile(resultsDir, n, 'run_info.txt')), names);
names = sort(names(hasInfo));          % names start with the date, so this is oldest .. newest
if isempty(names)
    error('No runs in %s - run the model as a batch first.', resultsDir);
end

% which batch
if runName == ""
    chosen = names(end);                          % newest
elseif any(names == runName)
    chosen = runName;                             % exact name
else
    matches = names(contains(names, runName));    % part of the name, newest match
    if isempty(matches)
        error('No run matching "%s" in %s.', runName, resultsDir);
    end
    chosen = matches(end);
end
runDir = char(fullfile(resultsDir, chosen));

% which seed
s = dir(fullfile(runDir, 'seed_*'));
s = s([s.isdir]);
seeds = sort(str2double(erase(string({s.name}), "seed_")));
seeds = seeds(~isnan(seeds));
if isempty(seeds)
    error('No seed folders in %s.', runDir);
end
if isempty(seed)
    seed = seeds(1);                              % first seed
elseif ~ismember(seed, seeds)
    error('Seed %d is not in %s (it has seeds %s).', seed, chosen, mat2str(seeds));
end
seedDir = fullfile(runDir, sprintf('seed_%d', seed));

fprintf('Using run %s, seed %d\n', chosen, seed);
end