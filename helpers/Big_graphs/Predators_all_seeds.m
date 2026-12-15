%% Predators in every seed of one run, with prey for comparison
% Needs feature.reactive.environment = true and env.level = 2.
%   Predators_all_seeds

%% settings
runToLoad = 1;      % 1 = newest run, 2 = the one before, or the full folder name
saveGraph = true;   % save to <run>/graphs/predators_all_seeds.png

%% find the model folder (works wherever this file is inside anasazi-model)
modelDir = fileparts(mfilename('fullpath'));
while ~isfolder(fullfile(modelDir, 'props')) && ~strcmp(modelDir, fileparts(modelDir))
    modelDir = fileparts(modelDir);
end
addpath(fullfile(modelDir, 'helpers'));

%% load
R = loadRun(runToLoad);
if ~isfield(R.seed, 'reactive_environment')
    error('Run %s has no reactive_environment.csv - run it with feature.reactive.environment = true.', R.name);
end
first = find(~arrayfun(@(s) isempty(s.reactive_environment), R.seed), 1);
if isempty(first), error('No seed in %s has environment data.', R.name); end
if ~ismember('TotalPredators', R.seed(first).reactive_environment.Properties.VariableNames)
    error('Run %s has no TotalPredators column - run it with env.level = 2.', R.name);
end

%% predators and prey per year for every seed
nSeeds = numel(R.seed);
years  = R.seed(first).reactive_environment.Year;
pred   = nan(numel(years), nSeeds);
prey   = nan(numel(years), nSeeds);
for k = 1:nSeeds
    T = R.seed(k).reactive_environment;
    if isempty(T), continue; end
    [found, where] = ismember(years, T.Year);
    pred(found, k) = T.TotalPredators(where(found));
    prey(found, k) = T.TotalPrey(where(found));
end
avgPred = mean(pred, 2, 'omitnan');
avgPrey = mean(prey, 2, 'omitnan');

%% most typical seed: least-squares error from the average
err = sum((pred - avgPred).^2, 1, 'omitnan');
err(all(isnan(pred), 1)) = Inf;
[bestErr, best] = min(err);

%% graph
figure('Color', 'w', 'Name', 'Predators - all seeds');

yyaxis left
hold on
hSeeds = plot(years, pred, '-', 'Color', [0.75 0.75 0.75], 'LineWidth', 0.8);
hAvg   = plot(years, avgPred, '--', 'Color', [0.60 0.10 0.10], 'LineWidth', 2);
hBest  = plot(years, pred(:, best), '-', 'Color', [0.85 0.33 0.10], 'LineWidth', 2);
hold off
ylabel('Predators (whole valley)');
ylim([0, max(pred(:), [], 'omitnan') * 1.1 + eps]);
set(gca, 'YColor', [0.60 0.10 0.10]);

yyaxis right
hPrey = plot(years, avgPrey, '-', 'Color', [0.55 0.35 0.15], 'LineWidth', 1.2);
ylabel('Prey (whole valley)');
ylim([0, max(avgPrey, [], 'omitnan') * 1.1 + eps]);
set(gca, 'YColor', [0.55 0.35 0.15]);

grid on; box on
xlabel('Year');
title("Predators: " + R.name, 'Interpreter', 'none');
legend([hSeeds(1) hAvg hBest hPrey], ...
       {sprintf('predators, each seed (%d)', nSeeds), ...
        'average of seeds', ...
        sprintf('most typical: seed %d (SSE %.3g)', R.seed(best).number, bestErr), ...
        'prey, average of seeds (right axis)'}, 'Location', 'northwest');

if saveGraph
    outDir = fullfile(R.folder, 'graphs');
    if ~isfolder(outDir), mkdir(outDir); end
    exportgraphics(gcf, fullfile(outDir, 'predators_all_seeds.png'), 'Resolution', 200);
end