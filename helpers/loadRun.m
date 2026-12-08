function R = loadRun(run, seeds)
%LOADRUN  Load all the output data from one batch run into MATLAB.
%
%   R = loadRun(1)                                       newest run, all seeds
%   R = loadRun(2)                                       the run before that
%   R = loadRun("2026-12-06_15-36-58_baseline_seeds1-3") that exact run
%   R = loadRun(1, [1 3])                                only seeds 1 and 3
%   loadRun("list")                                      show the runs and their numbers
%
%   R.name    run folder name           R.seeds   seed numbers loaded
%   R.folder  full path                 R.info    run_info.txt text
%   R.props   model.props used          R.seed(k) one entry per seed, e.g.
%                                       R.seed(1).household  (table from household.csv)

if nargin < 1 || isempty(run), run = 1; end
if nargin < 2, seeds = []; end

resultsDir = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'results');

% ---- every batch run, newest first ----
d = dir(resultsDir);
d = d([d.isdir] & ~startsWith({d.name}, ".") & ~strcmp({d.name}, "latest"));
names = string({d.name});
names = names(arrayfun(@(n) isfile(fullfile(resultsDir, n, "run_info.txt")), names));
if isempty(names), error('No runs found in %s', resultsDir); end
names = sort(names, 'descend');

if (isstring(run) || ischar(run)) && strcmpi(run, "list")
    for i = 1:numel(names), fprintf('%3d  %s\n', i, names(i)); end
    R = names;
    return
end

% ---- pick the run ----
if isnumeric(run)
    if run < 1 || run > numel(names) || run ~= round(run)
        error('run must be a whole number from 1 to %d (1 = newest). Try loadRun("list").', numel(names));
    end
    pick = names(run);
else
    pick = string(run);
    if ~any(names == pick)
        error('No run called "%s". Try loadRun("list").', pick);
    end
end
runDir = fullfile(resultsDir, pick);

% ---- pick the seeds ----
s = dir(fullfile(runDir, "seed_*"));
s = s([s.isdir]);
allSeeds = sort(str2double(erase(string({s.name}), "seed_")));
if isempty(seeds), seeds = allSeeds; end
missing = setdiff(seeds, allSeeds);
if ~isempty(missing)
    error('Run %s has no seed(s) %s. It has %s.', pick, mat2str(missing), mat2str(allSeeds));
end

% ---- load ----
w = warning('off', 'MATLAB:table:ModifiedAndSavedVarnames');   % hide the column-rename notice
restoreWarning = onCleanup(@() warning(w));                       % turn it back on afterwards

R.name   = pick;
R.folder = runDir;
R.seeds  = seeds;
R.info   = fileread(fullfile(runDir, 'run_info.txt'));
propsFile = fullfile(runDir, 'model.props');
if isfile(propsFile), R.props = fileread(propsFile); else, R.props = ""; end

fprintf('Loading %s, seeds %s\n', pick, mat2str(seeds));
S = cell(1, numel(seeds));
for k = 1:numel(seeds)
    seedDir = fullfile(runDir, "seed_" + seeds(k));
    S{k} = struct('number', seeds(k), 'folder', seedDir);
    csvs = dir(fullfile(seedDir, '*.csv'));
    for c = 1:numel(csvs)
        [~, base] = fileparts(csvs(c).name);
        S{k}.(matlab.lang.makeValidName(base)) = readtable(fullfile(seedDir, csvs(c).name));
    end
end

% give every seed the same fields (empty if a seed is missing a file), then make one struct array
f = cellfun(@fieldnames, S, 'UniformOutput', false);
f = unique(vertcat(f{:}), 'stable');
for k = 1:numel(S)
    for j = 1:numel(f)
        if ~isfield(S{k}, f{j}), S{k}.(f{j}) = []; end
    end
    S{k} = orderfields(S{k}, f);
end
R.seed = [S{:}];

fprintf('Loaded %d seed(s): %s\n', numel(seeds), strjoin(setdiff(string(f), ["number" "folder"], 'stable'), ', '));
end