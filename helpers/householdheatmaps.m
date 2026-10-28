% Heat map of household residences over the full simulation between 800-1300
clear; clc; close all;
cMax = 10;                                 

T = readtable('household.csv');
M = readtable('map.csv', 'VariableNamingRule', 'preserve');
startYear = min(T.year);
endYear   = max(T.year);

% Households per cell per year, averaged over every year in the data
nYears = numel(unique(T.year));
counts = accumarray([T.house_y + 1, T.house_x + 1], 1, [120 80]) / nYears;

zone   = string(M.zone);
idx    = sub2ind([120 80], M.y + 1, M.x + 1);
valley = false(120, 80);  valley(idx(zone ~= "Empty")) = true;
farm   = false(120, 80);  farm(idx(zone ~= "Empty" & zone ~= "Natural")) = true;
shade  = ones(120, 80);   shade(valley) = 0.90;  shade(farm) = 0.76;


% Plot the heatmap
figure('Color', 'w', 'Position', [100 100 600 800]);
cx = 0.5:80;  cy = 0.5:120;                         
image(cx, cy, repmat(shade, [1 1 3]));  hold on
contour(cx, cy, double(valley), [0.5 0.5], 'k', 'LineWidth', 1.2);
h = imagesc(cx, cy, log10(1 + counts));
h.AlphaData = counts > 0;
set(gca, 'YDir', 'normal', 'FontSize', 12, 'TickDir', 'out', 'Layer', 'top');
axis image
xlim([max(0, min(T.house_x) - 3), min(80, max(T.house_x) + 4)]);
ylim([max(0, min(T.house_y) - 3), min(120, max(T.house_y) + 4)]);
colormap(parula);
clim([0, log10(1 + cMax)]);
xlabel('x (cells, 100 m)');
ylabel('y (cells, 100 m)');
ticks = [0 0.05 0.1 0.25 0.5 1 2 5 10];
cb = colorbar('Ticks', log10(1 + ticks), 'TickLabels', string(ticks));
cb.Label.String = 'Households per hectare cell (yearly average)';
title({sprintf('Household residences, %d-%d', startYear, endYear), ...
       sprintf('%d cells used', nnz(counts))}, 'FontWeight', 'normal');
