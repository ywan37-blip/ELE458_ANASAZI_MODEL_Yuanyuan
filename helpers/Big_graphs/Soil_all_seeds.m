%% Fields and soil quality in every seed of one run (replaces the two Python scripts)
% Figure 1: mean soil quality of the cells being farmed, and the number of fields, per year.
% Figure 2: where the fields were in chosen years = share of seeds with a field in each cell.
% Optional: a GIF of those maps.
% NOTE: cells.csv holds each cell's soil quality at the START of the run. Until the model
% writes soil quality every year, figure 1 shows which soils the fields sit on, not soil
% wearing out.
%   R = loadRun(1);  Soil_all_seeds

%% settings
runToLoad = 1;              % only used if R isn't loaded yet: 1 = newest run, or the full folder name
mapYears  = 800:100:1300;   % years shown in figure 2
makeGif   = false;          % true = also make <run>/graphs/field_map_animation.gif
gifStep   = 25;             % years between GIF frames
saveGraph = true;           % save to <run>/graphs/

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
if ~isfield(R.seed, 'household') || ~isfield(R.seed, 'cells')
    error('Run %s needs household.csv and cells.csv - run it with viewer.output = true.', R.name);
end

%% years covered by all seeds
nSeeds = numel(R.seed);
firstYear = inf;  lastYear = -inf;
for k = 1:nSeeds
    T = R.seed(k).household;
    if isempty(T), continue; end
    firstYear = min(firstYear, min(T.year));
    lastYear  = max(lastYear,  max(T.year));
end
if ~isfinite(firstYear), error('No seed in %s has household data.', R.name); end
years = (firstYear:lastYear)';
nY    = numel(years);

wanted = mapYears;
if makeGif, wanted = union(mapYears, firstYear:gifStep:lastYear); end

%% per seed: soil under the fields, number of fields, field maps
meanSoil     = nan(nY, nSeeds);
nFields      = nan(nY, nSeeds);
allCellsMean = nan(1, nSeeds);
maps         = false(120, 80, numel(wanted), nSeeds);
for k = 1:nSeeds
    T = R.seed(k).household;
    C = R.seed(k).cells;
    if isempty(T) || isempty(C)
        warning('seed %d has no household.csv or cells.csv - skipped', R.seed(k).number);
        continue
    end
    soil = nan(120, 80);
    soil(sub2ind([120 80], C.y + 1, C.x + 1)) = C.soil_quality;   % each seed has its own soil
    allCellsMean(k) = mean(soil(:), 'omitnan');

    T = T(T.field_x >= 0 & T.field_y >= 0, :);                    % -1 = no field
    cellIdx = sub2ind([120 80], T.field_y + 1, T.field_x + 1);
    g = T.year - firstYear + 1;
    nFields(:, k)  = accumarray(g, 1, [nY 1]);
    meanSoil(:, k) = accumarray(g, soil(cellIdx), [nY 1]) ./ nFields(:, k);   % 0/0 = NaN: no fields that year

    for m = 1:numel(wanted)
        here = false(120, 80);
        here(cellIdx(T.year == wanted(m))) = true;
        maps(:, :, m, k) = here;
    end
end
valid = ~isnan(allCellsMean);

%% figure 1: soil quality and number of fields
fig1 = figure('Color', 'w', 'Name', 'Fields and soil - all seeds', 'Position', [100 100 1000 700]);
tiledlayout(2, 1, 'TileSpacing', 'compact');

nexttile
[best, bestErr, avg] = closestToAverage(meanSoil);
hold on
hSeeds = plot(years, meanSoil, 'Color', [0.75 0.75 0.75], 'LineWidth', 0.8);
hAvg   = plot(years, avg, '--', 'Color', [0.20 0.50 0.15], 'LineWidth', 2);
hBest  = plot(years, meanSoil(:, best), 'Color', [0.85 0.33 0.10], 'LineWidth', 1.5);
hAll   = yline(mean(allCellsMean, 'omitnan'), ':', 'Color', [0.4 0.4 0.4], 'LineWidth', 1.2);
hold off
grid on; box on
xlabel('Year'); ylabel('Mean soil quality of the fields');
title("Soil under the fields: " + R.name, 'Interpreter', 'none');
legend([hSeeds(1) hAvg hBest hAll], ...
       {sprintf('each seed (%d)', nSeeds), 'average of seeds', ...
        sprintf('most typical: seed %d (SSE %.3g)', R.seed(best).number, bestErr), ...
        'all cells, average of seeds'}, 'Location', 'best');

