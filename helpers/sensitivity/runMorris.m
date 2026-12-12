function outDir = runMorris(label, names, lb, ub, isInt, fixed, trajectories, seeds)
%RUNMORRIS  Morris sensitivity screening of any model.props settings, over several seeds.
% Used by Sensitivity_features and Sensitivity_network (runs with runBatch, reads with readRunOutputs); each of those just lists
% the settings to test, their ranges and the fixed settings, then calls this.
%
%   label         folder name part, e.g. "features"   -> results/sensitivity_<date>_features
%   names         settings to test (model.props keys), e.g. ["hunt.rate" "hunt.radius"]
%   lb, ub        lowest and highest value of each
%   isInt         true for settings that must be whole numbers
%   fixed         settings used in every run, e.g. "viewer.output=false env.level=2"
%   trajectories  one-at-a-time paths (10 is usual)    seeds  e.g. 1:3
%
% Each "trajectory" starts from random settings and changes ONE setting at a time, so each step
% shows that setting's effect. Every point is run with every seed and averaged; the spread between
% seeds gives a noise floor, and a setting only counts as mattering for an output above that floor.
%
% Results: results/sensitivity_<date>_<label>/
%   status.txt, log.txt, model.props, points.csv, morris.csv, summary.txt, results.mat, sens_*.png

levels    = 4;                               % Morris grid: each setting takes 4 evenly spaced values
keepRuns  = false;                           % true = keep every run's output folder (lots of disk space)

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
outDir = fullfile(modelDir, 'results', "sensitivity_" + stamp + "_" + label);
runDir = fullfile(outDir, 'runs');
mkdir(outDir);  mkdir(runDir);
copyfile(fullfile(modelDir, 'props', 'model.props'), fullfile(outDir, 'model.props'));
target = readmatrix(fullfile(modelDir, 'data', 'target_data.csv'));   % year, households

%% ---- Morris design: trajectories of one-at-a-time steps ----------------------------------
k     = numel(names);
delta = levels / (2 * (levels - 1));         % step size in 0..1 units (2/3 for 4 levels)
start = (0:levels/2 - 1) / (levels - 1);     % starting values that leave room for one step up
rng(1);
nPts    = trajectories * (k + 1);
U       = zeros(nPts, k);                    % settings in 0..1 units
traj    = zeros(nPts, 1);                    % which trajectory each point belongs to
changed = zeros(nPts, 1);                    % which setting changed from the previous point (0 = start)
row = 0;
for t = 1:trajectories
    x = start(randi(numel(start), 1, k));
    row = row + 1;  U(row, :) = x;  traj(row) = t;
    for j = randperm(k)                      % change each setting once, in a random order
        x(j) = x(j) + delta;
        row = row + 1;  U(row, :) = x;  traj(row) = t;  changed(row) = j;
    end
end
X = lb + U .* (ub - lb);                     % real values
X(:, isInt) = round(X(:, isInt));

