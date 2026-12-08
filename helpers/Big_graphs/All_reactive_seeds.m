%% Vegetation, prey and predators on one graph, each scaled to its own maximum
% Each line is shown as a fraction of its own highest value, so all three share one axis
% and you can see which rises and falls first. The legend gives what 100% is for each.
%   Ecosystem_all_seeds

%% settings
runToLoad = 1;      % 1 = newest run, 2 = the one before, or the full folder name
saveGraph = true;   % save to <run>/graphs/ecosystem_all_seeds.png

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
cols  = R.seed(first).reactive_environment.Properties.VariableNames;
years = R.seed(first).reactive_environment.Year;

% what to draw: column name, legend name, colour
lines = {'MeanVegetation', 'vegetation', [0.20 0.50 0.15]; ...
         'TotalPrey',      'prey',       [0.55 0.35 0.15]; ...
         'TotalPredators', 'predators',  [0.60 0.10 0.10]};
lines = lines(ismember(lines(:, 1), cols), :);           % skip any the run doesn't have

%% graph
figure('Color', 'w', 'Name', 'Ecosystem - all seeds');
hold on
h = gobjects(size(lines, 1), 1);
labels = cell(size(lines, 1), 1);

for p = 1:size(lines, 1)
    M = nan(numel(years), numel(R.seed));                % one column per seed
    for k = 1:numel(R.seed)
        T = R.seed(k).reactive_environment;
        if isempty(T), continue; end
        [found, where] = ismember(years, T.Year);
        M(found, k) = T.(lines{p, 1})(where(found));
    end

    top = max(M(:), [], 'omitnan');                      % this line's highest value = 100%
    if ~(top > 0), top = 1; end                          % all zeros: leave it unscaled
    lo  = min(M, [], 2, 'omitnan') / top;
    hi  = max(M, [], 2, 'omitnan') / top;
    avg = mean(M, 2, 'omitnan') / top;

    fill([years; flipud(years)], [lo; flipud(hi)], lines{p, 3}, ...
         'FaceAlpha', 0.15, 'EdgeColor', 'none', 'HandleVisibility', 'off');   % range across seeds
    h(p) = plot(years, avg, '-', 'Color', lines{p, 3}, 'LineWidth', 1.5);      % average of seeds
    labels{p} = sprintf('%s (100%% = %.3g)', lines{p, 2}, top);
end
hold off

ylim([0 1.05]);
grid on; box on
xlabel('Year');
ylabel('Fraction of its own maximum');
title("Ecosystem: " + R.name, 'Interpreter', 'none');
legend(h, labels, 'Location', 'southwest');

if saveGraph
    outDir = fullfile(R.folder, 'graphs');
    if ~isfolder(outDir), mkdir(outDir); end
    exportgraphics(gcf, fullfile(outDir, 'ecosystem_all_seeds.png'), 'Resolution', 200);
end