nexttile
[best, bestErr, avg] = closestToAverage(nFields);
hold on
hSeeds = plot(years, nFields, 'Color', [0.75 0.75 0.75], 'LineWidth', 0.8);
hAvg   = plot(years, avg, '--', 'Color', [0 0.45 0.74], 'LineWidth', 2);
hBest  = plot(years, nFields(:, best), 'Color', [0.85 0.33 0.10], 'LineWidth', 1.5);
hold off
grid on; box on
xlabel('Year'); ylabel('Number of fields');
title('Number of fields');
legend([hSeeds(1) hAvg hBest], ...
       {sprintf('each seed (%d)', nSeeds), 'average of seeds', ...
        sprintf('most typical: seed %d (SSE %.3g)', R.seed(best).number, bestErr)}, ...
       'Location', 'northwest');

%% figure 2: where the fields were
anyField = any(maps(:, :, :, valid), [3 4]);
[rows, cols] = find(anyField);
if isempty(rows), error('No fields found in %s.', R.name); end
xl = [max(0, min(cols) - 4), min(79, max(cols) + 2)];     % columns are x+1
yl = [max(0, min(rows) - 4), min(119, max(rows) + 2)];

fig2 = figure('Color', 'w', 'Name', 'Field maps - all seeds', 'Position', [50 50 1300 800]);
tiledlayout('flow', 'TileSpacing', 'compact');
for m = 1:numel(mapYears)
    idx  = find(wanted == mapYears(m), 1);
    freq = mean(maps(:, :, idx, valid), 4);
    ax = nexttile;
    drawFieldMap(ax, freq, xl, yl, sprintf('%d', mapYears(m)));
end
cb = colorbar;  cb.Layout.Tile = 'east';
cb.Label.String = 'Share of seeds with a field in this cell';
sgtitle("Field locations: " + R.name, 'Interpreter', 'none');

%% save
outDir = fullfile(R.folder, 'graphs');
if saveGraph
    if ~isfolder(outDir), mkdir(outDir); end
    exportgraphics(fig1, fullfile(outDir, 'soil_all_seeds.png'), 'Resolution', 200);
    exportgraphics(fig2, fullfile(outDir, 'field_maps_all_seeds.png'), 'Resolution', 200);
end

%% optional GIF
if makeGif
    if ~isfolder(outDir), mkdir(outDir); end
    gifFile = fullfile(outDir, 'field_map_animation.gif');
    gifYears = firstYear:gifStep:lastYear;
    figG = figure('Color', 'w', 'Position', [100 100 600 800]);
    for m = 1:numel(gifYears)
        clf(figG);
        axG = axes(figG);
        idx  = find(wanted == gifYears(m), 1);
        drawFieldMap(axG, mean(maps(:, :, idx, valid), 4), xl, yl, sprintf('Field locations, %d', gifYears(m)));
        colorbar(axG);
        drawnow
        [img, cmap] = rgb2ind(frame2im(getframe(figG)), 256);
        if m == 1
            imwrite(img, cmap, gifFile, 'gif', 'LoopCount', inf, 'DelayTime', 0.65);
        else
            imwrite(img, cmap, gifFile, 'gif', 'WriteMode', 'append', 'DelayTime', 0.65);
        end
    end
    close(figG);
end

%% ---- local functions -------------------------------------------------------
function [best, bestErr, avg] = closestToAverage(M)
% The seed closest to the average of all seeds (least-squares error).
avg = mean(M, 2, 'omitnan');
err = sum((M - avg).^2, 1, 'omitnan');
err(all(isnan(M), 1)) = Inf;                             % a seed with no data can't be picked
[bestErr, best] = min(err);
end

function drawFieldMap(ax, freq, xl, yl, ttl)
imagesc(ax, 0:79, 0:119, freq, 'AlphaData', freq > 0);
set(ax, 'YDir', 'normal', 'Color', [0.92 0.92 0.92], 'TickDir', 'out', 'Layer', 'top');
axis(ax, 'image');
xlim(ax, xl);  ylim(ax, yl);
colormap(ax, parula);
clim(ax, [0 1]);
title(ax, ttl, 'FontWeight', 'normal');
xlabel(ax, 'x (cells)');  ylabel(ax, 'y (cells)');
end