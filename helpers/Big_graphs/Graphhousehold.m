%% Households in every seed of one run, compared with the real data
% Uses R from loadRun if it is already in the workspace, otherwise loads a run itself.
%   R = loadRun(1);  Households_all_seeds

%% settings
runToLoad = 1;      % only used if R isn't loaded yet: 1 = newest run, or the full folder name
startYear = 800;    % first year of target_data.csv, if that file has no year column
saveGraph = true;   % save to <run>/graphs/households_all_seeds.png

%% find the model folder (works wherever this file is inside anasazi-model)
modelDir = fileparts(mfilename('fullpath'));            % start where this file is...
while ~isfolder(fullfile(modelDir, 'props')) && ~strcmp(modelDir, fileparts(modelDir))
    modelDir = fileparts(modelDir);                     % ...and go up until the folder with props/ in it
end
addpath(fullfile(modelDir, 'helpers'));                 % so loadRun can be found

%% load
if ~exist('R', 'var') || ~isstruct(R) || ~isfield(R, 'seed')
    R = loadRun(runToLoad);
end

% real household numbers
target = readmatrix(fullfile(modelDir, 'data', 'target_data.csv'));
target = target(~any(isnan(target), 2), :);             % drop blank or header rows
if size(target, 2) == 1                                  % one column: counts only
    years     = (startYear : startYear + size(target, 1) - 1)';
    realCount = target(:, 1);
else                                                     % year, count
    years     = target(:, 1);
    realCount = target(:, 2);
end

%% households per year for every seed
nSeeds = numel(R.seed);
sim = zeros(numel(years), nSeeds);                       % a year with no rows = 0 households
for k = 1:nSeeds
    if isempty(R.seed(k).household)
        warning('seed %d has no household.csv - left as zeros', R.seed(k).number);
        continue
    end
    [y, n] = householdCounts(R.seed(k).household);
    [found, where] = ismember(years, y);
    sim(found, k) = n(where(found));
end

avg = mean(sim, 2);                                      % average of the seeds, year by year

%% least-squares error against the real data
err    = sum((sim - realCount).^2, 1);                   % sum of squared errors, one per seed
avgErr = sum((avg - realCount).^2);
[bestErr, best] = min(err);

%% graph
figure('Color', 'w', 'Name', 'Households - all seeds');
hold on
hSeeds = plot(years, sim, 'Color', [0.75 0.75 0.75], 'LineWidth', 0.8);
hReal  = plot(years, realCount, 'k', 'LineWidth', 2);
hAvg   = plot(years, avg, '--', 'Color', [0 0.45 0.74], 'LineWidth', 2);
hBest  = plot(years, sim(:, best), 'Color', [0.85 0.33 0.10], 'LineWidth', 2);
hold off
grid on; box on
xlabel('Year'); ylabel('Number of households');
title("Households: " + R.name, 'Interpreter', 'none');
legend([hSeeds(1) hAvg hBest hReal], ...
       {sprintf('each seed (%d)', nSeeds), ...
        sprintf('average of seeds (SSE %.3g)', avgErr), ...
        sprintf('best fit: seed %d (SSE %.3g)', R.seed(best).number, bestErr), ...
        'real data'}, 'Location', 'northwest');

if saveGraph
    outDir = fullfile(R.folder, 'graphs');
    if ~isfolder(outDir), mkdir(outDir); end
    exportgraphics(gcf, fullfile(outDir, 'households_all_seeds.png'), 'Resolution', 200);
end

%% ---- local function --------------------------------------------------------
function [years, counts] = householdCounts(T)
% Number of households in each year, from one seed's household table.
names = string(T.Properties.VariableNames);
yc = find(contains(lower(names), "year"), 1);
if isempty(yc)
    error('household.csv has no Year column. Its columns are: %s', strjoin(names, ', '));
end
yr = T{:, yc};
if numel(unique(yr)) == numel(yr)                        % one row per year: the count is a column
    cc = find(contains(lower(names), "household") & ~contains(lower(names), "id"), 1);
    if isempty(cc), cc = find((1:width(T)) ~= yc, 1); end
    years = yr; counts = T{:, cc};
else                                                     % one row per household per year: count rows
    [counts, years] = groupcounts(yr);
end
end