%% Mean vegetation in every seed of one run
% Needs feature.reactive.environment = true (writes reactive_environment.csv).
% Uses R from loadRun if it is already in the workspace, otherwise loads a run itself.
%   R = loadRun(1);  Vegetation_all_seeds

%% settings
runToLoad = 1;      % only used if R isn't loaded yet: 1 = newest run, or the full folder name
saveGraph = true;   % save to <run>/graphs/vegetation_all_seeds.png

%% find the model folder (works wherever this file is inside anasazi-model)
modelDir = fileparts(mfilename('fullpath'));
while ~isfolder(fullfile(modelDir, 'props')) && ~strcmp(modelDir, fileparts(modelDir))
    modelDir = fileparts(modelDir);
end
addpath(fullfile(modelDir, 'helpers'));                 % so loadRun can be found

%% load
if ~exist('R', 'var') || ~isstruct(R) || ~isfield(R, 'seed')
    R = loadRun(runToLoad);
end
if ~isfield(R.seed, 'reactive_environment')
    error('Run %s has no reactive_environment.csv - run it with feature.reactive.environment = true.', R.name);
end

%% vegetation per year for every seed
nSeeds = numel(R.seed);
first  = find(~arrayfun(@(s) isempty(s.reactive_environment), R.seed), 1);
if isempty(first), error('No seed in %s has vegetation data.', R.name); end
years  = R.seed(first).reactive_environment.Year;        % years from the first seed with data

meanVeg = nan(numel(years), nSeeds);                     % NaN = that seed has no value for that year
minVeg  = nan(numel(years), nSeeds);
for k = 1:nSeeds
    T = R.seed(k).reactive_environment;
    if isempty(T)
        warning('seed %d has no reactive_environment.csv - skipped', R.seed(k).number);
        continue
    end
    [found, where] = ismember(years, T.Year);
    meanVeg(found, k) = T.MeanVegetation(where(found));
    minVeg(found, k)  = T.MinVegetation(where(found));
end

avg    = mean(meanVeg, 2, 'omitnan');                    % average of the seeds, year by year
avgMin = mean(minVeg, 2, 'omitnan');

%% most typical seed: least-squares error from the average
err = sum((meanVeg - avg).^2, 1, 'omitnan');
err(all(isnan(meanVeg), 1)) = Inf;                       % seeds with no data can't be picked
[bestErr, best] = min(err);

%% graph
figure('Color', 'w', 'Name', 'Vegetation - all seeds');
hold on
hSeeds = plot(years, meanVeg, 'Color', [0.75 0.75 0.75], 'LineWidth', 0.8);
hMin   = plot(years, avgMin, ':', 'Color', [0.47 0.67 0.19], 'LineWidth', 1.5);
hAvg   = plot(years, avg, '--', 'Color', [0.20 0.50 0.15], 'LineWidth', 2);
hBest  = plot(years, meanVeg(:, best), 'Color', [0.85 0.33 0.10], 'LineWidth', 2);
hold off
grid on; box on
ylim([0 1]);
xlabel('Year'); ylabel('Vegetation (0 = bare, 1 = full)');
title("Vegetation: " + R.name, 'Interpreter', 'none');
legend([hSeeds(1) hAvg hBest hMin], ...
       {sprintf('mean vegetation, each seed (%d)', nSeeds), ...
        'average of seeds', ...
        sprintf('most typical: seed %d (SSE %.3g)', R.seed(best).number, bestErr), ...
        'lowest tile, average of seeds'}, 'Location', 'southwest');

if saveGraph
    outDir = fullfile(R.folder, 'graphs');
    if ~isfolder(outDir), mkdir(outDir); end
    exportgraphics(gcf, fullfile(outDir, 'vegetation_all_seeds.png'), 'Resolution', 200);
end