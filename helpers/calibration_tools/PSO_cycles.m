function PSO_cycles
%PSO_CYCLES  Particle swarm search for ecology settings that give lasting, realistic predator-prey cycles.
%
% Each particle is one set of settings. Every run is the recorded spin-up only (no households,
% steady weather), so it takes a fraction of a second; a whole iteration of particles is run
% several at a time in the background. A run scores 0 when it meets every target:
%   prey 20-150 per km2, predators 0.2-1.4 per km2, cycle every 8-12 years,
%   prey max/min at least 10, and swings that do NOT die away (non-steady).
%
% Results: results/calibration_<date>_pso_cycles/
%   status.txt, log.txt, evaluations.csv, best.txt, best_settings.props (CalibrationLog)
%   best_run.csv        the best run's reactive_environment.csv
%   all_runs.mat        every run's prey and predator series and score
%   pso_runs.png        every run (grey) with the best one highlighted
%   pso_best.png        the best run over time, and prey against predators (the cycle loop)
%   pso_swarm.png       best and median score of each iteration
%   calibration_*.png   progress, settings tried, measured values vs targets
%
%   PSO_cycles

%% ---- settings -----------------------------------------------------------------
names = ["pred.attack", "pred.max.kill", "pred.conversion", "pred.mortality", "prey.growth", "prey.cap", "pred.immigration"];
lb    = [ 50,            50,              0.001,             0.10,             0.3,           0.5,        0.0];
ub    = [2000,          800,              0.020,             0.80,             3.0,           5.0,        2.0];
% pred.attack: ha searched per predator per year; pred.max.kill: most prey one predator eats per year
% (coyotes up to about 840 a year in the boreal studies); prey.cap: prey per ha at full vegetation

swarm      = 100;        % particles (runs per iteration)
iterations = 100;        % most iterations (stops earlier if the best stops improving)
nParallel  = max(1, feature('numcores'));   % runs at the same time
keepRuns   = false;      % true = keep every run's folder (lots of disk space)

spinupYears = 500;       % recorded spin-up length
skip        = 200;       % settling years ignored at the start
fixed = "count.of.agents=0 viewer.output=false env.level=2 env.record.spinup=1 end.year=800 random.seed=1 " + ...
        "env.spinup.years=" + spinupYears;

target.preyPerKm2  = [20 150];      % black-tailed jackrabbits
target.predPerKm2  = [0.2 1.4];     % coyotes
target.period      = [8 12];        % years between prey peaks
target.preyRatio   = [10 Inf];      % prey max / min
target.persistence = [0.85 1.2];    % size of swings in the 2nd half / 1st half (below = dying away)

%% ---- folders and build ----------------------------------------------------------
thisDir  = fileparts(mfilename('fullpath'));
modelDir = thisDir;
while ~isfolder(fullfile(modelDir, 'props')) && ~strcmp(modelDir, fileparts(modelDir))
    modelDir = fileparts(modelDir);
end
addpath(thisDir);
if system(sprintf('unset LD_LIBRARY_PATH; cd "%s" && make', modelDir)) ~= 0
    error('The model did not build - see the output above.');
end

cal = CalibrationLog("pso_cycles", names, swarm * iterations, fullfile(modelDir, 'results'));
cal.echo = false;                                  % per-run messages go to the files only
cal.note(sprintf('Optimiser: particleswarm, %d particles, up to %d iterations, %d runs at a time', ...
         swarm, iterations, nParallel));
for k = 1:numel(names)
    cal.note(sprintf('  %s from %g to %g', names(k), lb(k), ub(k)));
end
cal.note("Fixed settings: " + fixed);
tf = string(fieldnames(target))';
for k = 1:numel(tf)
    cal.note(sprintf('  target %s: %g to %g', tf(k), target.(tf(k))(1), target.(tf(k))(2)));
end
copyfile(fullfile(modelDir, 'props', 'model.props'), fullfile(cal.folder, 'model.props'));
tmpDir = fullfile(cal.folder, 'runs');
mkdir(tmpDir);

nYears   = spinupYears - skip;
maxRuns  = swarm * (iterations + 1);
allPrey  = nan(maxRuns, nYears, 'single');
allPred  = nan(maxRuns, nYears, 'single');
allScore = nan(maxRuns, 1);
allIter  = nan(maxRuns, 1);
allX     = nan(maxRuns, numel(names));
years    = [];
count    = 0;
iter     = 0;
fprintf('PSO started: %d particles x up to %d iterations. Progress: %s\n', swarm, iterations, ...
        fullfile(cal.folder, 'status.txt'));

%% ---- run the swarm ----------------------------------------------------------------
opts = optimoptions('particleswarm', 'SwarmSize', swarm, 'MaxIterations', iterations, ...
                    'UseVectorized', true, 'Display', 'iter', 'MaxStallIterations', 25);
