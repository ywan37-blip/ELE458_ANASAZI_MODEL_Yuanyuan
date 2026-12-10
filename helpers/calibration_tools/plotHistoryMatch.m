function plotHistoryMatch(folder, cutoff)
%PLOTHISTORYMATCH  Graphs for a history-matching folder made by historyMatch.
%
%   plotHistoryMatch(result.folder)
%   plotHistoryMatch("results/calibration_2026-12-09_11-30-02_hm_ecology")
%
% Saves in the folder:
%   hm_implausibility.png   max implausibility of every run by wave, cut-off line, best so far
%   hm_waves.png            share of each wave not ruled out, and how the search box shrank
%   hm_ranges.png           the range of each setting in each wave
%   hm_pairs.png            every pair of settings: ruled out (grey) vs non-implausible (by wave)
%   hm_outputs.png          every output against its target range

if nargin < 2, cutoff = 3; end
folder = string(folder);
w = warning('off', 'MATLAB:table:ModifiedAndSavedVarnames');
restoreWarning = onCleanup(@() warning(w));

E  = readtable(fullfile(folder, 'evaluations.csv'), 'VariableNamingRule', 'preserve');
Wv = readtable(fullfile(folder, 'waves.csv'));
Tg = readtable(fullfile(folder, 'targets.csv'), 'TextType', 'string');
s  = fileread(fullfile(folder, 'settings.txt'));
tuned = regexp(s, '(?m)^Tuned: *([^\n]*)', 'tokens', 'once');
names = strtrim(split(string(tuned{1}), ","))';
d = numel(names);

wave  = E.wave;
P     = E.plausible == 1;
Imax  = E.score;
nW    = max(wave);
cols  = parula(max(nW, 2) + 1);                  % one colour per wave
grey  = [0.75 0.75 0.75];
accent = [0.85 0.33 0.10];

%% 1. implausibility of every run, by wave ("training error")
f = figure('Color', 'w', 'Name', 'Implausibility by wave');
hold on
for k = 1:nW
    in = wave == k;
    scatter(E.eval(in), min(Imax(in), 1e3), 22, cols(k, :), 'filled', 'DisplayName', "wave " + k);
end
best = cummin(Imax);
stairs(E.eval, min(best, 1e3), '-', 'Color', accent, 'LineWidth', 2, 'DisplayName', 'best so far');
yline(cutoff, '--k', sprintf('cut-off I = %g', cutoff), 'LineWidth', 1.2, 'HandleVisibility', 'off');
hold off; grid on; box on
set(gca, 'YScale', 'log');
xlabel('Run'); ylabel('Largest implausibility I (log scale; below the line = not ruled out)');
title("History matching: " + folder, 'Interpreter', 'none');
legend('Location', 'northeast');
exportgraphics(f, fullfile(folder, 'hm_implausibility.png'), 'Resolution', 200);

%% 2. each wave: share not ruled out, and size of the search box
f = figure('Color', 'w', 'Name', 'Waves');
yyaxis left
bar(Wv.wave, 100 * Wv.fraction, 0.5, 'FaceColor', [0.30 0.55 0.80]);
ylabel('Runs not ruled out (%)'); ylim([0 105]);
yyaxis right
plot(Wv.wave, 100 * Wv.boxVolumeOfStart, 'o-', 'LineWidth', 1.8, 'MarkerFaceColor', 'auto');
if any(isfinite(Wv.emulatorEstimate))
    hold on
    plot(Wv.wave, 100 * Wv.boxVolumeOfStart .* Wv.emulatorEstimate, 's--', 'LineWidth', 1.2);
    hold off
    legend({'runs not ruled out', 'search box (% of start)', 'emulator: non-implausible (% of start)'}, 'Location', 'northeast');
else
    legend({'runs not ruled out', 'search box (% of start)'}, 'Location', 'northeast');
end
set(gca, 'YScale', 'log'); ylabel('Size (% of the starting space, log)');
xlabel('Wave'); xticks(Wv.wave); grid on; box on
title('Each wave rules out more of the space');
exportgraphics(f, fullfile(folder, 'hm_waves.png'), 'Resolution', 200);

%% 3. range of each setting searched in each wave
f = figure('Color', 'w', 'Name', 'Ranges by wave');
tl = tiledlayout(f, 'flow', 'TileSpacing', 'compact');
title(tl, 'Search range of each setting by wave (dots = non-implausible runs)');
vn = string(Wv.Properties.VariableNames);
lowCols  = vn(startsWith(vn, "low_"));
highCols = vn(startsWith(vn, "high_"));
for k = 1:d
    nexttile; hold on
    lo = Wv.(lowCols(k));
    hi = Wv.(highCols(k));
    for r = 1:height(Wv)
        plot([Wv.wave(r) Wv.wave(r)], [lo(r) hi(r)], '-', 'Color', cols(Wv.wave(r), :), 'LineWidth', 6);
    end
    x = E.(names(k));
    scatter(wave(P) + 0.15, x(P), 14, 'k', 'filled');
    hold off; grid on; box on
    xlim([0.5 nW + 0.5]); xticks(1:nW);
    xlabel('Wave'); ylabel(names(k), 'Interpreter', 'none');
end
exportgraphics(f, fullfile(folder, 'hm_ranges.png'), 'Resolution', 200);

%% 4. every pair of settings
f = figure('Color', 'w', 'Name', 'Pairs');
tl = tiledlayout(f, d, d, 'TileSpacing', 'tight', 'Padding', 'compact');
title(tl, 'Settings tried: grey = ruled out, colour = non-implausible (by wave)');
for r = 1:d
    for c = 1:d
        nexttile
        xr = E.(names(c));  yr = E.(names(r));
        if r == c
            histogram(xr(P), 12, 'FaceColor', accent, 'EdgeColor', 'none');
        else
            hold on
            scatter(xr(~P), yr(~P), 8, grey, 'filled');
            for k = 1:nW
                in = P & wave == k;
                scatter(xr(in), yr(in), 14, cols(k, :), 'filled');
            end
            hold off
        end
        box on
        if r == d, xlabel(names(c), 'Interpreter', 'none'); else, xticklabels([]); end
        if c == 1, ylabel(names(r), 'Interpreter', 'none'); else, yticklabels([]); end
    end
end
exportgraphics(f, fullfile(folder, 'hm_pairs.png'), 'Resolution', 200);

%% 5. every output against its target range
f = figure('Color', 'w', 'Name', 'Outputs vs targets');
tl = tiledlayout(f, 'flow', 'TileSpacing', 'compact');
title(tl, 'Outputs of every run (shaded = target range; colour = non-implausible)');
for j = 1:height(Tg)
    nexttile; hold on
    y = E.("out_" + matlab.lang.makeValidName(Tg.output(j)));
    lo = Tg.low(j);  hi = Tg.high(j);
    if isinf(hi), hi = max([y; lo], [], 'omitnan') * 1.2; end
    fill([E.eval(1) E.eval(end) E.eval(end) E.eval(1)], [lo lo hi hi], [0.3 0.7 0.3], ...
         'FaceAlpha', 0.15, 'EdgeColor', 'none');
    scatter(E.eval(~P), y(~P), 10, grey, 'filled');
    scatter(E.eval(P), y(P), 16, accent, 'filled');
    hold off; grid on; box on
    if Tg.logScale(j) && all(y(isfinite(y)) > 0), set(gca, 'YScale', 'log'); end
    xlabel('Run'); ylabel(Tg.output(j), 'Interpreter', 'none');
end
exportgraphics(f, fullfile(folder, 'hm_outputs.png'), 'Resolution', 200);
end
