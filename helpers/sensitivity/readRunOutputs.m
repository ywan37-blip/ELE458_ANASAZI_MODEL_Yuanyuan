function [y, names, text, households] = readRunOutputs(runFolder, target)
%READRUNOUTPUTS  The measured outputs of one model run (NaN for anything whose file is missing).
%
%   [y, names, text, households] = readRunOutputs(runFolder, target)
%   [~, names, text] = readRunOutputs("", [])        just the output names and labels
%
%   target      [year households] from data/target_data.csv (for the RMSE)
%   y           1 x 12 row of outputs, in the order of names
%   households  number of households each year (column), [] if the run failed
%
% Used by runMorris, Compare_feature and anything else that needs one number per output per run.

names = ["households_rmse", "households_mean", "households_peak", ...
         "prey_per_km2", "pred_per_km2", "veg_mean", "crop_lost_pct", "prey_hunted", ...
         "trust_mean", "loans_per_year", "maize_lent_per_year", "share_repaid"];
text  = ["Households: RMSE vs real data", "Households: mean", "Households: peak", ...
         "Prey per km^2 (mean)", "Predators per km^2 (mean)", "Vegetation (mean)", ...
         "Harvest lost to prey (%)", "Prey hunted per year", ...
         "Trust between ties (mean)", "Loans per year", "Maize lent per year (kg)", "Share of debt repaid"];
y = nan(1, numel(names));
households = [];
if strlength(string(runFolder)) == 0, return; end

% households per year
f = fullfile(runFolder, 'NumberOfHousehold.csv');
if isfile(f)
    H = readmatrix(f, 'NumHeaderLines', 1);                 % Year, households
    if ~isempty(H)
        households = H(:, 2);
        [~, ia, ib] = intersect(H(:, 1), target(:, 1));
        if ~isempty(ia), y(1) = sqrt(mean((H(ia, 2) - target(ib, 2)).^2)); end
        y(2) = mean(H(:, 2));
        y(3) = max(H(:, 2));
    end
end

% reactive environment (only written when that feature is on)
f = fullfile(runFolder, 'reactive_environment.csv');
if isfile(f)
    E = readtable(f, 'VariableNamingRule', 'preserve');
    if height(E) > 0
        E = E(E.Year >= 800, :);
        ok = E.MeanPrey > 0;
        y(4) = mean(E.MeanPrey) * 100;                      % tiles are 1 ha, so x100 = per km2
        if any(ok)
            km2  = median(E.TotalPrey(ok) ./ E.MeanPrey(ok)) / 100;   % valley size in km2
            y(5) = mean(E.TotalPredators) / km2;
        end
        y(6) = mean(E.MeanVegetation);
        if any(strcmp(E.Properties.VariableNames, 'CropLostFraction'))
            y(7) = 100 * mean(E.CropLostFraction);
        end
        y(8) = mean(E.PreyHunted);
    end
end

% trust network (only written when that feature is on)
f = fullfile(runFolder, 'trust.csv');
if isfile(f)
    T = readtable(f, 'VariableNamingRule', 'preserve');
    if height(T) > 0
        y(9)  = mean(T.mean_trust);
        y(10) = mean(T.loans);
        y(11) = mean(T.maize_lent);
        y(12) = mean(T.share_repaid);
    end
end
end
