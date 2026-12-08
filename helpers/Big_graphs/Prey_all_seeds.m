%% Prey in every seed of one run, with vegetation for comparison
% Needs feature.reactive.environment = true and env.level >= 1.
%   Preyseeds

%% settings
runToLoad = 1;      % 1 = newest run, 2 = the one before, or the full folder name
saveGraph = true;   % save to <run>/graphs/prey_all_seeds.png

%% find the model folder (works wherever this file is inside anasazi-model)
modelDir = fileparts(mfilename('fullpath'));
while ~isfolder(fullfile(modelDir, 'props')) && ~strcmp(modelDir, fileparts(modelDir))
    modelDir = fileparts(modelDir);
end
addpath(fullfile(modelDir, 'helpers'));                 % so loadRun can be found

%% load
R = loadRun(runToLoad);
if ~isfield(R.seed, 'reactive_environment')
    error('Run %s has no reactive_environment.csv - run it with feature.reactive.environment = true.', R.name);
end
first = find(~arrayfun(@(s) isempty(s.reactive_environment), R.seed), 1);
if isempty(first), error('No seed in %s has environment data.', R.name); end
if ~ismember('MeanPrey', R.seed(first).reactive_environment.Properties.VariableNames)
    error('Run %s has no MeanPrey column - it was made before prey were added.', R.name);
end

% prey cap from the settings used for this run (2 if not set)
capText = regexp(R.props, '(?m)^\s*prey\.cap\s*=\s*([\d.]+)', 'tokens', 'once');
if isempty(capText), preyCap = 2; else, preyCap = str2double(capText{1}); end

%% prey and vegetation per year for every seed
nSeeds  = numel(R.seed);
years   = R.seed(first).reactive_environment.Year;
prey    = nan(numel(years), nSeeds);                     % NaN = no value for that year
veg     = nan(numel(years), nSeeds);
for k = 1:nSeeds
    T = R.seed(k).reactive_environment;
    if isempty(T)
        warning('seed %d has no reactive_environment.csv - skipped', R.seed(k).number);
        continue
    end
    [found, where] = ismember(years, T.Year);
    prey(found, k) = T.MeanPrey(where(found));
    veg(found, k)  = T.MeanVegetation(where(found));
end

avgPrey = mean(prey, 2, 'omitnan');
avgVeg  = mean(veg, 2, 'omitnan');

%% most typical seed: least-squares error from the average
err = sum((prey - avgPrey).^2, 1, 'omitnan');
err(all(isnan(prey), 1)) = Inf;                          % seeds with no data can't be picked
[bestErr, best] = min(err);

%% graph
figure('Color', 'w', 'Name', 'Prey - all seeds');

yyaxis left
hold on
hSeeds = plot(years, prey, '-', 'Color', [0.75 0.75 0.75], 'LineWidth', 0.8);
hCap   = yline(preyCap, ':', 'Color', [0.4 0.4 0.4], 'LineWidth', 1.2);
hAvg   = plot(years, avgPrey, '--', 'Color', [0.55 0.35 0.15], 'LineWidth', 2);
hBest  = plot(years, prey(:, best), '-', 'Color', [0.85 0.33 0.10], 'LineWidth', 2);
hold off
ylabel('Prey per hectare');
ylim([0, preyCap * 1.1]);
set(gca, 'YColor', [0.55 0.35 0.15]);

yyaxis right
hVeg = plot(years, avgVeg, '-', 'Color', [0.20 0.50 0.15], 'LineWidth', 1.2);
ylabel('Vegetation (0 = bare, 1 = full)');
ylim([0 1.1]);
set(gca, 'YColor', [0.20 0.50 0.15]);

grid on; box on
xlabel('Year');
title("Prey: " + R.name, 'Interpreter', 'none');
legend([hSeeds(1) hAvg hBest hCap hVeg], ...
       {sprintf('mean prey, each seed (%d)', nSeeds), ...
        'average of seeds', ...
        sprintf('most typical: seed %d (SSE %.3g)', R.seed(best).number, bestErr), ...
        sprintf('prey cap at full vegetation (%g/ha)', preyCap), ...
        'mean vegetation, average of seeds (right axis)'}, 'Location', 'southwest');

if saveGraph
    outDir = fullfile(R.folder, 'graphs');
    if ~isfolder(outDir), mkdir(outDir); end
    exportgraphics(gcf, fullfile(outDir, 'prey_all_seeds.png'), 'Resolution', 200);
end