%% Stage 1 calibration: tune the ecology on its own to field-survey numbers with surrogateopt
% Each evaluation runs only the spin-up (no households, steady weather), records it, and scores
% prey and predator density, cycle length and cycle size against the targets.
% Everything is saved in results/calibration_<date>_ecology/ (see CalibrationLog for the layout).
% Open status.txt in that folder at any time to see what it is doing.
%   Calibrate_ecology

%% settings
names = ["pred.attack", "pred.conversion", "pred.mortality", "prey.growth"];   % what is tuned
lb    = [100,           0.001,             0.10,             0.3];             % search range (lower)
ub    = [1000,          0.010,             0.60,             3.0];             % search range (upper)
maxEvals   = 120;                                         % model runs allowed
spinupSkip = 100;                                         % settling years ignored at the start
fixed = "count.of.agents=0 viewer.output=false env.level=2 env.record.spinup=1 env.spinup.years=500 end.year=800";

% field targets (see the references in the report)
target.preyPerKm2 = [20 150];                             % black-tailed jackrabbits
target.predPerKm2 = [0.2 1.4];                            % coyotes
target.period     = [8 12];                               % years between prey peaks
target.preyRatio  = [10 Inf];                             % prey max / min

%% folders
thisDir  = fileparts(mfilename('fullpath'));
modelDir = thisDir;
while ~isfolder(fullfile(modelDir, 'props')) && ~strcmp(modelDir, fileparts(modelDir))
    modelDir = fileparts(modelDir);
end
addpath(thisDir);                                          % CalibrationLog, plotCalibration
addpath(fullfile(modelDir, 'helpers'));                    % RunModelMatlab, loadRun

%% start the record
cal = CalibrationLog("ecology", names, maxEvals, fullfile(modelDir, 'results'));
cal.note("Optimiser: surrogateopt, up to " + maxEvals + " evaluations");
for k = 1:numel(names)
    cal.note(sprintf('  %s from %g to %g', names(k), lb(k), ub(k)));
end
cal.note("Fixed settings: " + fixed);
cal.note("Settling years ignored: " + spinupSkip);
tf = string(fieldnames(target))';
for k = 1:numel(tf)
    cal.note(sprintf('  target %s: %g to %g', tf(k), target.(tf(k))(1), target.(tf(k))(2)));
end
copyfile(fullfile(modelDir, 'props', 'model.props'), fullfile(cal.folder, 'model.props'));

%% run the optimiser
score = @(x) ecologyScore(x, cal, fixed, target, spinupSkip);
opts  = optimoptions('surrogateopt', 'MaxFunctionEvaluations', maxEvals, 'PlotFcn', 'surrogateoptplot');
rng(1);                                                    % same search every time
surrogateopt(score, lb, ub, opts);
cal.done();

%% graphs
plotCalibration(cal.folder, target);
plotBestEcology(cal, target);

%% ---- local functions -------------------------------------------------------
function s = ecologyScore(x, cal, fixed, target, spinupSkip)
% run the spin-up with settings x and score how far it is from the targets (0 = all met)
cal.begin(x);
s = 100;                                                   % score if the run fails
stats = struct('preyPerKm2', NaN, 'predPerKm2', NaN, 'period', NaN, 'preyRatio', NaN);
runFolder = "";
try
    cal.stage("running the model");
    RunModelMatlab(1, 1, "cal", fixed + " " + cal.settingsText(x));
    cal.stage("loading and scoring");
    R = loadRun(1);
    runFolder = R.folder;
    E = R.seed(1).reactive_environment;
    E = E(E.Year < 800 & E.Year >= E.Year(1) + spinupSkip, :);
    if height(E) < 50
        error('Too few spin-up rows (%d): is env.record.spinup in the C++ code?', height(E));
    end
    stats = ecoStats(E);
    s = outside(stats.preyPerKm2, target.preyPerKm2) + outside(stats.predPerKm2, target.predPerKm2) ...
      + outside(stats.period, target.period)         + outside(stats.preyRatio, target.preyRatio);
catch err
    cal.stage("FAILED: " + err.message);
end
cal.finish(x, s, stats, runFolder);
end

function plotBestEcology(cal, target)
% prey and predators of the best evaluation's recorded spin-up, with the target ranges shaded
f = fullfile(cal.folder, sprintf('%03d', cal.bestN), 'seed_1', 'reactive_environment.csv');
if ~isfile(f), return; end
w = warning('off', 'MATLAB:table:ModifiedAndSavedVarnames');
restoreWarning = onCleanup(@() warning(w));
E = readtable(f);
E = E(E.Year < 800, :);
km2 = median(E.TotalPrey(E.MeanPrey > 0) ./ E.MeanPrey(E.MeanPrey > 0)) / 100;

fig = figure('Color', 'w', 'Name', 'Best evaluation');
tl = tiledlayout(fig, 2, 1, 'TileSpacing', 'compact');
title(tl, sprintf('Best evaluation %03d (score %.3g): %s', cal.bestN, cal.bestScore, cal.settingsText(cal.bestX)), ...
      'Interpreter', 'none');

nexttile; hold on
band(E.Year, target.preyPerKm2);
plot(E.Year, E.MeanPrey * 100, '-', 'Color', [0.55 0.35 0.15], 'LineWidth', 1.5);
hold off; grid on; box on
ylabel('Prey per km^2'); xlabel('Year (spin-up)');

nexttile; hold on
band(E.Year, target.predPerKm2);
plot(E.Year, E.TotalPredators / km2, '-', 'Color', [0.60 0.10 0.10], 'LineWidth', 1.5);
hold off; grid on; box on
ylabel('Predators per km^2'); xlabel('Year (spin-up)');

exportgraphics(fig, fullfile(cal.folder, 'best_evaluation.png'), 'Resolution', 200);
end

function band(years, r)
% shaded target range across the whole x axis
fill([years(1) years(end) years(end) years(1)], [r(1) r(1) r(2) r(2)], [0.3 0.7 0.3], ...
     'FaceAlpha', 0.15, 'EdgeColor', 'none');
end

function p = outside(v, range)
% 0 inside the range; grows the further outside it is, on a log scale (2x too high = 2x too low)
if isnan(v) || v <= 0, p = 10; return; end                % no cycle / no animals: big penalty
if v < range(1),     p = log(range(1) / v)^2;
elseif v > range(2), p = log(v / range(2))^2;
else,                p = 0;
end
end

function s = ecoStats(E)
% measured values for one run's reactive_environment rows
ok  = E.MeanPrey > 0;
km2 = median(E.TotalPrey(ok) ./ E.MeanPrey(ok)) / 100;    % valley size: total / per-ha = hectares
if isempty(km2), km2 = NaN; end
s.preyPerKm2 = mean(E.MeanPrey) * 100;
s.predPerKm2 = mean(E.TotalPredators) / km2;
s.period     = cyclePeriod(E.TotalPrey);
s.preyRatio  = max(E.TotalPrey) / max(min(E.TotalPrey), eps);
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
