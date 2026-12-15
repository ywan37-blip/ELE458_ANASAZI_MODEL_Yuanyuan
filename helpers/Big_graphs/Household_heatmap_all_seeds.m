%% Heat map of household residences, averaged over every seed of one run
% Replaces householdheatmaps.m. Households per cell per year, averaged over the years
% of each seed and then over the seeds.
%   R = loadRun(1);  Household_heatmap_all_seeds

%% settings
runToLoad     = 1;      % only used if R isn't loaded yet: 1 = newest run, or the full folder name
cMax          = 10;     % top of the colour scale (households per cell)
fromYear      = -inf;   % use only these years, e.g. 1100 and 1200; -inf / inf = all
toYear        = inf;
perSeedPanels = false;  % true = also a second figure with one map per seed
saveGraph     = true;   % save to <run>/graphs/household_heatmap_all_seeds.png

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

% valley and farmland shading from the map
M      = readtable(fullfile(modelDir, 'data', 'map.csv'), 'VariableNamingRule', 'preserve');
zone   = string(M.zone);
idx    = sub2ind([120 80], M.y + 1, M.x + 1);
valley = false(120, 80);  valley(idx(zone ~= "Empty")) = true;
farm   = false(120, 80);  farm(idx(zone ~= "Empty" & zone ~= "Natural")) = true;
shade  = ones(120, 80);   shade(valley) = 0.90;  shade(farm) = 0.76;

%% households per cell per year, one grid per seed
nSeeds = numel(R.seed);
counts = nan(120, 80, nSeeds);
xr = [inf -inf];  yr = [inf -inf];  yearsUsed = [inf -inf];
for k = 1:nSeeds
    T = R.seed(k).household;
    if isempty(T)
        warning('seed %d has no household.csv - skipped', R.seed(k).number);
        continue
    end
    T = T(T.year >= fromYear & T.year <= toYear, :);
    if isempty(T), continue; end
    nYears = numel(unique(T.year));
    counts(:, :, k) = accumarray([T.house_y + 1, T.house_x + 1], 1, [120 80]) / nYears;
    xr = [min(xr(1), min(T.house_x)), max(xr(2), max(T.house_x))];
    yr = [min(yr(1), min(T.house_y)), max(yr(2), max(T.house_y))];
    yearsUsed = [min(yearsUsed(1), min(T.year)), max(yearsUsed(2), max(T.year))];
end
if ~isfinite(xr(1)), error('No household data in %s for those years.', R.name); end

avgCounts = mean(counts, 3, 'omitnan');                 % average of the seeds
usedSeeds = squeeze(~all(all(isnan(counts), 1), 2));
xl = [max(0, xr(1) - 3), min(80, xr(2) + 4)];
yl = [max(0, yr(1) - 3), min(120, yr(2) + 4)];

%% graph: average of all seeds
fig = figure('Color', 'w', 'Position', [100 100 600 800]);
drawHeat(gca, avgCounts, shade, valley, cMax, xl, yl, true);
title({sprintf('Household residences, %d-%d, average of %d seeds', ...
               yearsUsed(1), yearsUsed(2), nnz(usedSeeds)), ...
       sprintf('%d cells used', nnz(avgCounts))}, 'FontWeight', 'normal');

if saveGraph
    outDir = fullfile(R.folder, 'graphs');
    if ~isfolder(outDir), mkdir(outDir); end
    exportgraphics(fig, fullfile(outDir, 'household_heatmap_all_seeds.png'), 'Resolution', 200);
end

%% optional: one map per seed, to see how much the seeds differ
if perSeedPanels
    fig2 = figure('Color', 'w', 'Position', [50 50 1400 800]);
    tiledlayout('flow', 'TileSpacing', 'compact');
    for k = 1:nSeeds
        if all(isnan(counts(:, :, k)), 'all'), continue; end
        ax = nexttile;
        drawHeat(ax, counts(:, :, k), shade, valley, cMax, xl, yl, false);
        title(ax, sprintf('seed %d', R.seed(k).number), 'FontWeight', 'normal');
    end
    if saveGraph
        exportgraphics(fig2, fullfile(outDir, 'household_heatmap_each_seed.png'), 'Resolution', 200);
    end
end

%% ---- local function --------------------------------------------------------
function drawHeat(ax, counts, shade, valley, cMax, xl, yl, showBar)
cx = 0.5:80;  cy = 0.5:120;
image(ax, cx, cy, repmat(shade, [1 1 3]));  hold(ax, 'on')
contour(ax, cx, cy, double(valley), [0.5 0.5], 'k', 'LineWidth', 1.2);
h = imagesc(ax, cx, cy, log10(1 + counts));
h.AlphaData = counts > 0;
set(ax, 'YDir', 'normal', 'FontSize', 12, 'TickDir', 'out', 'Layer', 'top');
axis(ax, 'image');
xlim(ax, xl);  ylim(ax, yl);
colormap(ax, parula);
clim(ax, [0, log10(1 + cMax)]);
xlabel(ax, 'x (cells, 100 m)');
ylabel(ax, 'y (cells, 100 m)');
if showBar
    ticks = [0 0.05 0.1 0.25 0.5 1 2 5 10];
    cb = colorbar(ax, 'Ticks', log10(1 + ticks), 'TickLabels', string(ticks));
    cb.Label.String = 'Households per hectare cell (yearly average)';
end
end