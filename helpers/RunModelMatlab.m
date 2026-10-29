%% optionally run the model

fprintf('Running the model');
cmd = sprintf('unset LD_LIBRARY_PATH; cd "%s" && ./bin/main.exe ./props/config.props ./props/model.props', modelDir);
status = system(cmd);
if status ~= 0
    error('The model exited with status %d - check the output above.', status);
end

