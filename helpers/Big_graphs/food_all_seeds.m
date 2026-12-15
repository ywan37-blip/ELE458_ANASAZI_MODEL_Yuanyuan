%% Stored maize and households in 25-year intervals, every seed of one run
% Bars: mean maize stored per household (average of the seeds; dots = each seed).
% Line: average number of households in the interval (average of the seeds;
% whiskers = lowest to highest seed). Replaces foodgraphs.m.
%   R = loadRun(1);  Food_all_seeds

%% settings
runToLoad = 1;      % only used if R isn't loaded yet: 1 = newest run, or the full folder name
binWidth  = 25;     % years per interval
saveGraph = true;   % save to <run>/graphs/food_all_seeds.png

%% find the model folder (works wherever this file is inside anasazi-model)
modelDir = fileparts(mfilename('fullpath'));
while ~isfolder(fullfile(modelDir, 'props')) && ~strcmp(modelDir, fileparts(modelDir))
    modelDir = fileparts(modelDir);
end
addpath(fullfile(modelDir, 'helpers'));

%% load
if ~exist('R', 'var') || ~isstruct(R) || ~isfield(R, 'seed')
    R = loadRun(runToLoad);
end
if ~isfield(R.seed, 'household')
    error('Run %s has no household.csv - run it with viewer.output = true.', R.name);
end

%% first and last year over all seeds
nSeeds = numel(R.seed);
firstYear = inf;  lastYear = -inf;
for k = 1:nSeeds
    T = R.seed(k).household;
    if isempty(T), continue; end
    firstYear = min(firstYear, min(T.year));
    lastYear  = max(lastYear,  max(T.year));
end
if ~isfinite(firstYear), error('No seed in %s has household data.', R.name); end

starts = firstYear:binWidth:lastYear;
if numel(starts) > 1 && lastYear - starts(end) + 1 < binWidth/2
    starts(end) = [];                                    % drop a last interval too short to mean much
end
ends   = [starts(2:end) - 1, lastYear];
n      = numel(starts);
labels = compose('%d-%d', starts', ends');

%% per seed and interval
meanMaize = nan(n, nSeeds);
avgHouses = nan(n, nSeeds);
for k = 1:nSeeds
    T = R.seed(k).household;
    if isempty(T)
        warning('seed %d has no household.csv - skipped', R.seed(k).number);
        continue
    end
    for b = 1:n
        inBin = T.year >= starts(b) & T.year <= ends(b);
        if any(inBin), meanMaize(b, k) = mean(T.maize(inBin)); end
        avgHouses(b, k) = nnz(inBin) / (ends(b) - starts(b) + 1);   % years with nobody count as 0
    end
end

avgMaize = mean(meanMaize, 2, 'omitnan');
avgH     = mean(avgHouses, 2, 'omitnan');
loH      = min(avgHouses, [], 2, 'omitnan');
hiH      = max(avgHouses, [], 2, 'omitnan');

%% graph
blue = [0 0.2 0.55];
cyan = [0 0.7 0.8];
fig = figure('Color', 'w', 'Position', [100 100 1200 560]);
ax = gca;

yyaxis left
hBar = bar(avgMaize, 0.75, 'FaceColor', blue, 'EdgeColor', 'none');
hold on
hDots = plot(repmat((1:n)', 1, nSeeds), meanMaize, 'k.', 'MarkerSize', 10);
ylabel('Mean stored maize per household (kg)');
ylim([0, max([1; meanMaize(:)]) * 1.1]);
ax.YColor = 'k';

yyaxis right
hold on
hLine = errorbar(1:n, avgH, avgH - loH, hiH - avgH, '-o', 'Color', cyan, ...
                 'LineWidth', 1.8, 'MarkerFaceColor', cyan);
ylabel('Average number of households');
ylim([0, max([1; hiH]) * 1.1]);
ax.YColor = 'k';

xticks(1:n);
xticklabels(labels);
xtickangle(45);
xlabel(sprintf('Years (%d year intervals)', binWidth));
title(sprintf('Stored maize per household, %d-%d: %s', firstYear, lastYear, R.name), ...
      'FontWeight', 'normal', 'Interpreter', 'none');
legend([hBar hDots(1) hLine], ...
       {'Mean maize per household, average of seeds', ...
        sprintf('each seed (%d)', nSeeds), ...
        'Households (right axis): average of seeds, bars = lowest to highest'}, ...
       'Location', 'northwest', 'Box', 'off');
set(ax, 'XColor', 'k', 'FontSize', 12, 'TickDir', 'out', 'Box', 'off', 'YGrid', 'on');

if saveGraph
    outDir = fullfile(R.folder, 'graphs');
    if ~isfolder(outDir), mkdir(outDir); end
    exportgraphics(fig, fullfile(outDir, 'food_all_seeds.png'), 'Resolution', 200);
end