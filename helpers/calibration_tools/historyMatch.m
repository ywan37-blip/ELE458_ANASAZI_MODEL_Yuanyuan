function result = historyMatch(problem)
%HISTORYMATCH  History matching in waves, for any simulator (Andrianakis et al. 2015; McCulloch et al. 2022).
%
% Each wave runs the model at a set of settings, works out the implausibility of each run,
%   I = |z - f(x)| / sqrt(Vo + Vs + Vm)          (one value per output; the largest one counts)
% and rules out every setting with I > cutoff (3, Pukelsheim's 3-sigma rule). The next wave samples
% only inside what survived, with the model discrepancy Vm recalculated from the survivors.
%
%   result = historyMatch(problem)
%
% problem (required):
%   name        short name for the folder, e.g. "hm_ecology"
%   names       settings to tune, e.g. ["pred.attack" "prey.growth"]
%   lb, ub      lower and upper limit of each setting
%   outputs     cell array, one row per output: {name, low, high, logScale}
%               low..high = the observed range, read as +-2 standard deviations (about 95%)
%               high = Inf means "at least low" (one-sided)
%               logScale = true to compare on a log scale (for things that vary by factors)
%   simulate    function handle @(x, cal) returning [out, runFolder]
%               out.(outputName) = that output for each seed run (a number or a vector of seeds)
%               runFolder = the run's results folder (moved into the calibration folder), or ""
%   resultsDir  where the calibration folder is made
%
% problem (optional, defaults in brackets):
%   nPerWave (40)      runs per wave
%   maxWaves (4)       most waves
%   cutoff (3)         implausibility cut-off
%   vmFraction (0.1)   model discrepancy = this fraction of the survivors' output variance
%   oneSidedSd (0.25)  observation standard deviation for "at least" outputs (working scale)
%   stopFraction (0.9) stop when this share of a wave is non-implausible
%   useEmulator (true) pre-screen candidates with a Gaussian-process emulator (needs fitrgp)
%   nCandidates (20000) candidate settings screened by the emulator per wave
%   seed (1)           random number seed for the sampling
%
% result: folder, box (final search box, 2 x d), nonImplausible (table), waves (table)
%
% Files written in the calibration folder (as well as CalibrationLog's files):
%   targets.csv          each output's range, scale and one-sided flag
%   waves.csv            one row per wave: runs, non-implausible share, box size, box limits, Vm
%   non_implausible.csv  every run that was not ruled out
%   summary.txt          the final range of each setting and the best run

%% options
nPerWave     = opt(problem, 'nPerWave', 40);
maxWaves     = opt(problem, 'maxWaves', 4);
cutoff       = opt(problem, 'cutoff', 3);
vmFraction   = opt(problem, 'vmFraction', 0.1);
oneSidedSd   = opt(problem, 'oneSidedSd', 0.25);
stopFraction = opt(problem, 'stopFraction', 0.9);
useEmulator  = opt(problem, 'useEmulator', true) && license('test', 'Statistics_Toolbox') && exist('fitrgp', 'file') > 0;
nCandidates  = opt(problem, 'nCandidates', 20000);
rng(opt(problem, 'seed', 1));

names = string(problem.names);
lb = problem.lb(:)';  ub = problem.ub(:)';  d = numel(lb);

%% targets on the working scale (log where asked)
outNames = string(problem.outputs(:, 1))';
nOut     = numel(outNames);
useLog   = false(1, nOut);  oneSided = false(1, nOut);
z = zeros(1, nOut);  Vo = zeros(1, nOut);
for j = 1:nOut
    lo = problem.outputs{j, 2};  hi = problem.outputs{j, 3};  useLog(j) = problem.outputs{j, 4};
    if isinf(hi)                                  % "at least lo"
        oneSided(j) = true;
        z(j)  = work(lo, useLog(j));
        Vo(j) = oneSidedSd ^ 2;
    else                                          % lo..hi read as mean +- 2 sd
        z(j)  = (work(lo, useLog(j)) + work(hi, useLog(j))) / 2;
        Vo(j) = ((work(hi, useLog(j)) - work(lo, useLog(j))) / 4) ^ 2;
    end
end
Vm = vmFraction * Vo;                             % wave 1 starting allowance; recalculated after each wave

%% the record
cal = CalibrationLog(problem.name, names, nPerWave * maxWaves, problem.resultsDir);
cal.note("Method: history matching in waves; a run is ruled out if any output has I > " + cutoff);
cal.note("I = |z - f(x)| / sqrt(Vo + Vs + Vm); Vs = variance between seeds of that run; Vm = " + ...
         vmFraction + " x variance of the outputs of the previous wave's survivors");
cal.note("Emulator pre-screening: " + string(useEmulator));
for k = 1:d
    cal.note(sprintf('  %s from %g to %g', names(k), lb(k), ub(k)));
end
targets = table(outNames', cell2mat(problem.outputs(:, 2)), cell2mat(problem.outputs(:, 3)), useLog', oneSided', ...
                'VariableNames', {'output', 'low', 'high', 'logScale', 'oneSided'});
writetable(targets, fullfile(cal.folder, 'targets.csv'));
for j = 1:nOut
    cal.note(sprintf('  output %s: %g to %g%s', outNames(j), targets.low(j), targets.high(j), ...
             ternary(useLog(j), ' (log scale)', '')));
end

%% waves
box   = [lb; ub];
X     = box(1, :) + lhsUnit(nPerWave, d) .* (box(2, :) - box(1, :));
allX  = zeros(0, d);  allM = zeros(0, nOut);  allP = false(0, 1);  allW = zeros(0, 1);  allI = zeros(0, 1);
waveRows = [];
estNI = NaN;                                      % emulator's estimate of the surviving share of the box

for w = 1:maxWaves
    cal.say(sprintf('Wave %d started: %d runs in %s', w, size(X, 1), boxText(names, box)));
    n  = size(X, 1);
    Mw = nan(n, nOut);  Iw = inf(n, 1);  Pw = false(n, 1);
    for i = 1:n
        [Mw(i, :), Iw(i), Pw(i)] = evaluate(X(i, :), w);
    end
    allX = [allX; X];  allM = [allM; Mw];  allP = [allP; Pw];  allW = [allW; w * ones(n, 1)];  allI = [allI; Iw]; %#ok<AGROW>

    frac = mean(Pw);
    volume = prod((box(2, :) - box(1, :)) ./ (ub - lb));
    waveRows = [waveRows; w, n, nnz(Pw), frac, volume, estNI, box(1, :), box(2, :), Vm]; %#ok<AGROW>
    cal.say(sprintf('Wave %d finished: %d of %d runs non-implausible (%.0f%%)', w, nnz(Pw), n, 100 * frac));

    if ~any(Pw)
        cal.say("Every run in this wave was ruled out: either the model cannot reproduce the targets, " + ...
                "or the targets or Vm are too strict.");
        break
    end
    if frac >= stopFraction
        cal.say(sprintf('Stopping: %.0f%% of the wave is non-implausible, so the region is found.', 100 * frac));
        break
    end
    if w == maxWaves
        break
    end

    % recalculate the model discrepancy from the survivors (keep the old value if too few)
    S = X(Pw, :);
    if nnz(Pw) >= 3
        v = var(Mw(Pw, :), 0, 1, 'omitnan');
        ok = isfinite(v) & v > 0;
        Vm(ok) = vmFraction * v(ok);
    end

    % shrink the box to the survivors, with a margin of 5% of the old width
    width  = box(2, :) - box(1, :);
    newBox = [max(lb, min(S, [], 1) - 0.05 * width); min(ub, max(S, [], 1) + 0.05 * width)];
    newBox(2, :) = max(newBox(2, :), newBox(1, :) + 1e-9 * (ub - lb));
    shrink = prod((newBox(2, :) - newBox(1, :)) ./ width);
    box = newBox;
    cal.say(sprintf('New search box is %.0f%% of the previous one: %s', 100 * shrink, boxText(names, box)));

    % next wave's settings
    [X, estNI] = nextSample(S, box, w + 1);
end

%% results
waveNames = ["wave", "runs", "nonImplausible", "fraction", "boxVolumeOfStart", "emulatorEstimate", ...
             "low_" + matlab.lang.makeValidName(names), "high_" + matlab.lang.makeValidName(names), ...
             "Vm_" + matlab.lang.makeValidName(outNames)];
wavesT = array2table(waveRows, 'VariableNames', cellstr(waveNames));
writetable(wavesT, fullfile(cal.folder, 'waves.csv'));

keep = find(allP);
niT = array2table([allW(keep), allX(keep, :), back(allM(keep, :)), allI(keep)], 'VariableNames', ...
      cellstr(["wave", matlab.lang.makeValidName(names), matlab.lang.makeValidName(outNames), "maxI"]));
writetable(niT, fullfile(cal.folder, 'non_implausible.csv'));

txt = "History matching: " + numel(allP) + " runs in " + size(waveRows, 1) + " waves; " + numel(keep) + " non-implausible";
if ~isempty(keep)
    lastW = max(allW(keep));
    inLast = keep(allW(keep) == lastW);
    txt(end + 1) = "Range of each setting over the non-implausible runs of wave " + lastW + ":";
    for k = 1:d
        txt(end + 1) = sprintf('  %s: %g to %g', names(k), min(allX(inLast, k)), max(allX(inLast, k))); %#ok<AGROW>
    end
    [~, b] = min(allI);
    txt(end + 1) = sprintf('Best run (lowest max I = %.3g): %s', allI(b), cal.settingsText(allX(b, :)));
end
fid = fopen(fullfile(cal.folder, 'summary.txt'), 'w');  fprintf(fid, '%s\n', txt);  fclose(fid);
cal.done();
cal.say(strjoin(txt, newline));

result.folder = cal.folder;
result.box = box;
result.nonImplausible = niT;
result.waves = wavesT;
result.cal = cal;

%% ---- nested functions (they share the variables above) ---------------------
    function [m, Imax, plausible] = evaluate(x, wave)
        cal.begin(x);
        cal.stage(sprintf('wave %d: running the model', wave));
        runFolder = "";
        m = nan(1, nOut);  vs = zeros(1, nOut);
        try
            [out, runFolder] = problem.simulate(x, cal);
            for jj = 1:nOut
                vv = out.(outNames(jj));
                vv = vv(:);
                if useLog(jj), vv(vv <= 0) = NaN; vv = log(vv); end
                m(jj) = mean(vv, 'omitnan');
                if nnz(isfinite(vv)) > 1, vs(jj) = var(vv, 'omitnan'); end
            end
        catch runErr
            cal.stage("FAILED: " + runErr.message);
        end
        I = implausibility(m, vs + Vm);
        Imax = max(I);
        plausible = Imax <= cutoff;

        stats.wave = wave;
        stats.plausible = double(plausible);
        mb = back(m);
        for jj = 1:nOut
            stats.("out_" + matlab.lang.makeValidName(outNames(jj))) = mb(jj);
        end
        for jj = 1:nOut
            stats.("I_" + matlab.lang.makeValidName(outNames(jj))) = I(jj);
        end
        cal.finish(x, Imax, stats, runFolder);
        if plausible
            cal.stage(sprintf('wave %d: non-implausible (max I = %.2f)', wave, Imax));
        else
            [~, worst] = max(I);
            cal.stage(sprintf('wave %d: ruled out by %s (I = %.2f)', wave, outNames(worst), Imax));
        end
    end

    function I = implausibility(m, Vextra)
        % one value per output (rows of m are runs); NaN output = ruled out
        V = Vo + Vextra;
        gap = abs(z - m);
        gap(:, oneSided) = max(0, z(oneSided) - m(:, oneSided));   % only too LOW counts for "at least"
        I = gap ./ sqrt(V);
        I(isnan(m)) = Inf;
    end

    function [Xn, est] = nextSample(S, box, wave)
        % settings for the next wave, inside the box and (with the emulator) likely to be non-implausible
        est = NaN;
        bw = box(2, :) - box(1, :);
        Xn = zeros(0, d);
        if useEmulator
            try
                C  = box(1, :) + lhsUnit(nCandidates, d) .* bw;
                Cn = (C - lb) ./ (ub - lb);
                An = (allX - lb) ./ (ub - lb);
                mu = zeros(nCandidates, nOut);  sd = zeros(nCandidates, nOut);
                for jj = 1:nOut
                    fin = isfinite(allM(:, jj));
                    gp = fitrgp(An(fin, :), allM(fin, jj), 'KernelFunction', 'ardsquaredexponential', 'Standardize', true);
                    [mu(:, jj), sd(:, jj)] = predict(gp, Cn);
                end
                Ie = max(implausibility(mu, Vm + sd .^ 2), [], 2);   % emulator uncertainty added as code variance
                good = find(Ie <= cutoff);
                est = numel(good) / nCandidates;
                cal.say(sprintf('Wave %d: the emulator expects %.1f%% of the box to be non-implausible', wave, 100 * est));
                Xn = C(good(randperm(numel(good), min(nPerWave, numel(good)))), :);
            catch gpErr
                cal.say("Emulator not used this wave: " + gpErr.message);
            end
        end
        if size(Xn, 1) < nPerWave                    % top up around the survivors
            nTop = nPerWave - size(Xn, 1);
            J = S(randi(size(S, 1), nTop, 1), :) + randn(nTop, d) .* (0.1 * bw);
            J = min(max(J, box(1, :)), box(2, :));
            Xn = [Xn; J];
        end
    end

    function y = back(mm)
        % working scale -> original scale (log outputs become geometric means)
        y = mm;
        y(:, useLog) = exp(mm(:, useLog));
    end
end

%% ---- local functions ----------------------------------------------------------
function v = opt(s, field, default)
if isfield(s, field), v = s.(field); else, v = default; end
end

function y = work(x, isLog)
if isLog, y = log(x); else, y = x; end
end

function U = lhsUnit(n, d)
% Latin hypercube sample in [0,1]^d: each column has one point in each of n equal slices
U = zeros(n, d);
for k = 1:d
    U(:, k) = (randperm(n)' - rand(n, 1)) / n;
end
end

function t = boxText(names, box)
parts = strings(1, numel(names));
for k = 1:numel(names)
    parts(k) = sprintf('%s %.3g-%.3g', names(k), box(1, k), box(2, k));
end
t = strjoin(parts, ', ');
end

function out = ternary(c, a, b)
if c, out = a; else, out = b; end
end
