classdef CalibrationLog < handle
%CALIBRATIONLOG  Folder, progress messages and results for any calibration or optimisation.
%
% Works with any optimiser (surrogateopt, bayesopt, particleswarm, a hand-made sweep):
% the score function calls begin / stage / finish for every evaluation.
%
%   cal = CalibrationLog("ecology", ["pred.attack" "prey.growth"], 120, resultsDir)
%   cal.note("text")                          add a line to settings.txt (what is tuned, ranges, targets)
%   n = cal.begin(x)                          evaluation n starts with settings x
%   cal.stage("running the model")            say what evaluation n is doing now
%   cal.finish(x, score, stats, runFolder)    record the result, move the run folder in, update the best
%   cal.done()                                final summary
%   cal.settingsText(x)                       "pred.attack=300 prey.growth=1.5" (for the command line)
%   cal.echo = false                          stop printing every message (files are still written)
%
% Folder made: <resultsDir>/calibration_<date>_<name>/
%   settings.txt          what is tuned, the ranges, the targets, the fixed settings
%   model.props           copy of the settings file the calibration started from (copied by the caller)
%   log.txt               every message, with the time, in order
%   status.txt            one line: what is happening right now (open it at any time)
%   evaluations.csv       one row per evaluation: number, settings, measured stats, score, best so far, seconds
%   best.txt              the best evaluation so far and its settings
%   best_settings.props   the best settings, ready to paste into model.props
%   001/ 002/ ...         each evaluation's run: model.props, run_info.txt, seed_1/ ...
%
% stats must be a struct with the SAME fields on every call (use NaN for a failed run).

    properties
        folder              % this calibration's folder
        name                % short name, e.g. "ecology"
        names               % names of the settings being tuned
        maxEvals            % planned number of evaluations (for "n of N" and the time left)
        n = 0               % current evaluation number
        bestScore = Inf     % best (lowest) score so far
        bestN = 0           % evaluation number of the best score
        bestX = []          % settings of the best score
        statNames = strings(0)
        echo = true         % false = write to the files only, not the Command Window
    end

    properties (Access = private)
        t0                  % clock for the whole calibration
        tEval               % clock for the current evaluation
    end

    methods
        function obj = CalibrationLog(name, names, maxEvals, resultsDir)
            obj.name     = string(name);
            obj.names    = string(names);
            obj.maxEvals = maxEvals;
            stamp = string(datetime('now', 'Format', 'yyyy-MM-dd_HH-mm-ss'));
            obj.folder = fullfile(string(resultsDir), "calibration_" + stamp + "_" + obj.name);
            mkdir(obj.folder);
            obj.t0 = tic;
            obj.note("Tuned: " + strjoin(obj.names, ", "));
            obj.say("Calibration '" + obj.name + "' started: " + numel(obj.names) + ...
                    " settings, up to " + maxEvals + " evaluations, folder " + obj.folder);
        end

        function say(obj, msg)
            % timestamped line: appended to log.txt, replaces status.txt, shown in the Command Window
            msgLine = string(datetime('now', 'Format', 'HH:mm:ss')) + "  " + string(msg);
            obj.writeText('log.txt', msgLine, 'a');
            obj.writeText('status.txt', msgLine, 'w');
            if obj.echo, disp(msgLine); end
        end

        function note(obj, msg)
            % a line for settings.txt (no time stamp)
            obj.writeText('settings.txt', string(msg), 'a');
        end

        function n = begin(obj, x)
            obj.n = obj.n + 1;
            n = obj.n;
            obj.tEval = tic;
            obj.say(sprintf('Evaluation %d/%d started: %s', n, obj.maxEvals, obj.settingsText(x)));
        end

        function stage(obj, what)
            obj.say(sprintf('Evaluation %d/%d: %s', obj.n, obj.maxEvals, what));
        end

        function finish(obj, x, score, stats, runFolder)
            secs = toc(obj.tEval);

            % move this evaluation's run folder into the calibration folder as 001, 002, ...
            if nargin >= 5 && strlength(string(runFolder)) > 0 && isfolder(runFolder)
                movefile(char(runFolder), char(fullfile(obj.folder, sprintf('%03d', obj.n))));
            end

            improved = score < obj.bestScore;
            if improved
                obj.bestScore = score;
                obj.bestN = obj.n;
                obj.bestX = x;
            end

            % one row in evaluations.csv
            f = fullfile(obj.folder, 'evaluations.csv');
            if ~isfile(f)
                obj.statNames = string(fieldnames(stats))';
                writecell(cellstr(["eval", obj.names, obj.statNames, "score", "best_so_far", "seconds"]), f);
            end
            statVals = zeros(1, numel(obj.statNames));
            for k = 1:numel(obj.statNames)
                statVals(k) = stats.(obj.statNames(k));
            end
            writematrix([obj.n, x(:)', statVals, score, obj.bestScore, secs], f, 'WriteMode', 'append');

            % best.txt and best_settings.props
            if improved
                txt = [sprintf("Best evaluation: %03d", obj.n); sprintf("Score: %.6g", score)];
                props = "# best settings from calibration " + obj.name + ", evaluation " + sprintf('%03d', obj.n);
                for k = 1:numel(obj.names)
                    txt(end + 1) = obj.names(k) + " = " + sprintf('%g', x(k)); %#ok<AGROW>
                    props(end + 1) = obj.names(k) + " = " + sprintf('%g', x(k)); %#ok<AGROW>
                end
                for k = 1:numel(obj.statNames)
                    txt(end + 1) = obj.statNames(k) + ": " + sprintf('%g', statVals(k)); %#ok<AGROW>
                end
                obj.writeText('best.txt', strjoin(txt, newline), 'w');
                obj.writeText('best_settings.props', strjoin(props, newline), 'w');
            end

            left = (obj.maxEvals - obj.n) * toc(obj.t0) / obj.n;
            flag = "";
            if improved, flag = "  NEW BEST"; end
            obj.say(sprintf('Evaluation %d/%d finished in %.0f s: score %.4g%s (best %.4g at %03d, about %.0f min left)', ...
                obj.n, obj.maxEvals, secs, score, flag, obj.bestScore, obj.bestN, left / 60));
        end

        function done(obj)
            obj.say(sprintf('Calibration finished: %d evaluations in %.1f min; best score %.4g at evaluation %03d', ...
                obj.n, toc(obj.t0) / 60, obj.bestScore, obj.bestN));
        end

        function t = settingsText(obj, x)
            t = strjoin(obj.names + "=" + string(x(:)'), " ");
        end
    end

    methods (Access = private)
        function writeText(obj, file, text, mode)
            fid = fopen(fullfile(obj.folder, file), mode);
            fprintf(fid, '%s\n', text);
            fclose(fid);
        end
    end
end
