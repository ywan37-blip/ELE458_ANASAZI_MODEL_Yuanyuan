%% Make the graphs for one seed of one batch run.
%% settings

startSeed = 1; % seeds for a new batch (only used if runModelFirst = true); [] = from model.props
endSeed   = 4;


runModelFirst = true; % true = run a new batch of seeds first (seeds from props/model.props)
runLabel = "run"; % name for that new batch's folder, e.g. "baseline"

runName = "";        % which batch to graph: "" = newest, or part of its name, e.g. "baseline"
seed    = [];          % which seed: [] = first seed of that batch, or a number, e.g. 3

runPython = true;  % true = also make the Python soil heat maps
pythonExe = 'python3';

%% folders (worked out from where this file is - no need to edit)
scriptDir  = fileparts(mfilename('fullpath')); % anasazi-model/helpers
modelDir   = fileparts(scriptDir); % anasazi-model
resultsDir = fullfile(modelDir, 'results'); % batches of seeds
dataDir    = fullfile(modelDir, 'data');% map.csv, target_data.csv
addpath(scriptDir); % findRunFolder, graph scripts
addpath(fullfile(scriptDir, 'HouseHolds')); % Householdsvsreal
addpath(dataDir); % so the graph scripts can read map.csv and target_data.csv

%% check the helper files are all here
needed = {'householdheatmaps.m', 'foodgraphs.m', 'RunModelMatlab.m', 'findRunFolder.m', ...
          fullfile('HouseHolds', 'Householdsvsreal.m'), ...
          'field_soil_heatmap.py', 'field_soil_heatmap_animation.py'};
for k = 1:numel(needed)
    if ~isfile(fullfile(scriptDir, needed{k}))
        error('Can''t find %s in %s.', needed{k}, scriptDir);
    end
end

%% optionally run the model
if runModelFirst
    RunModelMatlab(startSeed, endSeed, runLabel)
end

%% pick the batch and seed to graph
[outputDir, runDir, seed] = findRunFolder(resultsDir, runName, seed);
graphDir = fullfile(runDir, 'graphs', sprintf('seed_%d', seed));   % save graphs next to the data
if ~isfolder(graphDir), mkdir(graphDir); end
setappdata(0, 'run_graphs_graphDir', graphDir);

if ~isfile(fullfile(outputDir, 'household.csv'))
    error('No household.csv in %s - run the model with viewer.output = true.', outputDir);
end
if ~isfile(fullfile(dataDir, 'map.csv'))
    error('No map.csv in %s.', dataDir);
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
close all                                   % so the new graphs are figures 1, 2 and 3
setappdata(0, 'run_graphs_startDir', pwd);
cd(outputDir);                              % the graph scripts read the csv files from here

fprintf('household heat map\n');
householdheatmaps                           % figure 1

fprintf('food graph\n');
foodgraphs                                  % figure 2

fprintf('households vs real\n');
Householdsvsreal                            % figure 3

%% save the MATLAB figures
graphDir = getappdata(0, 'run_graphs_graphDir');   % the graph scripts 'clear' variables, so read it back
exportgraphics(figure(1), fullfile(graphDir, 'household_heatmap.png'), 'Resolution', 200);
exportgraphics(figure(2), fullfile(graphDir, 'food_graph.png'), 'Resolution', 200);
exportgraphics(figure(3), fullfile(graphDir, 'households_vs_real.png'), 'Resolution', 200);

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
fprintf('Done - %d figures open, saved in %s\n', numel(findall(0, 'Type', 'figure')), graphDir);