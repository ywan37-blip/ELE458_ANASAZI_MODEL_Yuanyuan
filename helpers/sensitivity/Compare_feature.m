function outDir = Compare_feature(featureKey, seeds, label, fixed)
%COMPARE_FEATURE  Does switching a feature on change the model? Runs the same seeds with it off and on.
%
%   Compare_feature("feature.soil.fertility")                 seeds 1:20, label "soil"
%   Compare_feature("feature.trust.network", 1:30, "network")
%   Compare_feature("feature.soil.fertility", 1:20, "soil", "feature.reactive.environment=false")
%
% For a feature with no settings of its own to vary, this is the sensitivity test: every seed is run
% twice, once with the feature off and once on, so each pair differs ONLY by the feature (the
% features draw their random numbers so the rest of the model's random stream stays the same).
% For every output it reports the average difference, a 95% confidence interval, and a paired
% t-test p-value; p < 0.05 = the feature makes a difference bigger than seed randomness explains.
%
% Results: results/compare_<date>_<label>/
%   status.txt, log.txt, model.props, comparison.csv, summary.txt, results.mat,
%   compare_households.png  households per year, off vs on (mean and seed range) with the real data
%   compare_outputs.png     change in each output when the feature is switched on, with 95% CI

if nargin < 2 || isempty(seeds), seeds = 1:20; end
if nargin < 3 || strlength(string(label)) == 0
    label = erase(erase(string(featureKey), "feature."), ".");
end
if nargin < 4, fixed = ""; end
featureKey = string(featureKey);
fixed = "viewer.output=false " + string(fixed);
keepRuns = false;

%% ---- folders, target data and build ------------------------------------------------------
thisDir  = fileparts(mfilename('fullpath'));
modelDir = thisDir;
while ~isfolder(fullfile(modelDir, 'props')) && ~strcmp(modelDir, fileparts(modelDir))
    modelDir = fileparts(modelDir);
end
addpath(thisDir);
if system(sprintf('unset LD_LIBRARY_PATH; cd "%s" && make', modelDir)) ~= 0
    error('The model did not build - see the output above.');
end
stamp  = string(datetime('now', 'Format', 'yyyy-MM-dd_HH-mm-ss'));
outDir = fullfile(modelDir, 'results', "compare_" + stamp + "_" + label);
runDir = fullfile(outDir, 'runs');
mkdir(outDir);  mkdir(runDir);
copyfile(fullfile(modelDir, 'props', 'model.props'), fullfile(outDir, 'model.props'));
target = readmatrix(fullfile(modelDir, 'data', 'target_data.csv'));   % year, households

%% ---- run every seed off and on -----------------------------------------------------------
nS    = numel(seeds);
state = ["false"; "true"];
args  = strings(2 * nS, 1);
dirs  = strings(2 * nS, 1);
for s = 1:nS
    for k = 1:2
        i = (s - 1) * 2 + k;
        args(i) = sprintf('%s %s=%s random.seed=%d', fixed, featureKey, state(k), seeds(s));
        dirs(i) = string(runDir) + filesep + sprintf('seed%d_%s', seeds(s), state(k));
    end
end
say(sprintf('Comparing %s off vs on: %d seeds = %d runs', featureKey, nS, 2 * nS));
[Y, H] = runBatch(modelDir, args, dirs, target, keepRuns, @say);
if ~keepRuns && isfolder(runDir), rmdir(runDir, 's'); end

%% ---- paired comparison -------------------------------------------------------------------
[~, outNames, outText] = readRunOutputs("", []);
Yoff = Y(1:2:end, :);  Yon = Y(2:2:end, :);            % seed x output
Hoff = H(:, 1:2:end);  Hon = H(:, 2:2:end);            % year x seed
keep = any(~isnan(Yoff), 1) | any(~isnan(Yon), 1);     % outputs this study produced
Yoff = Yoff(:, keep);  Yon = Yon(:, keep);  outNames = outNames(keep);  outText = outText(keep);

D = Yon - Yoff;                                         % effect of switching on, per seed
nOut = numel(outNames);
meanOff = mean(Yoff, 1, 'omitnan');  meanOn = mean(Yon, 1, 'omitnan');
meanD = nan(1, nOut);  ciD = nan(1, nOut);  pVal = nan(1, nOut);  nPairs = zeros(1, nOut);
for c = 1:nOut
    d = D(~isnan(D(:, c)), c);
    n = numel(d);  nPairs(c) = n;
    if n < 2, continue; end
    meanD(c) = mean(d);
    se = std(d) / sqrt(n);
    df = n - 1;
    tCrit = sqrt(df * (1 - betaincinv(0.05, df / 2, 0.5)) / betaincinv(0.05, df / 2, 0.5));  % 95%, two-sided
    ciD(c) = tCrit * se;
    if se == 0
        pVal(c) = double(meanD(c) == 0);                % identical every seed: p = 1 if no change
    else
        t = meanD(c) / se;
        pVal(c) = betainc(df / (df + t^2), df / 2, 0.5);    % paired t-test, two-sided
    end
end
pctD  = 100 * meanD ./ abs(meanOff);
pctCI = 100 * ciD ./ abs(meanOff);
significant = pVal < 0.05;

%% ---- save --------------------------------------------------------------------------------
C = table(outNames', outText', meanOff', meanOn', meanD', ciD', pctD', pVal', significant', nPairs', ...
          'VariableNames', {'output', 'description', 'mean_off', 'mean_on', 'difference', 'ci95', ...
                            'difference_pct', 'p_value', 'significant', 'seeds'});
writetable(C, fullfile(outDir, 'comparison.csv'));

lines = [sprintf('%s: off vs on, %d seeds (paired), %s', featureKey, nS, stamp), ...
         "Fixed: " + fixed, "", ...
         sprintf('%-30s %12s %12s %16s %10s  %s', 'Output', 'Off', 'On', 'Change (95% CI)', 'p', 'Verdict')];
for c = 1:nOut
    if isnan(pVal(c)), verdict = "not enough runs";
    elseif significant(c), verdict = "DIFFERENT";
    else, verdict = "no detectable change";
    end
    lines(end + 1) = sprintf('%-30s %12.4g %12.4g %+9.3g +/- %-5.2g %10.3g  %s', ...
                             outText(c), meanOff(c), meanOn(c), meanD(c), ciD(c), pVal(c), verdict); %#ok<AGROW>
end
lines(end + 1) = "";
lines(end + 1) = "Change = on minus off, averaged over seeds; p from a paired t-test (p < 0.05 = DIFFERENT).";
writelines(lines, fullfile(outDir, 'summary.txt'));

years = target(:, 1);
save(fullfile(outDir, 'results.mat'), 'featureKey', 'seeds', 'fixed', 'outNames', 'outText', 'Yoff', 'Yon', ...
     'Hoff', 'Hon', 'years', 'target', 'meanOff', 'meanOn', 'meanD', 'ciD', 'pctD', 'pctCI', 'pVal', 'significant');
say("Finished: " + outDir);
disp(join(lines, newline));

%% ---- graphs ------------------------------------------------------------------------------
grey = [0.45 0.45 0.45];  blue = [0.20 0.45 0.75];

fig = figure('Color', 'w', 'Name', 'Households off vs on');
hold on
band(years, Hoff, grey);  band(years, Hon, blue);
p1 = plot(years, mean(Hoff, 2, 'omitnan'), '-', 'Color', grey, 'LineWidth', 1.8);
p2 = plot(years, mean(Hon, 2, 'omitnan'), '-', 'Color', blue, 'LineWidth', 1.8);
p3 = plot(target(:, 1), target(:, 2), 'k--', 'LineWidth', 1.2);
hold off; grid on; box on
xlabel('Year (AD)'); ylabel('Households');
legend([p1 p2 p3], {sprintf('%s off (mean, shaded = seed range)', featureKey), ...
                    sprintf('%s on', featureKey), 'Real data'}, 'Location', 'northwest', 'Interpreter', 'none');
title(sprintf('Households with %s off and on (%d seeds)', featureKey, nS), 'Interpreter', 'none');
exportgraphics(fig, fullfile(outDir, 'compare_households.png'), 'Resolution', 200);

fig = figure('Color', 'w', 'Name', 'Change in each output');
ok = ~isnan(pctD);
yy = 1:sum(ok);
hold on
xline(0, '-', 'Color', [0.6 0.6 0.6]);
cols = repmat(grey, nOut, 1);  cols(significant, :) = repmat(blue, sum(significant), 1);
idx = find(ok);
for q = 1:numel(idx)
    c = idx(q);
    plot([pctD(c) - pctCI(c), pctD(c) + pctCI(c)], [q q], '-', 'Color', cols(c, :), 'LineWidth', 2);
    plot(pctD(c), q, 'o', 'MarkerFaceColor', cols(c, :), 'MarkerEdgeColor', 'none', 'MarkerSize', 7);
end
hold off; grid on; box on
set(gca, 'YTick', yy, 'YTickLabel', outText(ok), 'YDir', 'reverse');
xlabel('Change when switched on (% of the "off" value), with 95% CI');
title(sprintf('Effect of %s  (blue = p < 0.05)', featureKey), 'Interpreter', 'none');
exportgraphics(fig, fullfile(outDir, 'compare_outputs.png'), 'Resolution', 200);

%% ==== nested and local functions ==========================================================
    function say(msg)
        writelines(string(msg), fullfile(outDir, 'status.txt'));
        writelines(string(datetime('now', 'Format', 'HH:mm:ss')) + "  " + msg, fullfile(outDir, 'log.txt'), ...
                   'WriteMode', 'append');
        disp(msg);
    end
end

function band(x, Hs, colour)
% shaded min-max range across seeds
lo = min(Hs, [], 2, 'omitnan');  hi = max(Hs, [], 2, 'omitnan');
ok = ~isnan(lo) & ~isnan(hi);
x = x(ok);  lo = lo(ok);  hi = hi(ok);
fill([x; flipud(x)], [lo; flipud(hi)], colour, 'FaceAlpha', 0.15, 'EdgeColor', 'none');
end
