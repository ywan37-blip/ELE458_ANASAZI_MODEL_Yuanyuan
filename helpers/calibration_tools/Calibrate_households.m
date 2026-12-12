function Calibrate_households(maxEvals, seeds)
%CALIBRATE_HOUSEHOLDS  Fit the households to the real data by minimising the mean squared error,
% tuning only the settings the sensitivity analysis showed actually affect that error.
%
%   Calibrate_households              100 evaluations x 3 seeds (about 3.5 h with 12 runs at a time)
%   Calibrate_households(12, 1:3)     quick test that everything works (about 1 h, most of it the final check)
%
% 1. Choose the settings. From the Morris results (sensitivity folders below) it keeps every
%    setting whose effect on households_rmse is above seed noise and at least minShare of the
%    largest effect, and drops the rest (they stay at their model.props values). Starting values
%    (prey.start, pred.start) are always dropped: they only shift the phase of the prey cycles.
% 2. Search. Batch Bayesian optimisation: a Latin hypercube of starting points, then a Gaussian
%    process (fitrgp) learns score vs settings and each round proposes a batch of new points that
%    are either predicted to be good or still uncertain (lower confidence bound). Every point is run
%    with every seed and the MSE averaged, so seed randomness does not pick the winner by luck.
% 3. Check. The best few points (by the Gaussian process's predicted mean, which smooths out the
%    seed noise) and the current model.props are each re-run with finalSeeds; the lowest mean MSE
%    wins and goes in final_best.props.
%
% Score: mean over seeds of MSE = mean over years of (model households - real households)^2.
% Set scoreType = "mae" below for mean absolute error instead.
%
% Results: results/calibration_<date>_households/  (CalibrationLog files, plus)
%   selection.txt, selection.png   which settings were kept or dropped, and why
%   final_check.csv                the re-run finalists and the baseline, mean and spread of the score
%   final_best.props               the winning settings, ready to paste into model.props
%   final_households.png           households per year: winner vs current settings vs real data
%   calibration_*.png              progress and settings tried (plotCalibration)

if nargin < 1 || isempty(maxEvals), maxEvals = 100; end
if nargin < 2 || isempty(seeds), seeds = 1:3; end

%% ---- settings -----------------------------------------------------------------------------
% the Morris results to choose from (folder names in results/)
sensFolders = ["sensitivity_2026-12-11_16-53-34", ...            % reactive environment, hunting, crop damage
               "sensitivity_2026-12-11_22-35-53_network"];       % trust network
excluded    = ["prey.start", "pred.start", "veg.start"];          % starting values: phase only, never tuned
minShare    = 0.10;       % keep a setting only if its mu* is at least this share of the largest one
scoreType   = "mse";      % "mse" (mean squared error) or "mae" (mean absolute error)

nInit       = [];         % starting points; [] = 4 x number of settings
finalists   = 5;          % best points re-run at the end
finalSeeds  = 1:10;       % seeds for that final check
kappas      = [0.5 1 2 3];% exploit ... explore, one per point in a batch (cycled)
keepRuns    = false;

%% ---- folders, build, target ---------------------------------------------------------------
thisDir  = fileparts(mfilename('fullpath'));
modelDir = thisDir;
while ~isfolder(fullfile(modelDir, 'props')) && ~strcmp(modelDir, fileparts(modelDir))
    modelDir = fileparts(modelDir);
end
addpath(thisDir);
addpath(fullfile(modelDir, 'helpers', 'sensitivity'));               % runBatch, readRunOutputs
if ~(license('test', 'Statistics_Toolbox') && exist('fitrgp', 'file') > 0)
    error('This needs fitrgp (Statistics and Machine Learning Toolbox).');
end
if system(sprintf('unset LD_LIBRARY_PATH; cd "%s" && make', modelDir)) ~= 0
    error('The model did not build - see the output above.');
end
target = readmatrix(fullfile(modelDir, 'data', 'target_data.csv'));   % year, households

