%% Stage 1 calibration by history matching: which ecology settings give realistic wildlife numbers?
% Each run is the recorded spin-up only (no households, steady weather). Waves of runs rule out
% settings whose prey, predators or cycles are implausible against the field-survey ranges.
% Everything is saved in results/calibration_<date>_hm_ecology/ - open status.txt there at any
% time to see which wave and run it is on.
%   HistoryMatch_ecology

%% settings to search
problem.name  = "hm_ecology";
problem.names = ["pred.attack", "pred.conversion", "pred.mortality", "prey.growth"];
problem.lb    = [100,           0.001,             0.10,             0.3];
problem.ub    = [1000,          0.010,             0.60,             3.0];

%% targets: name, low, high (Inf = "at least low"), compare on a log scale?
% the ranges are read as +-2 standard deviations of the field data (see the references)
problem.outputs = {'preyPerKm2', 20,  150, true;     % black-tailed jackrabbits per km2
                   'predPerKm2', 0.2, 1.4, true;     % coyotes per km2
                   'period',     8,   12,  false;    % years between prey peaks
                   'preyRatio',  10,  Inf, true};    % prey max / min, at least 10

%% how to search
problem.nPerWave     = 40;       % runs per wave
problem.maxWaves     = 4;
problem.cutoff       = 3;        % Pukelsheim's 3-sigma rule
problem.vmFraction   = 0.1;      % model discrepancy = 10% of the survivors' output variance
problem.stopFraction = 0.9;      % stop once 90% of a wave is non-implausible
problem.useEmulator  = true;     % Gaussian-process pre-screening, if the Statistics toolbox is there

%% how one run is done
fixed      = "count.of.agents=0 viewer.output=false env.level=2 env.record.spinup=1 env.spinup.years=500 end.year=800";
spinupSkip = 100;                % settling years ignored at the start of the spin-up

%% folders
thisDir  = fileparts(mfilename('fullpath'));
modelDir = thisDir;
while ~isfolder(fullfile(modelDir, 'props')) && ~strcmp(modelDir, fileparts(modelDir))
    modelDir = fileparts(modelDir);
end
addpath(thisDir);                                % historyMatch, CalibrationLog, plotting
addpath(fullfile(modelDir, 'helpers'));          % RunModelMatlab, loadRun
problem.resultsDir = fullfile(modelDir, 'results');
problem.simulate   = @(x, cal) ecologyRun(x, cal, fixed, spinupSkip);

%% run it
result = historyMatch(problem);
copyfile(fullfile(modelDir, 'props', 'model.props'), fullfile(result.folder, 'model.props'));

%% graphs
plotHistoryMatch(result.folder, problem.cutoff);
plotCalibration(result.folder);                  % progress and settings graphs (shared with surrogateopt)
plotBestEcology(result.cal, problem.outputs);

%% ---- local functions -------------------------------------------------------
function [out, runFolder] = ecologyRun(x, cal, fixed, spinupSkip)
% one recorded spin-up with settings x; returns the four measured outputs
cal.stage("running the model");
RunModelMatlab(1, 1, "hm", fixed + " " + cal.settingsText(x));
cal.stage("loading and measuring");
R = loadRun(1);
runFolder = R.folder;
E = R.seed(1).reactive_environment;
E = E(E.Year < 800 & E.Year >= E.Year(1) + spinupSkip, :);
if height(E) < 50
    error('Too few spin-up rows (%d): is env.record.spinup in the C++ code?', height(E));
end
ok  = E.MeanPrey > 0;
km2 = median(E.TotalPrey(ok) ./ E.MeanPrey(ok)) / 100;   % valley size: total / per-ha = hectares
out.preyPerKm2 = mean(E.MeanPrey) * 100;
out.predPerKm2 = mean(E.TotalPredators) / km2;
out.period     = cyclePeriod(E.TotalPrey);
out.preyRatio  = max(E.TotalPrey) / max(min(E.TotalPrey), eps);
end

function p = cyclePeriod(x)
% years between prey peaks: first autocorrelation peak after lag 2 (NaN = no cycle)
x = x(:) - mean(x);
maxLag = min(60, floor(numel(x) / 3));
r = zeros(1, maxLag);
for L = 1:maxLag
    c = corrcoef(x(1:end-L), x(1+L:end));
    r(L) = c(1, 2);
end
p = NaN;
for L = 3:maxLag-1
    if r(L) > r(L-1) && r(L) >= r(L+1) && r(L) > 0.2
        p = L;
        return
    end
end
end

function plotBestEcology(cal, outputs)
% prey and predators of the best run's recorded spin-up, with the target ranges shaded
f = fullfile(cal.folder, sprintf('%03d', cal.bestN), 'seed_1', 'reactive_environment.csv');
if ~isfile(f), return; end
w = warning('off', 'MATLAB:table:ModifiedAndSavedVarnames');
restoreWarning = onCleanup(@() warning(w));
E = readtable(f);
E = E(E.Year < 800, :);
km2 = median(E.TotalPrey(E.MeanPrey > 0) ./ E.MeanPrey(E.MeanPrey > 0)) / 100;

fig = figure('Color', 'w', 'Name', 'Best run');
tl = tiledlayout(fig, 2, 1, 'TileSpacing', 'compact');
title(tl, sprintf('Best run %03d (largest I = %.3g): %s', cal.bestN, cal.bestScore, cal.settingsText(cal.bestX)), ...
      'Interpreter', 'none');
nexttile; hold on
band(E.Year, [outputs{1, 2} outputs{1, 3}]);
plot(E.Year, E.MeanPrey * 100, '-', 'Color', [0.55 0.35 0.15], 'LineWidth', 1.5);
hold off; grid on; box on; ylabel('Prey per km^2'); xlabel('Year (spin-up)');
nexttile; hold on
band(E.Year, [outputs{2, 2} outputs{2, 3}]);
plot(E.Year, E.TotalPredators / km2, '-', 'Color', [0.60 0.10 0.10], 'LineWidth', 1.5);
hold off; grid on; box on; ylabel('Predators per km^2'); xlabel('Year (spin-up)');
exportgraphics(fig, fullfile(cal.folder, 'best_run.png'), 'Resolution', 200);
end

function band(years, r)
fill([years(1) years(end) years(end) years(1)], [r(1) r(1) r(2) r(2)], [0.3 0.7 0.3], ...
     'FaceAlpha', 0.15, 'EdgeColor', 'none');
end