%% ---- run every point with every seed -----------------------------------------------------
nS    = numel(seeds);
jobs  = [repelem((1:nPts)', nS), repmat(seeds(:), nPts, 1)];   % point, seed
total = size(jobs, 1);
dirs  = string(runDir) + filesep + compose("p%04d_s%d", jobs(:, 1), jobs(:, 2));
args  = strings(total, 1);
for i = 1:total
    args(i) = sprintf('%s %s random.seed=%d', fixed, settingsText(X(jobs(i, 1), :)), jobs(i, 2));
end

say(sprintf('Sensitivity started: %d settings to test, %d points x %d seeds = %d runs, %d at a time', ...
            k, nPts, nS, total, max(1, feature('numcores'))));
Y = runBatch(modelDir, args, dirs, target, keepRuns, @say);
if ~keepRuns && isfolder(runDir), rmdir(runDir, 's'); end

%% ---- elementary effects ------------------------------------------------------------------
% keep only the outputs this study produced (e.g. no trust outputs when the network is off)
[~, outNames, outText] = readRunOutputs("", []);
keep = any(~isnan(Y), 1);
Y = Y(:, keep);  outNames = outNames(keep);  outText = outText(keep);
Y3   = reshape(Y, nS, nPts, []);             % seed x point x output
Ym   = reshape(mean(Y3, 1, 'omitnan'), nPts, []);   % seed-averaged
Ysd  = reshape(std(Y3, 0, 1, 'omitnan'), nPts, []); % spread between seeds
nOut = numel(outNames);

EE = nan(trajectories, k, nOut);             % effect of a full step of setting j, in output units
for r = find(changed > 0)'
    EE(traj(r), changed(r), :) = reshape((Ym(r, :) - Ym(r - 1, :)) / delta, 1, 1, []);
end
mu     = reshape(mean(EE, 1, 'omitnan'), k, nOut);        % average effect (sign = direction)
muStar = reshape(mean(abs(EE), 1, 'omitnan'), k, nOut);   % average size of effect (the ranking)
sigma  = reshape(std(EE, 0, 1, 'omitnan'), k, nOut);      % spread = non-linear / interacts with others

% noise floor: the mu* a setting with NO effect would still get from seed randomness.
% One step compares two means of nS seeds, so its noise is sdSeed*sqrt(2/nS)/delta; the mean of
% |noise| is 0.8 of that, and a further 2 standard errors over the trajectories is added on top.
sdSeed  = mean(Ysd, 1, 'omitnan');
noiseEE = sdSeed * sqrt(2 / nS) / delta;
floorMu = noiseEE * (0.8 + 2 * 0.6 / sqrt(trajectories));
if nS < 2, floorMu(:) = 0; end               % one seed: no spread to measure
matters = muStar > floorMu;                  % k x nOut

%% ---- save --------------------------------------------------------------------------------
P = array2table([(1:nPts)' traj changed X Ym Ysd]);
P.Properties.VariableNames = cellstr(["point" "trajectory" "changed" names outNames + "_mean" outNames + "_seed_sd"]);
writetable(P, fullfile(outDir, 'points.csv'));

[oi, si] = meshgrid(1:nOut, 1:k);
M = table(outNames(oi(:))', names(si(:))', mu(:), muStar(:), sigma(:), floorMu(oi(:))', matters(:), ...
          'VariableNames', {'output', 'setting', 'mu', 'mu_star', 'sigma', 'noise_floor', 'matters'});
writetable(M, fullfile(outDir, 'morris.csv'));

% overall ranking: each output's mu* scaled to its biggest, averaged over the outputs
scaled = muStar ./ max(max(muStar, [], 1), eps);
overall = mean(scaled, 2, 'omitnan');
[~, order] = sort(overall, 'descend');
lines = ["Morris sensitivity: " + label, ...
         sprintf('%d trajectories x %d seeds = %d runs, %s', trajectories, nS, total, stamp), ...
         "Fixed: " + fixed, "", ...
         "Rank  Setting                 Overall (0-1)  Affects (mu* above seed noise)"];
for q = 1:k
    j = order(q);
    hits = outNames(matters(j, :));
    if isempty(hits), hits = "nothing measurable"; end
    lines(end + 1) = sprintf('%-5d %-23s %-14.2f %s', q, names(j), overall(j), strjoin(hits, ", ")); %#ok<AGROW>
end
lines(end + 1) = "";
lines(end + 1) = "mu* = average size of the change in an output when the setting moves across 2/3 of its range.";
lines(end + 1) = "sigma well above mu* = the effect depends on the other settings (non-linear or interacting).";
writelines(lines, fullfile(outDir, 'summary.txt'));

save(fullfile(outDir, 'results.mat'), 'names', 'lb', 'ub', 'outNames', 'outText', 'X', 'U', 'traj', ...
     'changed', 'seeds', 'Y', 'Ym', 'Ysd', 'EE', 'mu', 'muStar', 'sigma', 'floorMu', 'matters', ...
     'overall', 'delta', 'trajectories', 'fixed');
say("Finished: " + outDir);
disp(join(lines, newline));

plotSensitivity(outDir);

%% ==== nested functions (share the variables above) ========================================
    function s = settingsText(x)
        s = strjoin(names + "=" + compose('%g', x), " ");
    end

    function say(msg)
        % one line to status.txt (overwritten) and log.txt (kept), and on screen
        writelines(string(msg), fullfile(outDir, 'status.txt'));
        writelines(string(datetime('now', 'Format', 'HH:mm:ss')) + "  " + msg, fullfile(outDir, 'log.txt'), ...
                   'WriteMode', 'append');
        disp(msg);
    end
end
