%% settings: change these if your folders move 
modelDir  = fullfile(getenv('HOME'), 'Documents', 'ELE458 multi agent systems', ...
                     'Model&coursework', 'Model', 'anasazi-model');
outputDir = fullfile(modelDir, 'outputs');   % household.csv
dataDir   = fullfile(modelDir, 'data');      % map.csv
runModelFirst = false;

%% checks
scriptDir = fileparts(mfilename('fullpath'));
needed = {fullfile(scriptDir, 'householdheatmaps.m'), fullfile(scriptDir, 'foodgraphs.m'), ...
    fullfile(scriptDir, 'Householdsvsreal.m'),  fullfile(scriptDir, 'RunModelMatlab.m')};
for k = 1:numel(needed)
    if ~isfile(needed{k})
        error('Can''t find %s - put run_graphs.m in the same folder as it.', needed{k});
    end
end

%% optionally run the model
if runModelFirst
    RunModelMatlab
end

%%

if ~isfile(fullfile(outputDir, 'household.csv'))
    error('No household.csv in %s - run the model with viewer.output = true first.', outputDir);
end
if ~isfile(fullfile(dataDir, 'map.csv'))
    error('No map.csv in %s - check modelDir at the top of run_graphs.m.', dataDir);
end

%% ---- run the graphs -------------------------------------------------------
% The scripts call "clear", which would wipe this file's variables. Anything
% needed afterwards is stored with setappdata, which "clear" doesn't touch.
setappdata(0, 'run_graphs_startDir', pwd);

addpath(scriptDir);   % so the scripts can be called by name
addpath(dataDir);     % so readtable('map.csv') finds it
cd(outputDir);        % so readtable('household.csv') finds it

fprintf('household heat map');
householdheatmaps     % runs first because it does "close all"

fprintf('food graph');
foodgraphs

fprintf('households vs real\n');
Householdsvsreal

%% ---- tidy up -------------------------------------------------------------
cd(getappdata(0, 'run_graphs_startDir'));
rmappdata(0, 'run_graphs_startDir');
fprintf('Done - %d figures open.\n', numel(findall(0, 'Type', 'figure')));
