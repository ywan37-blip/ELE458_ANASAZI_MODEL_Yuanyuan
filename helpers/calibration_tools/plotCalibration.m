function plotCalibration(calFolder, target)
%PLOTCALIBRATION  Progress graphs for any calibration folder made by CalibrationLog.
%
%   plotCalibration(cal.folder)                  progress and settings graphs
%   plotCalibration(cal.folder, target)          also each measured value against its target range
%   plotCalibration("results/calibration_2026-12-09_11-02-13_ecology", target)   a finished one
%
%   target = struct with a [low high] range for any of the measured values, e.g.
%   target.preyPerKm2 = [20 150]; target.period = [8 12];
%
% Saves calibration_progress.png, calibration_settings.png and calibration_targets.png in the folder.

if nargin < 2, target = struct(); end
calFolder = string(calFolder);

w = warning('off', 'MATLAB:table:ModifiedAndSavedVarnames');
restoreWarning = onCleanup(@() warning(w));
T = readtable(fullfile(calFolder, 'evaluations.csv'), 'VariableNamingRule', 'preserve');
cols = string(T.Properties.VariableNames);

% columns: eval, <settings...>, <stats...>, score, best_so_far, seconds
% the settings are listed on the "Tuned:" line that CalibrationLog writes in settings.txt
iScore = find(cols == "score");
s = fileread(fullfile(calFolder, 'settings.txt'));
tuned = regexp(s, '(?m)^Tuned: *([^\n]*)', 'tokens', 'once');
settingCols = strtrim(split(string(tuned{1}), ","))';
statCols = cols(find(cols == settingCols(end)) + 1 : iScore - 1);

evalN  = T.eval;
score  = T.score;
best   = T.best_so_far;
[~, iBest] = min(score);
accent = [0.85 0.33 0.10];
dots   = [0.55 0.55 0.55];

%% 1. progress: score of every evaluation and the best so far ("training error")
f1 = figure('Color', 'w', 'Name', 'Calibration progress');
tl = tiledlayout(f1, 2, 1, 'TileSpacing', 'compact');
title(tl, "Calibration progress: " + calFolder, 'Interpreter', 'none');

nexttile; hold on
scatter(evalN, score, 18, dots, 'filled', 'DisplayName', 'score of each evaluation');
stairs(evalN, best, '-', 'Color', accent, 'LineWidth', 2, 'DisplayName', 'best so far');
plot(evalN(iBest), score(iBest), 'p', 'MarkerSize', 14, 'MarkerFaceColor', accent, 'MarkerEdgeColor', 'k', ...
     'DisplayName', sprintf('best: evaluation %d (%.3g)', evalN(iBest), score(iBest)));
hold off; grid on; box on
if all(score > 0) && max(score) / min(score) > 50, set(gca, 'YScale', 'log'); end
xlabel('Evaluation'); ylabel('Score (lower = closer to targets)');
legend('Location', 'northeast');

nexttile
plot(cumsum(T.seconds) / 60, best, '-', 'Color', accent, 'LineWidth', 2);
grid on; box on
if all(best > 0) && max(best) / min(best) > 50, set(gca, 'YScale', 'log'); end
xlabel('Time (minutes)'); ylabel('Best score so far');

exportgraphics(f1, fullfile(calFolder, 'calibration_progress.png'), 'Resolution', 200);

%% 2. settings tried, best marked
f2 = figure('Color', 'w', 'Name', 'Settings tried');
tl = tiledlayout(f2, 'flow', 'TileSpacing', 'compact');
title(tl, "Settings tried (star = best)", 'Interpreter', 'none');
for k = 1:numel(settingCols)
    nexttile; hold on
    y = T.(settingCols(k));
    scatter(evalN, y, 22, dots, 'filled', 'MarkerFaceAlpha', 0.15);
    plot(evalN(iBest), y(iBest), 'p', 'MarkerSize', 14, 'MarkerFaceColor', accent, 'MarkerEdgeColor', 'k');
    hold off; grid on; box on
    xlabel('Evaluation'); ylabel(settingCols(k), 'Interpreter', 'none');
end
exportgraphics(f2, fullfile(calFolder, 'calibration_settings.png'), 'Resolution', 200);

%% 3. each measured value against its target range
if isempty(statCols), return; end
f3 = figure('Color', 'w', 'Name', 'Measured values vs targets');
tl = tiledlayout(f3, 'flow', 'TileSpacing', 'compact');
title(tl, "Measured values (shaded = target range, star = best)", 'Interpreter', 'none');
for k = 1:numel(statCols)
    nexttile; hold on
    y = T.(statCols(k));
    if isfield(target, statCols(k))
        r = target.(statCols(k));
        hi = r(2);
        if isinf(hi), hi = max([y; r(1)], [], 'omitnan') * 1.2; end
        fill([evalN(1) evalN(end) evalN(end) evalN(1)], [r(1) r(1) hi hi], [0.3 0.7 0.3], ...
             'FaceAlpha', 0.15, 'EdgeColor', 'none');
    end
    scatter(evalN, y, 18, dots, 'filled');
    plot(evalN(iBest), y(iBest), 'p', 'MarkerSize', 14, 'MarkerFaceColor', accent, 'MarkerEdgeColor', 'k');
    hold off; grid on; box on
    xlabel('Evaluation'); ylabel(statCols(k), 'Interpreter', 'none');
end
exportgraphics(f3, fullfile(calFolder, 'calibration_targets.png'), 'Resolution', 200);
end