%% ---- 1. choose the settings from the sensitivity results -----------------------------------
allNames = strings(0);  allMu = [];  allFloor = [];  allLb = [];  allUb = [];  allMatters = false(0);
for f = sensFolders
    S = load(fullfile(modelDir, 'results', f, 'results.mat'));
    c = find(S.outNames == "households_rmse", 1);
    if isempty(c), error('%s has no households_rmse output.', f); end
    allNames   = [allNames,   S.names];                 %#ok<AGROW>
    allMu      = [allMu,      S.muStar(:, c)'];         %#ok<AGROW>
    allFloor   = [allFloor,   repmat(S.floorMu(c), 1, numel(S.names))];   %#ok<AGROW>
    allMatters = [allMatters, S.matters(:, c)'];        %#ok<AGROW>
    allLb      = [allLb,      S.lb];                    %#ok<AGROW>
    allUb      = [allUb,      S.ub];                    %#ok<AGROW>
end
keep   = allMatters & allMu >= minShare * max(allMu) & ~ismember(allNames, excluded);
reason = repmat("kept", size(allNames));
reason(allMu < minShare * max(allMu)) = sprintf("dropped: below %g%% of the largest effect", 100 * minShare);
reason(~allMatters) = "dropped: within seed noise";
reason(ismember(allNames, excluded)) = "dropped: starting value (phase only)";
[~, order] = sort(allMu, 'descend');

names = allNames(keep);
lb = allLb(keep);  ub = allUb(keep);
isInt = ismember(names, ["hunt.radius", "trust.radius"]);
d = numel(names);
if d == 0, error('No settings passed the selection.'); end

fixed = "viewer.output=false feature.reactive.environment=true env.level=2 env.record.spinup=0";
if any(startsWith(names, "trust.")), fixed = fixed + " feature.trust.network=true"; end
if isempty(nInit), nInit = 4 * d; end
nInit = min(nInit, maxEvals);

%% ---- logger and selection record ----------------------------------------------------------
cal = CalibrationLog("households", names, maxEvals, fullfile(modelDir, 'results'));
cal.echo = false;
copyfile(fullfile(modelDir, 'props', 'model.props'), fullfile(cal.folder, 'model.props'));
cal.note(sprintf('Score: mean over seeds %s of households %s against data/target_data.csv', ...
                 mat2str(seeds), upper(scoreType)));
cal.note("Optimiser: batch Bayesian optimisation (fitrgp + lower confidence bound)");
cal.note("Fixed settings: " + fixed);
for k = 1:d, cal.note(sprintf('  %s from %g to %g', names(k), lb(k), ub(k))); end

sel = ["Settings chosen from the Morris results (effect on households_rmse)", ...
       "Folders: " + strjoin(sensFolders, ", "), "", ...
       sprintf('%-22s %10s %12s  %s', 'Setting', 'mu*', 'noise floor', 'Decision')];
for j = order
    sel(end + 1) = sprintf('%-22s %10.3g %12.3g  %s', allNames(j), allMu(j), allFloor(j), reason(j)); %#ok<AGROW>
end
writelines(sel, fullfile(cal.folder, 'selection.txt'));
disp(join(sel, newline));
plotSelection();

%% ---- 2. search --------------------------------------------------------------------------
batch = max(1, floor(max(1, feature('numcores')) / numel(seeds)));   % points per round (fills the cores)
runDir = fullfile(cal.folder, 'runs');  mkdir(runDir);
Xu = zeros(0, d);  score = zeros(0, 1);  scoreSd = zeros(0, 1);
rng(1);
msg = sprintf('Households calibration: %d settings, %d evaluations x %d seeds, %d points per round', ...
              d, maxEvals, numel(seeds), batch);
cal.say(msg);  disp(msg);

% starting points: Latin hypercube in 0..1 units
U0 = (repmat((0:nInit-1)', 1, d) + rand(nInit, d)) / nInit;
for k = 1:d, U0(:, k) = U0(randperm(nInit), k); end
for s = 1:batch:nInit
    evaluate(U0(s:min(nInit, s + batch - 1), :));
end

% Bayesian rounds
while size(Xu, 1) < maxEvals
    nNext = min(batch, maxEvals - size(Xu, 1));
    evaluate(propose(nNext));
end
cal.done();

%% ---- 3. final check: finalists and the current settings, with more seeds -------------------
gp = fitGP();
[~, byPred] = sort(predict(gp, Xu), 'ascend');
cand = byPred(1:min(finalists, numel(byPred)));
Xfin = toReal(Xu(cand, :));
base = currentValues();                                  % model.props values of the tuned settings
Xfin = [Xfin; base];
labels = [compose("evaluation %03d", cand); "current model.props"];
nF = size(Xfin, 1);  nFS = numel(finalSeeds);

args = strings(nF * nFS, 1);  dirs = strings(nF * nFS, 1);
for a = 1:nF
    for b = 1:nFS
        i = (a - 1) * nFS + b;
        args(i) = sprintf('%s %s random.seed=%d', fixed, settingsText(Xfin(a, :)), finalSeeds(b));
        dirs(i) = string(runDir) + filesep + sprintf('final%d_s%d', a, finalSeeds(b));
    end
end
cal.say(sprintf('Final check: %d candidates x %d seeds', nF, nFS));
[~, H] = runBatch(modelDir, args, dirs, target, keepRuns, @(m) cal.say(m));
E = errorsOf(H);                                         % one score per run
E = reshape(E, nFS, nF);
finalMean = mean(E, 1, 'omitnan')';  finalSd = std(E, 0, 1, 'omitnan')';
[~, w] = min(finalMean(1:end-1));                        % winner among the finalists
F = [table(labels, finalMean, finalSd, 'VariableNames', {'candidate', 'score_mean', 'score_sd'}), ...
     array2table(Xfin, 'VariableNames', cellstr(names))];
writetable(F, fullfile(cal.folder, 'final_check.csv'));

props = "# households calibration (" + upper(scoreType) + " over seeds " + mat2str(finalSeeds) + ")";
props(end + 1) = sprintf('# score %.4g (sd %.3g); current model.props scored %.4g (sd %.3g)', ...
                         finalMean(w), finalSd(w), finalMean(end), finalSd(end));
for k = 1:d, props(end + 1) = names(k) + " = " + sprintf('%g', Xfin(w, k)); end %#ok<AGROW>
writelines(props, fullfile(cal.folder, 'final_best.props'));
cal.say(sprintf('Winner: %s, %s %.4g (current settings %.4g)', labels(w), upper(scoreType), finalMean(w), finalMean(end)));
disp(join(props, newline));

Hw = reshape(H, size(H, 1), nFS, nF);
plotFinal(Hw(:, :, w), Hw(:, :, end));
if ~keepRuns && isfolder(runDir), rmdir(runDir, 's'); end
plotCalibration(cal.folder);

%% ==== nested functions (share the variables above) ========================================
    function evaluate(Ub)
        % run every point in Ub with every seed, record the mean score of each
        nB = size(Ub, 1);  nS = numel(seeds);
        Xr = toReal(Ub);
        args = strings(nB * nS, 1);  dirs = strings(nB * nS, 1);
        for a = 1:nB
            for b = 1:nS
                i = (a - 1) * nS + b;
                args(i) = sprintf('%s %s random.seed=%d', fixed, settingsText(Xr(a, :)), seeds(b));
                dirs(i) = string(runDir) + filesep + sprintf('e%04d_s%d', cal.n + a, seeds(b));
            end
        end
        [~, H] = runBatch(modelDir, args, dirs, target, keepRuns, @(m) cal.say(m));
        e = reshape(errorsOf(H), nS, nB);
        for a = 1:nB
            m = mean(e(:, a), 'omitnan');
            if isnan(m), m = 1e6; end                     % every seed failed
            st.score_mean = m;
            st.score_seed_sd = std(e(:, a), 'omitnan');
            st.rmse = sqrt(mean(e(:, a), 'omitnan'));
            if scoreType == "mae", st.rmse = NaN; end
            cal.begin(Xr(a, :));
            cal.finish(Xr(a, :), m, st, "");
            Xu(end + 1, :) = Ub(a, :);                     %#ok<AGROW>
            score(end + 1, 1) = m;                         %#ok<AGROW>
            scoreSd(end + 1, 1) = st.score_seed_sd;        %#ok<AGROW>
        end
        msg = sprintf('%d of %d evaluations done, best %s %.4g (evaluation %03d)', ...
                      size(Xu, 1), maxEvals, upper(scoreType), cal.bestScore, cal.bestN);
        cal.say(msg);  disp(msg);
    end

    function e = errorsOf(H)
        % one error per run (column of H = households per year)
        t = target(:, 2);
        m = min(size(H, 1), numel(t));
        diffs = H(1:m, :) - t(1:m);
        if scoreType == "mae", e = mean(abs(diffs), 1)'; else, e = mean(diffs.^2, 1)'; end
    end

    function gp = fitGP()
        % Gaussian process of log(score) against the settings (0..1 units); it estimates the noise too
        gp = fitrgp(Xu, log(score), 'KernelFunction', 'ardmatern52', 'Standardize', true);
    end

    function Ub = propose(nNext)
        % next batch: lowest "predicted - kappa x uncertainty", spread out so points don't bunch
        gp = fitGP();
        [~, iBest] = min(predict(gp, Xu));
        C = [rand(4000, d); ...                                         % anywhere
             min(1, max(0, Xu(iBest, :) + 0.08 * randn(1000, d)))];     % near the best so far
        [mu, sdv] = predict(gp, C);
        Ub = zeros(nNext, d);
        taken = false(size(C, 1), 1);
        for b = 1:nNext
            kap = kappas(mod(b - 1, numel(kappas)) + 1);
            lcb = mu - kap * sdv;
            lcb(taken) = Inf;
            [~, i] = min(lcb);
            Ub(b, :) = C(i, :);
            taken = taken | sqrt(sum((C - C(i, :)).^2, 2)) < 0.1 * sqrt(d);   % keep the next one away
        end
    end

    function X = toReal(U)
        X = lb + U .* (ub - lb);
        X(:, isInt) = round(X(:, isInt));
    end

    function s = settingsText(x)
        s = strjoin(names + "=" + compose('%g', x), " ");
    end

    function v = currentValues()
        % the tuned settings' values in props/model.props (the middle of the range if missing)
        txt = string(splitlines(fileread(fullfile(modelDir, 'props', 'model.props'))));
        v = (lb + ub) / 2;
        for k = 1:d
            hit = regexp(txt, "^\s*" + regexptranslate('escape', names(k)) + "\s*=\s*(\S+)", 'tokens', 'once');
            hit = hit(~cellfun(@isempty, hit));
            if ~isempty(hit), v(k) = str2double(hit{end}{1}); end      % last one wins, as in Repast
        end
    end

    function plotSelection()
        fig = figure('Color', 'w', 'Name', 'Settings chosen for the households calibration');
        b = barh(allMu(order), 'FaceColor', 'flat', 'EdgeColor', 'none');
        b.CData = repmat([0.70 0.70 0.70], numel(order), 1);
        b.CData(keep(order), :) = repmat([0.20 0.45 0.75], sum(keep), 1);
        set(gca, 'YTick', 1:numel(order), 'YTickLabel', allNames(order), 'YDir', 'reverse', ...
                 'TickLabelInterpreter', 'none');
        xline(minShare * max(allMu), '--', sprintf('%g%% of largest', 100 * minShare));
        xlabel('\mu^* on households RMSE (Morris)'); grid on; box on
        title('Settings tuned (blue) and left at their model.props values (grey)');
        exportgraphics(fig, fullfile(cal.folder, 'selection.png'), 'Resolution', 200);
    end

    function plotFinal(Hbest, Hbase)
        yrs = target(:, 1);  m = min(size(Hbest, 1), numel(yrs));  yrs = yrs(1:m);
        Hbest = Hbest(1:m, :);  Hbase = Hbase(1:m, :);
        fig = figure('Color', 'w', 'Name', 'Calibrated households');
        hold on
        shade(yrs, Hbase, [0.45 0.45 0.45]);  shade(yrs, Hbest, [0.20 0.45 0.75]);
        p1 = plot(yrs, mean(Hbase, 2, 'omitnan'), '-', 'Color', [0.45 0.45 0.45], 'LineWidth', 1.6);
        p2 = plot(yrs, mean(Hbest, 2, 'omitnan'), '-', 'Color', [0.20 0.45 0.75], 'LineWidth', 1.8);
        p3 = plot(target(1:m, 1), target(1:m, 2), 'k--', 'LineWidth', 1.2);
        hold off; grid on; box on
        xlabel('Year (AD)'); ylabel('Households');
        legend([p1 p2 p3], {sprintf('current settings (%s %.3g)', upper(scoreType), finalMean(end)), ...
                            sprintf('calibrated (%s %.3g)', upper(scoreType), finalMean(w)), 'Real data'}, ...
               'Location', 'northwest');
        title(sprintf('Households, mean and seed range over %d seeds', nFS));
        exportgraphics(fig, fullfile(cal.folder, 'final_households.png'), 'Resolution', 200);
    end
end

function shade(x, Hs, colour)
lo = min(Hs, [], 2, 'omitnan');  hi = max(Hs, [], 2, 'omitnan');
ok = ~isnan(lo) & ~isnan(hi);
fill([x(ok); flipud(x(ok))], [lo(ok); flipud(hi(ok))], colour, 'FaceAlpha', 0.15, 'EdgeColor', 'none');
end