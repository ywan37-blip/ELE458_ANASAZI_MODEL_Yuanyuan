% Simulated vs historical number of households
clear; clc;

simulatedTable  = readtable('NumberOfHousehold.csv');                       
historicalTable = readtable('target_data.csv', 'ReadVariableNames', false);

simulatedYears       = simulatedTable{:, 1};
simulatedHouseholds  = simulatedTable{:, 2};
historicalYears      = historicalTable{:, 1};
historicalHouseholds = historicalTable{:, 2};

firstYear = min(simulatedYears);
lastYear  = max(simulatedYears);
maxHouseholds = max([simulatedHouseholds; historicalHouseholds]);

% Plot
historicalColour = [0.80 0.15 0.10];   % red
simulatedColour  = [0 0.2 0.55];       % dark blue

figure('Color', 'w', 'Position', [150 150 1100 550]);
plot(historicalYears, historicalHouseholds, 'Color', historicalColour, 'LineWidth', 2.2);
hold on
plot(simulatedYears, simulatedHouseholds, 'Color', simulatedColour, 'LineWidth', 1.5);

xlabel('Year (AD)');
ylabel('Number of households');
xlim([firstYear, lastYear]);
ylim([0, maxHouseholds * 1.1]);
legend('Historical (archaeological record)', 'Simulated (model)', ...
       'Location', 'northwest', 'Box', 'off');
title(sprintf('Simulated vs historical households, %d-%d', firstYear, lastYear), ...
      'FontWeight', 'normal');
set(gca, 'FontSize', 12, 'TickDir', 'out', 'Box', 'off', 'YGrid', 'on');