rng(1);
particleswarm(@scoreSwarm, numel(names), lb, ub, opts);
cal.done();
fprintf('Best score %.4g at run %d: %s\n', cal.bestScore, cal.bestN, cal.settingsText(cal.bestX));

allPrey = allPrey(1:count, :);  allPred = allPred(1:count, :);
allScore = allScore(1:count);  allIter = allIter(1:count);  allX = allX(1:count, :);
save(fullfile(cal.folder, 'all_runs.mat'), 'allPrey', 'allPred', 'allScore', 'allIter', 'allX', 'years', 'names');
if ~keepRuns && isfolder(tmpDir), rmdir(tmpDir, 's'); end

%% ---- graphs ---------------------------------------------------------------------
plotCalibration(cal.folder, target);
plotRuns();

%% ==== nested functions (share the variables above) ================================
    function f = scoreSwarm(X)
        % called once per iteration with every particle's settings (one row each)
        iter = iter + 1;
        n = size(X, 1);
        f = 100 * ones(n, 1);
        first = cal.n;
        msg = sprintf('Iteration %d: running %d particles, %d at a time', iter, n, nParallel);
        cal.say(msg);  disp(msg);

        dirs = strings(n, 1);
        for i = 1:n
            dirs(i) = fullfile(tmpDir, sprintf('run_%05d', first + i));
        end
        for s = 1:nParallel:n                      % launch a batch in the background, then wait for it
            idx = s : min(n, s + nParallel - 1);
            parts = strings(1, numel(idx));
            for q = 1:numel(idx)
                i = idx(q);
                parts(q) = sprintf('./bin/main.exe ./props/config.props ./props/model.props %s %s "output.dir=%s" > /dev/null 2>&1 &', ...
                                   fixed, cal.settingsText(X(i, :)), dirs(i));
            end
            % cd first on its own (";" not "&&"), so every background run starts in the model folder
            system(sprintf('unset LD_LIBRARY_PATH; cd "%s" || exit 1; %s wait', modelDir, strjoin(parts, ' ')));
        end

        for i = 1:n                                % score and record every particle
            cal.begin(X(i, :));
            cal.stage(sprintf('iteration %d, particle %d of %d: scoring', iter, i, n));
            [f(i), stats, prey, pred, yrs] = scoreRun(dirs(i));
            count = count + 1;
            allScore(count) = f(i);  allIter(count) = iter;  allX(count, :) = X(i, :);
            if ~isempty(prey)
                m = min(numel(prey), nYears);
                allPrey(count, 1:m) = prey(1:m);
                allPred(count, 1:m) = pred(1:m);
                if isempty(years), years = yrs(1:m); end
            end
            if f(i) < cal.bestScore && isfile(fullfile(dirs(i), 'reactive_environment.csv'))
                copyfile(fullfile(dirs(i), 'reactive_environment.csv'), fullfile(cal.folder, 'best_run.csv'));
            end
            cal.finish(X(i, :), f(i), stats, "");
            if ~keepRuns && isfolder(dirs(i)), rmdir(dirs(i), 's'); end
        end
        msg = sprintf('Iteration %d done: best this iteration %.3g, best overall %.3g (run %d)', ...
                      iter, min(f), cal.bestScore, cal.bestN);
        cal.say(msg);  disp(msg);
    end

    function [s, stats, prey, pred, yrs] = scoreRun(dir)
        % read one run's spin-up and score it against the targets (0 = every target met)
        s = 100;  prey = [];  pred = [];  yrs = [];
        stats = struct('preyPerKm2', NaN, 'predPerKm2', NaN, 'period', NaN, 'preyRatio', NaN, 'persistence', NaN);
        csv = fullfile(dir, 'reactive_environment.csv');
        if ~isfile(csv), return; end
        M = readmatrix(csv, 'NumHeaderLines', 1);  % Year, MeanVeg, MinVeg, MeanPrey, TotalPrey, TotalPredators, PreyHunted
        if isempty(M), return; end
        M = M(M(:, 1) < 800 & M(:, 1) >= M(1, 1) + skip, :);
        if size(M, 1) < 50, return; end
        ok = M(:, 4) > 0;
        if ~any(ok), s = 50; return; end          % prey extinct
        km2  = median(M(ok, 5) ./ M(ok, 4)) / 100; % valley size: total / per-ha = hectares
        yrs  = M(:, 1);
        prey = M(:, 4) * 100;                      % per km2
        pred = M(:, 6) / km2;                      % per km2
        h = floor(numel(prey) / 2);
        stats.preyPerKm2  = mean(prey);
        stats.predPerKm2  = mean(pred);
        stats.period      = cyclePeriod(prey);
        stats.preyRatio   = max(prey) / max(min(prey), eps);
        stats.persistence = std(prey(h+1:end)) / max(std(prey(1:h)), eps);
        s = 0;
        fn = string(fieldnames(target))';
        for k = 1:numel(fn)
            s = s + outside(stats.(fn(k)), target.(fn(k)));
        end
    end

    function plotRuns()
        if count == 0 || isempty(years), return; end
        good = find(allScore < 100);
        [~, b] = min(allScore);
        grey = [0.78 0.78 0.78];  brown = [0.55 0.35 0.15];  red = [0.60 0.10 0.10];

        % every run (a sample if there are many) with the best highlighted
        show = good(randperm(numel(good), min(400, numel(good))));
        fig = figure('Color', 'w', 'Name', 'All runs');
        tl = tiledlayout(fig, 2, 1, 'TileSpacing', 'compact');
        title(tl, sprintf('%d runs (grey, %d shown) and the best (score %.3g)', count, numel(show), allScore(b)));
        nexttile; hold on
        band(years, target.preyPerKm2);
        plot(years, allPrey(show, :)', '-', 'Color', grey);
        plot(years, allPrey(b, :), '-', 'Color', brown, 'LineWidth', 2);
        hold off; grid on; box on; set(gca, 'YScale', 'log'); ylabel('Prey per km^2 (log)');
        nexttile; hold on
        band(years, target.predPerKm2);
        plot(years, allPred(show, :)', '-', 'Color', grey);
        plot(years, allPred(b, :), '-', 'Color', red, 'LineWidth', 2);
        hold off; grid on; box on; set(gca, 'YScale', 'log'); ylabel('Predators per km^2 (log)'); xlabel('Year (spin-up)');
        exportgraphics(fig, fullfile(cal.folder, 'pso_runs.png'), 'Resolution', 200);

        % the best run: over time, and prey against predators
        fig = figure('Color', 'w', 'Name', 'Best run');
        tl = tiledlayout(fig, 1, 3, 'TileSpacing', 'compact');
        title(tl, "Best run: " + cal.settingsText(allX(b, :)), 'Interpreter', 'none');
        nexttile([1 2]);
        yyaxis left;  plot(years, allPrey(b, :), '-', 'Color', brown, 'LineWidth', 1.6); ylabel('Prey per km^2');
        yyaxis right; plot(years, allPred(b, :), '-', 'Color', red, 'LineWidth', 1.6);   ylabel('Predators per km^2');
        grid on; box on; xlabel('Year (spin-up)');
        legend({'prey', 'predators'}, 'Location', 'northwest');
        nexttile;
        plot(allPrey(b, :), allPred(b, :), '-', 'Color', [0.3 0.3 0.3]); hold on
        plot(allPrey(b, end), allPred(b, end), 'o', 'MarkerFaceColor', red, 'MarkerEdgeColor', 'k'); hold off
        grid on; box on; xlabel('Prey per km^2'); ylabel('Predators per km^2');
        title('Cycle (a closed loop = lasting)');
        exportgraphics(fig, fullfile(cal.folder, 'pso_best.png'), 'Resolution', 200);

        % how the swarm improved
        its = unique(allIter)';
        bestIt = arrayfun(@(t) min(allScore(allIter == t)), its);
        medIt  = arrayfun(@(t) median(allScore(allIter == t)), its);
        fig = figure('Color', 'w', 'Name', 'Swarm progress');
        plot(its, medIt, 'o-', 'Color', [0.55 0.55 0.55], 'LineWidth', 1.2); hold on
        plot(its, bestIt, 's-', 'Color', [0.30 0.55 0.80], 'LineWidth', 1.2);
        plot(its, cummin(bestIt), '-', 'Color', [0.85 0.33 0.10], 'LineWidth', 2.2); hold off
        grid on; box on; set(gca, 'YScale', 'log');
        xlabel('Iteration'); ylabel('Score (0 = every target met)');
        legend({'median of the swarm', 'best this iteration', 'best so far'}, 'Location', 'northeast');
        title('Particle swarm progress');
        exportgraphics(fig, fullfile(cal.folder, 'pso_swarm.png'), 'Resolution', 200);
    end
end

%% ==== local functions ==================================================================
function p = outside(v, range)
% 0 inside the range; grows the further outside it is, on a log scale (2x too high = 2x too low)
if isnan(v) || v <= 0, p = 10; return; end
if v < range(1),     p = log(range(1) / v)^2;
elseif v > range(2), p = log(v / range(2))^2;
else,                p = 0;
end
end

function p = cyclePeriod(x)
% years between peaks: first autocorrelation peak after lag 2 (NaN = no cycle)
x = x(:) - mean(x);
if all(abs(x) < 1e-9), p = NaN; return; end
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

function band(years, r)
hi = r(2);  if isinf(hi), hi = r(1) * 100; end
fill([years(1) years(end) years(end) years(1)], [r(1) r(1) hi hi], [0.3 0.7 0.3], ...
     'FaceAlpha', 0.12, 'EdgeColor', 'none');
end
