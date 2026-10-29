%% settings: change these if your folders move 
modelDir  = fullfile(getenv('HOME'), 'Documents', 'ELE458 multi agent systems', ...
                     'Model&coursework', 'Model', 'anasazi-model');
outputDir = fullfile(modelDir, 'outputs');   % household.csv
dataDir   = fullfile(modelDir, 'data');      % map.csv
runModelFirst = false;

runPython = true;
pythonExe = 'python3';

%% checks
scriptDir = fileparts(mfilename('fullpath'));

graphDir = fullfile(scriptDir, 'graph_outputs');   % every graph gets saved here
if ~isfolder(graphDir)
    mkdir(graphDir);
end
setappdata(0, 'run_graphs_graphDir', graphDir);    % survives the scripts' "clear"


needed = {fullfile(scriptDir, 'householdheatmaps.m'), fullfile(scriptDir, 'foodgraphs.m'), ...
          fullfile(scriptDir, 'RunModelMatlab.m'), ...
          fullfile(scriptDir, 'field_soil_heatmap.py'), ...
          fullfile(scriptDir, 'field_soil_heatmap_animation.py')};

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
%% Python graphs
pythonImages = {};
if runPython
    pyScripts = {'field_soil_heatmap.py', 'field_soil_heatmap_animation.py'};
    for k = 1:numel(pyScripts)
        fprintf('Python: %s\n', pyScripts{k});
        cmd = sprintf('unset LD_LIBRARY_PATH; cd "%s" && %s "%s" "%s" "%s"', ...
                      modelDir, pythonExe, fullfile(scriptDir, pyScripts{k}), outputDir, graphDir);
        status = system(cmd);
        if status ~= 0
            error('%s failed (status %d) - see the Python error above.', pyScripts{k}, status);
        end
    end
    soilDir = fullfile(graphDir, 'field_soil_heatmaps');
    pythonImages = {fullfile(soilDir, 'soil_quality_comparison.png'), ...
                    fullfile(soilDir, 'field_count_comparison.png'), ...
                    fullfile(soilDir, 'field_soil_animation.gif')};
end
setappdata(0, 'run_graphs_images', pythonImages);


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

%% save the MATLAB figures
graphDir = getappdata(0, 'run_graphs_graphDir');
exportgraphics(figure(1), fullfile(graphDir, 'household_heatmap.png'), 'Resolution', 200);
exportgraphics(figure(2), fullfile(graphDir, 'food_graph.png'), 'Resolution', 200);

%% show the Python graphs
images = getappdata(0, 'run_graphs_images');
for k = 1:numel(images)
    [~, name, ext] = fileparts(images{k});
    if ~isfile(images{k})
        fprintf('Missing %s%s - skipped\n', name, ext);
    elseif strcmpi(ext, '.png')
        figure('Color', 'w', 'Name', name);
        image(imread(images{k}));
        axis image off
    else
        system(sprintf('unset LD_LIBRARY_PATH; xdg-open "%s" > /dev/null 2>&1 &', images{k}));
    end
end




%% ---- tidy up -------------------------------------------------------------
cd(getappdata(0, 'run_graphs_startDir'));
rmappdata(0, 'run_graphs_images');
rmappdata(0, 'run_graphs_graphDir');
fprintf('Done - %d figures open.\n', numel(findall(0, 'Type', 'figure')));
