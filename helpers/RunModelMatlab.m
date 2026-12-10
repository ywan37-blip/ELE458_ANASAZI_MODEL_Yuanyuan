function RunModelMatlab(startSeed, endSeed, runLabel, extra)
%RUNMODELMATLAB  Run the model for seeds startSeed..endSeed, all in parallel.
%
%   RunModelMatlab(1, 10)              seeds 1 to 10
%   RunModelMatlab(1, 10, "baseline")  same, with "baseline" in the results folder name
%   RunModelMatlab                     seeds from props/model.props (random.seed.start/end)
%
%   Results go in results/<date>_<runLabel>_seeds<start>-<end>/seed_N/

modelDir = fileparts(fileparts(mfilename('fullpath')));   % this file is in anasazi-model/helpers

% anything not given comes from model.props
props = fileread(fullfile(modelDir, 'props', 'model.props'));
if nargin < 1 || isempty(startSeed)
    startSeed = str2double(regexp(props, '(?m)^\s*random\.seed\.start\s*=\s*(\d+)', 'tokens', 'once'));
end

if nargin < 2 || isempty(endSeed)
    endSeed = str2double(regexp(props, '(?m)^\s*random\.seed\.end\s*=\s*(\d+)', 'tokens', 'once'));
end
if nargin < 3 || strlength(string(runLabel)) == 0
    runLabel = "run";
end
if nargin < 4, extra = ""; end

if isnan(startSeed), startSeed = 1; end
if isnan(endSeed),   endSeed = startSeed; end
if endSeed < startSeed
    error('endSeed (%d) is smaller than startSeed (%d).', endSeed, startSeed);
end

nProcs = max(2, endSeed - startSeed + 1);   % one process per seed (at least 2, so it runs as a batch)

% build, then run; the seed range is passed on the command line, so model.props is not changed
cmd = sprintf(['unset LD_LIBRARY_PATH; cd "%s" && make && ' ...
               'mpirun --oversubscribe -np %d ./bin/main.exe ./props/config.props ./props/model.props ' ...
                              'random.seed.start=%d random.seed.end=%d run.name=%s %s'], ...
              modelDir, nProcs, startSeed, endSeed, runLabel,extra);

fprintf('Running seeds %d-%d (%d processes)\n', startSeed, endSeed, nProcs);
status = system(cmd);
if status ~= 0
    error('The model run failed (status %d) - check the output above.', status);
end
end