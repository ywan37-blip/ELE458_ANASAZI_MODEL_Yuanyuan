function replotPSO(folder, saveGraphs)
%REPLOTPSO  Rebuild all the graphs of a PSO_cycles calibration from its saved results.
%
%   replotPSO                                              newest results/calibration_*_pso_cycles
%   replotPSO("results/calibration_*_pso_cycles")          newest one matching the pattern
%   replotPSO("results/calibration_2026-12-09_12-13-05_pso_cycles")   that exact folder
%   replotPSO(folder, false)                               show the graphs without re-saving the PNGs
%
% Draws: progress, settings tried, measured values vs targets (plotCalibration),
%        all runs with the best highlighted, the best run and its cycle loop, and the swarm's progress.

if nargin < 1 || strlength(string(folder)) == 0, folder = "results/calibration_*_pso_cycles"; end
if nargin < 2, saveGraphs = true; end
folder = string(folder);

%% find the model folder, then the calibration folder
modelDir = fileparts(mfilename('fullpath'));
while ~isfolder(fullfile(modelDir, 'props')) && ~strcmp(modelDir, fileparts(modelDir))
    modelDir = fileparts(modelDir);
end
addpath(fileparts(mfilename('fullpath')));                 % plotCalibration lives next to this file
if ~isfolder(folder) && ~contains(folder, "*")
    folder = fullfile(modelDir, folder);                   % relative to anasazi-model
end
if contains(folder, "*")                                   % a pattern: take the newest match
    if ~startsWith(folder, filesep), folder = fullfile(modelDir, folder); end
    d = dir(folder);
    d = d([d.isdir]);
    if isempty(d), error('No folder matches %s', folder); end
    [~, order] = sort(string({d.name}));                   % names start with the date, so the last one is the newest
    folder = string(fullfile(d(order(end)).folder, d(order(end)).name));
end
if ~isfolder(folder), error('Folder not found: %s', folder); end
fprintf('Rebuilding graphs for %s\n', folder);

%% targets, read back from settings.txt ("  target preyPerKm2: 20 to 150")
target = struct();
s = fileread(fullfile(folder, 'settings.txt'));
tok = regexp(s, '(?m)^\s*target (\w+): *(\S+) to (\S+)', 'tokens');
for k = 1:numel(tok)
    target.(tok{k}{1}) = [str2double(tok{k}{2}), str2double(tok{k}{3})];
end

%% 1-3: progress, settings tried, measured values vs targets
plotCalibration(folder, target);

%% 4-6: the PSO graphs, from every run's saved series
matFile = fullfile(folder, 'all_runs.mat');
if ~isfile(matFile)
    warning('No all_runs.mat in %s (stopped early?) - only the calibration graphs were drawn.', folder);
    return
end
S = load(matFile);
[~, b] = min(S.allScore);
good  = find(S.allScore < 100);
grey  = [0.78 0.78 0.78];  brown = [0.55 0.35 0.15];  red = [0.60 0.10 0.10];
names = string(S.names);
bestText = strjoin(names + "=" + compose('%g', S.allX(b, :)), " ");

% all runs (a sample of up to 400) with the best highlighted
show = good(randperm(numel(good), min(400, numel(good))));
fig = figure('Color', 'w', 'Name', 'All runs');
tl = tiledlayout(fig, 2, 1, 'TileSpacing', 'compact');
title(tl, sprintf('%d runs (grey, %d shown) and the best (score %.3g)', numel(S.allScore), numel(show), S.allScore(b)));
nexttile; hold on
band(S.years, field(target, 'preyPerKm2'));
plot(S.years, S.allPrey(show, :)', '-', 'Color', grey);
plot(S.years, S.allPrey(b, :), '-', 'Color', brown, 'LineWidth', 2);
hold off; grid on; box on; set(gca, 'YScale', 'log'); ylabel('Prey per km^2 (log)');
nexttile; hold on
band(S.years, field(target, 'predPerKm2'));
plot(S.years, S.allPred(show, :)', '-', 'Color', grey);
plot(S.years, S.allPred(b, :), '-', 'Color', red, 'LineWidth', 2);
hold off; grid on; box on; set(gca, 'YScale', 'log'); ylabel('Predators per km^2 (log)'); xlabel('Year (spin-up)');
if saveGraphs, exportgraphics(fig, fullfile(folder, 'pso_runs.png'), 'Resolution', 200); end

% the best run over time, and prey against predators
fig = figure('Color', 'w', 'Name', 'Best run');
tl = tiledlayout(fig, 1, 3, 'TileSpacing', 'compact');
title(tl, "Best run: " + bestText, 'Interpreter', 'none');
nexttile([1 2]);
yyaxis left;  plot(S.years, S.allPrey(b, :), '-', 'Color', brown, 'LineWidth', 1.6); ylabel('Prey per km^2');
yyaxis right; plot(S.years, S.allPred(b, :), '-', 'Color', red, 'LineWidth', 1.6);   ylabel('Predators per km^2');
grid on; box on; xlabel('Year (spin-up)');
legend({'prey', 'predators'}, 'Location', 'northwest');
nexttile;
plot(S.allPrey(b, :), S.allPred(b, :), '-', 'Color', [0.3 0.3 0.3]); hold on
plot(S.allPrey(b, end), S.allPred(b, end), 'o', 'MarkerFaceColor', red, 'MarkerEdgeColor', 'k'); hold off
grid on; box on; xlabel('Prey per km^2'); ylabel('Predators per km^2');
title('Cycle (a closed loop = lasting)');
if saveGraphs, exportgraphics(fig, fullfile(folder, 'pso_best.png'), 'Resolution', 200); end

% how the swarm improved, iteration by iteration
its    = unique(S.allIter)';
bestIt = arrayfun(@(t) min(S.allScore(S.allIter == t)), its);
medIt  = arrayfun(@(t) median(S.allScore(S.allIter == t)), its);
fig = figure('Color', 'w', 'Name', 'Swarm progress');
plot(its, medIt, 'o-', 'Color', [0.55 0.55 0.55], 'LineWidth', 1.2); hold on
plot(its, bestIt, 's-', 'Color', [0.30 0.55 0.80], 'LineWidth', 1.2);
plot(its, cummin(bestIt), '-', 'Color', [0.85 0.33 0.10], 'LineWidth', 2.2); hold off
grid on; box on; set(gca, 'YScale', 'log');
xlabel('Iteration'); ylabel('Score (0 = every target met)');
legend({'median of the swarm', 'best this iteration', 'best so far'}, 'Location', 'northeast');
title('Particle swarm progress');
if saveGraphs, exportgraphics(fig, fullfile(folder, 'pso_swarm.png'), 'Resolution', 200); end

fprintf('Best run: score %.4g, %s\n', S.allScore(b), bestText);
end

%% ---- local functions ----
function r = field(target, name)
% the target range if there is one, otherwise nothing to shade
if isfield(target, name), r = target.(name); else, r = []; end
end

function band(years, r)
% shaded target range across the whole x axis
if isempty(r), return; end
hi = r(2);  if isinf(hi), hi = r(1) * 100; end
fill([years(1) years(end) years(end) years(1)], [r(1) r(1) hi hi], [0.3 0.7 0.3], ...
     'FaceAlpha', 0.12, 'EdgeColor', 'none');
end