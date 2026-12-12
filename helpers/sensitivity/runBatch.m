function [Y, households] = runBatch(modelDir, args, dirs, target, keepRuns, say)
%RUNBATCH  Run the model once per row of args, several at a time, and read each run's outputs.
%
%   [Y, households] = runBatch(modelDir, args, dirs, target, keepRuns, say)
%
%   args       string array: the extra model.props settings for each run ("key=value key=value ...")
%   dirs       string array: the output folder for each run
%   target     [year households] from data/target_data.csv
%   keepRuns   false = delete each run's folder once its outputs are read
%   say        function that reports progress, e.g. @disp
%
%   Y           one row of outputs per run (see readRunOutputs)
%   households  households per year, one column per run (NaN if a run failed)

nParallel = max(1, feature('numcores'));
total = numel(args);
[~, names] = readRunOutputs("", []);
Y = nan(total, numel(names));
households = nan(size(target, 1), total);
tic
for s = 1:nParallel:total                    % launch a batch in the background, wait, read it
    idx = s : min(total, s + nParallel - 1);
    parts = strings(1, numel(idx));
    for q = 1:numel(idx)
        i = idx(q);
        parts(q) = sprintf('./bin/main.exe ./props/config.props ./props/model.props %s "output.dir=%s" > /dev/null 2>&1 &', ...
                           args(i), dirs(i));
    end
    % cd on its own (";" not "&&"), so every background run starts in the model folder
    system(sprintf('unset LD_LIBRARY_PATH; cd "%s" || exit 1; %s wait', modelDir, strjoin(parts, ' ')));
    for i = idx
        [Y(i, :), ~, ~, h] = readRunOutputs(dirs(i), target);
        m = min(numel(h), size(households, 1));
        households(1:m, i) = h(1:m);
        if ~keepRuns && isfolder(dirs(i)), rmdir(dirs(i), 's'); end
    end
    done = idx(end);
    left = toc / done * (total - done);
    say(sprintf('Run %d of %d (%.0f%%), %.1f min so far, about %.1f min left, %d failed', ...
                done, total, 100 * done / total, toc / 60, left / 60, sum(all(isnan(Y(1:done, :)), 2))));
end
end
