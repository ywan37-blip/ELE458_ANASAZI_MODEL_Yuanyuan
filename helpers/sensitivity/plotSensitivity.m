function plotSensitivity(folder, saveGraphs)
%PLOTSENSITIVITY  Graphs of a Sensitivity_features run (re-run any time from its results.mat).
%
%   plotSensitivity                                       newest results/sensitivity_*
%   plotSensitivity("results/sensitivity_*")              newest one matching the pattern
%   plotSensitivity("results/sensitivity_2026-12-11_16-30-00")
%   plotSensitivity(folder, false)                        show only, don't overwrite the PNGs
%
% sens_ranking.png   overall importance of each setting (filled = above seed noise for some output)
% sens_heatmap.png   each setting's effect on each output, scaled 0-1 per output; "-" = below seed noise
% sens_morris.png    mu* against sigma for every output; dashed line = seed-noise floor

if nargin < 1 || strlength(string(folder)) == 0, folder = "results/sensitivity_*"; end
if nargin < 2, saveGraphs = true; end
folder = string(folder);

%% find the folder (newest match for a pattern)
modelDir = fileparts(mfilename('fullpath'));
while ~isfolder(fullfile(modelDir, 'props')) && ~strcmp(modelDir, fileparts(modelDir))
    modelDir = fileparts(modelDir);
end
if ~startsWith(folder, filesep) && ~isfolder(folder), folder = fullfile(modelDir, folder); end
if contains(folder, "*")
    d = dir(folder);
    d = d([d.isdir]);
    if isempty(d), error('No folder matches %s', folder); end
    [~, order] = sort(string({d.name}));                 % names start with the date: last = newest
    folder = string(fullfile(d(order(end)).folder, d(order(end)).name));
end
S = load(fullfile(folder, 'results.mat'));
k = numel(S.names);  nOut = numel(S.outNames);
blue = [0.20 0.45 0.75];  grey = [0.70 0.70 0.70];

%% 1. overall ranking
[val, order] = sort(S.overall, 'ascend');
anyHit = any(S.matters, 2);
fig = figure('Color', 'w', 'Name', 'Sensitivity ranking');
b = barh(val, 'FaceColor', 'flat', 'EdgeColor', 'none');
b.CData = repmat(grey, k, 1);
b.CData(anyHit(order), :) = repmat(blue, sum(anyHit), 1);
set(gca, 'YTick', 1:k, 'YTickLabel', S.names(order), 'TickLabelInterpreter', 'none');
xlabel('Overall effect (each output''s \mu^* scaled to its largest, then averaged)');
title(sprintf('Which settings matter (%d trajectories, %d seeds)', S.trajectories, numel(S.seeds)));
subtitle('blue = above seed noise for at least one output,  grey = indistinguishable from seed noise');
grid on; box on; xlim([0 1]);
if saveGraphs, exportgraphics(fig, fullfile(folder, 'sens_ranking.png'), 'Resolution', 200); end

%% 2. heatmap: setting x output
scaled = S.muStar ./ max(max(S.muStar, [], 1), eps);
[~, rowOrder] = sort(S.overall, 'descend');
fig = figure('Color', 'w', 'Name', 'Sensitivity heatmap', 'Position', [100 100 900 520]);
imagesc(scaled(rowOrder, :), [0 1]);
colormap([linspace(1, blue(1), 64)', linspace(1, blue(2), 64)', linspace(1, blue(3), 64)']);
cb = colorbar; cb.Label.String = '\mu^* / largest \mu^* for that output';
set(gca, 'YTick', 1:k, 'YTickLabel', S.names(rowOrder), 'XTick', 1:nOut, 'XTickLabel', S.outText, ...
         'TickLabelInterpreter', 'none', 'XTickLabelRotation', 30);
for r = 1:k
    for c = 1:nOut
        j = rowOrder(r);
        if S.matters(j, c), t = sprintf('%.2f', scaled(j, c)); else, t = '-'; end
        text(c, r, t, 'HorizontalAlignment', 'center', 'FontSize', 8);
    end
end
title('Effect of each setting on each output ("-" = within seed noise)');
if saveGraphs, exportgraphics(fig, fullfile(folder, 'sens_heatmap.png'), 'Resolution', 200); end

%% 3. classic Morris plots: mu* against sigma, one per output
fig = figure('Color', 'w', 'Name', 'Morris mu* vs sigma', 'Position', [100 100 1200 750]);
tl = tiledlayout(fig, 'flow', 'TileSpacing', 'compact');
title(tl, 'Morris screening: right = bigger effect, up = non-linear or interacting; dashed = seed noise');
for c = 1:nOut
    nexttile; hold on
    x = S.muStar(:, c);  y = S.sigma(:, c);
    hit = S.matters(:, c);
    plot(x(~hit), y(~hit), 'o', 'MarkerFaceColor', grey, 'MarkerEdgeColor', 'none');
    plot(x(hit),  y(hit),  'o', 'MarkerFaceColor', blue, 'MarkerEdgeColor', 'none');
    for j = find(hit)'
        text(x(j), y(j), "  " + S.names(j), 'FontSize', 7, 'Interpreter', 'none');
    end
    if S.floorMu(c) > 0, xline(S.floorMu(c), '--', 'Color', [0.4 0.4 0.4]); end
    hold off; grid on; box on
    xlabel('\mu^*'); ylabel('\sigma'); title(S.outText(c), 'Interpreter', 'tex');
end
if saveGraphs, exportgraphics(fig, fullfile(folder, 'sens_morris.png'), 'Resolution', 200); end
end
