
% Mean stored maize per household and average number of households
% in 25-year intervals

clear;

T = readtable('household.csv');
binWidth = 25;

starts = min(T.year):binWidth:max(T.year);
if numel(starts) > 1 && max(T.year) - starts(end) + 1 < binWidth/2
    starts(end) = [];
end
ends = [starts(2:end) - 1, max(T.year)];
n = numel(starts);

meanMaize = zeros(1, n);
avgHouses = zeros(1, n);
for b = 1:n
    inBin = T.year >= starts(b) & T.year <= ends(b);
    meanMaize(b) = mean(T.maize(inBin));
    avgHouses(b) = nnz(inBin) / numel(unique(T.year(inBin)));
end
labels = compose('%d-%d', starts', ends');

% Plot
blue   = [0 0.2 0.55];
cyan   = [0 1 1];
figure('Color', 'w', 'Position', [100 100 1200 560]);
ax = gca;

yyaxis left
bar(meanMaize, 0.75, 'FaceColor', blue, 'EdgeColor', 'none');
ylabel('Mean stored maize per household (kg)');
ax.YColor = 'k';

yyaxis right
plot(avgHouses, '-o', 'Color', cyan, 'LineWidth', 1.8, 'MarkerFaceColor', cyan);
ylabel('Average number of households');
ylim([0, max([1, avgHouses]) * 1.1]);
ax.YColor = 'k';

xticks(1:n);
xticklabels(labels);
xtickangle(45);
xlabel('Years (25 year intervals)');
title(sprintf('Stored maize per household, %d-%d', min(T.year), max(T.year)), ...
      'FontWeight', 'normal');
legend('Mean maize per household', 'Households (right axis)', ...
       'Location', 'northwest', 'Box', 'off');
set(ax, 'XColor', 'k', 'FontSize', 12, 'TickDir', 'out', 'Box', 'off', 'YGrid', 'on');

% Display values
% disp(table(labels, meanMaize', avgHouses','VariableNames', {'Interval', 'MeanMaize_kg', 'AvgHouseholds'}));